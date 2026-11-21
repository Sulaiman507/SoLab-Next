import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

/// 用户实测报告第 1 组守护：**文件工具与 shell 必须是同一条边界**。
///
/// 过去 sandboxed 挂载一律按可写挂：`write_file /skills/x` 报 `skills_readonly`，
/// 而同一路径在沙盒 shell 里（root）能直接写成功——两条通道两套规则。
/// 现在 `/skills` 挂载标成只读，Kotlin 侧 `MountWriteGuards` 会按只读前缀拦命令。
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('solab-mount-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  WorkspacePaths paths() => WorkspacePaths.sandboxed(
    workspaceHostRoot: p.join(temp.path, 'work'),
    sessionHostDir: p.join(temp.path, 'chat'),
    skillsHostDir: p.join(temp.path, 'skills'),
  );

  test('/skills 挂载是只读（与 isWritableZone 的策略一致）', () {
    final mounts = paths().mounts;
    final skills = mounts.where((m) => m.guest == '/skills').toList();
    expect(skills, hasLength(1), reason: '/skills 必须恰好挂一次');
    expect(
      skills.single.readOnly,
      isTrue,
      reason: '只读区不能按可写挂，否则 shell 与文件工具边界不一致',
    );
    expect(paths().zoneAllowsWrite(WorkspaceZone.skills), isFalse);
  });

  test('可写分区仍然是可写（别把整个沙盒锁死）', () {
    final mounts = paths().mounts;
    for (final guest in const ['/workspace', '/chat', '/tmp']) {
      final mount = mounts.firstWhere((m) => m.guest == guest);
      expect(mount.readOnly, isFalse, reason: '$guest 必须可写');
    }
  });
}
