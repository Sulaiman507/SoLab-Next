import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/business_test_harness.dart';
import 'package:solab/core/models/message_part.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/tts_provider.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_run_monitor.dart';
import 'package:solab/features/runtime/pages/subagent_sheets.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 子代理对话历史 → 主对话同款消息的映射契约（2026-10-01）。
///
/// 用户要求弹窗「跟主页面一样是对话渲染、尽量复用组件」——所以历史弹窗
/// 不自己画列表，而是把 transcript 映射成 ChatMessage + ToolUIPart，
/// 交给 ChatMessageWidget 渲染。这里锁映射本身（渲染链复用主对话）。
Widget _harness(Widget child) {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            TtsProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(create: (_) => ToolApprovalService()),
      ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SubAgentRun runWith(
    List<SubAgentTranscriptEntry> entries, {
    String task = '看看现状',
  }) {
    final run = SubAgentRun(
      id: 'r1',
      agent: 'researcher',
      label: '',
      startedAt: DateTime.now(),
      task: task,
      conversationId: 'c1',
    );
    run.transcript.addAll(entries);
    return run;
  }

  test('任务 + 每步 + 工具结果回填：消息形状与主对话一致', () {
    final run = runWith(<SubAgentTranscriptEntry>[
      SubAgentTranscriptEntry.assistant(
        text: '我先读文件',
        reasoning: '需要先确认入口',
        toolCalls: <SubAgentToolCall>[
          const SubAgentToolCall(
            id: 'c1',
            name: 'file',
            arguments: <String, dynamic>{'action': 'read'},
          ),
        ],
      ),
      SubAgentTranscriptEntry.tool(
        name: 'file',
        args: const <String, dynamic>{'action': 'read'},
        result: '{"ok":true}',
      ),
      SubAgentTranscriptEntry.assistant(text: '结论：没问题'),
    ]);

    final items = buildSubAgentChatItems(run);
    expect(items, hasLength(3));

    // ① 任务 = 用户消息（跟主对话一样的气泡）。
    expect(items[0].message.role, 'user');
    expect(items[0].message.content, '看看现状');

    // ② 第一步：思考 + 文本 + 工具调用 parts；工具结果按序回填。
    final step = items[1];
    expect(step.message.role, 'assistant');
    expect(step.reasoningText, '需要先确认入口');
    expect(step.message.parts.whereType<ReasoningPart>(), hasLength(1));
    expect(step.message.parts.whereType<ToolCallPart>(), hasLength(1));
    expect(step.toolParts, hasLength(1));
    expect(step.toolParts.single.toolName, 'file');
    expect(step.toolParts.single.loading, isFalse, reason: '结果已回填');
    expect(step.toolParts.single.content, '{"ok":true}');

    // ③ 收口步：纯文本。
    expect(items[2].message.role, 'assistant');
    expect(items[2].message.content, '结论：没问题');
    expect(items[2].toolParts, isEmpty);
  });

  test('工具还在跑：对应 toolPart 保持 loading（弹窗实时显示）', () {
    final run = runWith(<SubAgentTranscriptEntry>[
      SubAgentTranscriptEntry.assistant(
        toolCalls: <SubAgentToolCall>[
          const SubAgentToolCall(
            id: 'c1',
            name: 'dex_search',
            arguments: <String, dynamic>{'query': 'vip'},
          ),
        ],
      ),
    ]);
    final items = buildSubAgentChatItems(run);
    final step = items.last;
    expect(step.toolParts.single.loading, isTrue);
    expect(step.toolParts.single.content, isNull);
  });

  testWidgets('复用主对话渲染：历史弹窗的消息行能真渲染（文本+工具卡片）', (tester) async {
    final run = runWith(<SubAgentTranscriptEntry>[
      SubAgentTranscriptEntry.assistant(
        text: '结论：链路是通的',
        toolCalls: <SubAgentToolCall>[
          const SubAgentToolCall(
            id: 'c1',
            name: 'file',
            arguments: <String, dynamic>{'action': 'read'},
          ),
        ],
      ),
      SubAgentTranscriptEntry.tool(
        name: 'file',
        args: const <String, dynamic>{'action': 'read'},
        result: '{"ok":true}',
      ),
    ]);
    final items = buildSubAgentChatItems(run);
    await tester.pumpWidget(_harness(SubAgentChatMessageRow(item: items.last)));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('结论：链路是通的'), findsOneWidget);
  });

  test('空任务不产生用户气泡（只留执行步）', () {
    final run = runWith(
      <SubAgentTranscriptEntry>[
        SubAgentTranscriptEntry.assistant(text: '只有一步'),
      ],
      task: '',
    );
    final items = buildSubAgentChatItems(run);
    expect(items, hasLength(1));
    expect(items.single.message.role, 'assistant');
  });
}
