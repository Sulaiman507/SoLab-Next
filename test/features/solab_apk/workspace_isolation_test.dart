import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 项目隔离（用户 2026-10-03：「不同项目的绝对不能互通，同一个项目可以」）。
///
/// 背景：`workDirKey` 是**全局** prefs 键，而 `_activeApkKey` / `_fileArtifactsKey` /
/// `_taskCheckpointsKey` 早已按 scope 隔离——于是换项目后 APK 文件族仍在同一个目录里
/// 干活，这就是串项目。工具分发点把会话绑定工作区的根目录压进 zone，
/// `workDir()` 取它。
///
/// 2026-10-04 起这个口径**由开关控制**：默认「工作台目录优先」（用户：设了工作目录
/// 就直接读写它，产物可见可取），关掉 `preferWorkbenchDirKey` 才回到按工作区隔离。
/// 本文件测的是**关掉开关后**的隔离口径；默认行为的用例见
/// `apk_work_dir_precedence_test.dart`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ApkWorkspaceBindingService.setPreferWorkbenchDir(false);
  });

  test('未绑定工作区：沿用全局目录（行为不变）', () async {
    await ApkWorkspaceBindingService.setWorkDir('/global/ai');
    expect(await ApkWorkspaceBindingService.workDir(), '/global/ai');
  });

  test('绑定工作区后：按工作区取值，不同项目互不可见', () async {
    await ApkWorkspaceBindingService.setWorkDir('/global/ai');

    final a = await ApkWorkspaceBindingService.runInWorkspaceRoot(
      '/ws/project-a',
      () async => ApkWorkspaceBindingService.workDir(),
    );
    final b = await ApkWorkspaceBindingService.runInWorkspaceRoot(
      '/ws/project-b',
      () async => ApkWorkspaceBindingService.workDir(),
    );

    expect(a, '/ws/project-a');
    expect(b, '/ws/project-b');
    expect(a, isNot(b), reason: '两个项目不能拿到同一个根目录');
  });

  test('工作区作用域可嵌套，内层优先；退出后回到全局', () async {
    await ApkWorkspaceBindingService.setWorkDir('/global/ai');

    final nested = await ApkWorkspaceBindingService.runInWorkspaceRoot(
      '/ws/outer',
      () async {
        final inner = await ApkWorkspaceBindingService.runInWorkspaceRoot(
          '/ws/inner',
          () async => ApkWorkspaceBindingService.workDir(),
        );
        final after = await ApkWorkspaceBindingService.workDir();
        return (inner: inner, after: after);
      },
    );
    expect(nested.inner, '/ws/inner');
    expect(nested.after, '/ws/outer');
    expect(await ApkWorkspaceBindingService.workDir(), '/global/ai');
  });

  test('空/空白根目录 = 不设作用域（不把全局目录意外顶掉）', () async {
    await ApkWorkspaceBindingService.setWorkDir('/global/ai');
    expect(
      await ApkWorkspaceBindingService.runInWorkspaceRoot(
        '   ',
        () async => ApkWorkspaceBindingService.workDir(),
      ),
      '/global/ai',
    );
    expect(ApkWorkspaceBindingService.currentWorkspaceRoot, isNull);
  });

  test('并发/交错：两个项目各自的作用域互不污染', () async {
    await ApkWorkspaceBindingService.setWorkDir('/global/ai');

    final results = await Future.wait(<Future<String?>>[
      ApkWorkspaceBindingService.runInWorkspaceRoot(
        '/ws/a',
        () async => ApkWorkspaceBindingService.workDir(),
      ),
      ApkWorkspaceBindingService.runInWorkspaceRoot(
        '/ws/b',
        () async => ApkWorkspaceBindingService.workDir(),
      ),
    ]);

    expect(results, <String>['/ws/a', '/ws/b']);
  });
}
