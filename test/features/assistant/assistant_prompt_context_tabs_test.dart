import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/instruction_injection.dart';
import 'package:solab/core/models/world_book.dart';
import 'package:solab/core/providers/instruction_injection_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/world_book_provider.dart';
import 'package:solab/features/assistant/pages/assistant_prompt_context_tabs.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 第 70 项：助手编辑页的「世界书」「指令注入」tab 必须严格按 tab 自己的
/// assistantId 读写，不能碰当前助手。
///
/// [pumpTab] 故意不提供 AssistantProvider：如果这两个 tab 内部读了
/// `currentAssistant`，测试会直接抛 ProviderNotFoundException，而不是静默
/// 写错桶。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsProvider settings;
  late WorldBookProvider worldBooks;
  late InstructionInjectionProvider injections;
  late WorldBookProvider reloadedBooks;
  late InstructionInjectionProvider reloadedInjections;

  setUp(() async {
    // 每次 createBusinessTestPreferences() 都会重置 SharedPreferences mock，
    // 所以先建好全部 facade 再构造 provider。
    final settingsPreferences = createBusinessTestPreferences();
    final bookPreferences = createBusinessTestPreferences();
    final injectionPreferences = createBusinessTestPreferences();
    settings = SettingsProvider(settingsPreferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    worldBooks = WorldBookProvider(preferences: bookPreferences);
    injections = InstructionInjectionProvider(
      preferences: injectionPreferences,
    );

    await worldBooks.initialize();
    // initialize() 会无条件补一本内置 APK 种子知识书，删掉让断言可预期。
    for (final seeded in worldBooks.books.toList()) {
      await worldBooks.deleteBook(seeded.id);
    }
    await worldBooks.addBook(
      const WorldBook(id: 'book-a', name: 'Book A', description: 'desc A'),
    );
    await worldBooks.addBook(
      const WorldBook(id: 'book-off', name: 'Book Off', enabled: false),
    );

    await injections.initialize();
    await injections.clear();
    await injections.add(
      const InstructionInjection(
        id: 'ins-a',
        title: 'Ins A',
        prompt: 'Prompt A',
        group: 'Group A',
      ),
    );

    // 第二套 provider 读同一份存储，用来证明写真的落盘到了该助手的桶。
    reloadedBooks = WorldBookProvider(preferences: bookPreferences);
    reloadedInjections = InstructionInjectionProvider(
      preferences: injectionPreferences,
    );
  });

  Future<AppLocalizations> pumpTab(WidgetTester tester, Widget tab) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          // IosCardPress 的触感开关读 SettingsProvider（ios_tactile.dart:307）。
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<WorldBookProvider>.value(value: worldBooks),
          ChangeNotifierProvider<InstructionInjectionProvider>.value(
            value: injections,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: tab),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
  }

  /// tab 里的勾选走 `unawaited(...)`，等一次真实异步让落盘完成。
  Future<void> flushWrites(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pump();
  }

  Future<void> reloadPersisted() async {
    await reloadedBooks.loadAll();
    await reloadedInjections.loadAll();
  }

  testWidgets('world book selection lands in the tab assistant bucket', (
    tester,
  ) async {
    await pumpTab(
      tester,
      const AssistantSettingsEditWorldBookTab(assistantId: 'a1'),
    );
    await tester.tap(
      find.byKey(AssistantSettingsEditWorldBookTab.bookKey('book-a')),
    );
    await flushWrites(tester);

    expect(worldBooks.activeBookIdsFor('a1'), contains('book-a'));
    expect(worldBooks.activeBookIdsFor('a2'), isEmpty);

    await tester.runAsync(reloadPersisted);
    expect(reloadedBooks.activeBookIdsFor('a1'), ['book-a']);
    expect(reloadedBooks.activeBookIdsFor('a2'), isEmpty);
  });

  testWidgets('world book selection does not leak to another assistant', (
    tester,
  ) async {
    await pumpTab(
      tester,
      const AssistantSettingsEditWorldBookTab(assistantId: 'a2'),
    );
    await tester.tap(
      find.byKey(AssistantSettingsEditWorldBookTab.bookKey('book-a')),
    );
    await flushWrites(tester);

    expect(worldBooks.activeBookIdsFor('a2'), contains('book-a'));
    expect(worldBooks.activeBookIdsFor('a1'), isEmpty);
  });

  testWidgets('disabled world book row cannot be selected', (tester) async {
    await pumpTab(
      tester,
      const AssistantSettingsEditWorldBookTab(assistantId: 'a1'),
    );
    await tester.tap(
      find.byKey(AssistantSettingsEditWorldBookTab.bookKey('book-off')),
      warnIfMissed: false,
    );
    await flushWrites(tester);

    expect(worldBooks.activeBookIdsFor('a1'), isEmpty);
  });

  testWidgets('instruction injection selection is per assistant', (
    tester,
  ) async {
    await pumpTab(
      tester,
      const AssistantSettingsEditInstructionTab(assistantId: 'a1'),
    );
    await tester.tap(
      find.byKey(AssistantSettingsEditInstructionTab.instructionKey('ins-a')),
    );
    await flushWrites(tester);

    expect(injections.activeIdsFor('a1'), contains('ins-a'));
    expect(injections.activeIdsFor('a2'), isEmpty);

    await tester.runAsync(reloadPersisted);
    expect(reloadedInjections.activeIdsFor('a1'), contains('ins-a'));
    expect(reloadedInjections.activeIdsFor('a2'), isEmpty);
  });

  testWidgets('tabs render the assistant scope hint and manager entry', (
    tester,
  ) async {
    final l10n = await pumpTab(
      tester,
      const AssistantSettingsEditWorldBookTab(assistantId: 'a1'),
    );
    expect(find.text(l10n.assistantEditAssistantScopeHint), findsOneWidget);
    expect(
      find.byKey(AssistantSettingsEditWorldBookTab.openManagerKey),
      findsOneWidget,
    );

    final l10n2 = await pumpTab(
      tester,
      const AssistantSettingsEditInstructionTab(assistantId: 'a1'),
    );
    expect(find.text(l10n2.assistantEditAssistantScopeHint), findsOneWidget);
    expect(
      find.byKey(AssistantSettingsEditInstructionTab.openManagerKey),
      findsOneWidget,
    );
  });
}
