import 'dart:convert';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/solab_apk/services/apk_memory_distill_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// APK 经验蒸馏的收口（用户 2026-10-04）：
/// ①「无需整理」要说清为什么（scan 诊断）②只扫 active（写回改归档后不能重复合并）
/// ③缺包名不合并（跨 APP 合并是历史事故）④输出收敛长度 ⑤写回是归档不是删除。
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase database;
  late BusinessPreferences preferences;
  late MemoryRepository memoryRepository;

  setUp(() async {
    database = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON;'),
      ),
    );
    final businessRepository = BusinessRepository(database);
    preferences = BusinessPreferences(businessRepository);
    final chatRepository = ChatDatabaseRepository(database);
    memoryRepository = MemoryRepository(preferences);
    await chatRepository.ensureReady();
    await preferences.load();
  });

  tearDown(() => database.close());

  MemoryEntry patchEntry({
    required String id,
    String? appId,
    String title = '标题',
    String solution = '方案',
    String outcome = 'verified_success',
    int timestamp = 1,
    MemoryStatus status = MemoryStatus.active,
    String pitfall = '',
    List<String> targets = const <String>[],
    String? workspaceId,
  }) => MemoryEntry(
    id: id,
    scope: MemoryScope.assistant,
    assistantId: 'builtin-apk-mod',
    type: MemoryType.apkPatch,
    status: status,
    content: solution,
    source: MemorySource.tool,
    extraJson: {
      'title': title,
      'fingerprint': {
        'appId': ?appId,
        'vendors': <String>['admob'],
        'shell': <String>['360'],
        'engine': 'native',
      },
      'outcome': outcome,
      'timestamp': timestamp,
      if (pitfall.isNotEmpty) 'pitfall': pitfall,
      if (targets.isNotEmpty) 'targets': targets,
      'workspaceId': ?workspaceId,
    },
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  group('scan：分组 + 为什么没分组', () {
    test('同一 APP 多条成组；单条 APP 与缺包名分别计数', () async {
      await memoryRepository.writeAll(<MemoryEntry>[
        patchEntry(id: 'p1', appId: 'com.a', timestamp: 1),
        patchEntry(id: 'p2', appId: 'com.a', timestamp: 2),
        patchEntry(id: 'p3', appId: 'com.b', timestamp: 3),
        patchEntry(id: 'p4', appId: null, timestamp: 4),
      ]);
      final scan = await ApkMemoryDistillService.scan(memoryRepository);
      expect(scan.groups, hasLength(1));
      expect(scan.groups.single.map((e) => e.id), <String>['p1', 'p2']);
      expect(scan.appsWithSingle, 1, reason: 'com.b 只有一条');
      expect(scan.withoutAppId, 1, reason: '缺包名不参与合并，但要报数');
      expect(scan.activePatchCount, 4);
    });

    test('只扫 active：归档条目不再参与（写回改归档后不会重复合并）', () async {
      await memoryRepository.writeAll(<MemoryEntry>[
        patchEntry(id: 'p1', appId: 'com.a', timestamp: 1),
        patchEntry(id: 'p2', appId: 'com.a', timestamp: 2),
        patchEntry(
          id: 'old1',
          appId: 'com.c',
          timestamp: 3,
          status: MemoryStatus.archived,
        ),
        patchEntry(
          id: 'old2',
          appId: 'com.c',
          timestamp: 4,
          status: MemoryStatus.archived,
        ),
      ]);
      final scan = await ApkMemoryDistillService.scan(memoryRepository);
      expect(scan.groups, hasLength(1));
      expect(scan.groups.single.map((e) => e.id), <String>['p1', 'p2']);
      expect(scan.activePatchCount, 2);
    });

    test('没有任何经验时给出可解释的空结果', () async {
      final scan = await ApkMemoryDistillService.scan(memoryRepository);
      expect(scan.hasWork, isFalse);
      expect(scan.activePatchCount, 0);
    });
  });

  group('applyDistill：归档而不是删除', () {
    test('旧条目变 archived、新增合并条目（新 id），可撤销', () async {
      final group = <MemoryEntry>[
        patchEntry(id: 'p1', appId: 'com.a', solution: '做法一', timestamp: 1),
        patchEntry(
          id: 'p2',
          appId: 'com.a',
          solution: '做法二',
          timestamp: 2,
          outcome: 'verified_success',
        ),
      ];
      await memoryRepository.writeAll(group);
      final merged = ApkMemoryDistillService.distillGroupDeterministic(group);

      await ApkMemoryDistillService.applyDistill(
        repo: memoryRepository,
        group: group,
        merged: merged,
      );

      final all = await memoryRepository.readAll();
      final patch = all.where((e) => e.type == MemoryType.apkPatch).toList();
      // 旧条目还在（归档），合并条目是新的 active 一条。
      expect(patch, hasLength(3));
      expect(
        patch.where((e) => e.status == MemoryStatus.archived).map((e) => e.id),
        containsAll(<String>['p1', 'p2']),
      );
      final active = patch
          .where((e) => e.status == MemoryStatus.active)
          .toList();
      expect(active, hasLength(1));
      expect(active.single.id, isNot('p1'));
      expect(active.single.id, isNot('p2'));
      expect(active.single.content, contains('做法一'));
      expect(active.single.content, contains('做法二'));

      // 再扫一次：归档件不参与，不会把同一批再合一遍。
      final rescan = await ApkMemoryDistillService.scan(memoryRepository);
      expect(rescan.groups, isEmpty);
    });
  });

  group('隔离工作区作用域（M3）', () {
    Future<void> seedMixed() async {
      await memoryRepository.writeAll(<MemoryEntry>[
        patchEntry(id: 'a1', appId: 'com.a', timestamp: 1, workspaceId: 'ws-a'),
        patchEntry(id: 'a2', appId: 'com.a', timestamp: 2, workspaceId: 'ws-a'),
        patchEntry(id: 'b1', appId: 'com.a', timestamp: 3, workspaceId: 'ws-b'),
        patchEntry(id: 'b2', appId: 'com.a', timestamp: 4, workspaceId: 'ws-b'),
        // 未打标旧条目：隔离工作区里不可见。
        patchEntry(id: 'u1', appId: 'com.a', timestamp: 5),
        patchEntry(id: 'a3', appId: 'com.b', timestamp: 6, workspaceId: 'ws-a'),
      ]);
    }

    test('scan 在隔离工作区只看到本工作区的条目', () async {
      await seedMixed();
      final scan = await ProjectScope.run(
        'ws-a',
        '/ws/a',
        () => ApkMemoryDistillService.scan(memoryRepository),
        isolated: true,
      );
      expect(scan.groups, hasLength(1));
      expect(scan.groups.single.map((e) => e.id), <String>['a1', 'a2']);
      expect(scan.appsWithSingle, 1, reason: 'com.b 只有 a3 一条');
      expect(scan.activePatchCount, 3, reason: '只数 ws-a 可见的 a1/a2/a3');
      expect(scan.candidateCount, 3);
    });

    test('scan 在非隔离工作区行为不变：跨工作区条目仍同组', () async {
      await seedMixed();
      final scan = await ApkMemoryDistillService.scan(memoryRepository);
      expect(scan.groups, hasLength(1));
      expect(
        scan.groups.single.map((e) => e.id),
        <String>['a1', 'a2', 'b1', 'b2', 'u1'],
      );
      expect(scan.activePatchCount, 6);
    });

    test('applyDistill 在隔离工作区拒绝混合工作区的组，且不动任何条目', () async {
      await seedMixed();
      final all = await memoryRepository.readAll();
      final mixed = <MemoryEntry>[
        all.firstWhere((e) => e.id == 'a1'),
        all.firstWhere((e) => e.id == 'b1'),
      ];
      final merged = ApkMemoryDistillService.distillGroupDeterministic(mixed);
      await expectLater(
        ProjectScope.run(
          'ws-a',
          '/ws/a',
          () => ApkMemoryDistillService.applyDistill(
            repo: memoryRepository,
            group: mixed,
            merged: merged,
          ),
          isolated: true,
        ),
        throwsArgumentError,
      );
      final after = await memoryRepository.readAll();
      expect(
        after.where((e) => e.status == MemoryStatus.archived),
        isEmpty,
        reason: '拒绝写回：没有条目被归档',
      );
      expect(after, hasLength(6));
    });

    test('applyDistill 在隔离工作区拒绝只有未打标旧条目的组', () async {
      await seedMixed();
      final all = await memoryRepository.readAll();
      final legacy = <MemoryEntry>[
        all.firstWhere((e) => e.id == 'u1'),
      ];
      final merged = ApkMemoryDistillService.distillGroupDeterministic(legacy);
      await expectLater(
        ProjectScope.run(
          'ws-a',
          '/ws/a',
          () => ApkMemoryDistillService.applyDistill(
            repo: memoryRepository,
            group: legacy,
            merged: merged,
          ),
          isolated: true,
        ),
        throwsArgumentError,
      );
    });

    test('applyDistill 在隔离工作区单工作区组成功，合并条目带本工作区戳', () async {
      await seedMixed();
      final all = await memoryRepository.readAll();
      final group = <MemoryEntry>[
        all.firstWhere((e) => e.id == 'a1'),
        all.firstWhere((e) => e.id == 'a2'),
      ];
      final merged = ApkMemoryDistillService.distillGroupDeterministic(group);
      await ProjectScope.run(
        'ws-a',
        '/ws/a',
        () => ApkMemoryDistillService.applyDistill(
          repo: memoryRepository,
          group: group,
          merged: merged,
        ),
        isolated: true,
      );
      final after = await memoryRepository.readAll();
      final patch = after.where((e) => e.type == MemoryType.apkPatch).toList();
      expect(
        patch.where((e) => e.status == MemoryStatus.archived).map((e) => e.id),
        containsAll(<String>['a1', 'a2']),
      );
      // ws-b 的条目没被碰。
      expect(
        patch.firstWhere((e) => e.id == 'b1').status,
        MemoryStatus.active,
      );
      final active = patch
          .where((e) => e.status == MemoryStatus.active)
          .toList();
      final created = active.where((e) => e.id != 'b1' && e.id != 'b2' && e.id != 'u1' && e.id != 'a3').toList();
      expect(created, hasLength(1));
      expect(created.single.extraJson?['workspaceId'], 'ws-a');
    });
  });

  group('输出格式收敛', () {
    test('clampSolution 超过 20 行时截断并标注省略量', () {
      final long = List.generate(30, (i) => '第 $i 行结论').join('\n');
      final clamped = ApkMemoryDistillService.clampSolution(long);
      final lines = clamped.split('\n');
      expect(lines.first, '第 0 行结论');
      expect(lines[ApkMemoryDistillService.maxSolutionLines - 1], '第 19 行结论');
      expect(clamped, contains('another 10 lines'));
      expect(clamped, contains('see the archived entry for the full content'));
    });

    test('clampSolution 不超限时原样返回（含字符上限）', () {
      expect(ApkMemoryDistillService.clampSolution('一行结论'), '一行结论');
      // Over the cap by a margin larger than the omission note itself, so
      // the clamped output (content + note) is still shorter than the input.
      final many = 'x' * (ApkMemoryDistillService.maxSolutionChars + 500);
      final clamped = ApkMemoryDistillService.clampSolution(many);
      expect(clamped.length, lessThan(many.length));
      expect(clamped, contains('omitted'));
    });

    test('LLM 半成品（空 title / 超长 solution）回落到确定性结果并收敛长度', () async {
      final group = <MemoryEntry>[
        patchEntry(
          id: 'p1',
          appId: 'com.a',
          title: '确定性标题',
          solution: '确定性方案',
          timestamp: 1,
        ),
        patchEntry(
          id: 'p2',
          appId: 'com.a',
          title: '确定性标题',
          solution: '确定性方案二',
          timestamp: 2,
        ),
      ];
      final merged = await ApkMemoryDistillService.distillGroupWithLlm(
        group: group,
        llmCall: (_) async => jsonEncode({
          'title': '   ',
          'solution': List.generate(40, (i) => 'LLM 第 $i 行').join('\n'),
          'pitfall': '',
          'targets': <String>['Lx;->a:Z'],
          'fingerprint': <String, dynamic>{},
        }),
      );
      expect(merged.title, '确定性标题', reason: '空 title 回落');
      expect(
        merged.solution.split('\n').length,
        lessThanOrEqualTo(ApkMemoryDistillService.maxSolutionLines + 1),
        reason: '40 行收敛到上限 + 省略说明',
      );
      expect(merged.targets, contains('Lx;->a:Z'));
    });
  });
}
