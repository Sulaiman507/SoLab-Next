import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/solab_apk/services/apk_toolchain_service.dart';

/// U1 (2026-12-04)：so_analyze 每次调用必须把当前 scope 的 owner 下发给
/// Kotlin（`ownerWorkspaceId` / `ownerIsolated`），否则引擎侧无法区分
/// "A 项目的工作区"与"B 项目的工作区"，裸 workspaceId/editSessionId/jobId
/// 会跨项目直通。
///
/// 只测 Dart 侧的下发（Kotlin 侧的校验无法在容器内编译，见任务报告）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  late List<Map<String, Object?>> capturedArgs;

  setUp(() {
    capturedArgs = <Map<String, Object?>>[];
    ProjectScope.activeId = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'soAnalyze') {
            capturedArgs.add(
              Map<String, Object?>.from(call.arguments as Map),
            );
          }
          return <String, Object?>{'ok': true};
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    ProjectScope.activeId = null;
  });

  test('隔离 scope：下发解析出的工作区 id + isolated=true', () async {
    await ProjectScope.run(
      'ws-A',
      '/root/A',
      () => ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'workspaces',
      }),
      force: true,
      isolated: true,
    );

    expect(capturedArgs, hasLength(1));
    expect(capturedArgs.single['ownerWorkspaceId'], 'ws-A');
    expect(capturedArgs.single['ownerIsolated'], isTrue);
    expect(capturedArgs.single['action'], 'workspaces');
  });

  test('非隔离项目 scope：下发 id + isolated=false', () async {
    await ProjectScope.run(
      'proj-1',
      '/root/p1',
      () => ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'open',
        'path': '/root/p1/libapp.so',
      }),
      force: true,
      isolated: false,
    );

    expect(capturedArgs.single['ownerWorkspaceId'], 'proj-1');
    expect(capturedArgs.single['ownerIsolated'], isFalse);
  });

  test('默认/未绑定 scope：owner 为空串，不泄露上一个项目', () async {
    ProjectScope.activeId = 'stale-project';
    await ProjectScope.run(
      null,
      null,
      () => ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'workspaces',
      }),
      force: true,
    );

    expect(capturedArgs.single['ownerWorkspaceId'], '');
    expect(capturedArgs.single['ownerIsolated'], isFalse);
  });

  test('zone 内绑定优先于进程级活动项目（stale activeId 不串 scope）', () async {
    // 工具分发点把本会话解析出的工作区压进 zone；zone 里的绑定一律优先，
    // 不回落到进程级 activeId（它可能还是上一个会话的项目——见 U2）。
    ProjectScope.activeId = 'stale-project';
    await ProjectScope.run(
      'ws-B',
      '/root/B',
      () => ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'workspaces',
      }),
      force: true,
      isolated: true,
    );

    expect(capturedArgs.single['ownerWorkspaceId'], 'ws-B');
    expect(capturedArgs.single['ownerIsolated'], isTrue);
  });

  test('调用方显式传 owner 时以 scope 解析值为准，调用方的值被忽略', () async {
    await ProjectScope.run(
      'ws-B',
      '/root/B',
      () => ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'workspaces',
        'ownerWorkspaceId': 'explicit-owner',
        'ownerIsolated': false,
      }),
      force: true,
      isolated: true,
    );

    expect(capturedArgs.single['ownerWorkspaceId'], 'ws-B');
    expect(capturedArgs.single['ownerIsolated'], isTrue);
  });
}
