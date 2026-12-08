import '../../../support/business_test_harness.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/features/model/pages/default_model_page.dart';
import 'package:solab/features/model/widgets/model_select_sheet.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/core/services/haptics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

ProviderConfig _providerConfig(String key, String modelId) => ProviderConfig(
  id: key,
  enabled: true,
  name: key,
  apiKey: '',
  baseUrl: '',
  providerType: ProviderKind.openai,
  models: [modelId],
  balanceEnabled: false,
);

class _FakeChatService extends ChatService {
  _FakeChatService([this.conversation]);

  final Conversation? conversation;

  @override
  String? get currentConversationId => conversation?.id;

  @override
  Conversation? getConversation(String id) =>
      id == conversation?.id ? conversation : null;
}

bool _providerTabSelected(WidgetTester tester, String providerKey) {
  final semantics = tester.widget<Semantics>(
    find.descendant(
      of: find.byKey(ValueKey('model-selector-provider-tab-$providerKey')),
      matching: find.byType(Semantics),
    ),
  );
  return semantics.properties.selected ?? false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(const {});
  });

  testWidgets('title summary card shows not enabled until a model is selected', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    addTearDown(settings.dispose);
    await awaitLoadedInRunAsync(settings.loaded);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DefaultModelPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Title Summary Model'), findsOneWidget);
    expect(
      find.text(
        'Used for summarizing conversation titles; prefer fast & cheap models. Disabled until a model is selected.',
      ),
      findsOneWidget,
    );
    expect(find.text('Not enabled'), findsWidgets);
    expect(find.text('Use current chat model'), findsWidgets);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  // 本 fork 把标题摘要改成 opt-in（未选模型=功能关闭，不再回退到聊天模型，
  // 见 settings_provider 的 isTitleGenerationEnabled 注释），因此标题卡片不再
  // 提供 follow-current 展示。follow-current 的解析链仍由
  // showModelSelectorWithCurrentChatFallback 承担（建议模型卡片在用），这里直接
  // 覆盖该解析：会话级 pin > 助手默认 > 全局默认。
  testWidgets(
    'follow-current picker opens on the conversation model',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
        await awaitLoadedInRunAsync(settings.loaded);
        await settings.setPerChatModelEnabled(true);
        for (final model in const {
          'global-provider': 'global-model',
          'assistant-provider': 'assistant-model',
          'conversation-provider': 'conversation-model',
        }.entries) {
          await settings.setProviderConfig(
            model.key,
            _providerConfig(model.key, model.value),
          );
        }
        await settings.setProvidersOrder(const [
          'global-provider',
          'assistant-provider',
          'conversation-provider',
        ]);
        await settings.setCurrentModel('global-provider', 'global-model');

        final assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await awaitLoadedInRunAsync(assistants.loaded);
        final assistantId = await assistants.addAssistant(name: 'Assistant');
        await assistants.setCurrentAssistant(assistantId);
        await assistants.updateAssistant(
          assistants.currentAssistant!.copyWith(
            chatModelProvider: 'assistant-provider',
            chatModelId: 'assistant-model',
          ),
        );
        final chats = _FakeChatService(
          Conversation(
            title: 'Chat',
            assistantId: assistantId,
            chatModelProvider: 'conversation-provider',
            chatModelId: 'conversation-model',
          ),
        );
        addTearDown(chats.dispose);
        addTearDown(settings.dispose);
        addTearDown(assistants.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<AssistantProvider>.value(
                value: assistants,
              ),
              ChangeNotifierProvider<ChatService>.value(value: chats),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => showModelSelectorWithCurrentChatFallback(
                        context,
                      ),
                      child: const Text('open-picker'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Haptics.setEnabled(false);
        await tester.tap(find.text('open-picker'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(_providerTabSelected(tester, 'conversation-provider'), isTrue);
        expect(_providerTabSelected(tester, 'assistant-provider'), isFalse);

        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await tester.pumpAndSettle();
      } finally {
        Haptics.setEnabled(true);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  // 关闭「按会话固定模型」后，同一套解析必须落到助手默认，而不是继续读
  // 会话上的旧 pin（pin 仍留在库里，重新开启即恢复）。
  testWidgets('follow-current picker falls back to the assistant model', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    try {
      final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
      await awaitLoadedInRunAsync(settings.loaded);
      await settings.setPerChatModelEnabled(false);
      for (final model in const {
        'global-provider': 'global-model',
        'assistant-provider': 'assistant-model',
        'conversation-provider': 'conversation-model',
      }.entries) {
        await settings.setProviderConfig(
          model.key,
          _providerConfig(model.key, model.value),
        );
      }
      await settings.setProvidersOrder(const [
        'global-provider',
        'assistant-provider',
        'conversation-provider',
      ]);
      await settings.setCurrentModel('global-provider', 'global-model');

      final assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await awaitLoadedInRunAsync(assistants.loaded);
      final assistantId = await assistants.addAssistant(name: 'Assistant');
      await assistants.setCurrentAssistant(assistantId);
      await assistants.updateAssistant(
        assistants.currentAssistant!.copyWith(
          chatModelProvider: 'assistant-provider',
          chatModelId: 'assistant-model',
        ),
      );
      final chats = _FakeChatService(
        Conversation(
          title: 'Chat',
          assistantId: assistantId,
          chatModelProvider: 'conversation-provider',
          chatModelId: 'conversation-model',
        ),
      );
      addTearDown(chats.dispose);
      addTearDown(settings.dispose);
      addTearDown(assistants.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
            ChangeNotifierProvider<ChatService>.value(value: chats),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showModelSelectorWithCurrentChatFallback(
                      context,
                    ),
                    child: const Text('open-picker'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Haptics.setEnabled(false);
      await tester.tap(find.text('open-picker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(_providerTabSelected(tester, 'assistant-provider'), isTrue);
      expect(_providerTabSelected(tester, 'conversation-provider'), isFalse);

      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
    } finally {
      Haptics.setEnabled(true);
      debugDefaultTargetPlatformOverride = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }, timeout: const Timeout(Duration(seconds: 20)));
}
