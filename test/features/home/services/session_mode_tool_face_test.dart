import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/mcp_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp/mcp_tool_service.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/tool_handler_service.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 模式策略**真的接上了**每轮工具定义（不只是 SessionModePolicy 单测）。
///
/// 这一类"策略写对了、但调用点没接"的缺陷本会话已经踩过两次，所以用真实
/// ToolHandlerService 装配一次来钉住。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 模式按会话隔离：策略写在固定会话上，工具面也必须用同一个 id 取策略。
  const modeConversation = 'conv-mode-face';

  Future<List<String>> definitionsFor(WidgetTester tester, SessionMode mode) async {
    SessionModeRuntime.apply(
      modeConversation,
      SessionModePolicy(mode: mode, goal: '把登录页改好'),
    );
    late List<String> names;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) =>
                AssistantProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(
            create: (_) => McpProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(create: (_) => McpToolService()),
        ],
        child: Builder(
          builder: (context) {
            final harnessSettings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
            final tools = ToolHandlerService(contextProvider: context)
                .buildToolDefinitions(
                  harnessSettings,
                  const Assistant(
                    id: 'apk',
                    name: 'APK',
                    localToolIds: LocalToolNames.all,
                  ),
                  'openai',
                  'gpt-test',
                  false,
                  conversationId: modeConversation,
                  isToolModel: (_, _) => true,
                );
            names = [
              for (final definition in tools)
                ((definition['function'] as Map?)?['name'] ?? '').toString(),
            ];
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    return names;
  }

  setUp(() {
    SessionModeRuntime.reset();
    ToolApprovalService.clearBypassApprovals();
  });
  tearDown(() {
    SessionModeRuntime.reset();
    ToolApprovalService.clearBypassApprovals();
  });

  testWidgets('build 模式：变更类工具在工具面里', (tester) async {
    final names = await definitionsFor(tester, SessionMode.build);
    expect(names, contains(LocalToolNames.apkSign));
    expect(names, contains(LocalToolNames.soAnalyze));
    expect(names, contains(LocalToolNames.file));
  });

  testWidgets('plan 模式：产物类工具从工具面摘掉，文档/待办/只读工具留下', (tester) async {
    final names = await definitionsFor(tester, SessionMode.plan);
    expect(names, isNot(contains(LocalToolNames.apkSign)));
    // 文档与待办不在拦截名单：计划模式下也要能建文档、维护待办。
    expect(names, contains(LocalToolNames.file));
    expect(names, contains(LocalToolNames.todoWrite));
    expect(names, contains(LocalToolNames.soAnalyze));
    expect(names, contains(LocalToolNames.subagent), reason: '子代理本身不是变更类，计划模式下仍可用');
    // 执行期兜底同样生效（MCP 面与直连都过同一个咽喉）。
    expect(SessionModeRuntime.denyReason(modeConversation, LocalToolNames.apkSign), isNotNull);
  });

  testWidgets('goal 模式：工具面不变，但审批门被旁路', (tester) async {
    final names = await definitionsFor(tester, SessionMode.goal);
    expect(names, contains(LocalToolNames.apkSign));
    expect(ToolApprovalService.bypassesApprovalsFor(modeConversation), isTrue);
    expect(SessionModeRuntime.denyReason(modeConversation, LocalToolNames.apkSign), isNull);
  });
}
