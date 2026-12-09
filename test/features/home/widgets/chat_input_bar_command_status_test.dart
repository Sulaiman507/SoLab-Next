import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cup;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/chat_input_data.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 斜杠命令反馈条（2026-09-29 用户：「子代理没有任何效果，只是一个能调用的壳，
/// 说是完成了，其实啥作用都没有」）。
///
/// 实证根因之一：SlashCommandResult.notice 在输入框里被**直接丢弃**——
/// /subagent、/team、/review 这类要跑几十秒的命令，用户全程看不到任何反馈，
/// 跑完也看不到结论，于是「像是没反应」。本文件锁两件事：动作类命令必须有
/// 执行中与结果两态；模式命令不重复提示（胶囊/横幅已经是反馈）。
void main() {
  Widget buildHarness({
    required TextEditingController controller,
    required FocusNode focusNode,
    required List<String> sent,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        ),
        ChangeNotifierProvider.value(
          value: AssistantProvider(
            preferences: createBusinessTestPreferences(),
          ),
        ),
      ],
      child: MaterialApp(
        // These assertions are written against the Chinese strings.
        locale: const Locale('zh'),
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          ...AppLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          cup.GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatInputBar(
            controller: controller,
            focusNode: focusNode,
            conversationId: 'conv-command-status',
            sendButtonTooltip: '发送',
            onSend: (data) async {
              sent.add(data.text);
              return ChatInputSubmissionResult.sent;
            },
          ),
        ),
      ),
    );
  }

  testWidgets('动作类命令：先亮「正在执行」，跑完给出结论（不再静默）', (tester) async {
    // 用一个可控的模型口把「执行中」这一态稳定下来（真实派发是异步的，
    // 不加闸门时很可能在第一次 pump 里就跑完了）。
    final gate = Completer<void>();
    addTearDown(() {
      LocalToolsService.subAgentHandler.generator = null;
    });
    LocalToolsService.subAgentHandler.generator = ({
      required String prompt,
      required String systemPrompt,
      required String? conversationId,
    }) async {
      if (!gate.isCompleted) await gate.future;
      return '结论：一切正常';
    };

    final controller = TextEditingController(text: '/subagent general 看一眼这个工程');
    final focusNode = FocusNode();
    final sent = <String>[];
    await tester.pumpWidget(
      buildHarness(controller: controller, focusNode: focusNode, sent: sent),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('发送'));
    await tester.pump();
    expect(
      find.textContaining('正在执行 /subagent'),
      findsOneWidget,
      reason: '长命令一执行就要有反馈，否则用户以为没反应',
    );

    gate.complete();
    await tester.pumpAndSettle();
    expect(sent, isEmpty, reason: '命令被消化，不应把原文当普通消息发出去');
    expect(
      find.textContaining('子代理「general」完成'),
      findsOneWidget,
      reason: '结果必须落到用户看得见的一行（含步数与结论摘要）',
    );
    expect(find.textContaining('正在执行 /subagent'), findsNothing);
    expect(find.textContaining('一切正常'), findsOneWidget);

    // 自动消失，且不留悬挂定时器。
    await tester.pump(const Duration(seconds: 13));
    expect(find.textContaining('子代理「general」完成'), findsNothing);

    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('模式命令不重复弹提示：胶囊与常驻横幅就是反馈', (tester) async {
    final controller = TextEditingController(text: '/plan');
    final focusNode = FocusNode();
    final sent = <String>[];
    await tester.pumpWidget(
      buildHarness(controller: controller, focusNode: focusNode, sent: sent),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.textContaining('计划模式'), findsOneWidget);
    expect(
      find.textContaining('已切换到'),
      findsNothing,
      reason: '用户明确不要 toast：模式胶囊与横幅已经说明状态',
    );

    controller.dispose();
    focusNode.dispose();
  });
}
