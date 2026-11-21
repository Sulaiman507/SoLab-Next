import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// `file` 工具参数转发契约（2026-09-29，第 53 项）。
///
/// 背景：`local_tool_schemas.dart` 的 file properties 早已声明
/// `maxFileBytes` / `forceText`（:2629 / :2634，描述都写 "action=grep only"），
/// 原生 `FileOpsTool.kt:875-876` 也会读它们；而原生恢复文案反向要求调用方
/// 「size_exceeds_limit 可提高 maxFileBytes 重试，non_text_or_binary 可加
/// forceText=true 重试」（FileOpsTool.kt:916 / :942）。但 Dart 的
/// `_handleFileGrep`（local_tool_handlers.dart:6448-6458）此前既不读也不转发
/// 这两个键 ⇒ 模型照文案重试无效。`include`（扩展名过滤，FileOpsTool.kt:1086-1088
/// 契约）则连声明都没有，完全不可达。
///
/// 本测试钉住「声明 → 转发 → 原生」这条链的中间那节。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workspace;
  late Directory appData;
  late List<Map<Object?, Object?>> requests;

  const workspaceChannel = MethodChannel('solab/workspace');

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('file_grep_forward_');
    appData = await Directory.systemTemp.createTemp('file_grep_appdata_');
    requests = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => appData.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(workspaceChannel, (call) async {
          expect(call.method, 'fileOps');
          requests.add(Map<Object?, Object?>.from(call.arguments as Map));
          return <String, dynamic>{'ok': true, 'action': 'grep'};
        });
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: workspace.path,
    });
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(workspaceChannel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await workspace.exists()) await workspace.delete(recursive: true);
    if (await appData.exists()) await appData.delete(recursive: true);
  });

  const assistant = Assistant(
    id: 'file',
    name: 'Files',
    localToolIds: [LocalToolNames.file],
  );

  test('action=grep 会把 include/maxFileBytes/forceText 转发给原生', () async {
    final file = File(p.join(workspace.path, 'a.dart'));
    await file.writeAsString('foo\n');

    final result = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.file,
      <String, dynamic>{
        'action': 'grep',
        'path': file.path,
        'pattern': 'foo',
        'include': 'dart,java',
        'maxFileBytes': 1048576,
        'forceText': true,
      },
      assistant,
    );

    expect(result, isNotNull);
    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request['action'], 'grep');
    expect(request['pattern'], 'foo');
    expect(request['include'], 'dart,java');
    expect(request['maxFileBytes'], 1048576);
    expect(request['forceText'], true);
  });

  test('action=replace 仍转发 include，但不带 grep 专用旋钮', () async {
    final file = File(p.join(workspace.path, 'b.dart'));
    await file.writeAsString('foo\n');

    final result = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.file,
      <String, dynamic>{
        'action': 'replace',
        'path': file.path,
        'find': 'foo',
        'replacement': 'bar',
        'dryRun': true,
        'include': 'dart',
        'maxFileBytes': 4096,
        'forceText': true,
      },
      assistant,
    );

    expect(result, isNotNull);
    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request['action'], 'replace');
    expect(request['include'], 'dart');
    expect(request.containsKey('maxFileBytes'), isFalse);
    expect(request.containsKey('forceText'), isFalse);
  });
}
