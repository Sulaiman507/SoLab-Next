import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cup;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/tts_provider.dart';
import 'package:solab/core/providers/user_provider.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/composer_notices.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/slash_commands.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';
import '../../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 斜杠命令与四档模式的 **widget 级** 验证。
///
/// 与真机的差别要说清楚：这里验的是真实 widget 树里的交互（输入 `/` 弹选择器、
/// 点选命令后模式真的写进会话态、监看条渲染），不是端上表现；端上仍需设备。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<TextEditingController> pumpBar(
    WidgetTester tester, {
    String conversationId = 'conv-slash',
  }) async {
    final harness = await createBusinessTestHarness();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await awaitLoadedInRunAsync(settings.loaded);
    final controller = TextEditingController();
    final assistantProvider = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await awaitLoadedInRunAsync(assistantProvider.loaded);
    final assistantId = await assistantProvider.addAssistant(name: 'Test');
    await assistantProvider.setCurrentAssistant(assistantId);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<AssistantProvider>.value(value: assistantProvider),
          ChangeNotifierProvider(
            create: (_) => TtsProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(create: (_) => ToolApprovalService()),
          ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
          ChangeNotifierProvider(
            create: (_) =>
                UserProvider(preferences: createBusinessTestPreferences()),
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
              conversationId: conversationId,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('目标循环提示走输入框上方的内联行，不弹 SnackBar（不要 toast）', (tester) async {
    SessionModeRuntime.reset();
    await pumpBar(tester, conversationId: 'conv-goal-notice');

    // 别的会话的提示不显示在本会话。
    ComposerNotices.post('conv-other', '别的会话的目标提示');
    await tester.pumpAndSettle();
    expect(find.textContaining('别的会话的目标提示'), findsNothing);

    ComposerNotices.post('conv-goal-notice', '目标已完成，自动推进停止');
    await tester.pumpAndSettle();
    expect(find.textContaining('目标已完成，自动推进停止'), findsOneWidget);
    // 用户 2026-09-28 定过「不要 toast」：这类反馈一律不走底部 SnackBar。
    expect(find.byType(SnackBar), findsNothing);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('打 / 弹出模式面板（只列两档模式：/plan 与 /goal）', (tester) async {
    SessionModeRuntime.reset();
    final controller = await pumpBar(tester);
    await tester.enterText(find.byType(TextField), '/');
    await tester.pumpAndSettle();

    // 面板：标题 + 搜索提示 + 两档模式命令；不带任何额外功能项。
    expect(find.text('命令'), findsOneWidget);
    expect(find.textContaining('输入内容以搜索命令、技能或子智能体'), findsOneWidget);
    expect(find.textContaining('/plan'), findsWidgets);
    expect(find.textContaining('/goal'), findsWidgets);
    // 用户 2026-09-28 定稿：只留这两档。
    expect(find.textContaining('/build'), findsNothing);
    expect(find.textContaining('/yolo'), findsNothing);
    expect(find.textContaining('/review'), findsNothing);
    expect(find.textContaining('/subagent'), findsNothing);
    expect(find.textContaining('/skills'), findsNothing);
    // 原来的输入行一个像素不动：不额外加模式 chip。
    expect(find.textContaining('普通模式'), findsNothing);
    controller.dispose();
  });

  testWidgets('已在计划模式时，面板必须列出 /build（唯一出口，此前被一并滤掉）', (tester) async {
    SessionModeRuntime.reset();
    final controller = await pumpBar(tester, conversationId: 'conv-plan');

    // 走真实路径进入计划模式：发 /plan（模式写入会话态并刷新进程内策略）。
    await tester.enterText(find.byType(TextField), '/plan');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Lucide.ArrowUp));
    await tester.pumpAndSettle();
    expect(SessionModeRuntime.modeFor('conv-plan'), SessionMode.plan);

    // 再打一个 `/`：面板里必须能看到「回普通模式」的出口。
    await tester.enterText(find.byType(TextField), '/');
    await tester.pumpAndSettle();
    expect(find.textContaining('/plan'), findsWidgets);
    expect(find.textContaining('/goal'), findsWidgets);
    expect(
      find.textContaining('/build'),
      findsWidgets,
      reason: 'plan 模式下 /build 是唯一出口；滤掉后用户只能靠手打 /build 猜',
    );
    // 出口真的可用：/build 是注册命令，能切回普通模式（语义另有单测覆盖）。
    expect(SlashCommands.byName('build'), isNotNull);
    controller.dispose();
  });

  testWidgets('选中 /plan：写进输入框、面板收起；发送后模式生效', (tester) async {
    SessionModeRuntime.reset();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = await pumpBar(tester);
    await tester.enterText(find.byType(TextField), '/pl');
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('/plan').first);
    await tester.pumpAndSettle();

    // 用户要求：选中后把模式写进输入框（不直接执行）；末尾留一个分隔空格，
    // 否则接着打字会拼成 /plan你好（不是命令，会被当普通消息发出）。
    expect(controller.text, '/plan ');
    expect(find.text('命令'), findsNothing, reason: '选完后面板收起');
    expect(SessionModeRuntime.modeFor('conv-slash'), SessionMode.build, reason: '还没发送，模式未生效');

    // 发送：走发送键，命令被消化（不当作普通消息发出）且模式生效。
    await tester.tap(find.byIcon(Lucide.ArrowUp));
    await tester.pumpAndSettle();

    final store = SessionModeStore();
    expect(await store.modeOf('conv-slash'), SessionMode.plan);
    expect(SessionModeRuntime.modeFor('conv-slash'), SessionMode.plan);
    expect(
      SessionModeRuntime.denyReason('conv-slash', 'apk_sign'),
      isNotNull,
      reason: '/plan 下变更类工具必须被执行期拦截',
    );
    expect(controller.text, isEmpty);
    // 用户明确不要 toast：模式写进输入框/生效即可，不弹提示。
    expect(find.byType(SnackBar), findsNothing);
    controller.dispose();
  });

  testWidgets('goal 目标模式：带目标发送后免审批生效', (tester) async {
    SessionModeRuntime.reset();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = await pumpBar(tester);

    await tester.enterText(find.byType(TextField), '/goal 修好登录页');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Lucide.ArrowUp));
    await tester.pumpAndSettle();

    expect(SessionModeRuntime.modeFor('conv-slash'), SessionMode.goal);
    expect(ToolApprovalService.bypassesApprovalsFor('conv-slash'), isTrue);
    expect(await SessionModeStore().goalOf('conv-slash'), '修好登录页');
    expect(controller.text, isEmpty);
    controller.dispose();
  });

  testWidgets('选中 /goal 回草稿模板（等待补目标）', (tester) async {
    SessionModeRuntime.reset();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = await pumpBar(tester);

    await tester.enterText(find.byType(TextField), '/go');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('/goal').first);
    await tester.pumpAndSettle();
    // 需要参数的命令：选中后写进输入框的是待补模板。
    expect(controller.text, '/goal ');
    controller.dispose();
  });


}
