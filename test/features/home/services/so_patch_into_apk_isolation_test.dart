import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/tool_session_state.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 审计 M-06：so_patch_into_apk 隐式复用记忆的 SO 产物时只做 File.exists()——
/// 不做隔离根检查；且归属校验在 activeTarget 为空时直接跳过。修复后：记忆/
/// 恢复的 soPath 必须落在当前隔离根内（`so_path_outside_root`）+ 无当前目标
/// 时拒绝隐式复用（`so_path_mismatch`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('solab/workspace');
  const pathProviderChannel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );
  const assistant = Assistant(
    id: 'm06-audit',
    name: 'M06 audit',
    localToolIds: <String>[LocalToolNames.soPatchIntoApk],
  );

  late Directory appDataDir;
  late Directory rootA;
  late Directory rootB;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ToolSessionState.resetForTest();
    appDataDir = await Directory.systemTemp.createTemp('m06_app_');
    rootA = await Directory.systemTemp.createTemp('m06_ws_a_');
    rootB = await Directory.systemTemp.createTemp('m06_ws_b_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathProviderChannel,
          (call) async => appDataDir.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return <String, Object?>{'ok': false, 'error': 'unmocked'};
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    ToolSessionState.resetForTest();
  });

  Future<void> seedRememberedSo({
    required String soPath,
    required String soApkPath,
  }) async {
    await ApkWorkspaceBindingService.runInScope('conv-m06', () async {
      ToolSessionState.lastBuiltSoPath = soPath;
      ToolSessionState.lastBuiltSoApkPath = soApkPath;
    });
  }

  Future<Map<String, dynamic>> callSoPatch({required bool isolated}) async {
    final raw = await ProjectScope.run(
      'ws-A',
      rootA.path,
      () => LocalToolsService.tryHandleToolCall(
        LocalToolNames.soPatchIntoApk,
        <String, dynamic>{'dryRun': true, 'confirm': true},
        assistant,
        conversationId: 'conv-m06',
      ),
      force: true,
      isolated: isolated,
    );
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  /// 工具出口把错误归一化为 {code, message, ...} 信封——断言取 code。
  String? errorCode(Map<String, dynamic> body) {
    final e = body['error'];
    if (e is String) return e;
    if (e is Map) return e['code']?.toString();
    return null;
  }

  test('隔离工作区：记忆的 SO 在根外时拒绝', () async {
    final foreignSo = File('${rootB.path}/libtest.so')..createSync();
    await seedRememberedSo(
      soPath: foreignSo.path,
      soApkPath: '${rootB.path}/app.apk',
    );
    final body = await callSoPatch(isolated: true);
    expect(errorCode(body), 'so_path_outside_root');
  });

  test('隔离工作区：无当前目标时拒绝隐式复用', () async {
    final ownSo = File('${rootA.path}/libtest.so')..createSync();
    await seedRememberedSo(
      soPath: ownSo.path,
      soApkPath: '${rootA.path}/old.apk',
    );
    final body = await callSoPatch(isolated: true);
    expect(errorCode(body), 'so_path_mismatch');
  });

  test('非隔离工作区：记忆产物与当前目标一致时不触发隔离拒绝', () async {
    final foreignSo = File('${rootB.path}/libtest.so')..createSync();
    await seedRememberedSo(
      soPath: foreignSo.path,
      soApkPath: '${rootB.path}/app.apk',
    );
    await ApkWorkspaceBindingService.runInScope('conv-m06', () async {
      await ApkWorkspaceBindingService.setActiveApkPath(
        '${rootB.path}/app.apk',
      );
    });
    final body = await callSoPatch(isolated: false);
    expect(errorCode(body), isNot('so_path_outside_root'));
    expect(errorCode(body), isNot('so_path_mismatch'));
  });
}
