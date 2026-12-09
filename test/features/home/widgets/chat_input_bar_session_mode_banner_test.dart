import 'dart:convert';

import 'package:solab/core/models/chat_input_data.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cup;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 会话模式指示条（用户 2026-09-29：模式不能是隐形状态——切完 SnackBar 一闪
/// 就没，goal 的目标文本更是从此不可见）。
///
/// 注意：模式数据必须经 [createBusinessTestPreferences] 的 localInitial 传入
/// ——它内部会调 setMockInitialValues 重置 mock，测试体内预设的值会被清掉。
void main() {
  Map<String, Object> modePrefs({
    Map<String, String> modes = const {},
    Map<String, String> goals = const {},
  }) => <String, Object>{
    'session_mode_v1': jsonEncode(modes),
    'session_goals_v1': jsonEncode(goals),
  };

  Widget buildHarness({
    required TextEditingController controller,
    required FocusNode focusNode,
    String? conversationId,
    Map<String, Object> prefsInitial = const {},
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: SettingsProvider(createBusinessTestPreferences(localInitial: prefsInitial), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        ),
        ChangeNotifierProvider.value(
          value: AssistantProvider(
            preferences: createBusinessTestPreferences(localInitial: prefsInitial),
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
            onSend: (_) async => ChatInputSubmissionResult.sent,
            conversationId: conversationId,
          ),
        ),
      ),
    );
  }

  testWidgets('普通会话不显示模式指示条', (tester) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    await tester.pumpWidget(
      buildHarness(controller: controller, focusNode: focusNode, conversationId: 'conv-build'),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('计划模式'), findsNothing);
    expect(find.textContaining('目标模式'), findsNothing);

    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('plan 会话：指示条常驻显示；X 退出回普通且不动输入框草稿', (tester) async {
    final controller = TextEditingController(text: '草稿不能被吞');
    final focusNode = FocusNode();
    await tester.pumpWidget(
      buildHarness(
        controller: controller,
        focusNode: focusNode,
        conversationId: 'conv-plan',
        prefsInitial: modePrefs(modes: {'conv-plan': 'plan'}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('计划模式'), findsOneWidget);

    await tester.tap(find.byTooltip('退出模式（回普通）'));
    await tester.pumpAndSettle();
    expect(find.textContaining('计划模式'), findsNothing);
    expect(controller.text, '草稿不能被吞');
    final store = SessionModeStore();
    expect(await store.modeOf('conv-plan'), SessionMode.build);

    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('goal 会话：目标文本常驻可见（不是只闪一次 SnackBar）', (tester) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    await tester.pumpWidget(
      buildHarness(
        controller: controller,
        focusNode: focusNode,
        conversationId: 'conv-goal',
        prefsInitial: modePrefs(modes: {'conv-goal': 'goal'}, goals: {'conv-goal': '把登录页改好'}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('目标模式'), findsOneWidget);
    expect(find.textContaining('把登录页改好'), findsOneWidget);

    // X 退出模式，但目标文本保留（想彻底清掉用 /goal clear）。
    await tester.tap(find.byTooltip('退出模式（回普通）'));
    await tester.pumpAndSettle();
    expect(find.textContaining('目标模式'), findsNothing);
    final store = SessionModeStore();
    expect(await store.modeOf('conv-goal'), SessionMode.build);
    expect(await store.goalOf('conv-goal'), '把登录页改好');

    controller.dispose();
    focusNode.dispose();
  });
}
