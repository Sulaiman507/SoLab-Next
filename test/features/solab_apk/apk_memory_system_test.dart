import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/services/memory/memory_block_builder.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/solab_apk/services/apk_patch_memory_service.dart';
import 'package:solab/features/solab_apk/services/apk_patch_note_service.dart';
import 'package:solab/features/solab_apk/services/apk_memory_distill_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Map<String, dynamic> fp(String vendor) => {
    'vendors': [vendor],
    'shell': const <String>[],
    'engine': 'native',
  };

  late AppDatabase database;
  late BusinessPreferences preferences;
  late MemoryRepository repo;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    preferences = BusinessPreferences(BusinessRepository(database));
    repo = MemoryRepository(preferences);
    await preferences.load();
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  tearDown(() => database.close());

  group('MemoryType / MemoryEntry 扩展', () {
    test('typeFromString 认识 apk_patch / apk_note 并往返', () {
      expect(MemoryEntry.typeFromString('apk_patch'), MemoryType.apkPatch);
      expect(MemoryEntry.typeFromString('apk_note'), MemoryType.apkNote);
      expect(MemoryEntry.typeToString(MemoryType.apkPatch), 'apk_patch');
      expect(MemoryEntry.typeToString(MemoryType.apkNote), 'apk_note');
    });

    test('extraJson 经 toPayload/fromPayload 往返', () {
      final entry = MemoryEntry(
        id: 'mem_1',
        scope: MemoryScope.assistant,
        assistantId: 'builtin-apk-mod',
        type: MemoryType.apkPatch,
        content: '一句话方案',
        source: MemorySource.tool,
        extraJson: {
          'title': '标题',
          'fingerprint': {
            'vendors': ['a'],
            'shell': ['b'],
            'engine': 'native',
          },
          'outcome': 'verified_success',
        },
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      final decoded = MemoryEntry.fromPayload(entry.toPayload());
      expect(decoded.extraJson?['title'], '标题');
      expect((decoded.extraJson?['fingerprint'] as Map)['engine'], 'native');
      expect(decoded.type, MemoryType.apkPatch);
    });

    test('APK 记忆类型不在注入范围', () {
      expect(MemoryBlockBuilder.isInjectableType(MemoryType.apkPatch), isFalse);
      expect(MemoryBlockBuilder.isInjectableType(MemoryType.apkNote), isFalse);
      expect(MemoryBlockBuilder.isInjectableType(MemoryType.workflow), isTrue);
    });
  });

  group('ApkPatchMemoryService 后端（MemoryRepository）', () {
    Map<String, dynamic> fp(String vendor) => {
      'vendors': [vendor],
      'shell': const <String>[],
      'engine': 'native',
    };

    test('空库 add 不崩（unmodifiable list 修复）并写回', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm1',
          fingerprint: fp('com.a'),
          title: 't',
          solution: 's1',
          timestamp: 1,
        ),
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.first.solution, 's1');
    });

    test('APK 经验单行写入和删除不重写其他记忆类型', () async {
      await repo.create(
        scope: MemoryScope.global,
        type: MemoryType.workflow,
        content: '保留的工作流记忆',
        source: MemorySource.manual,
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'patch-direct',
          fingerprint: fp('com.direct'),
          title: '单行写入',
          solution: 'solution',
          timestamp: 1,
        ),
      );

      expect(await repo.readByType(MemoryType.workflow), hasLength(1));
      expect(await repo.readByType(MemoryType.apkPatch), hasLength(1));

      // 单行删除走 MemoryRepository.deleteOne（管理页的单条删除入口是
      // MemoryProviderV2.hardDelete，见 MemoryEntryCard._hardDelete 的确认流程）。
      await repo.deleteOne('patch-direct');
      expect(await repo.readByType(MemoryType.apkPatch), isEmpty);
      expect(await repo.readByType(MemoryType.workflow), hasLength(1));
    });

    test('同指纹同方案去重覆盖（不堆积）', () async {
      final fpA = fp('com.a');
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm1',
          fingerprint: fpA,
          title: 't',
          solution: 'same solution',
          timestamp: 1,
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm2',
          fingerprint: fpA,
          title: 't2',
          solution: 'same solution',
          timestamp: 2,
        ),
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      // 覆盖保留原 id。
      expect(loaded.first.id, 'm1');
    });

    test('同指纹不同方案收敛单条（方案行级共存 + targets 累积去重）', () async {
      final fpA = fp('com.a');
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm1',
          fingerprint: fpA,
          title: '去广告',
          solution: 'NOP TTAdSdk.init',
          timestamp: 1,
          pitfall: '勿裸 hex 改栈帧',
          targets: const ['Lcom/x;->initAd()V', 'libapp.so:symbolA'],
        ),
      );
      // 措辞不同的新方案 + 部分重叠 targets：同指纹收敛为一条
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm2',
          fingerprint: fpA,
          title: '去广告2',
          solution: '恒返回常量置空 isVip',
          timestamp: 2,
          pitfall: '用 force_return_constant',
          targets: const ['Lcom/x;->initAd()V', 'Lcom/y;->isVip()Z'],
        ),
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.first.id, 'm1');
      // 两个方案点行级共存，不互相覆盖
      expect(loaded.first.solution, contains('NOP TTAdSdk.init'));
      expect(loaded.first.solution, contains('恒返回常量置空 isVip'));
      // pitfall 合并
      expect(loaded.first.pitfall, contains('勿裸 hex 改栈帧'));
      expect(loaded.first.pitfall, contains('force_return_constant'));
      // targets 并集去重（3 个唯一值）
      expect(loaded.first.targets, hasLength(3));
      expect(
        loaded.first.targets,
        containsAll(const ['libapp.so:symbolA', 'Lcom/y;->isVip()Z']),
      );
    });

    test('同一 APP 指纹随版本变化仍只保留一条记忆', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'app-v1',
          fingerprint: const {
            'appId': 'com.example.diary',
            'vendors': ['pangle'],
            'shell': <String>[],
            'engine': 'flutter',
          },
          title: 'v1',
          solution: '补丁一',
          timestamp: 1,
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'app-v2',
          fingerprint: const {
            'appId': 'com.example.diary',
            'vendors': ['gdt'],
            'shell': ['new-shell'],
            'engine': 'flutter',
          },
          title: 'v2',
          solution: '补丁二',
          timestamp: 2,
        ),
      );

      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.single.id, 'app-v1');
      expect(loaded.single.solution, contains('补丁一'));
      expect(loaded.single.solution, contains('补丁二'));
    });

    test('upsertVerification 同指纹收敛更新（不堆积）', () async {
      final fpA = fp('com.a');
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: 't',
        solution: 'v1',
        operation: 'op',
      );
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_failure',
        title: 't2',
        solution: 'v2',
        operation: 'op',
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.first.outcome, 'verified_failure');
    });

    // D10（2026-09-21 复验）：草稿标题「待验证 APK 修改」会盖住后续验证结论，
    // 出现"标题说待验证、outcome 说已验证成功"的自相矛盾。验证落地后标题
    // 必须换成反映当前结论的那条。
    test('验证落地后待验证草稿标题被结论标题取代', () async {
      final fpA = fp('com.b');
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'pending_verification',
        title: '待验证 APK 修改: patch_apk_dex_methods',
        solution: '草稿',
        operation: 'patch_apk_dex_methods',
      );
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: '已验证有效·1处: Lcom/x/Main;->v()V',
        solution: 'v() 置 return-void',
        operation: 'patch_apk_dex_methods',
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.first.outcome, 'verified_success');
      expect(
        loaded.first.title,
        isNot(startsWith('待验证')),
        reason: '结论已落地，标题不能还停在待验证草稿',
      );
      expect(loaded.first.title, contains('已验证有效'));
    });

    test('非草稿的既有标题不被验证覆盖（保留人工命名）', () async {
      final fpA = fp('com.c');
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: '会员解锁（人工命名）',
        solution: 's1',
        operation: 'op',
      );
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: '已验证有效·1处: X',
        solution: 's2',
        operation: 'op',
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded.single.title, '会员解锁（人工命名）');
    });

    test('产物指纹档案：验证落库后可按文件 sha256 跨记录反查', () async {
      final fpA = fp('com.a');
      const artifactSha = 'abc123def4567890abc123def4567890abc123def4567890abc123def4567890';
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: '会员已验证',
        solution: 'v() 置 return-void',
        operation: 'patch_apk_dex_methods',
        targets: const ['Lcom/x/Main;->v()V'],
        artifacts: const [
          {
            'sha256': artifactSha,
            'path': '/storage/emulated/0/Ai/app_signed.apk',
            'size': 58000000,
            'fileName': 'app_signed.apk',
            'kind': 'patched_output',
          },
        ],
      );
      // 同指纹第二次验证带新产物：档案并集（旧 sha 不丢）
      const artifactSha2 = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff';
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fpA,
        outcome: 'verified_success',
        title: '会员已验证',
        solution: 'v() 置 return-void',
        operation: 'patch_apk_dex_methods',
        artifacts: const [
          {
            'sha256': artifactSha2,
            'path': '/storage/emulated/0/Ai/app_v2_signed.apk',
            'kind': 'patched_output',
          },
        ],
      );
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(1));
      expect(loaded.first.artifacts.map((a) => a['sha256']), containsAll(<String>[artifactSha, artifactSha2]));

      // 反查：新旧指纹都能命中同一条记录；未知指纹不命中
      final hit1 = await ApkPatchMemoryService.findByArtifactSha256(repo, artifactSha);
      final hit2 = await ApkPatchMemoryService.findByArtifactSha256(repo, artifactSha2.toUpperCase());
      final miss = await ApkPatchMemoryService.findByArtifactSha256(repo, 'no-such-sha');
      expect(hit1.single.title, '会员已验证');
      expect(hit2.single.id, hit1.single.id);
      expect(miss, isEmpty);
      expect(await ApkPatchMemoryService.findByArtifactSha256(repo, ''), isEmpty);
    });

    test('空指纹防护：退化指纹（无厂商无壳）不参与匹配', () async {
      // 场景：历史里存过一条"无厂商+无壳+native"的退化指纹经验，
      // 任何同引擎 APK 都会算出满分——必须被拦住（宁缺勿滥）。
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'degenerate',
          fingerprint: const {
            'vendors': <String>[],
            'shell': <String>[],
            'engine': 'native',
          },
          title: '退化指纹经验',
          solution: '把 initAd 置空',
          timestamp: 1,
        ),
      );

      // 查询侧也是退化指纹 → 直接空集（信号不足）
      final emptyQuery = await ApkPatchMemoryService.match(repo, const {
        'vendors': <String>[],
        'shell': <String>[],
        'engine': 'native',
      });
      expect(emptyQuery, isEmpty);

      // 查询侧有真实指纹 → 记忆侧退化指纹被跳过，不误命中
      final realQuery = await ApkPatchMemoryService.match(repo, fp('com.a'));
      expect(realQuery, isEmpty);
    });

    test('不同包名/名称的同类型 APK 靠指纹命中（版本演进 SDK 增多降分）', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'same-type',
          fingerprint: fp('pangle'),
          title: '穿山甲去广告',
          solution: 'NOP TTAdSdk init',
          timestamp: 1,
        ),
      );

      // 同厂商组合（包名/名称不同）→ 命中
      final sameVendors = await ApkPatchMemoryService.match(repo, fp('pangle'));
      expect(sameVendors, hasLength(1));
      expect(sameVendors.first['score'], greaterThanOrEqualTo(0.6));

      // 新版本多检出 SDK（超集）→ Jaccard 降分，1/2 时仍过阈值
      final superset = await ApkPatchMemoryService.match(repo, {
        'vendors': const ['pangle', 'gdt'],
        'shell': const <String>[],
        'engine': 'native',
      });
      expect(
        superset.first['score'] as double,
        allOf(greaterThan(0.5), lessThan(1.0)),
      );

      // 完全不同厂商 → 不命中
      final different = await ApkPatchMemoryService.match(
        repo,
        fp('ironsource'),
      );
      expect(different, isEmpty);

      // 引擎权重修复回归：厂商几乎不同（1/5 重合）+ 同为 native 引擎
      // → 不得因引擎满额计分而误命中（历史 bug：0.2 厂商 + 引擎 = 0.92）。
      final lowOverlap = await ApkPatchMemoryService.match(repo, {
        'vendors': const ['pangle', 'gdt', 'kuaishou', 'baidu', 'sigmob'],
        'shell': const <String>[],
        'engine': 'native',
      });
      if (lowOverlap.isNotEmpty) {
        expect(lowOverlap.first['score'] as double, lessThan(0.6));
      }
    });

    test('match 按 outcome 优先级排序（verified_success 优先）', () async {
      final fpA = fp('com.a');
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'un',
          fingerprint: fpA,
          title: 'un',
          solution: 'unverified solution',
          timestamp: 1,
          outcome: 'unverified',
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'ok',
          fingerprint: fpA,
          title: 'ok',
          solution: 'verified solution',
          timestamp: 2,
          outcome: 'verified_success',
        ),
      );
      final matched = await ApkPatchMemoryService.match(repo, fpA);
      expect(matched.first['outcome'], 'verified_success');
    });

    test('AI 只读取当前 APP 的已验证记忆', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'other-app',
          fingerprint: const {
            'appId': 'com.example.other',
            'vendors': ['pangle'],
            'shell': <String>[],
            'engine': 'native',
          },
          title: '其他 APP',
          solution: '其他 APP 的修改方案',
          timestamp: 1,
          outcome: 'verified_success',
        ),
      );
      const currentFingerprint = {
        'appId': 'com.example.current',
        'vendors': ['pangle'],
        'shell': <String>[],
        'engine': 'native',
      };

      var decoded =
          jsonDecode(
                await ApkPatchMemoryService.readForAi(repo, currentFingerprint),
              )
              as Map<String, dynamic>;
      expect(decoded['matchedMemories'], isEmpty);

      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'current-app',
          fingerprint: currentFingerprint,
          title: '当前 APP',
          solution: '当前 APP 的修改方案',
          timestamp: 2,
          outcome: 'verified_success',
        ),
      );
      decoded =
          jsonDecode(
                await ApkPatchMemoryService.readForAi(repo, currentFingerprint),
              )
              as Map<String, dynamic>;
      final matched = decoded['matchedMemories'] as List;
      expect(matched, hasLength(1));
      expect((matched.single as Map)['id'], 'current-app');
    });
  });

  group('ApkPatchNoteService 后端（MemoryRepository）', () {
    test('write/read/remove 按 apkId 隔离', () async {
      await ApkPatchNoteService.write(
        repo,
        'apk-a',
        'loc1',
        summary: '改了一处',
        details: const {
          'operation': 'patch_apk_dex_methods',
          'locatorQuality': 'exact',
          'result': {'trueMethods': 1},
        },
      );
      await ApkPatchNoteService.write(repo, 'apk-b', 'loc2', summary: '另一个包');
      final a = await ApkPatchNoteService.read(repo, 'apk-a');
      final b = await ApkPatchNoteService.read(repo, 'apk-b');
      expect(a, hasLength(1));
      expect(a.first['locator'], 'loc1');
      expect((a.first['details'] as Map)['locatorQuality'], 'exact');
      expect(b, hasLength(1));
      expect(b.first['locator'], 'loc2');
      expect(await repo.readByType(MemoryType.apkNote), hasLength(2));

      await ApkPatchNoteService.write(repo, 'apk-a', 'loc3', summary: '再改一处');
      expect(await ApkPatchNoteService.read(repo, 'apk-a'), hasLength(2));
      expect(await repo.readByType(MemoryType.apkNote), hasLength(2));

      await ApkPatchNoteService.remove(repo, 'apk-a', 'loc1');
      expect(await ApkPatchNoteService.read(repo, 'apk-a'), hasLength(1));
      await ApkPatchNoteService.remove(repo, 'apk-a', 'loc3');
      expect(await ApkPatchNoteService.read(repo, 'apk-a'), isEmpty);
      expect(await ApkPatchNoteService.read(repo, 'apk-b'), hasLength(1));
    });

    test('操作级旧笔记要求重新定位，精确笔记保留续做信息', () async {
      await ApkPatchNoteService.write(
        repo,
        'apk-a',
        'auto:patch_apk_dex_methods',
        summary: '旧汇总',
      );
      await ApkPatchNoteService.write(
        repo,
        'apk-a',
        'Lx/A;->isVip()Z',
        summary: '已修改会员判断',
        details: const {
          'basedOnApk': '/work/base.apk',
          'outputApk': '/work/base_dexpatch.apk',
          'locatorQuality': 'exact',
          'resumeAction': '先核对方法体。',
        },
      );

      final decoded =
          jsonDecode(await ApkPatchNoteService.readForAi(repo, 'apk-a'))
              as Map<String, dynamic>;
      expect(decoded['needsRelocation'], isTrue);
      expect(decoded['hint'], contains('cannot be reused or verified directly'));
      final notes = decoded['modified'] as List;
      final exact = notes.cast<Map>().firstWhere(
        (note) => note['locator'] == 'Lx/A;->isVip()Z',
      );
      expect((exact['details'] as Map)['outputApk'], '/work/base_dexpatch.apk');
    });
  });

  group('迁移器', () {
    test('draftsFromLegacyJson 转换旧经验 JSON', () {
      const legacy = '''
        [{"id":"m1","title":"t","solution":"s","outcome":"verified_success",
          "operation":"op","timestamp":1,
          "fingerprint":{"vendors":["a"],"shell":[],"engine":"native"}}]
      ''';
      final drafts = ApkPatchMemoryService.draftsFromLegacyJson(legacy);
      expect(drafts, hasLength(1));
      expect(drafts.first.type, MemoryType.apkPatch);
      expect(drafts.first.content, 's');
      expect(drafts.first.migrationId, 'apk_patch_m1');
      expect((drafts.first.extraJson?['title']), 't');
    });

    test('笔记旧 JSON 转换', () {
      const legacy =
          '{"apk-a":[{"locator":"l1","status":"patched","summary":"s","timestamp":1}]}';
      final drafts = ApkPatchNoteService.draftsFromLegacyJson(legacy);
      expect(drafts, hasLength(1));
      expect(drafts.first.type, MemoryType.apkNote);
      expect(drafts.first.content, 's');
      expect((drafts.first.extraJson?['locator']), 'l1');
    });
  });

  group('蒸馏服务', () {
    test('分组按相似度聚类：指纹微变（厂商列表增项）也聚同组', () async {
      // 同 APP 版本迭代：厂商列表多检出一项 → 指纹 key 不同，但 appId 相同
      // 应聚到一组蒸馏。appId 是硬边界（跨 APP 永不合并，见下一测试）。
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'v1',
          fingerprint: const {
            'appId': 'com.same.app',
            'vendors': ['pangle'],
            'shell': <String>[],
            'engine': 'native',
          },
          title: 't1',
          solution: 's1',
          timestamp: 1,
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'v2',
          fingerprint: const {
            'appId': 'com.same.app',
            'vendors': ['pangle', 'gdt'],
            'shell': <String>[],
            'engine': 'native',
          },
          title: 't2',
          solution: 's2',
          timestamp: 2,
        ),
      );
      // 无关指纹（不同厂商）不混入
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'other',
          fingerprint: fp('ironsource'),
          title: 't3',
          solution: 's3',
          timestamp: 3,
        ),
      );
      final groups = await ApkMemoryDistillService.groupsForDistill(repo);
      // 新契约：同 APP add 即收敛为一条（一个软件一条经验），无组可蒸
      expect(groups, isEmpty);
      final merged = await ApkPatchMemoryService.load(repo);
      expect(merged, hasLength(2));
      // v2 与 v1 同 APP：add 时收敛为一条；other（不同厂商）独立
      final byTitle = {for (final m in merged) m.title: m};
      expect(byTitle.keys, containsAll(const ['t1', 't3']));
    });

    test('蒸馏 appId 硬边界：相似的不同 APP 不合并（跨 APP 联合已废除）', () async {
      // 旧逻辑：同为 Flutter AOT arm64 的两个包 matchScore 过 0.6 就并成一坨。
      // 新契约：只有 appKey 相同才合并。
      Future<void> addApp(String appId, String id) async {
        await ApkPatchMemoryService.add(
          repo,
          ApkPatchMemory(
            id: id,
            fingerprint: {
              'appId': appId,
              'vendors': <String>[],
              'shell': <String>[],
              'engine': 'flutter',
              'flutterProfile': {'mode': 'aot', 'abi': 'arm64-v8a', 'vipBucket': 'few'},
            },
            title: appId,
            solution: '方案-$appId',
            timestamp: 1,
          ),
        );
      }

      await addApp('com.app.one', 'app1');
      await addApp('com.app.two', 'app2');
      final groups = await ApkMemoryDistillService.groupsForDistill(repo);
      // 两个 APP 各自成组（单条不蒸馏），绝不合到一起
      expect(groups, isEmpty);
      final loaded = await ApkPatchMemoryService.load(repo);
      expect(loaded, hasLength(2));
      expect(loaded.map((m) => m.title), containsAll(const ['com.app.one', 'com.app.two']));
    });

    test('版本归档：新版本验证成功后旧条目 archived，读取降级返回供复查', () async {
      Future<Map<String, dynamic>> fpWithVersion(String version) async => {
            'appId': 'com.demo',
            'vendors': const ['pangle'],
            'shell': const <String>[],
            'engine': 'native',
            'versionName': version,
          };

      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: await fpWithVersion('1.0'),
        outcome: 'verified_success',
        title: '1.0 会员方案',
        solution: '1.0 的改法',
        operation: 'patch_apk_dex_methods',
        versionName: '1.0',
      );
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: await fpWithVersion('2.0'),
        outcome: 'verified_success',
        title: '2.0 会员方案',
        solution: '2.0 的新改法',
        operation: 'patch_apk_dex_methods',
        versionName: '2.0',
      );

      final all = await ApkPatchMemoryService.load(repo, includeArchived: true);
      expect(all, hasLength(2), reason: '1.0 归档保留 + 2.0 active');
      final statuses = {for (final m in all) m.title: m.status};
      expect(statuses['1.0 会员方案'], MemoryStatus.archived);
      expect(statuses['2.0 会员方案'], MemoryStatus.active);

      // 默认匹配只回 active 新方案；1.0 指纹查询同 APP 也优先返回 2.0 active
      // （appKey 匹配不看版本——同 APP 永远优先给当前经验）
      final activeRead = jsonDecode(
        await ApkPatchMemoryService.readForAi(repo, await fpWithVersion('2.0')),
      ) as Map<String, dynamic>;
      expect((activeRead['matchedMemories'] as List).single['solution'], '2.0 的新改法');
      final v1Query = jsonDecode(
        await ApkPatchMemoryService.readForAi(repo, await fpWithVersion('1.0')),
      ) as Map<String, dynamic>;
      expect((v1Query['matchedMemories'] as List).single['solution'], '2.0 的新改法',
          reason: '同 APP 有 active 时永远优先当前经验');

      // 降级路径：同 APP 无 active（仅 archived）→ 返回归档经验供复查
      final allNow = await ApkPatchMemoryService.load(repo, includeArchived: true);
      for (final m in allNow) {
        if (m.status == MemoryStatus.active) continue;
        final entry = await repo.readByType(MemoryType.apkPatch);
        // 直接把 active 条目归档，模拟“无 active 只有旧版归档”的场景
        final activeEntry = entry.singleWhere((e) => e.status == MemoryStatus.active);
        await repo.upsertOne(activeEntry.copyWith(status: MemoryStatus.archived));
        break;
      }
      final legacyRead = jsonDecode(
        await ApkPatchMemoryService.readForAi(repo, await fpWithVersion('2.0')),
      ) as Map<String, dynamic>;
      final legacy = legacyRead['matchedMemories'] as List;
      expect(legacy, isNotEmpty);
      expect(
        legacy.every((item) => item['legacyForReference'] == true),
        isTrue,
      );
      expect(
        legacy.map((item) => item['solution']),
        contains('2.0 的新改法'),
      );
    });

    test('listAll 返回全部经验简表（跨会话浏览入口）', () async {
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fp('com.alpha'),
        outcome: 'verified_success',
        title: 'A 方案',
        solution: 'sa',
        operation: 'op',
        versionName: '3.0',
      );
      await ApkPatchMemoryService.upsertVerification(
        repo: repo,
        fingerprint: fp('com.beta'),
        outcome: 'verified_success',
        title: 'B 方案',
        solution: 'sb',
        operation: 'op',
        versionName: '1.1',
      );
      final listed = jsonDecode(
        await ApkPatchMemoryService.readForAi(
          repo,
          fp('com.alpha'),
          listAll: true,
        ),
      ) as Map<String, dynamic>;
      expect(listed['listAll'], isTrue);
      expect((listed['memories'] as List).length, 2);
      final titles = [
        for (final m in listed['memories'] as List) m['title'],
      ];
      expect(titles, containsAll(const ['A 方案', 'B 方案']));
    });

    test('distillGroupDeterministic 保留 verified_success 优先', () async {
      final now = DateTime.now().toUtc();
      final group = [
        MemoryEntry(
          id: 'a',
          scope: MemoryScope.assistant,
          assistantId: 'builtin-apk-mod',
          type: MemoryType.apkPatch,
          content: 'old',
          source: MemorySource.tool,
          extraJson: {
            'title': 'old',
            'fingerprint': {
              'vendors': ['x'],
              'shell': <String>[],
              'engine': 'native',
            },
            'outcome': 'unverified',
          },
          createdAt: now,
          updatedAt: now,
        ),
        MemoryEntry(
          id: 'b',
          scope: MemoryScope.assistant,
          assistantId: 'builtin-apk-mod',
          type: MemoryType.apkPatch,
          content: 'verified one',
          source: MemorySource.tool,
          extraJson: {
            'title': 'ok',
            'fingerprint': {
              'vendors': ['x'],
              'shell': <String>[],
              'engine': 'native',
            },
            'outcome': 'verified_success',
          },
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final merged = ApkMemoryDistillService.distillGroupDeterministic(group);
      expect(merged.solution, contains('old'));
      expect(merged.solution, contains('verified one'));
      expect(merged.outcome, 'verified_success');
    });
  });

  group('peekVerifiedExperience（resume-state 经验自动浮现）', () {
    // 生产指纹由 fingerprintFromReport 生成，必含 appId；
    // exactAppOnly 匹配要求双方 appId 一致（缺失=不匹配）。
    Map<String, dynamic> fp(String appId, {String? vendor}) => {
      'appId': appId,
      'vendors': [?vendor],
      'shell': const <String>[],
      'engine': 'native',
    };

    test('active 命中：返回极简摘要并带读取指引', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'peek-1',
          fingerprint: fp('com.appA', vendor: 'com.vendorA'),
          title: '会员布尔置假',
          solution: 'setVip 置 false',
          timestamp: 1,
          outcome: 'verified_success',
          targets: const ['Lcom/x/A;->setVip(Z)V'],
        ),
      );
      final peek = await ApkPatchMemoryService.peekVerifiedExperience(
        repo,
        fp('com.appA', vendor: 'com.vendorA'),
      );
      expect(peek, isNotNull);
      expect(peek!['availability'], 'active');
      expect(peek['title'], '会员布尔置假');
      // 精确命中抑制同类浮现：只回本 APP 的那条，不带 similar 列表
      expect(peek.containsKey('similar'), isFalse);
      expect(peek['outcome'], 'verified_success');
      expect(peek['targetsCount'], 1);
      expect(
        (peek['hint'] as String),
        contains('get_apk_patch_memory'),
        reason: '摘要必须指引按需读取全文',
      );
    });

    test('仅同 app 归档经验：availability=archived', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'peek-2',
          fingerprint: {
            'appId': 'com.appB',
            'vendors': ['com.vendorB'],
            'shell': const <String>[],
            'engine': 'native',
            'versionName': '1.0',
          },
          title: '旧版去广告',
          solution: 'old solution',
          timestamp: 1,
          outcome: 'verified_success',
          status: MemoryStatus.archived,
        ),
      );
      final peek = await ApkPatchMemoryService.peekVerifiedExperience(
        repo,
        fp('com.appB', vendor: 'com.vendorB'),
      );
      expect(peek, isNotNull);
      expect(peek!['availability'], 'archived');
      expect(peek['versionName'], '1.0');
    });

    test('无命中 / 退化指纹：回 null（resume state 不加键）', () async {
      expect(
        await ApkPatchMemoryService.peekVerifiedExperience(
          repo,
          fp('com.nobody', vendor: 'com.vendorX'),
        ),
        isNull,
      );
      expect(
        await ApkPatchMemoryService.peekVerifiedExperience(repo, {
          'appId': '',
          'vendors': const <String>[],
          'shell': const <String>[],
          'engine': '',
        }),
        isNull,
        reason: '退化指纹（无任何类型信号）拒绝浮现，防误导',
      );
    });

    test('无精确命中但有同类：availability=similar 并指引浏览', () async {
      // appB 的经验（vendorB），查询 appA 同厂商同引擎——跨 APP 类型指纹
      // 命中，思路可迁移（类型指纹体系的核心红利）。
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'sim-1',
          fingerprint: fp('com.appB', vendor: 'com.vendorB'),
          title: '同类厂商去广告',
          solution: 's',
          timestamp: 2,
          outcome: 'verified_success',
        ),
      );
      final peek = await ApkPatchMemoryService.peekVerifiedExperience(
        repo,
        fp('com.appA', vendor: 'com.vendorB'),
      );
      expect(peek, isNotNull);
      expect(peek!['availability'], 'similar');
      final similar = peek['similar'] as List;
      expect(similar, hasLength(1));
      // appKey 归一小写（生产行为：appId 大小写不敏感）
      expect(similar.first['appId'], 'com.appb');
      expect(similar.first['matchScore'], greaterThanOrEqualTo(0.6));
      expect((peek['hint'] as String), contains('listAll'));
    });

    test('同类经验按 appId 去重（同 APP 多条取最优）', () async {
      // 同 appC 两条、指纹不同（shell 维度区分）不触发 add 内合并
      Map<String, dynamic> fpShell(String shell) => {
        'appId': 'com.appC',
        'vendors': ['com.vendorC'],
        'shell': [shell],
        'engine': 'native',
      };
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'dup-1',
          fingerprint: fpShell('sec0'),
          title: '经验一',
          solution: 's1',
          timestamp: 3,
          outcome: 'verified_success',
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'dup-2',
          fingerprint: fpShell('sec1'),
          title: '经验二',
          solution: 's2',
          timestamp: 4,
          outcome: 'unverified_legacy',
        ),
      );
      final peek = await ApkPatchMemoryService.peekVerifiedExperience(
        repo,
        {
          'appId': 'com.appD',
          'vendors': ['com.vendorC'],
          'shell': const <String>[],
          'engine': 'native',
        },
      );
      expect(peek, isNotNull);
      expect(peek!['availability'], 'similar');
      final similar = peek['similar'] as List;
      expect(similar, hasLength(1), reason: '同 APP 多条去重为一条');
      expect(similar.first['title'], '经验一', reason: 'verified_success 优先');
    });

    test('peekCached：同状态复用同一实例，经验变化自动失效', () async {
      ApkPatchMemoryService.resetPeekCacheForTest();
      final query = fp('com.appE', vendor: 'com.vendorE');
      // 空库：结果 null 且进缓存
      final first = await ApkPatchMemoryService.peekVerifiedExperienceCached(
        repo,
        report: const {'packageName': 'com.appE'},
        vendors: {'com.vendorE'},
      );
      expect(first, isNull);
      final second = await ApkPatchMemoryService.peekVerifiedExperienceCached(
        repo,
        report: const {'packageName': 'com.appE'},
        vendors: {'com.vendorE'},
      );
      expect(identical(first, second), isTrue, reason: '同键命中直接复用');
      // 新增经验 → count/maxTimestamp 变化 → 缓存失效并返回新结果
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'cache-1',
          fingerprint: query,
          title: '命中经验',
          solution: 's',
          timestamp: 9,
          outcome: 'verified_success',
        ),
      );
      final third = await ApkPatchMemoryService.peekVerifiedExperienceCached(
        repo,
        report: const {'packageName': 'com.appE'},
        vendors: {'com.vendorE'},
      );
      expect(third, isNotNull);
      expect(third!['availability'], 'active');
      ApkPatchMemoryService.resetPeekCacheForTest();
    });
  });

  /// 用户报告 #4：记忆说"验证通过"，但它记的成品文件可能已经不在工作目录里，
  /// 旧行为只回 verified_success → 调用方以为有可用基线。这里锁住在场性回报。
  group('产物在场性（#4）', () {
    test('产物文件不存在时标 artifactPresence=missing 并给处置指引', () async {
      final memory = ApkPatchMemory(
        id: 'gone',
        fingerprint: <String, dynamic>{
          'appId': 'com.example.gone',
          'vendors': <String>[],
          'shell': <String>[],
          'engine': 'flutter',
          'flutterProfile': <String, dynamic>{
            'mode': 'aot',
            'abi': 'arm64-v8a',
            'vipBucket': 'few',
          },
        },
        title: '会员布尔置假',
        solution: 's',
        timestamp: 1,
        outcome: 'verified_success',
        operation: 'patch_apk_dex_methods',
        artifacts: <Map<String, dynamic>>[
          <String, dynamic>{
            'sha256': 'a' * 64,
            'path': '/nonexistent/dir/成品.apk',
            'fileName': '成品.apk',
            'kind': 'patched_output',
          },
        ],
      );
      final presence = ApkPatchMemoryService.artifactPresenceOf(memory);
      expect(presence['artifactPresence'], 'missing');
      expect(presence['artifactMissingCount'], 1);
      expect(presence['artifactPresentCount'], 0);
      expect('${presence['artifactMissingNote']}', contains('Do not treat them as a usable baseline'));
    });

    test('产物在场时标 present，不给误导性提示', () async {
      final dir = await Directory.systemTemp.createTemp('kelivo_presence_');
      addTearDown(() => dir.delete(recursive: true));
      final f = File(p.join(dir.path, '成品.apk'));
      await f.writeAsBytes([0x50, 0x4b]);
      final memory = ApkPatchMemory(
        id: 'here',
        fingerprint: <String, dynamic>{'appId': 'com.example.here'},
        title: 't',
        solution: 's',
        timestamp: 1,
        outcome: 'verified_success',
        operation: 'patch_apk_dex_methods',
        artifacts: <Map<String, dynamic>>[
          <String, dynamic>{'sha256': 'b' * 64, 'path': f.path, 'kind': 'patched_output'},
        ],
      );
      final presence = ApkPatchMemoryService.artifactPresenceOf(memory);
      expect(presence['artifactPresence'], 'present');
      expect(presence['artifactPresentCount'], 1);
      expect(presence.containsKey('artifactMissingNote'), isFalse);
    });

    test('没记产物档案时如实说 not_recorded（不假装在场也不假装缺失）', () {
      final memory = ApkPatchMemory(
        id: 'norec',
        fingerprint: <String, dynamic>{'appId': 'com.example.norec'},
        title: 't',
        solution: 's',
        timestamp: 1,
        outcome: 'verified_success',
        operation: 'patch_apk_dex_methods',
      );
      expect(
        ApkPatchMemoryService.artifactPresenceOf(memory)['artifactPresence'],
        'not_recorded',
      );
    });
  });

  /// 用户报告 #8：同引擎 + 同任务形态的**跨 APP** 经验不能横向复用时，同类任务每次
  /// 都要从零开始。设计上不松 `matchedMemories`（appId 是用户定案的硬边界），
  /// 而是单开 `crossAppMethodology` 字段给"方法级"摘要。设备上观察不到（当前包
  /// 有自己的记忆时按设计就不给该字段），所以这里锁住它的触发条件与边界。
  group('跨 APP 方法级复用（#8）', () {
    const otherAppFlutter = <String, dynamic>{
      'appId': 'com.example.other.flutter',
      'vendors': <String>[],
      'shell': <String>[],
      'engine': 'flutter',
      'flutterProfile': <String, dynamic>{
        'mode': 'aot',
        'abi': 'arm64-v8a',
        'vipBucket': 'some',
      },
    };
    const currentAppFlutter = <String, dynamic>{
      'appId': 'com.example.current.flutter',
      'vendors': <String>[],
      'shell': <String>[],
      'engine': 'flutter',
      'flutterProfile': <String, dynamic>{
        'mode': 'aot',
        'abi': 'arm64-v8a',
        'vipBucket': 'some',
      },
    };

    test('同引擎同形态的跨 APP 经验出现在 crossAppMethodology，且不混进 matchedMemories', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'other-flutter-vip',
          fingerprint: otherAppFlutter,
          title: 'Flutter AOT VIP 解锁（UH::checkVAndTips + VipPO.valid）',
          solution: '其他 APP 的具体方案全文',
          timestamp: 1,
          outcome: 'verified_success',
          operation: 'patch_apk_so',
        ),
      );

      final decoded =
          jsonDecode(
                await ApkPatchMemoryService.readForAi(repo, currentAppFlutter),
              )
              as Map<String, dynamic>;

      // appId 硬边界不变：方案全文不得混入
      expect(decoded['matchedMemories'], isEmpty);
      final method = decoded['crossAppMethodology'] as List?;
      expect(method, isNotNull, reason: '同引擎同形态应给方法论摘要');
      expect(method, isNotEmpty);
      final first = method!.first as Map;
      expect(first['evidenceScope'], 'other_app_methodology_only');
      expect('${first['title']}', contains('VIP'));
      expect(first.containsKey('solution'), isFalse,
          reason: '跨包方案全文既不是证据也容易误导照搬，只给方法级摘要');
      expect('${decoded['hint']}', contains('not evidence for this package'));
    });

    test('形态不同（vipBucket 不一致）不给方法论——别凭"都是 Flutter"乱猜', () async {
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'other-flutter-ads',
          fingerprint: const <String, dynamic>{
            'appId': 'com.example.ads.only',
            'vendors': <String>[],
            'shell': <String>[],
            'engine': 'flutter',
            'flutterProfile': <String, dynamic>{
              'mode': 'aot',
              'abi': 'arm64-v8a',
              'vipBucket': 'none',
            },
          },
          title: '纯广告包经验',
          solution: 's',
          timestamp: 1,
          outcome: 'verified_success',
          operation: 'patch_apk_so',
        ),
      );

      final decoded =
          jsonDecode(
                await ApkPatchMemoryService.readForAi(repo, currentAppFlutter),
              )
              as Map<String, dynamic>;
      expect(decoded['matchedMemories'], isEmpty);
      expect(decoded['crossAppMethodology'], isNull,
          reason: 'vipBucket 不同 = 任务形态不同，不该当方法论命中');
    });
  });

  group('隔离工作区记忆定界（2026-11-24 审计 M1/M4）', () {
    MemoryEntry patchEntry({
      required String id,
      required String workspaceId,
      required Map<String, dynamic> fingerprint,
      required String outcome,
      required String solution,
      required DateTime createdAt,
    }) {
      return MemoryEntry(
        id: id,
        scope: MemoryScope.assistant,
        assistantId: 'builtin-apk-mod',
        type: MemoryType.apkPatch,
        content: solution,
        source: MemorySource.tool,
        extraJson: {
          'title': 't-$id',
          'fingerprint': fingerprint,
          'fingerprintKey':
              ApkPatchMemoryService.fingerprintKey(fingerprint),
          'workspaceId': workspaceId,
          'outcome': outcome,
          'timestamp': createdAt.millisecondsSinceEpoch,
        },
        createdAt: createdAt,
        updatedAt: createdAt,
      );
    }

    Map<String, dynamic> demoFp({String version = ''}) => {
      'appId': 'com.demo',
      'vendors': const ['pangle'],
      'shell': const <String>[],
      'engine': 'native',
      if (version.isNotEmpty) 'versionName': version,
    };

    Map<String, dynamic> otherFp() => {
      'appId': 'com.other',
      'vendors': const ['other-v'],
      'shell': const <String>[],
      'engine': 'native',
    };

    test('M1：upsertVerification 合并重删只删本工作区条目', () async {
      // 另一工作区的旧条目排在前面：未修复时 scoped 下标会错指到它。
      await repo.writeAll([
        patchEntry(
          id: 'a-foreign',
          workspaceId: 'ws-b',
          fingerprint: otherFp(),
          outcome: 'verified_success',
          solution: 'foreign-solution',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        patchEntry(
          id: 'm-dup1',
          workspaceId: 'ws-a',
          fingerprint: demoFp(),
          outcome: 'verified_success',
          solution: 's1',
          createdAt: DateTime.utc(2026, 1, 2),
        ),
        patchEntry(
          id: 'm-dup2',
          workspaceId: 'ws-a',
          fingerprint: demoFp(),
          outcome: 'unverified',
          solution: 's2',
          createdAt: DateTime.utc(2026, 1, 3),
        ),
      ]);
      // 先决条件：读回顺序就是种子顺序，否则下标错位的前提不成立。
      expect(
        (await repo.readByType(MemoryType.apkPatch))
            .map((e) => e.id)
            .toList(),
        ['a-foreign', 'm-dup1', 'm-dup2'],
      );

      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchMemoryService.upsertVerification(
          repo: repo,
          fingerprint: demoFp(),
          outcome: 'verified_success',
          title: 't',
          solution: 's-new',
          operation: 'op',
        );
      }, isolated: true);

      final all = await repo.readByType(MemoryType.apkPatch);
      expect(all.map((e) => e.id).toSet(), {'a-foreign', 'm-dup1'});
      final foreign = all.firstWhere((e) => e.id == 'a-foreign');
      expect(foreign.content, 'foreign-solution');
      final merged = all.firstWhere((e) => e.id == 'm-dup1');
      expect(merged.content, contains('s1'));
      expect(merged.content, contains('s2'));
      expect(merged.content, contains('s-new'));
      expect(
        merged.createdAt.millisecondsSinceEpoch,
        DateTime.utc(2026, 1, 2).millisecondsSinceEpoch,
        reason: '合并条目保留本工作区首条的 createdAt，不取其它工作区条目的',
      );
    });

    test('M1：版本归档分支同样只删本工作区重删、归档时间取本工作区条目', () async {
      await repo.writeAll([
        patchEntry(
          id: 'a-foreign',
          workspaceId: 'ws-b',
          fingerprint: otherFp(),
          outcome: 'verified_success',
          solution: 'foreign-solution',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        patchEntry(
          id: 'm-dup1',
          workspaceId: 'ws-a',
          fingerprint: demoFp(version: '1.0'),
          outcome: 'verified_success',
          solution: 's1',
          createdAt: DateTime.utc(2026, 1, 2),
        ),
        patchEntry(
          id: 'm-dup2',
          workspaceId: 'ws-a',
          fingerprint: demoFp(version: '1.0'),
          outcome: 'unverified',
          solution: 's2',
          createdAt: DateTime.utc(2026, 1, 3),
        ),
      ]);

      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchMemoryService.upsertVerification(
          repo: repo,
          fingerprint: demoFp(version: '2.0'),
          outcome: 'verified_success',
          title: 't2',
          solution: 's-new',
          operation: 'op',
          versionName: '2.0',
        );
      }, isolated: true);

      final all = await repo.readByType(MemoryType.apkPatch);
      expect(all, hasLength(3), reason: 'foreign + 归档旧条 + 新 active 条');
      final foreign = all.firstWhere((e) => e.id == 'a-foreign');
      expect(foreign.content, 'foreign-solution');
      final archived = all.firstWhere((e) => e.id == 'm-dup1');
      expect(archived.status, MemoryStatus.archived);
      expect(
        archived.createdAt.millisecondsSinceEpoch,
        DateTime.utc(2026, 1, 2).millisecondsSinceEpoch,
        reason: '归档条目保留本工作区首条的 createdAt，不取其它工作区条目的',
      );
      final fresh = all.singleWhere(
        (e) => e.id != 'a-foreign' && e.id != 'm-dup1',
      );
      expect(fresh.status, MemoryStatus.active);
      expect(fresh.content, 's-new');
    });

    test('M4：remove/readAll 只作用于本工作区笔记', () async {
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchNoteService.write(
          repo,
          'apk-a',
          'loc-a',
          summary: 'ws-a 笔记',
        );
      }, isolated: true);
      await ProjectScope.run('ws-b', '/ws/b', () async {
        await ApkPatchNoteService.write(
          repo,
          'apk-a',
          'loc-b',
          summary: 'ws-b 笔记',
        );
      }, isolated: true);

      final inA = await ProjectScope.run('ws-a', '/ws/a', () async {
        return ApkPatchNoteService.readAll(repo);
      }, isolated: true);
      expect(inA['apk-a']?.map((n) => n['locator']).toList(), ['loc-a']);

      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchNoteService.remove(repo, 'apk-a', 'loc-a');
      }, isolated: true);

      final inB = await ProjectScope.run('ws-b', '/ws/b', () async {
        return ApkPatchNoteService.read(repo, 'apk-a');
      }, isolated: true);
      expect(inB.map((n) => n['locator']).toList(), ['loc-b']);
      final inBAll = await ProjectScope.run('ws-b', '/ws/b', () async {
        return ApkPatchNoteService.readAll(repo);
      }, isolated: true);
      expect(inBAll['apk-a']?.map((n) => n['locator']).toList(), ['loc-b']);
    });
  });
}
