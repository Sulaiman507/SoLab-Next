import "../../../support/business_test_harness.dart";

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/tts_provider.dart';
import 'package:solab/core/providers/user_provider.dart';
import 'package:solab/features/chat/widgets/chat_message_widget.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/l10n/app_localizations.dart';
import '../../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 上游壳在展开内容左侧画的串联线（默认路由 2026-09-14 已按用户要求删除）。
const ValueKey<String> _contentLineKey = ValueKey(
  'chatMessageTimelineContentLine',
);

const ValueKey<String> _firstStepShellKey = ValueKey(
  'chatMessageTimelineStepShell:true:false',
);

const ValueKey<String> _firstIconColumnKey = ValueKey(
  'chatMessageTimelineIconColumn:true:false',
);

/// 默认路由的步骤卡：圆角 14 的 Container（`_stepCardRadius`）。
final Finder _stepCardFinder = find.byWidgetPredicate(
  (widget) =>
      widget is Container &&
      widget.decoration is BoxDecoration &&
      (widget.decoration! as BoxDecoration).borderRadius ==
          BorderRadius.circular(14),
);

Future<SettingsProvider> _settings({required bool sharedBubble}) async {
  final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
  await awaitLoadedInRunAsync(settings.loaded);
  // 2026-09-21 的持久化修复（893bb062）之后，该开关的读与写都走业务存储
  // （BusinessPreferences）；再往 localInitial（旧 SharedPreferences 通道）里
  // 塞值不会被读到，所以这里走真实 setter。
  await settings.setChatStepsSharedBubble(sharedBubble);
  expect(settings.chatStepsSharedBubble, sharedBubble);
  return settings;
}

Widget _host(SettingsProvider settings) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsProvider>.value(value: settings),
      ChangeNotifierProvider(
        create: (_) =>
            AssistantProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            TtsProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(
        create: (_) => UserProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
      ChangeNotifierProvider(create: (_) => ToolApprovalService()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ChatMessageWidget(
          message: ChatMessage(
            id: 'm1',
            role: 'assistant',
            content: '',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: '先分析问题', expanded: false, loading: false),
          ],
          toolParts: const [
            ToolUIPart(
              id: 't0',
              toolName: 'search',
              arguments: {'path': 'lib/a.dart'},
              content: 'ok',
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _pumpMessage(WidgetTester tester, SettingsProvider settings) async {
  tester.view.physicalSize = const Size(1170, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(settings));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('开关打开：整段走上游壳（串联线 + 定制图标列 + 不再每步一张卡）', (
    tester,
  ) async {
    await _pumpMessage(tester, await _settings(sharedBubble: true));

    // 步骤本身必须渲染出来，否则下面的 findsNothing 断言会假通过。
    expect(find.byKey(_firstStepShellKey), findsOneWidget);
    // 上游壳的串联线回来了。
    expect(find.byKey(_contentLineKey), findsWidgets);
    // 上游图标列 = CustomPaint(_UpstreamTimelineLinePainter)（默认路由是 SizedBox）。
    expect(tester.widget(find.byKey(_firstIconColumnKey)), isA<CustomPaint>());
    // 上游布局：图标列由 Positioned(top/bottom 0) 撑满整行，不再是固定 18 高的
    // 图标位——串联线要贯穿多行标签，靠的是这个高度。
    expect(
      tester.getSize(find.byKey(_firstIconColumnKey)).height,
      greaterThan(18),
    );
    // 上游没有"每步一张卡"，步骤壳外面不再有圆角 14 的 Container。
    expect(
      find.ancestor(of: find.byKey(_firstStepShellKey), matching: _stepCardFinder),
      findsNothing,
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('开关关闭：默认路由一行未变（无串联线、定制图标列、每步一张卡）', (
    tester,
  ) async {
    await _pumpMessage(tester, await _settings(sharedBubble: false));

    expect(find.byKey(_firstStepShellKey), findsOneWidget);
    expect(find.byKey(_contentLineKey), findsNothing);
    expect(tester.widget(find.byKey(_firstIconColumnKey)), isA<SizedBox>());
    // 默认路由的图标位是固定 24x18 的 SizedBox（无串联线，也不需要撑满整行）。
    expect(
      tester.getSize(find.byKey(_firstIconColumnKey)),
      const Size(24, 18),
    );
    expect(
      find.ancestor(of: find.byKey(_firstStepShellKey), matching: _stepCardFinder),
      findsOneWidget,
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('开关热切换：不重建步骤缓存也能换到上游路由', (tester) async {
    // 步骤被 _CachedTimelineStep 记忆化（签名不变就不重建 builder），
    // 这里守住路由分流用的是 select 依赖，而不是读一次就定死的值。
    final settings = await _settings(sharedBubble: false);
    await _pumpMessage(tester, settings);

    expect(find.byKey(_contentLineKey), findsNothing);
    expect(tester.widget(find.byKey(_firstIconColumnKey)), isA<SizedBox>());

    await settings.setChatStepsSharedBubble(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(_contentLineKey), findsWidgets);
    expect(tester.widget(find.byKey(_firstIconColumnKey)), isA<CustomPaint>());

    await settings.setChatStepsSharedBubble(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(_contentLineKey), findsNothing);
    expect(tester.widget(find.byKey(_firstIconColumnKey)), isA<SizedBox>());
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
