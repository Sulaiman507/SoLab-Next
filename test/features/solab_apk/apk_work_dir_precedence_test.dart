import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

class _FakePathProviderPlatform extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProviderPlatform(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;

  @override
  Future<String?> getApplicationCachePath() async => root;
}

/// P1「工作区即项目」（用户 2026-10-04 批准）：
/// 以前「APK 工作台目录」是第二套全局根，工作区是另一套；现在**工作区是唯一
/// 容器**，工作台目录就是「默认工作区」的根，环境模式（direct/sandbox）是工作区
/// 的一个属性。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('根口径（工作区根唯一，工作台目录不再是第二套全局根）', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await ApkWorkspaceBindingService.clearWorkDir();
    });

    test('有工作区根就用它（不再被工作台目录顶掉）', () async {
      await ApkWorkspaceBindingService.setWorkDir('/storage/emulated/0/Ai');
      expect(
        await ApkWorkspaceBindingService.effectiveWorkRoot(
          workspaceRoot: '/storage/emulated/0/SoLab/proj-a',
        ),
        '/storage/emulated/0/SoLab/proj-a',
      );
    });

    test('没有工作区根（无会话上下文）时回落到工作台目录', () async {
      await ApkWorkspaceBindingService.setWorkDir('/storage/emulated/0/Ai');
      expect(
        await ApkWorkspaceBindingService.effectiveWorkRoot(),
        '/storage/emulated/0/Ai',
      );
    });

    test('两者都没有 → null（工具报 work_dir_not_set，不静默用内部目录）', () async {
      expect(await ApkWorkspaceBindingService.effectiveWorkRoot(), isNull);
    });

    test('app 私有路径识别（用于「取不出文件」提示）', () {
      expect(
        ApkWorkspaceBindingService.isAppPrivatePath(
          '/data/user/0/zhou.solab/app_flutter/workspaces/w1/files',
        ),
        isTrue,
      );
      expect(
        ApkWorkspaceBindingService.isAppPrivatePath('/storage/emulated/0/Ai'),
        isFalse,
      );
    });
  });

  group('工作区模型：环境模式与默认工作区', () {
    late Directory tempDir;
    late AppDatabase database;
    late WorkspaceProvider workspaces;
    late PathProviderPlatform previousPathProvider;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('kelivo_ws_merge_');
      previousPathProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
      database = AppDatabase(NativeDatabase.memory());
      await database.customSelect('SELECT 1;').getSingle();
      workspaces = WorkspaceProvider(store: ExtensionEntityStore(database));
      await workspaces.loaded;
    });

    tearDown(() async {
      PathProviderPlatform.instance = previousPathProvider;
      await database.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('envMode 缺省是 sandbox（老数据升级后行为不变），可 JSON 往返', () {
      final now = DateTime.utc(2026, 10, 4);
      final legacy = Workspace(
        id: 'w1',
        name: 'a',
        kind: WorkspaceKind.managed,
        createdAt: now,
        updatedAt: now,
      );
      expect(legacy.envMode, WorkspaceEnvMode.sandbox);
      // 老数据没有 envMode 字段。
      final decoded = Workspace.fromJson(<String, dynamic>{
        'id': 'w1',
        'name': 'a',
        'kind': 'managed',
        'createdAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      });
      expect(decoded.envMode, WorkspaceEnvMode.sandbox);

      final direct = legacy.copyWith(envMode: WorkspaceEnvMode.direct);
      expect(
        Workspace.fromJson(direct.toJson()).envMode,
        WorkspaceEnvMode.direct,
      );
    });

    test('默认工作区：加载时自动建好、排在列表最前、不可删除', () async {
      // 用户 2026-10-04：「工作区这边搞一个默认的，就是不能删除的一个，用来不挂
      // 环境、直接可用」。
      // 用户 2026-10-06 改口径：默认工作区现在挂载虚拟环境（sandbox），
      // 不再是 2026-10-04 的「不挂环境」direct，见 workspace_provider.dart
      // 的 _migrateDefaultWorkspaceEnvMode 注释。
      final workspace = workspaces.byId(Workspace.defaultId);
      expect(workspace, isNotNull);
      expect(workspace!.name, '默认工作区');
      expect(workspace.isDefault, isTrue);
      expect(workspace.envMode, WorkspaceEnvMode.sandbox);
      expect(workspaces.workspaces.first.id, Workspace.defaultId);

      // 不可删除：delete 直接 no-op。
      await workspaces.delete(Workspace.defaultId, deleteFiles: true);
      expect(workspaces.byId(Workspace.defaultId), isNotNull);
    });

    test('默认工作区：根取「工作台目录」（注入的解析器），没有就回落可见/私有目录', () async {
      // 先清掉 setUp 里建好的那条，模拟「首次启动就带着工作台目录」。
      await ExtensionEntityStore(database).delete(
        ExtensionEntityStore.kindWorkspace,
        Workspace.defaultId,
      );
      WorkspaceProvider.defaultRootResolver =
          () async => '/storage/emulated/0/Ai';
      addTearDown(() => WorkspaceProvider.defaultRootResolver = null);
      final injected = WorkspaceProvider(store: ExtensionEntityStore(database));
      await injected.loaded;

      final workspace = injected.byId(Workspace.defaultId)!;
      expect(workspace.hostPath, '/storage/emulated/0/Ai');
      expect(workspace.kind, WorkspaceKind.linked);
      expect(await injected.hostRootFor(workspace), '/storage/emulated/0/Ai');
    });

    test('没有工作台目录时：默认工作区**不设根**（needsRoot），也不落私有目录', () async {
      // 用户 2026-10-04：「没有就让设置啊，别默认」——不替用户挑目录，也不把文件
      // 悄悄写进应用私有目录。
      final workspace = workspaces.byId(Workspace.defaultId)!;
      expect(workspace.needsRoot, isTrue);
      expect(workspace.hostPath, isNull);
      expect(workspace.envMode, WorkspaceEnvMode.sandbox);
    });

    test('defaultWorkspace() 返回已建好的那条（不再另造内存记录）', () async {
      final workspace = await workspaces.defaultWorkspace();
      expect(workspace, isNotNull);
      expect(workspace!.id, Workspace.defaultId);
      expect(workspaces.workspaces.where((w) => w.isDefault).length, 1);
    });

    test('显式 hostPath 的工作区：根就是它（managed 也能落可见目录）', () async {
      final created = await workspaces.create(
        name: 'proj',
        hostPath: '${tempDir.path}/SoLab/proj',
      );
      expect(
        await workspaces.hostRootFor(created),
        '${tempDir.path}/SoLab/proj',
      );
    });

    test('没给 hostPath 的 managed 沿用 app 私有目录（老工作区不迁移）', () async {
      final created = await workspaces.create(name: 'legacy');
      final root = await workspaces.hostRootFor(created);
      expect(root, contains('/workspaces/${created.id}/files'));
    });
  });
}
