import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/isolated_pending_memories.dart';
import 'package:solab/core/services/workspace/isolated_workspace_gate.dart';
import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/features/home/services/isolated_workspace_wipe.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/todo_store.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';
import 'package:solab/features/solab_apk/services/apk_patch_memory_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('隔离工作区门禁（gate）', () {
    test('隔离工作区内：工作区内路径放行，工作区外路径拒绝', () {
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.check(
            'apk_archive',
            {'path': '/ws/a/app.apk'},
          ),
          isNull,
        );
        final denied = IsolatedWorkspaceGate.check(
          'apk_archive',
          {'path': '/ws/b/app.apk'},
        );
        expect(denied, isNotNull);
        expect(denied!['error'], 'isolated_workspace_path_denied');
      }, isolated: true);
    });

    test('隔离工作区内：/workspace 别名映射到工作区根', () {
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.check(
            'file',
            {'path': '/workspace/app.apk'},
          ),
          isNull,
        );
        expect(
          IsolatedWorkspaceGate.check(
            'file',
            {'path': '/workspace/../b/app.apk'},
          )!['error'],
          'isolated_workspace_path_denied',
        );
      }, isolated: true);
    });

    test('隔离工作区内：相对路径按工作区根拼接，.. 越界拒绝', () {
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.check(
            'apk_sign',
            {'path': 'sub/app.apk'},
          ),
          isNull,
        );
        expect(
          IsolatedWorkspaceGate.check(
            'apk_sign',
            {'path': '../outside.apk'},
          )!['error'],
          'isolated_workspace_path_denied',
        );
      }, isolated: true);
    });

    test('隔离工作区内：Shell 不进门禁（用户明确要求保持开放）', () {
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.check(
            'run_task_command',
            {'command': 'ls /etc'},
          ),
          isNull,
        );
      }, isolated: true);
    });

    test('非隔离工作区：工作区外路径放行', () {
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.check(
            'apk_archive',
            {'path': '/ws/b/app.apk'},
          ),
          isNull,
        );
      });
    });

    test('隔离但根未解析：fail-closed，拒绝', () {
      ProjectScope.run('ws-a', null, () {
        final denied = IsolatedWorkspaceGate.check(
          'apk_archive',
          {'path': '/ws/a/app.apk'},
        );
        expect(denied, isNotNull);
        expect(denied!['error'], 'isolated_workspace_root_unresolved');
      }, isolated: true);
    });
  });

  group('作用域记忆隔离（两个工作区）', () {
    late BusinessTestHarness harness;
    late Directory appDataDir;

    setUp(() async {
      harness = await BusinessTestHarness.create();
      SharedPreferences.setMockInitialValues({});
      appDataDir = await Directory.systemTemp.createTemp('kelivo_iso_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => appDataDir.path,
          );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await harness.close();
    });

    ApkPatchMemory memory(String id, String workspaceId) => ApkPatchMemory(
          id: id,
          fingerprint: <String, dynamic>{
            'vendors': <String>['v-$id'],
            'shell': <String>[],
            'engine': 'dex',
          },
          title: 'title-$id',
          solution: 'solution-$id',
          timestamp: 1,
          workspaceId: workspaceId,
        );

    test('补丁记忆只在本工作区可见；删除只删本工作区', () async {
      final repo = MemoryRepository(harness.preferences);
      await ApkPatchMemoryService.add(repo, memory('m-a', 'ws-a'));
      await ApkPatchMemoryService.add(repo, memory('m-b', 'ws-b'));

      final inA = await ProjectScope.run('ws-a', '/ws/a', () async {
        return ApkPatchMemoryService.load(repo);
      }, isolated: true);
      expect(inA.map((m) => m.id), ['m-a']);

      final inB = await ProjectScope.run('ws-b', '/ws/b', () async {
        return ApkPatchMemoryService.load(repo);
      }, isolated: true);
      expect(inB.map((m) => m.id), ['m-b']);

      // 非隔离：两边都可见（旧行为不变）。
      final open = await ProjectScope.run('ws-a', '/ws/a', () async {
        return ApkPatchMemoryService.load(repo);
      });
      expect(open.map((m) => m.id).toSet(), {'m-a', 'm-b'});

      final deleted =
          await ApkPatchMemoryService.deleteForWorkspace(repo, 'ws-a');
      expect(deleted, 1);
      final remaining = await ApkPatchMemoryService.load(
        repo,
        applyWorkspaceScope: false,
      );
      expect(remaining.map((m) => m.id), ['m-b']);
    });

    test('台账只写本工作区标记；删除只删本工作区', () async {
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'a.apk',
          output: '/ws/a/out-a.apk',
        );
      }, isolated: true);
      await ProjectScope.run('ws-b', '/ws/b', () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'b.apk',
          output: '/ws/b/out-b.apk',
        );
      }, isolated: true);

      final builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds, hasLength(2));
      expect(
        builds.map((b) => b['workspaceId']).toSet(),
        {'ws-a', 'ws-b'},
      );

      final deleted =
          await ApkWorkspaceBindingService.deleteBuildsForWorkspace('ws-a');
      expect(deleted, 1);
      final remaining = await ApkWorkspaceBindingService.readBuilds();
      expect(remaining, hasLength(1));
      expect(remaining.single['workspaceId'], 'ws-b');
    });

    test('M4 台账：隔离工作区写回不认领未打标旧条目', () async {
      // 旧全局条目：未打标。
      await ApkWorkspaceBindingService.replaceBuilds(<Map<String, dynamic>>[
        {'output': '/legacy/old.apk', 'kind': 'build', 'timestamp': 1},
      ]);
      // 在隔离工作区 A 里登记两条新产物：每次写回都重序列化全表。
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'a.apk',
          output: '/ws/a/out-a.apk',
        );
      }, isolated: true);
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkWorkspaceBindingService.recordPatchArtifact(
          source: '/ws/a/out-a.apk',
          output: '/ws/a/out-a-patched.apk',
          operation: 'op_test',
        );
      }, isolated: true);

      final builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds, hasLength(3));
      final legacy = builds.firstWhere(
        (b) => b['output'] == '/legacy/old.apk',
      );
      expect(
        legacy['workspaceId'],
        isNull,
        reason: '写回不得把未打标旧条目认领进 ws-a',
      );
      final fresh = builds.where((b) => b['output'] != '/legacy/old.apk');
      expect(
        fresh.map((b) => b['workspaceId']).toSet(),
        {'ws-a'},
        reason: '新建条目仍按当前工作区打标',
      );

      // 全清 ws-a 只删新条目，旧全局条目不动。
      final deleted =
          await ApkWorkspaceBindingService.deleteBuildsForWorkspace('ws-a');
      expect(deleted, 2);
      final remaining = await ApkWorkspaceBindingService.readBuilds();
      expect(remaining, hasLength(1));
      expect(remaining.single['output'], '/legacy/old.apk');
      expect(remaining.single['workspaceId'], isNull);
    });

    test('M4 补丁记忆：新记忆在隔离工作区打标，旧全局记忆不被认领', () async {
      final repo = MemoryRepository(harness.preferences);
      // 注意：新条目必须用另一个 appId——同 appId 会被 upsertVerification
      // 的同应用收敛当成同一条合并/删重（与 M4 无关的既有行为）。
      Map<String, dynamic> fp(String vendor, {String appId = 'com.demo'}) =>
          <String, dynamic>{
            'appId': appId,
            'vendors': <String>[vendor],
            'shell': <String>[],
            'engine': 'dex',
          };
      // 未打标旧记忆（全局）：extraJson 里没有 workspaceId。
      await repo.writeAll([
        MemoryEntry(
          id: 'm-legacy',
          scope: MemoryScope.assistant,
          assistantId: 'builtin-apk-mod',
          type: MemoryType.apkPatch,
          content: 'old-solution',
          source: MemorySource.tool,
          extraJson: <String, dynamic>{
            'title': 't-legacy',
            'fingerprint': fp('v-legacy'),
            'fingerprintKey':
                ApkPatchMemoryService.fingerprintKey(fp('v-legacy')),
            'outcome': 'unverified',
            'timestamp': 1,
          },
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ]);

      // 在隔离工作区 A 里写一条新指纹的验证记忆：旧条目在 A 内不可见，
      // 不参与合并；新条目必须打标 ws-a，旧条目保持未打标。
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchMemoryService.upsertVerification(
          repo: repo,
          fingerprint: fp('v-new', appId: 'com.other'),
          outcome: 'verified_success',
          title: 't-new',
          solution: 'new-solution',
          operation: 'op',
        );
      }, isolated: true);

      var all = await repo.readByType(MemoryType.apkPatch);
      expect(all, hasLength(2));
      final fresh = all.singleWhere((e) => e.id != 'm-legacy');
      expect(
        fresh.extraJson?['workspaceId'],
        'ws-a',
        reason: '新建记忆仍按当前工作区打标',
      );
      final legacy = all.singleWhere((e) => e.id == 'm-legacy');
      expect(
        legacy.extraJson?['workspaceId'],
        isNull,
        reason: '无关写回不得把未打标旧记忆认领进 ws-a',
      );

      // 在非隔离工作区 B 里对旧指纹做验证写回：合并重序列化旧条目，
      // 仍不得把它认领进 ws-b（保持全局）。
      await ProjectScope.run('ws-b', '/ws/b', () async {
        await ApkPatchMemoryService.upsertVerification(
          repo: repo,
          fingerprint: fp('v-legacy'),
          outcome: 'verified_success',
          title: 't-legacy-new',
          solution: 'merged-solution',
          operation: 'op',
        );
      });

      all = await repo.readByType(MemoryType.apkPatch);
      expect(all, hasLength(2));
      final merged = all.singleWhere((e) => e.id == 'm-legacy');
      expect(merged.content, contains('old-solution'));
      expect(merged.content, contains('merged-solution'));
      expect(
        merged.extraJson?['workspaceId'],
        isNull,
        reason: '合并写回不得把未打标旧记忆认领进当前工作区',
      );

      // 全清 ws-a 只删新条目，旧全局记忆不动。
      final deleted =
          await ApkPatchMemoryService.deleteForWorkspace(repo, 'ws-a');
      expect(deleted, 1);
      expect(
        (await repo.readByType(MemoryType.apkPatch))
            .map((e) => e.id)
            .toList(),
        ['m-legacy'],
      );
    });

    test('M4 add()：隔离工作区不合并范围外条目（旧全局条目不动）', () async {
      final repo = MemoryRepository(harness.preferences);
      final legacyFp = <String, dynamic>{
        'appId': 'com.demo',
        'vendors': <String>['v-legacy'],
        'shell': <String>[],
        'engine': 'dex',
      };
      await repo.writeAll([
        MemoryEntry(
          id: 'm-legacy',
          scope: MemoryScope.assistant,
          assistantId: 'builtin-apk-mod',
          type: MemoryType.apkPatch,
          content: 'old-solution',
          source: MemorySource.tool,
          extraJson: <String, dynamic>{
            'title': 't-legacy',
            'fingerprint': legacyFp,
            'fingerprintKey':
                ApkPatchMemoryService.fingerprintKey(legacyFp),
            'outcome': 'unverified',
            'timestamp': 1,
          },
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ]);

      // add() 只收敛本工作区可见的同指纹条目（与 upsertVerification 同口径）：
      // 未打标的旧全局条目不参与合并——本次写入新建一条 ws-a 条目，旧条目原样保留。
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkPatchMemoryService.add(
          repo,
          ApkPatchMemory(
            id: 'm-incoming',
            fingerprint: legacyFp,
            title: 't-incoming',
            solution: 'incoming-solution',
            timestamp: 2,
          ),
        );
      }, isolated: true);

      final all = await repo.readByType(MemoryType.apkPatch);
      expect(all, hasLength(2));
      final legacy = all.firstWhere((e) => e.id == 'm-legacy');
      expect(legacy.content, 'old-solution');
      expect(
        legacy.extraJson?['workspaceId'],
        isNull,
        reason: '旧全局条目未被合并写回、未被认领进 ws-a',
      );
      final incoming = all.firstWhere((e) => e.id == 'm-incoming');
      expect(incoming.content, 'incoming-solution');
      expect(incoming.extraJson?['workspaceId'], 'ws-a');
      final deleted =
          await ApkPatchMemoryService.deleteForWorkspace(repo, 'ws-a');
      expect(deleted, 1);
      expect((await repo.readByType(MemoryType.apkPatch)), hasLength(1));
      expect(
        (await repo.readByType(MemoryType.apkPatch)).single.id,
        'm-legacy',
      );
    });
  });

  group('审批队列（approve / reject）', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('stage 入队后只在本工作区可见；reject 移除；approve 落库并打标', () async {
      final item = await IsolatedPendingMemories.stage(
        workspaceId: 'ws-a',
        assistantId: 'asst',
        type: 'identity',
        content: '用户喜欢深绿色',
        scope: 'assistant',
        legacy: false,
      );
      expect(await IsolatedPendingMemories.count('ws-a'), 1);
      expect(await IsolatedPendingMemories.count('ws-b'), 0);

      // Reject：只删队列条目，不写记忆。
      final rejected = await IsolatedPendingMemories.remove(item.id);
      expect(rejected, isTrue);
      expect(await IsolatedPendingMemories.count('ws-a'), 0);

      // Approve：按页面同样的语义落库（打标 projectId）再出队。
      final item2 = await IsolatedPendingMemories.stage(
        workspaceId: 'ws-a',
        assistantId: 'asst',
        type: 'identity',
        content: '用户喜欢深绿色',
        scope: 'assistant',
        legacy: false,
      );
      final harness = await BusinessTestHarness.create();
      addTearDown(harness.close);
      final repo = MemoryRepository(harness.preferences);
      final entry = await repo.create(
        scope: MemoryScope.assistant,
        assistantId: item2.assistantId,
        type: MemoryType.identity,
        content: item2.content,
        source: MemorySource.manual,
        extraJson: <String, dynamic>{'projectId': 'ws-a'},
      );
      await IsolatedPendingMemories.remove(item2.id);
      expect(await IsolatedPendingMemories.count('ws-a'), 0);
      expect(entry.visibleInProject('ws-a', isolated: true), isTrue);
      expect(entry.visibleInProject('ws-b', isolated: true), isFalse);
    });

    test('stageProfile 入队档案写请求；老 JSON 无 kind 时按记忆处理', () async {
      await IsolatedPendingMemories.stageProfile(
        workspaceId: 'ws-a',
        key: 'preferred_name',
        value: 'Alex',
      );
      await IsolatedPendingMemories.stageProfile(
        workspaceId: 'ws-a',
        key: 'location',
        value: '',
      );
      expect(await IsolatedPendingMemories.count('ws-a'), 2);
      expect(await IsolatedPendingMemories.count('ws-b'), 0);

      final items = await IsolatedPendingMemories.list('ws-a');
      final byKey = {for (final e in items) e.profileKey: e};
      expect(byKey['preferred_name']!.kind, IsolatedPendingKind.profile);
      expect(byKey['preferred_name']!.profileValue, 'Alex');
      expect(byKey['preferred_name']!.clearsProfileField, isFalse);
      expect(byKey['location']!.clearsProfileField, isTrue);

      // 同一队列、同一出队/清理口径：removeForWorkspace 连档案条目一起清
      // （按 workspaceId 删，不依赖条目 id；id 本身仍是毫秒级时间戳，
      // 同毫秒入队的两条可能撞 id——见审计 m1，不在本项修复范围）。
      expect(await IsolatedPendingMemories.removeForWorkspace('ws-a'), 2);
      expect(await IsolatedPendingMemories.count('ws-a'), 0);

      final single = await IsolatedPendingMemories.stageProfile(
        workspaceId: 'ws-a',
        key: 'timezone',
        value: 'Asia/Riyadh',
      );
      expect(await IsolatedPendingMemories.remove(single.id), isTrue);
      expect(await IsolatedPendingMemories.count('ws-a'), 0);

      // 老条目（无 kind/profile 字段）反序列化后仍是记忆条目。
      final legacyJson = IsolatedPendingMemory(
        id: 'pending_old',
        workspaceId: 'ws-a',
        assistantId: 'asst',
        type: 'identity',
        content: '老条目',
        scope: 'assistant',
        createdAt: 1,
        legacy: true,
      ).toJson()
        ..remove('kind')
        ..remove('profileKey')
        ..remove('profileValue');
      final parsed = IsolatedPendingMemory.fromJson(legacyJson);
      expect(parsed.kind, IsolatedPendingKind.memory);
      expect(parsed.profileKey, isNull);
    });
  });

  group('全清（wipe）', () {
    late BusinessTestHarness harness;
    late Directory appDataDir;

    setUp(() async {
      harness = await BusinessTestHarness.create();
      SharedPreferences.setMockInitialValues({});
      appDataDir = await Directory.systemTemp.createTemp('kelivo_iso_wipe_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => appDataDir.path,
          );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await harness.close();
    });

    test('只清本工作区的记录，其它工作区不动', () async {
      final repo = MemoryRepository(harness.preferences);
      final prefs = await SharedPreferences.getInstance();
      final todos = TodoStore(preferences: prefs);
      final modes = SessionModeStore(preferences: prefs);

      // 台账 + 补丁记忆 + 待批准记忆，各工作区一份。
      await ProjectScope.run('ws-a', '/ws/a', () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'a.apk',
          output: '/ws/a/out-a.apk',
        );
      }, isolated: true);
      await ProjectScope.run('ws-b', '/ws/b', () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'b.apk',
          output: '/ws/b/out-b.apk',
        );
      }, isolated: true);
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm-a',
          fingerprint: <String, dynamic>{
            'vendors': <String>['va'],
            'shell': <String>[],
            'engine': 'dex',
          },
          title: 'ta',
          solution: 'sa',
          timestamp: 1,
          workspaceId: 'ws-a',
        ),
      );
      await ApkPatchMemoryService.add(
        repo,
        ApkPatchMemory(
          id: 'm-b',
          fingerprint: <String, dynamic>{
            'vendors': <String>['vb'],
            'shell': <String>[],
            'engine': 'dex',
          },
          title: 'tb',
          solution: 'sb',
          timestamp: 1,
          workspaceId: 'ws-b',
        ),
      );
      await repo.create(
        scope: MemoryScope.assistant,
        assistantId: 'asst',
        type: MemoryType.identity,
        content: 'general-a',
        source: MemorySource.manual,
        extraJson: <String, dynamic>{'projectId': 'ws-a'},
      );
      await repo.create(
        scope: MemoryScope.assistant,
        assistantId: 'asst',
        type: MemoryType.identity,
        content: 'general-b',
        source: MemorySource.manual,
        extraJson: <String, dynamic>{'projectId': 'ws-b'},
      );
      await IsolatedPendingMemories.stage(
        workspaceId: 'ws-a',
        assistantId: 'asst',
        type: 'identity',
        content: 'pending-a',
        scope: 'assistant',
        legacy: false,
      );
      await IsolatedPendingMemories.stage(
        workspaceId: 'ws-b',
        assistantId: 'asst',
        type: 'identity',
        content: 'pending-b',
        scope: 'assistant',
        legacy: false,
      );
      // 待办 + 目标：conv-a 属于 ws-a，conv-b 属于 ws-b。
      await todos.write('conv-a', const [
        TodoItem(text: 'todo-a', status: TodoStatus.pending),
      ]);
      await todos.write('conv-b', const [
        TodoItem(text: 'todo-b', status: TodoStatus.pending),
      ]);
      await modes.setGoal('conv-a', 'goal-a');
      await modes.setGoal('conv-b', 'goal-b');

      final result = await IsolatedWorkspaceWipe.wipe(
        workspaceId: 'ws-a',
        memoryRepository: repo,
        conversationIds: const ['conv-a'],
        todoStore: todos,
        sessionModeStore: modes,
      );
      expect(result.builds, 1);
      expect(result.patchMemories, 1);
      expect(result.pendingMemories, 1);
      expect(result.projectMemories, 1);
      expect(result.todos, 1);
      expect(result.goals, 1);

      final builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds, hasLength(1));
      expect(builds.single['workspaceId'], 'ws-b');
      final memories = await ApkPatchMemoryService.load(
        repo,
        applyWorkspaceScope: false,
      );
      expect(memories.map((m) => m.id), ['m-b']);
      final all = await repo.readAll();
      expect(
        all.where((e) => e.projectId == 'ws-a'),
        isEmpty,
      );
      expect(
        all.where((e) => e.projectId == 'ws-b'),
        hasLength(1),
      );
      expect(await IsolatedPendingMemories.count('ws-a'), 0);
      expect(await IsolatedPendingMemories.count('ws-b'), 1);
      expect(await todos.read('conv-a'), isEmpty);
      expect(await todos.read('conv-b'), hasLength(1));
      expect(await modes.goalOf('conv-a'), isEmpty);
      expect(await modes.goalOf('conv-b'), 'goal-b');
    });
  });

  group('默认工作区', () {
    late AppDatabase database;
    late Directory appDataDir;
    late WorkspaceProvider provider;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues({});
      appDataDir = await Directory.systemTemp.createTemp('kelivo_iso_def_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => appDataDir.path,
          );
      database = AppDatabase(NativeDatabase.memory());
      provider = WorkspaceProvider(
        store: ExtensionEntityStore(database),
      );
      await provider.loaded;
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await database.close();
    });

    test('默认工作区不能被标记为隔离', () {
      final now = DateTime.utc(2026, 1, 1);
      final def = Workspace(
        id: Workspace.defaultId,
        name: 'Default',
        kind: WorkspaceKind.managed,
        createdAt: now,
        updatedAt: now,
      );
      expect(def.copyWith(isolated: true).isolated, isFalse);
      expect(
        Workspace.fromJson(def.toJson()..['isolated'] = true).isolated,
        isFalse,
      );
    });

    test('创建时把 default id 的 isolated 强制关掉；删除默认工作区是空操作', () async {
      final created = await provider.create(
        name: 'Default',
        id: Workspace.defaultId,
        isolated: true,
      );
      expect(created.isolated, isFalse);
      expect(provider.byId(Workspace.defaultId), isNotNull);
      await provider.delete(Workspace.defaultId);
      expect(provider.byId(Workspace.defaultId), isNotNull);
    });
  });

  group('MCP 面默认工作区作用域（审计 M2）', () {
    late AppDatabase database;
    late Directory appDataDir;
    late Directory defaultRoot;
    late WorkspaceProvider provider;
    late WorkspaceProvider? Function()? savedProviderResolver;
    late Future<String?> Function({String? workspaceRoot})?
    savedWorkRootResolver;
    late String? savedActiveId;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues({});
      appDataDir = await Directory.systemTemp.createTemp('kelivo_iso_mcp_');
      defaultRoot = await Directory.systemTemp.createTemp('kelivo_mcp_def_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => appDataDir.path,
          );
      database = AppDatabase(NativeDatabase.memory());
      provider = WorkspaceProvider(
        store: ExtensionEntityStore(database),
      );
      await provider.loaded;
      savedProviderResolver = WorkspaceToolsService.workspaceProviderResolver;
      savedWorkRootResolver =
          WorkspaceToolsService.effectiveWorkRootResolver;
      savedActiveId = ProjectScope.activeId;
      WorkspaceToolsService.workspaceProviderResolver = null;
      WorkspaceToolsService.effectiveWorkRootResolver = null;
    });

    tearDown(() async {
      WorkspaceToolsService.workspaceProviderResolver = savedProviderResolver;
      WorkspaceToolsService.effectiveWorkRootResolver = savedWorkRootResolver;
      ProjectScope.activeId = savedActiveId;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await database.close();
    });

    test('默认工作区有根：解析出根、id 为 null、永不隔离', () async {
      final def = provider.byId(Workspace.defaultId)!;
      await provider.update(def.copyWith(hostPath: defaultRoot.path));
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
      );
      // 默认工作区不参与记忆隔离（id 传 null，与端内口径相同）；模型层恒为
      // 非隔离，所以 MCP 面的门禁读到它恒放行——这是 M2 方向不成立的直接证据。
      expect(project.id, isNull);
      expect(project.root, defaultRoot.path);
      expect(project.isolated, isFalse);
      ProjectScope.run(project.id, project.root, () {
        expect(ProjectScope.currentId, isNull);
        expect(ProjectScope.currentRoot, defaultRoot.path);
        expect(ProjectScope.currentIsolated, isFalse);
        expect(
          IsolatedWorkspaceGate.check('file', {
            'path': '/anywhere/else.apk',
          }),
          isNull,
        );
      }, force: true, isolated: project.isolated);
    });

    test('默认工作区未设根：根为 null，不落应用私有目录', () async {
      expect(provider.byId(Workspace.defaultId)!.needsRoot, isTrue);
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
      );
      expect(project, (id: null, root: null, isolated: false));
    });

    test('解析器未注入：按无工作区处理', () async {
      final project =
          await WorkspaceToolsService.resolveDefaultProjectFromResolvers();
      expect(project, (id: null, root: null, isolated: false));
    });

    test('记忆不再串到上一个端内会话的项目', () async {
      final def = provider.byId(Workspace.defaultId)!;
      await provider.update(def.copyWith(hostPath: defaultRoot.path));
      // 模拟：用户最后一次端内生成在隔离工作区 ws-x，进程级活动项目残留。
      ProjectScope.activeId = 'ws-x';
      // zone 外（修复前的 MCP 行为）：一般记忆会被打标到 ws-x。
      expect(
        MemoryRepository.withProjectTag(
          type: MemoryType.identity,
          extraJson: null,
        ),
        <String, dynamic>{'projectId': 'ws-x'},
      );
      // zone 内（修复后的 MCP 行为）：id 为 null，记忆按全局处理，不打标。
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
      );
      ProjectScope.run(project.id, project.root, () {
        expect(ProjectScope.currentId, isNull);
        expect(
          MemoryRepository.withProjectTag(
            type: MemoryType.identity,
            extraJson: null,
          ),
          isNull,
        );
      }, force: true, isolated: project.isolated);
    });
  });

  group('隐式目标解析（审计 C1）', () {
    const channel = MethodChannel('solab/workspace');
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    const assistant = Assistant(
      id: 'c1-audit',
      name: 'C1 audit',
      localToolIds: <String>[LocalToolNames.apkPatchDex],
    );

    late Directory appDataDir;
    late Directory rootA;
    late Directory rootB;
    late List<String> channelCalls;
    late List<String> channelPaths;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      appDataDir = await Directory.systemTemp.createTemp('kelivo_c1_app_');
      rootA = await Directory.systemTemp.createTemp('kelivo_c1_wsa_');
      rootB = await Directory.systemTemp.createTemp('kelivo_c1_wsb_');
      channelCalls = <String>[];
      channelPaths = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            pathProviderChannel,
            (call) async => appDataDir.path,
          );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            channelCalls.add(call.method);
            final args = call.arguments;
            if (args is Map && args['path'] is String) {
              channelPaths.add(args['path'] as String);
            }
            if (call.method == 'patchDexMethods') {
              return <String, Object?>{'ok': true};
            }
            return <String, Object?>{'ok': false, 'error': 'unmocked'};
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
    });

    /// 在隔离工作区 ws-a 内，不带路径调一次 patch_apk_dex_methods（dryRun）。
    Future<String?> callPatchDexNoPath() {
      return ProjectScope.run('ws-a', rootA.path, () async {
        return LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkPatchDex,
          <String, dynamic>{
            'dryRun': true,
            'voidMethods': <String>['Lcom/example/Test;->foo()V'],
          },
          assistant,
          conversationId: 'conv-c1',
        );
      }, isolated: true);
    }

    Future<void> setActive(String path) {
      return ApkWorkspaceBindingService.runInScope('conv-c1', () async {
        await ApkWorkspaceBindingService.setActiveApkPath(path);
      });
    }

    Future<String?> readActive() {
      return ApkWorkspaceBindingService.runInScope('conv-c1', () async {
        return ApkWorkspaceBindingService.activeApkPath();
      });
    }

    test('allowsAmbientTarget：根内放行、根外拒绝', () {
      // 非隔离：恒放行。
      expect(
        IsolatedWorkspaceGate.allowsAmbientTarget('/anywhere/app.apk'),
        isTrue,
      );
      ProjectScope.run('ws-a', '/ws/a', () {
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/ws/a/app.apk'),
          isTrue,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/ws/a/sub/app.apk'),
          isTrue,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/ws/b/app.apk'),
          isFalse,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/workspace/app.apk'),
          isTrue,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/workspace/../b/app.apk'),
          isFalse,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('sub/app.apk'),
          isTrue,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('../outside.apk'),
          isFalse,
        );
      }, isolated: true);
      // 隔离但根未解析：fail-closed。
      ProjectScope.run('ws-a', null, () {
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget('/ws/a/app.apk'),
          isFalse,
        );
      }, isolated: true);
    });

    test('patch_apk_dex_methods 的 schema 声明 apkPath', () {
      final defs = LocalToolsService.buildToolDefinitions(
        assistant: BuiltinApkMod.definition(),
        supportsTools: true,
      );
      final def = defs.firstWhere(
        (d) => (d['function'] as Map)['name'] == LocalToolNames.apkPatchDex,
      );
      final properties =
          ((def['function'] as Map)['parameters'] as Map)['properties'] as Map;
      expect(properties.containsKey('apkPath'), isTrue);
    });

    test('隔离工作区：active 指向根外 APK 时拒绝，不调原生、不改绑', () async {
      final foreign = File('${rootB.path}/app.apk')
        ..writeAsBytesSync(<int>[0x50, 0x4b]);
      await setActive(foreign.path);

      final raw = await callPatchDexNoPath();
      expect(raw, isNotNull);
      expect(raw, contains('isolated_workspace_ambient_target_denied'));
      expect(
        channelCalls,
        isEmpty,
        reason: '拒绝发生在解析层，原生补丁根本没跑',
      );
      expect(await readActive(), foreign.path, reason: '不改绑、不清除');
    });

    test('隔离工作区：台账回退不指向别的空间的产物，也不改绑', () async {
      // 外空间产物：真实存在、打标 ws-b。
      final foreignOut = File('${rootB.path}/out-b.apk')
        ..writeAsBytesSync(<int>[0x50, 0x4b]);
      await ProjectScope.run('ws-b', rootB.path, () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'b.apk',
          output: foreignOut.path,
        );
      }, isolated: true);
      // active 指向已删的外空间文件（触发自愈回退）。
      await setActive('${rootB.path}/missing.apk');

      final raw = await callPatchDexNoPath();
      expect(raw, isNotNull);
      expect(raw, contains('isolated_workspace_ambient_target_denied'));
      expect(channelCalls, isEmpty);
      // stale 指针按既有缺失语义清除——但绝不是改绑到外空间成品。
      expect(await readActive(), isNull);
      final builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds, hasLength(1));
      expect(builds.single['workspaceId'], 'ws-b');
      expect(builds.single['output'], foreignOut.path);
    });

    test('隔离工作区：active 缺失时自愈到本工作区产物并改绑', () async {
      final ownOut = File('${rootA.path}/out-a.apk')
        ..writeAsBytesSync(<int>[0x50, 0x4b]);
      await ProjectScope.run('ws-a', rootA.path, () async {
        await ApkWorkspaceBindingService.recordSignedBuild(
          source: 'a.apk',
          output: ownOut.path,
        );
      }, isolated: true);
      await setActive('${rootA.path}/missing.apk');

      final raw = await callPatchDexNoPath();
      expect(raw, isNotNull);
      expect(raw, isNot(contains('isolated_workspace_ambient_target_denied')));
      expect(channelCalls, contains('patchDexMethods'));
      expect(channelPaths.single, ownOut.path);
      expect(await readActive(), ownOut.path);
    });

    test('隔离工作区：active 指向根内 APK 时放行', () async {
      final own = File('${rootA.path}/app.apk')
        ..writeAsBytesSync(<int>[0x50, 0x4b]);
      await setActive(own.path);

      final raw = await callPatchDexNoPath();
      expect(raw, isNotNull);
      expect(raw, isNot(contains('isolated_workspace_ambient_target_denied')));
      expect(channelCalls, contains('patchDexMethods'));
      expect(channelPaths.single, own.path);
    });

    test('非隔离工作区：active 指向根外 APK 时仍按旧行为放行', () async {
      final foreign = File('${rootB.path}/app.apk')
        ..writeAsBytesSync(<int>[0x50, 0x4b]);
      await setActive(foreign.path);

      // 同一组装、同一会话，但不隔离：解析器必须保持旧行为（放行根外目标）。
      final raw = await ProjectScope.run('ws-a', rootA.path, () async {
        return LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkPatchDex,
          <String, dynamic>{
            'dryRun': true,
            'voidMethods': <String>['Lcom/example/Test;->foo()V'],
          },
          assistant,
          conversationId: 'conv-c1',
        );
      });
      expect(raw, isNotNull);
      expect(raw, isNot(contains('isolated_workspace_ambient_target_denied')));
      expect(channelCalls, contains('patchDexMethods'));
      expect(channelPaths.single, foreign.path);
    });
  });
}
