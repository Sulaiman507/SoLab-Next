import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/user_provider.dart';
import 'package:solab/core/providers/tts_provider.dart';
import 'package:solab/features/chat/widgets/chat_message_widget.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 消息动作行口径：**没有回调就不渲染按钮**（子代理弹窗只传消息，过去一排死按钮，
/// 只有复制能用——用户 2026-10-03 实测）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget harness(Widget child) {
    SharedPreferences.setMockInitialValues(const {});
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        ),
        ChangeNotifierProvider(
          create: (_) => TtsProvider(preferences: createBusinessTestPreferences()),
        ),
        ChangeNotifierProvider(
          create: (_) => UserProvider(preferences: createBusinessTestPreferences()),
        ),
        ChangeNotifierProvider(create: (_) => ToolApprovalService()),
        ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  ChatMessage assistantMessage() => ChatMessage(
    id: 'a1',
    role: 'assistant',
    conversationId: 'c1',
    content: 'HELLO',
    parts: const [],
  );

  testWidgets('助手消息：没有任何回调时只渲染「复制」，其余按钮不出现', (tester) async {
    await tester.pumpWidget(harness(ChatMessageWidget(message: assistantMessage())));
    await tester.pumpAndSettle();

    expect(find.byIcon(Lucide.Copy), findsOneWidget, reason: '复制自带兜底，始终可用');
    expect(find.byIcon(Lucide.RefreshCw), findsNothing, reason: '没有重生成回调就不画');
    expect(find.byIcon(Lucide.Volume2), findsNothing, reason: '没有朗读回调就不画');
    expect(find.byIcon(Lucide.Languages), findsNothing, reason: '没有翻译回调就不画');
    expect(find.byIcon(Lucide.Ellipsis), findsNothing, reason: '没有更多回调就不画');
  });

  testWidgets('助手消息：回调齐全时五个按钮都在（主对话口径）', (tester) async {
    await tester.pumpWidget(
      harness(
        ChatMessageWidget(
          message: assistantMessage(),
          onRegenerate: () {},
          onSpeak: () {},
          onTranslate: () {},
          onMore: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Lucide.Copy), findsOneWidget);
    expect(find.byIcon(Lucide.RefreshCw), findsOneWidget);
    expect(find.byIcon(Lucide.Volume2), findsOneWidget);
    expect(find.byIcon(Lucide.Languages), findsOneWidget);
    expect(find.byIcon(Lucide.Ellipsis), findsOneWidget);
  });

  testWidgets('用户消息：没有重发/编辑/删除回调时不渲染对应按钮', (tester) async {
    await tester.pumpWidget(
      harness(
        ChatMessageWidget(
          message: ChatMessage(
            id: 'u1',
            role: 'user',
            conversationId: 'c1',
            content: 'HI',
            parts: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Lucide.Copy), findsOneWidget);
    expect(find.byIcon(Lucide.RefreshCw), findsNothing);
    expect(find.byIcon(Lucide.Pencil), findsNothing);
  });
}
