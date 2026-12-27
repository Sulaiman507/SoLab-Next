import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

/// 报告 2-1 守护：`cwd` 传区外路径**不许静默回落**到 /workspace。
///
/// 真实语义（probe 实测）：分区内模型路径正常解析；区外路径（/etc、/usr、设备
/// 私有目录、`..` 穿越）**抛 PathResolutionException**。shell handler 捕获它并返回
/// 结构化 `invalid_cwd` + 可用分区清单——绝不无声换目录。
void main() {
  late Directory workspace;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('solab-cwd-');
  });

  tearDown(() async {
    if (await workspace.exists()) await workspace.delete(recursive: true);
  });

  // 真机 shell 跑在 PRoot 沙盒里 ⇒ 走 sandboxed 模型路径词表（/workspace、/chat…）。
  WorkspacePaths paths() => WorkspacePaths.sandboxed(
    workspaceHostRoot: workspace.path,
    sessionHostDir: p.join(workspace.path, 'chat'),
    skillsHostDir: p.join(workspace.path, 'chat', 'skills'),
  );

  test('分区内路径：正常解析（可以放心执行）', () {
    final resolved = paths().resolve('/workspace', cwd: '/');
    expect(resolved.zone, WorkspaceZone.workspace);
    expect(resolved.hostPath.toLowerCase(), contains('solab-cwd-'));
  });

  test('区外路径：抛 PathResolutionException（handler 转 invalid_cwd）', () {
    for (final outside in const ['/etc', '/usr/bin', '/data/data/zhou.solab']) {
      expect(
        () => paths().resolve(outside, cwd: '/'),
        throwsA(isA<PathResolutionException>()),
        reason: '$outside 在沙盒可见分区之外，不能静默当作 /workspace 执行',
      );
    }
  });

  test('路径穿越（..）：同样拒绝，不会逃出分区', () {
    expect(
      () => paths().resolve('../../etc', cwd: '/workspace'),
      throwsA(isA<PathResolutionException>()),
    );
  });

  // direct（native）模式下文件族用宿主词表，但 shell 仍跑在 PRoot 里：cwd 必须
  // 翻成 guest 词表，否则 `-w /storage/...` 在 rootfs 内不存在，命令从 `/` 起步。
  group('direct 模式 → shell 的 guest cwd', () {
    WorkspacePaths nativePaths() => WorkspacePaths.native(
      workspaceHostRoot: workspace.path,
      sessionHostDir: p.join(workspace.path, 'chat'),
      skillsHostDir: p.join(workspace.path, 'chat', 'skills'),
    );

    test('工作目录根：翻译为 /workspace', () {
      expect(nativePaths().runtimeCwd(workspace.path), '/workspace');
      expect(
        nativePaths().runtimeCwd(p.join(workspace.path, 'SoLab')),
        '/workspace/SoLab',
      );
    });

    test('runtimeView：/workspace 映射回真实工作目录', () {
      final resolved = nativePaths().runtimeView().resolve(
        '/workspace/SoLab',
        cwd: '/workspace',
      );
      expect(resolved.zone, WorkspaceZone.workspace);
      expect(resolved.hostPath, p.join(workspace.path, 'SoLab'));
    });

    test('挂载根之外的路径：回落到 /workspace', () {
      expect(
        nativePaths().runtimeCwd('/storage/emulated/0/Other'),
        '/workspace',
      );
    });

    test('sandboxed：保持原词表不变', () {
      expect(paths().runtimeCwd('/workspace/SoLab'), '/workspace/SoLab');
    });

    // E-M04: 回落必须可检测，handler 才能在载荷里披露 cwd_fallback。
    test('E-M04: runtimeCwdInfo 报告回落与否', () {
      final native = nativePaths();
      expect(native.runtimeCwdInfo(workspace.path).fellBack, isFalse);
      expect(
        native.runtimeCwdInfo(p.join(workspace.path, 'SoLab')).cwd,
        '/workspace/SoLab',
      );
      final outside = native.runtimeCwdInfo('/storage/emulated/0/Other');
      expect(outside.cwd, '/workspace');
      expect(outside.fellBack, isTrue);
      expect(native.runtimeCwdInfo('').fellBack, isFalse);
      expect(native.runtimeCwdInfo(null).fellBack, isFalse);
      final sandboxed = paths();
      expect(sandboxed.runtimeCwdInfo('/etc').fellBack, isTrue);
      expect(sandboxed.runtimeCwdInfo('/etc').cwd, '/workspace');
      expect(sandboxed.runtimeCwdInfo('/workspace').fellBack, isFalse);
      expect(sandboxed.runtimeCwdInfo('sub').cwd, '/workspace/sub');
      expect(sandboxed.runtimeCwdInfo('sub').fellBack, isFalse);
    });
  });
}
