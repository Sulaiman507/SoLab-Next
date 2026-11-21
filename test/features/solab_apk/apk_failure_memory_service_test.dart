import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/features/solab_apk/services/apk_failure_memory_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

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

  tearDown(() => database.close());

  group('ApkFailureMemoryService（A2 失败记忆落库）', () {
    test('recordFailure 落库 apk_failure 类型，content 可读、extraJson 结构化', () async {
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: 'FIELD_STATE_LOCATE',
        apkPath: '/w/FlowMark_3.3.6.apk',
        failureReason: 'NO_WRITER',
        target: 'Lcom/x/Bean;->isVip:Z',
        detail: '2 写 0 读',
      );
      final all = await memoryRepository.readByType(MemoryType.apkFailure);
      expect(all.length, 1);
      final e = all.single;
      expect(e.type, MemoryType.apkFailure);
      expect(e.source, MemorySource.tool);
      expect(e.content, contains('NO_WRITER'));
      expect(e.extraJson?['failureReason'], 'NO_WRITER');
      expect(e.extraJson?['apkKey'], 'FlowMark_3.3.6.apk');
      expect(e.extraJson?['count'], 1);
    });

    test('同键重复失败去重：count 递增不新增条目', () async {
      const args = (
        command: 'FIELD_STATE_LOCATE',
        apkPath: '/w/FlowMark_3.3.6.apk',
        failureReason: 'NO_WRITER',
        target: 'Lcom/x/Bean;->isVip:Z',
      );
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: args.command,
        apkPath: args.apkPath,
        failureReason: args.failureReason,
        target: args.target,
      );
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: args.command,
        apkPath: args.apkPath,
        failureReason: args.failureReason,
        target: args.target,
      );
      // 同 apk 不同目标 → 新条目。
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: args.command,
        apkPath: args.apkPath,
        failureReason: args.failureReason,
        target: 'Lcom/y/Other;->flag:Z',
      );
      final all = await memoryRepository.readByType(MemoryType.apkFailure);
      expect(all.length, 2);
      final dup = all.firstWhere(
        (e) => e.extraJson?['target'] == args.target,
      );
      expect(dup.extraJson?['count'], 2);
    });

    test('failureReason 为空不落库', () async {
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: 'VERIFY_ARTIFACT',
        apkPath: '/w/app.apk',
        failureReason: '',
      );
      expect(await memoryRepository.readByType(MemoryType.apkFailure), isEmpty);
    });

    test('summaryForPrompt 按 apk 过滤并倒序输出', () async {
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: 'FIELD_STATE_LOCATE',
        apkPath: '/w/a.apk',
        failureReason: 'NO_WRITER',
        target: 'Lx;->a:Z',
      );
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: 'FIELD_CANDIDATE_MINE',
        apkPath: '/w/b.apk',
        failureReason: 'NO_CANDIDATES',
      );
      final forA = await ApkFailureMemoryService.summaryForPrompt(
        memoryRepository,
        apkPath: '/w/a.apk',
      );
      expect(forA.length, 1);
      expect(forA.single['failureReason'], 'NO_WRITER');
      final all = await ApkFailureMemoryService.summaryForPrompt(
        memoryRepository,
      );
      expect(all.length, 2);
    });
  });

  group('每 APP 只保留最近几条（用户 2026-10-04 口径）', () {
    Future<void> recordMany(
      String apkPath,
      String prefix,
      int count, {
      int startDay = 1,
    }) async {
      for (var i = 0; i < count; i++) {
        await ApkFailureMemoryService.recordFailure(
          memoryRepository,
          command: '$prefix$i',
          apkPath: apkPath,
          failureReason: 'REASON_$i',
          now: DateTime.utc(2026, 1, startDay + i),
        );
      }
    }

    test('同 APP 超过上限时自动清理，保留最近的几条', () async {
      await recordMany('/w/FlowMark.apk', 'CMD_', 8);
      final all = await memoryRepository.readByType(MemoryType.apkFailure);
      expect(all.length, ApkFailureMemoryService.keepPerApp);
      expect(
        all.map((e) => e.extraJson?['command']).toSet(),
        <String>{'CMD_3', 'CMD_4', 'CMD_5', 'CMD_6', 'CMD_7'},
        reason: '保留最近 5 条（第 4~8 天写入的），最旧的被清理',
      );
    });

    test('上限按 APP 分别计数：另一个 APP 的记忆不被牵连', () async {
      await recordMany('/w/a.apk', 'A', 7);
      await ApkFailureMemoryService.recordFailure(
        memoryRepository,
        command: 'B0',
        apkPath: '/w/b.apk',
        failureReason: 'R0',
        now: DateTime.utc(2026, 2, 1),
      );
      final all = await memoryRepository.readByType(MemoryType.apkFailure);
      expect(
        all.where((e) => e.extraJson?['apkKey'] == 'a.apk').length,
        ApkFailureMemoryService.keepPerApp,
      );
      expect(all.where((e) => e.extraJson?['apkKey'] == 'b.apk').length, 1);
    });

    test('pruned 是纯函数：只裁失败记忆，别的类型原样保留', () async {
      await memoryRepository.create(
        scope: MemoryScope.global,
        type: MemoryType.workflow,
        content: '别的记忆',
        source: MemorySource.manual,
      );
      // 直接落盘 8 条（recordFailure 写入时已自带清理，这里要验纯函数本身）。
      await memoryRepository.writeAll(<MemoryEntry>[
        ...await memoryRepository.readAll(),
        for (var i = 0; i < 8; i++)
          MemoryEntry(
            id: 'f$i',
            scope: MemoryScope.assistant,
            assistantId: 'builtin-apk-mod',
            type: MemoryType.apkFailure,
            content: 'CMD_$i',
            source: MemorySource.tool,
            extraJson: {'apkKey': 'FlowMark.apk', 'command': 'CMD_$i'},
            createdAt: DateTime.utc(2026, 1, 1 + i),
            updatedAt: DateTime.utc(2026, 1, 1 + i),
          ),
      ]);
      final kept = ApkFailureMemoryService.pruned(
        await memoryRepository.readAll(),
      );
      expect(kept.where((e) => e.type == MemoryType.workflow).length, 1);
      expect(
        kept.where((e) => e.type == MemoryType.apkFailure).length,
        ApkFailureMemoryService.keepPerApp,
      );
      // 纯函数不改仓库：磁盘上仍是 8 条。
      expect(
        (await memoryRepository.readByType(MemoryType.apkFailure)).length,
        8,
      );
    });

    test('pruneNow 返回清理条数，第二次为空操作', () async {
      await memoryRepository.writeAll(<MemoryEntry>[
        for (var i = 0; i < 8; i++)
          MemoryEntry(
            id: 'f$i',
            scope: MemoryScope.assistant,
            assistantId: 'builtin-apk-mod',
            type: MemoryType.apkFailure,
            content: 'CMD_$i',
            source: MemorySource.tool,
            extraJson: {'apkKey': 'FlowMark.apk', 'command': 'CMD_$i'},
            createdAt: DateTime.utc(2026, 1, 1 + i),
            updatedAt: DateTime.utc(2026, 1, 1 + i),
          ),
      ]);
      expect(await ApkFailureMemoryService.pruneNow(memoryRepository), 3);
      expect(await ApkFailureMemoryService.pruneNow(memoryRepository), 0);
    });
  });
}
