import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_data.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/models/message_part.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/project_scope.dart';

/// Stage 3 batch 3: B5 (row-level memory mutations + unified lock),
/// B6 (project-aware bounded snapshot), B8 (malformed tool payload logging).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase database;
  late BusinessRepository businessRepository;
  late BusinessPreferences preferences;
  late ChatDatabaseRepository chatRepository;
  late MemoryRepository memoryRepository;

  setUp(() async {
    database = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON;'),
      ),
    );
    businessRepository = BusinessRepository(database);
    preferences = BusinessPreferences(businessRepository);
    chatRepository = ChatDatabaseRepository(database);
    memoryRepository = MemoryRepository(preferences);
    await chatRepository.ensureReady();
    await preferences.load();
  });

  tearDown(() async {
    ProjectScope.clearActive();
    await database.close();
  });

  Future<void> seed(
    String id, {
    MemoryType type = MemoryType.identity,
    MemoryScope scope = MemoryScope.global,
    String? assistantId,
    String? projectId,
    String? workspaceId,
    int created = 1000,
    int? updated,
    int sortOrder = 0,
    List<String> relatedIds = const [],
  }) {
    return businessRepository.upsertEntity(
      BusinessEntityKind.memoryEntry,
      BusinessEntityValue(
        id: id,
        sortOrder: sortOrder,
        payload: jsonEncode({
          'id': id,
          'scope': MemoryEntry.scopeToString(scope),
          'assistantId': assistantId,
          'type': MemoryEntry.typeToString(type),
          'status': 'active',
          'content': 'content-$id',
          'source': 'manual',
          'relatedIds': relatedIds,
          if (projectId != null || workspaceId != null)
            'extraJson': {'projectId': ?projectId, 'workspaceId': ?workspaceId},
          'createdAt': created,
          'updatedAt': updated ?? created,
        }),
      ),
    );
  }

  Future<List<String>> blobIds() async {
    final raw = preferences.getString(BusinessEntityKind.memoryEntry.sourceKey);
    if (raw == null || raw.isEmpty) return const [];
    return [
      for (final item in jsonDecode(raw) as List) (item as Map)['id'] as String,
    ];
  }

  group('B5 unified lock + row-level mutations', () {
    test(
      'second repository instance cannot lose a concurrent create',
      () async {
        await seed('mem_seed', sortOrder: 0);
        // Fresh preferences so the runtime blob reflects the seeded row.
        preferences = BusinessPreferences(businessRepository);
        memoryRepository = MemoryRepository(preferences);
        await preferences.load();
        final other = MemoryRepository(preferences);
        var insideLock = false;
        final holder = memoryRepository.runExclusive(() async {
          final stale = await memoryRepository.readAll();
          insideLock = true;
          // Give the other instance time to finish if it is not locked out.
          await Future<void>.delayed(const Duration(milliseconds: 80));
          await memoryRepository.writeAll(stale);
        });
        while (!insideLock) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        final concurrent = other.create(
          scope: MemoryScope.global,
          type: MemoryType.workflow,
          content: 'from other instance',
          source: MemorySource.manual,
        );
        await holder;
        final created = await concurrent;
        final ids = (await memoryRepository.readAll()).map((e) => e.id).toSet();
        expect(ids, containsAll(['mem_seed', created.id]));
        final rows = await chatRepository.memoriesByIds([created.id]);
        expect(rows, hasLength(1));
      },
    );

    test('standalone upsertOne queues behind a bulk write', () async {
      final a = await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.identity,
        content: 'Alpha',
        source: MemorySource.manual,
      );
      var insideLock = false;
      final holder = memoryRepository.runExclusive(() async {
        final stale = await memoryRepository.readAll();
        insideLock = true;
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await memoryRepository.writeAll(stale);
      });
      while (!insideLock) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      final upsert = memoryRepository.upsertOne(
        a.copyWith(content: 'Alpha updated by row'),
      );
      await holder;
      await upsert;
      final loaded = (await chatRepository.memoriesByIds([a.id])).single;
      expect(loaded.content, 'Alpha updated by row');
    });

    test(
      'upsertOne preserves blob position and sort_order; new rows append',
      () async {
        await seed('mem_a', sortOrder: 0, created: 1000);
        await seed('mem_b', sortOrder: 1, created: 2000);
        await seed('mem_c', sortOrder: 2, created: 3000);
        // Fresh preferences so the runtime blob reflects seeded rows.
        preferences = BusinessPreferences(businessRepository);
        memoryRepository = MemoryRepository(preferences);
        await preferences.load();
        expect(await blobIds(), ['mem_a', 'mem_b', 'mem_c']);

        final b = (await chatRepository.memoriesByIds(['mem_b'])).single;
        await memoryRepository.upsertOne(b.copyWith(content: 'B changed'));
        expect(await blobIds(), ['mem_a', 'mem_b', 'mem_c']);

        final d = await memoryRepository.create(
          scope: MemoryScope.global,
          type: MemoryType.identity,
          content: 'Delta',
          source: MemorySource.manual,
        );
        expect(await blobIds(), ['mem_a', 'mem_b', 'mem_c', d.id]);

        final rows = await database
            .customSelect(
              'SELECT id, sort_order FROM memory_entry_rows ORDER BY sort_order;',
            )
            .get();
        expect(rows.map((r) => r.read<String>('id')).toList(), [
          'mem_a',
          'mem_b',
          'mem_c',
          d.id,
        ]);
        final sortOrders = rows.map((r) => r.read<int>('sort_order')).toList();
        expect(sortOrders.toSet(), hasLength(4));
        expect(sortOrders, orderedEquals([...sortOrders]..sort()));
      },
    );

    test('single-entry update does not rewrite untouched rows', () async {
      final a = await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.identity,
        content: 'Keep A',
        source: MemorySource.manual,
      );
      final b = await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.identity,
        content: 'Change B',
        source: MemorySource.manual,
      );
      Future<Map<String, (String, int, int)>> snapshotRows() async {
        final rows = await database
            .customSelect(
              'SELECT id, payload, sort_order, updated_at '
              'FROM memory_entry_rows;',
            )
            .get();
        return {
          for (final r in rows)
            r.read<String>('id'): (
              r.read<String>('payload'),
              r.read<int>('sort_order'),
              r.read<int>('updated_at'),
            ),
        };
      }

      final before = await snapshotRows();
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final updated = await memoryRepository.updateContent(b.id, 'B v2');
      expect(updated?.content, 'B v2');
      final after = await snapshotRows();
      expect(after[a.id], before[a.id]);
      expect(after[b.id]!.$2, before[b.id]!.$2);
      expect(after[b.id]!.$1, contains('B v2'));
      expect(await blobIds(), [a.id, b.id]);
    });

    test('archive strips reverse links via row writes only', () async {
      final a = await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.workflow,
        content: 'Keep',
        source: MemorySource.manual,
      );
      final b = await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.workflow,
        content: 'Archive',
        source: MemorySource.manual,
        relatedIds: [a.id],
      );
      await memoryRepository.linkBidirectional(a.id, b.id);
      expect(await memoryRepository.archive(b.id), isTrue);
      final kept = (await chatRepository.memoriesByIds([a.id])).single;
      expect(kept.relatedIds, isEmpty);
      final archived = (await chatRepository.memoriesByIds([b.id])).single;
      expect(archived.status, MemoryStatus.archived);
      expect(await blobIds(), containsAll([a.id, b.id]));
    });
  });

  group('B6 project-aware bounded snapshot', () {
    test('safety cap keeps newest visible of current project only', () async {
      // Other project has many older entries that would fill a naive
      // oldest-first LIMIT and crowd out the current project.
      for (var i = 0; i < 6; i++) {
        await seed(
          'mem_other$i',
          projectId: 'p-other',
          created: 1000 + i,
          updated: 1000 + i,
          sortOrder: i,
        );
      }
      for (var i = 0; i < 5; i++) {
        await seed(
          'mem_cur$i',
          projectId: 'p-cur',
          created: 5000 + i,
          updated: 5000 + i,
          sortOrder: 10 + i,
        );
      }
      await seed('mem_global', created: 9000, updated: 9000, sortOrder: 99);

      final capped = await chatRepository.queryVisibleMemories(
        assistantId: null,
        applyProjectScope: false,
        projectVisibility: (projectId: 'p-cur', isolated: false),
        safetyCap: 3,
      );
      // Newest-updated three visible: global(9000), cur4(5004), cur3(5003),
      // returned in canonical scope/created order.
      expect(capped.map((e) => e.id).toList(), [
        'mem_cur3',
        'mem_cur4',
        'mem_global',
      ]);

      final uncapped = await chatRepository.queryVisibleMemories(
        assistantId: null,
        applyProjectScope: false,
        projectVisibility: (projectId: 'p-cur', isolated: false),
      );
      expect(uncapped.map((e) => e.id).toSet(), {
        'mem_cur0',
        'mem_cur1',
        'mem_cur2',
        'mem_cur3',
        'mem_cur4',
        'mem_global',
      });
    });

    test('isolated visibility is enforced in SQL selection', () async {
      await seed('mem_iso', projectId: 'ws-1', created: 1000, sortOrder: 0);
      await seed('mem_plain', created: 2000, sortOrder: 1);
      await seed(
        'mem_apk',
        type: MemoryType.apkPatch,
        workspaceId: 'ws-1',
        created: 3000,
        sortOrder: 2,
      );
      await seed(
        'mem_apk_other',
        type: MemoryType.apkPatch,
        workspaceId: 'ws-2',
        created: 4000,
        sortOrder: 3,
      );
      final visible = await chatRepository.queryVisibleMemories(
        assistantId: null,
        applyProjectScope: false,
        projectVisibility: (projectId: 'ws-1', isolated: true),
        safetyCap: 10,
      );
      expect(visible.map((e) => e.id).toSet(), {'mem_iso', 'mem_apk'});
    });

    test('snapshot data is capped and totals stay truthful', () async {
      for (var i = 0; i < 4; i++) {
        await seed(
          'mem_s$i',
          projectId: 'p-cur',
          created: 1000 + i,
          updated: 1000 + i,
          sortOrder: i,
        );
      }
      await seed('mem_else', projectId: 'p-other', created: 500, sortOrder: 9);
      final data = await chatRepository.readMemorySnapshotData(
        assistantId: 'assistant-1',
        projectVisibility: (projectId: 'p-cur', isolated: false),
        safetyCap: 2,
      );
      expect(data.memories.map((e) => e.id).toList(), ['mem_s2', 'mem_s3']);
      expect(data.totalsByType[MemoryType.identity], 4);
    });

    test(
      'queryAllMemories supports limit/offset without hiding by default',
      () async {
        for (var i = 0; i < 5; i++) {
          await seed('mem_all$i', created: 1000 + i, updated: 1000 + i);
        }
        final all = await chatRepository.queryAllMemories();
        expect(all, hasLength(5));
        final page = await chatRepository.queryAllMemories(limit: 2, offset: 2);
        expect(page.map((e) => e.id).toList(), ['mem_all2', 'mem_all1']);
      },
    );
  });

  group('B8 malformed tool payloads are logged once, without raw content', () {
    test(
      'truncated payload logs once per site and message still loads',
      () async {
        final logs = <String>[];
        final previous = debugPrint;
        debugPrint = (message, {wrapWidth}) {
          if (message != null) logs.add(message);
        };
        addTearDown(() => debugPrint = previous);
        final now = DateTime.utc(2026, 12, 27);
        const secret = 'sk-secret-value-1234567890';
        Future<void> save() => chatRepository.putMigrationBatch(
          conversations: [
            Conversation(
              id: 'conv-b8',
              title: 'B8',
              createdAt: now,
              updatedAt: now,
              messageIds: const ['msg-b8'],
            ),
          ],
          messages: [
            (
              message: ChatMessage(
                id: 'msg-b8',
                role: 'assistant',
                conversationId: 'conv-b8',
                timestamp: now,
                parts: const [
                  TextPart('before'),
                  ToolCallPart('{"id":"call_1","content":"$secret"'),
                  TextPart('after'),
                ],
              ),
              messageOrder: 0,
            ),
          ],
          toolEventsByMessageId: const {
            'msg-b8': [
              {
                'id': 'call_1',
                'name': 'search_web',
                'content': '{"items": [{"title": "x"}',
              },
            ],
          },
          geminiSignaturesByMessageId: const {},
        );

        await save();
        final firstCount = chatRepository.malformedToolPayloadLogCount;
        expect(firstCount, greaterThanOrEqualTo(2));
        await save();
        expect(chatRepository.malformedToolPayloadLogCount, firstCount);

        final malformedLogs = logs
            .where((line) => line.contains('Malformed tool payload'))
            .toList();
        expect(malformedLogs, hasLength(firstCount));
        expect(malformedLogs.join('\n'), isNot(contains(secret)));
        expect(malformedLogs.join('\n'), contains('payloadChars='));

        final loaded = await chatRepository.getMessage('msg-b8');
        expect(loaded, isNotNull);
        expect(loaded!.parts.whereType<TextPart>(), hasLength(2));
      },
    );
  });
}
