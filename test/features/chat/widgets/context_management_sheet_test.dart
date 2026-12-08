import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/instruction_injection_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/world_book_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/features/chat/widgets/context_management_sheet.dart';
import 'package:solab/shared/widgets/ios_switch.dart';
import 'package:solab/features/chat/widgets/context_usage_header.dart';
import 'package:solab/features/home/services/context_usage_service.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/context_usage_ring.dart';

import '../../../support/business_test_harness.dart';
import '../../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

class _RecordingUsage extends ContextUsageService {
  _RecordingUsage({
    required super.chatService,
    required super.settings,
    required super.assistants,
    required super.instructions,
    required super.worldBooks,
  });

  ContextUsageSnapshot? seeded;
  int refreshCalls = 0;
  String? lastDraft;
  bool? lastForce;

  @override
  ContextUsageSnapshot? get current => seeded;

  @override
  ContextUsageSnapshot? snapshot(String conversationId) => seeded;

  @override
  Future<void> refresh(
    String conversationId, {
    String? draftText,
    bool force = false,
  }) async {
    refreshCalls++;
    lastDraft = draftText;
    lastForce = force;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('header renders and triggers refresh on open', (tester) async {
    final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    final assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await awaitAllLoadedInRunAsync([settings.loaded, assistants.loaded]);
    final instructions = InstructionInjectionProvider(
      preferences: createBusinessTestPreferences(),
    );
    final worldBooks = WorldBookProvider(
      preferences: createBusinessTestPreferences(),
    );
    final usage = _RecordingUsage(
      chatService: ChatService(),
      settings: settings,
      assistants: assistants,
      instructions: instructions,
      worldBooks: worldBooks,
    );
    usage.seeded = ContextUsageSnapshot(
      state: ContextUsageState.estimated,
      buckets: const ContextUsageBuckets(
        system: 12,
        injections: 0,
        history: 40,
        tools: 0,
        attachments: 0,
        draft: 5,
      ),
      usedTokens: 57,
      contextWindow: 1000,
      conversationId: 'c1',
      revision: 1,
      providerKey: 'TestProvider',
      modelId: 'window-model',
      assistantId: null,
      computedAt: DateTime.utc(2026, 1, 1),
    );
    addTearDown(assistants.dispose);
    addTearDown(settings.dispose);
    addTearDown(instructions.dispose);
    addTearDown(worldBooks.dispose);
    addTearDown(usage.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ContextUsageService>.value(value: usage),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ContextManagementSheet(
              conversationId: 'c1',
              draftText: 'draft',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ContextUsageHeader), findsOneWidget);
    expect(find.byType(ContextUsageRing), findsNothing);
    expect(find.text('Context window'), findsOneWidget);
    expect(find.text('57 / 1K (6%)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('context-usage-stacked-bar')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-usage-bucket-freeSpace')),
      findsOneWidget,
    );
    expect(usage.refreshCalls, 1);
    expect(usage.lastDraft, 'draft');
    expect(usage.lastForce, isFalse);
    expect(
      find.byKey(const ValueKey('context-usage-bucket-system')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-usage-bucket-history')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-usage-bucket-draft')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-usage-bucket-tools')),
      findsNothing,
    );

    // All sources on a short phone must remain reachable by scrolling.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 440);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const detailed = ContextUsageBuckets(
      history: 40,
      system: 12,
      memory: 5,
      worldBook: 5,
      skills: 5,
      workspace: 5,
      search: 5,
      tools: 5,
      mcpTools: 5,
      injections: 5,
      attachments: 5,
      draft: 5,
    );
    usage.seeded = usage.seeded!.copyWith(
      buckets: detailed,
      usedTokens: detailed.total,
    );
    usage.notifyListeners();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Clear Context'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Clear Context').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('auto-compress and auto-reconnect switches drive settings', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    final assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await awaitAllLoadedInRunAsync([settings.loaded, assistants.loaded]);
    final instructions = InstructionInjectionProvider(
      preferences: createBusinessTestPreferences(),
    );
    final worldBooks = WorldBookProvider(
      preferences: createBusinessTestPreferences(),
    );
    final usage = _RecordingUsage(
      chatService: ChatService(),
      settings: settings,
      assistants: assistants,
      instructions: instructions,
      worldBooks: worldBooks,
    );
    addTearDown(assistants.dispose);
    addTearDown(settings.dispose);
    addTearDown(instructions.dispose);
    addTearDown(worldBooks.dispose);
    addTearDown(usage.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ContextUsageService>.value(value: usage),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ContextManagementSheet(conversationId: 'c1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // 主列表三项：压缩上下文 / 清空上下文 / 自动重连。
    // 压缩只有一项——自动压缩并进它的弹窗，不在主列表并排两条（用户 2026-10-02）。
    expect(find.text('Compress Context'), findsOneWidget);
    expect(find.text('Clear Context'), findsOneWidget);
    expect(find.text('Auto-reconnect'), findsOneWidget);
    expect(find.text('Auto-compress'), findsNothing);
    expect(find.text('Trigger threshold'), findsNothing);
    expect(find.text('Retries'), findsNothing);

    // 点「压缩上下文」→ 弹窗里同时有立即压缩与自动压缩（开关 + 阈值，默认 80%）。
    await tester.ensureVisible(find.text('Compress Context'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Compress Context'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Auto-compress'), findsOneWidget);
    expect(find.text('Trigger threshold'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(settings.autoCompactEnabled, isFalse, reason: '打开弹窗不等于开启');

    await tester.tap(find.byType(IosSwitch));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoCompactEnabled, isTrue);
    await tester.tap(find.text('60%'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoCompactThresholdPercent, 60);

    // 关闭弹窗 → 压缩行的说明跟着变。
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('auto-compress on · at 60% of window'), findsOneWidget);

    // 自动重连同理（默认 3 次）。
    await tester.ensureVisible(find.text('Auto-reconnect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Auto-reconnect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Retries'), findsOneWidget);
    expect(find.text('3 times'), findsOneWidget);
    await tester.tap(find.byType(IosSwitch));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoRetryOptions.enabled, isTrue);
    expect(settings.autoRetryOptions.maxRetries, 3);
    await tester.tap(find.text('5 times'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoRetryOptions.maxRetries, 5);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('On · up to 5 retries'), findsOneWidget);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('点阈值芯片即自动启用自动压缩（2026-10-05 实测：设了 50% 却不触发）', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    final assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await awaitAllLoadedInRunAsync([settings.loaded, assistants.loaded]);
    final instructions = InstructionInjectionProvider(
      preferences: createBusinessTestPreferences(),
    );
    final worldBooks = WorldBookProvider(
      preferences: createBusinessTestPreferences(),
    );
    final usage = _RecordingUsage(
      chatService: ChatService(),
      settings: settings,
      assistants: assistants,
      instructions: instructions,
      worldBooks: worldBooks,
    );
    addTearDown(assistants.dispose);
    addTearDown(settings.dispose);
    addTearDown(instructions.dispose);
    addTearDown(worldBooks.dispose);
    addTearDown(usage.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ContextUsageService>.value(value: usage),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ContextManagementSheet(conversationId: 'c1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoCompactEnabled, isFalse);

    await tester.ensureVisible(find.text('Compress Context'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Compress Context'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // 只点阈值、不碰开关：应同时写入阈值并开启（用户设 50% 却不触发的根因之一）。
    await tester.tap(find.text('50%'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(settings.autoCompactThresholdPercent, 50);
    expect(settings.autoCompactEnabled, isTrue, reason: '点阈值即视为要启用');
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('auto-compact threshold is clamped and persisted', () async {    final preferences = createBusinessTestPreferences();
    final settings = SettingsProvider(preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await settings.loaded;
    addTearDown(settings.dispose);

    expect(settings.autoCompactEnabled, isFalse);
    expect(settings.autoCompactThresholdPercent, 80);

    await settings.setAutoCompactThresholdPercent(200);
    expect(settings.autoCompactThresholdPercent, 95);
    await settings.setAutoCompactThresholdPercent(1);
    expect(settings.autoCompactThresholdPercent, 30);
    await settings.setAutoCompactEnabled(true);
    expect(settings.autoCompactEnabled, isTrue);

    // 同一份 preferences 上的第二个实例读到同样的值（persist 生效）。
    final reread = SettingsProvider(preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await reread.loaded;
    addTearDown(reread.dispose);
    expect(reread.autoCompactEnabled, isTrue);
    expect(reread.autoCompactThresholdPercent, 30);
  });
}
