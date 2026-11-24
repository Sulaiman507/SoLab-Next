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
