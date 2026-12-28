import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/todo_store.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

import '../../support/business_test_harness.dart';

/// 内置「开发助手」在 /plan 计划模式下**真的能用**（用户 2026-09-28：
/// 「这个 agent 可以使用 plan 模式，而且可以正常使用，包括建立待办、建立文档，
/// 这些都要确保正常的用」）。
///
/// 只测策略对象不够：本会话已经踩过「策略写对了但调用点没接」的坑，所以这里
/// 走真实分派咽喉（LocalToolsService.tryHandleToolCall）与真实工具面装配，
/// 断言两件事同时成立——
///   1) 文档/待办/子代理在计划模式下不被拦，调用真的到达原生层（参数原样透传）；
///   2) 产物类工具（APK/签名/注入）在计划模式下仍被拒，门没有被拆掉。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workDir;

  setUp(() async {
    workDir = await Directory.systemTemp.createTemp('kelivo_dev_assistant_');
    SessionModeRuntime.reset();
    ToolApprovalService.clearBypassApprovals();
  });

  tearDown(() async {
    SessionModeRuntime.reset();
    ToolApprovalService.clearBypassApprovals();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('solab/workspace'), null);
    if (workDir.existsSync()) await workDir.delete(recursive: true);
  });

  // 模式按会话隔离：策略写在固定会话上，取策略也用同一个 id（不能再用全局态）。
  const modeConversation = 'dev-plan-mode';

  /// 把 plan 策略写到指定会话（默认给本文件用的固定会话）。执行期拦截按
  /// conversationId 查策略，所以**传的 id 必须与工具调用的会话一致**。
  void usePlanMode([String conversationId = modeConversation]) =>
      SessionModeRuntime.apply(
        conversationId,
        const SessionModePolicy(mode: SessionMode.plan),
      );

  List<String> namesOf(List<Map<String, dynamic>> definitions) => <String>[
    for (final definition in definitions)
      ((definition['function'] as Map?)?['name'] ?? '').toString(),
  ];

  test('内置开发助手随默认助手一起注册，且工具集不含 APK 产物链路', () async {
    final provider = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await provider.ensureDefaults(null);

    final dev = provider.assistants.firstWhere(
      (assistant) => assistant.id == BuiltinDevAssistant.assistantId,
      orElse: () => fail('默认助手列表里没有内置开发助手'),
    );
    expect(dev.name, 'مساعد التطوير');
    // 每个声明名都必须是真实存在的工具：改名后不同步就会静默挂空。
    for (final id in dev.localToolIds) {
      expect(LocalToolNames.all, contains(id), reason: '$id 不在工具总表里');
    }
    expect(
      dev.localToolIds,
      containsAll(<String>[
        LocalToolNames.file,
        LocalToolNames.todoWrite,
        LocalToolNames.todoRead,
        LocalToolNames.subagent,
      ]),
    );
    // 各司其职：开发助手不碰 APK 逆向/改包，那些归 SoLab（BuiltinApkMod）。
    for (final apkOnly in <String>[
      LocalToolNames.apkSign,
      LocalToolNames.soAnalyze,
      LocalToolNames.frida,
      LocalToolNames.apkPatchDex,
    ]) {
      expect(dev.localToolIds, isNot(contains(apkOnly)), reason: apkOnly);
      expect(BuiltinApkMod.toolIds, contains(apkOnly));
    }
  });

  test('plan 模式下开发助手的工具面：文档/待办/子代理都在，产物类被摘', () {
    usePlanMode();
    final face = namesOf(
      SessionModeRuntime.policyFor(modeConversation).filterDefinitions(
        LocalToolsService.buildToolDefinitions(
          assistant: BuiltinDevAssistant.definition(),
          supportsTools: true,
        ),
      ),
    );
    expect(face, contains(LocalToolNames.file));
    expect(face, contains(LocalToolNames.todoWrite));
    expect(face, contains(LocalToolNames.todoRead));
    expect(face, contains(LocalToolNames.subagent));
    // 执行期兜底同样放行（唯一咽喉，MCP 面与直连都过这条）。
    for (final allowed in <String>[
      LocalToolNames.file,
      LocalToolNames.todoWrite,
      LocalToolNames.todoRead,
    ]) {
      expect(SessionModeRuntime.denyReason(modeConversation, allowed), isNull, reason: allowed);
    }

    // 对照：同一策略下 APK 助手的产物类工具确实被摘掉，证明过滤真的在跑。
    final apkFace = namesOf(
      SessionModeRuntime.policyFor(modeConversation).filterDefinitions(
        LocalToolsService.buildToolDefinitions(
          assistant: BuiltinApkMod.definition(),
          supportsTools: true,
        ),
      ),
    );
    expect(apkFace, isNot(contains(LocalToolNames.apkSign)));
    expect(apkFace, contains(LocalToolNames.file), reason: '文档/笔记在计划模式下也要能用');
  });

  test('plan 模式下 file(action=write) 不被拦，dryRun=false 原样透传', () async {
    createBusinessTestPreferences(
      localInitial: <String, Object>{
        ApkWorkspaceBindingService.workDirKey: workDir.path,
      },
    );
    usePlanMode();

    Map<String, dynamic>? forwarded;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('solab/workspace'), (
          call,
        ) async {
          if (call.method == 'fileOps') {
            forwarded = Map<String, dynamic>.from(
              (call.arguments as Map).cast<String, dynamic>(),
            );
            return <String, dynamic>{
              'ok': true,
              'action': 'write',
              'bytesWritten': 42,
            };
          }
          return <String, dynamic>{'ok': true};
        });

    final raw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.file,
      <String, dynamic>{
        'action': 'write',
        'path': 'plans/login-plan.md',
        'content': '# 登录页改造计划\n\n1. 先读现有实现\n',
        'dryRun': false,
      },
      BuiltinDevAssistant.definition(),
      conversationId: 'dev-plan-doc',
    );

    expect(forwarded, isNotNull, reason: '计划模式不该拦下建文档，调用应到达原生层');
    expect(forwarded!['action'], 'write');
    expect(forwarded!['dryRun'], isFalse, reason: '写类动作必须是真写，不能被归一成 dryRun');
    expect('${forwarded!['content']}', contains('登录页改造计划'));
    expect('${forwarded!['path']}', endsWith('login-plan.md'));
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    expect(decoded['ok'], isNot(false), reason: '$decoded');
  });

  test('plan 模式下 todo_write → todo_read 往返（建待办可用且落库）', () async {
    createBusinessTestPreferences();
    usePlanMode();
    const conversationId = 'dev-plan-todos';
    final dev = BuiltinDevAssistant.definition();

    final writeRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoWrite,
      <String, dynamic>{
        'todos': <Map<String, String>>[
          {'text': '读现有登录实现', 'status': 'done'},
          {'text': '写登录页改造计划文档', 'status': 'in_progress'},
          {'text': '实现并跑测试', 'status': 'pending'},
        ],
      },
      dev,
      conversationId: conversationId,
    );
    final written = jsonDecode(writeRaw!) as Map<String, dynamic>;
    expect(written['ok'], isTrue, reason: '$written');
    expect((written['counts'] as Map)['done'], 1);
    expect((written['counts'] as Map)['total'], 3);

    // 直接从存储层读：证明清单真的落库，而不是只在响应里回显。
    final persisted = await TodoStore().read(conversationId);
    expect(persisted.map((item) => item.text), <String>[
      '读现有登录实现',
      '写登录页改造计划文档',
      '实现并跑测试',
    ]);
    expect(persisted[1].status, TodoStatus.inProgress);

    final readRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      dev,
      conversationId: conversationId,
    );
    final read = jsonDecode(readRaw!) as Map<String, dynamic>;
    expect(read['ok'], isTrue, reason: '$read');
    expect((read['todos'] as List).length, 3);
    expect('${read['rendered']}', contains('写登录页改造计划文档'));
  });

  test('plan 模式下产物类工具仍被拒（门没被拆），且不触达原生层', () async {
    usePlanMode('apk-plan-session');
    var channelCalled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('solab/workspace'), (
          call,
        ) async {
          channelCalled = true;
          return <String, dynamic>{'ok': true};
        });

    final raw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.frida,
      const <String, dynamic>{'action': 'status'},
      BuiltinApkMod.definition(),
      conversationId: 'apk-plan-session',
    );
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    expect(decoded['ok'], isFalse, reason: '$decoded');
    expect(decoded['error'], 'plan_mode_readonly');
    expect(channelCalled, isFalse, reason: '被拦下的调用不应触达原生层');
  });
}
