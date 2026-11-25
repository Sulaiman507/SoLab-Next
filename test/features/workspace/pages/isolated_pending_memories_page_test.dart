import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/providers/memory_provider_v2.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/isolated_pending_memories.dart';
import 'package:solab/features/workspace/pages/isolated_pending_memories_page.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Test state. Built inside each test body (not setUp): harness/database
  /// setup done in setUp runs outside the widget tester's fake-async zone,
  /// after which tester.tap no longer delivers the tap to the page.
  late BusinessTestHarness harness;
  late MemoryRepository repository;
  late ChatDatabaseRepository chatRepository;
  late MemoryProviderV2 memoryV2;

  Future<void> initState() async {
    SharedPreferences.setMockInitialValues({});
    harness = await BusinessTestHarness.create();
    addTearDown(harness.close);
    repository = MemoryRepository(harness.preferences);
    chatRepository = ChatDatabaseRepository(harness.database);
    await chatRepository.ensureReady();
    memoryV2 = MemoryProviderV2(
      repository: repository,
      chatRepository: chatRepository,
    );
  }

  /// Bounded pumps until [condition] holds (no pumpAndSettle: the page's
  /// approve path finishes real async store writes that pumpAndSettle does
  /// not wait for).
  Future<void> pumpUntil(
    WidgetTester tester,
    Future<bool> Function() condition,
  ) async {
    for (var i = 0; i < 50; i++) {
      if (await condition()) return;
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await condition(), isTrue);
  }

  Future<void> pumpPage(WidgetTester tester, String expectedText) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider<MemoryProviderV2>.value(
          value: memoryV2,
          child: const IsolatedPendingMemoriesPage(
            workspaceId: 'ws-a',
            workspaceName: 'WS A',
          ),
        ),
      ),
    );
    await pumpUntil(
      tester,
      () async => find.text(expectedText).evaluate().isNotEmpty,
    );
  }

  /// Tap a card action, wait for the queue to drain, then let the
  /// post-action snackbar (3s) finish so its ticker is gone before the
  /// tree is disposed.
  Future<void> tapCardAction(
    WidgetTester tester,
    Type buttonType,
    String label,
  ) async {
    await tester.tap(find.widgetWithText(buttonType, label).first);
    await pumpUntil(
      tester,
      () async => await IsolatedPendingMemories.count('ws-a') == 0,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  testWidgets('legacy approval writes a stamped V2 entry, not the global legacy store (M3)',
      (tester) async {
    await initState();
    await IsolatedPendingMemories.stage(
      workspaceId: 'ws-a',
      assistantId: 'asst',
      type: 'identity',
      content: 'legacy memory content',
      scope: 'assistant',
      legacy: true,
    );
    await pumpPage(tester, 'legacy memory content');
    expect(find.text('legacy memory content'), findsOneWidget);

    await tapCardAction(tester, FilledButton, 'Approve');

    expect(await IsolatedPendingMemories.count('ws-a'), 0);
    final entries = await repository.readAll();
    expect(entries, hasLength(1));
    final entry = entries.single;
    expect(entry.content, 'legacy memory content');
    expect(entry.type, MemoryType.identity);
    expect(entry.projectId, 'ws-a');
    expect(entry.visibleInProject('ws-a', isolated: true), isTrue);
    expect(entry.visibleInProject('ws-b', isolated: true), isFalse);
  });

  testWidgets('profile approval writes the global profile field (M2)',
      (tester) async {
    await initState();
    await IsolatedPendingMemories.stageProfile(
      workspaceId: 'ws-a',
      key: 'preferred_name',
      value: 'Alex',
    );
    await pumpPage(tester, 'preferred_name = Alex');
    expect(find.text('Profile field'), findsOneWidget);
    expect(find.text('preferred_name = Alex'), findsOneWidget);

    await tapCardAction(tester, FilledButton, 'Approve');

    expect(await IsolatedPendingMemories.count('ws-a'), 0);
    final fields = await chatRepository.readProfileFields();
    expect(
      fields.any((f) => f.key == 'preferred_name' && f.value == 'Alex'),
      isTrue,
    );
  });

  testWidgets('profile-clear approval removes the field (M2)',
      (tester) async {
    await initState();
    await repository.putProfileField(
      'location',
      'Riyadh',
      MemorySource.manual,
    );
    await IsolatedPendingMemories.stageProfile(
      workspaceId: 'ws-a',
      key: 'location',
      value: '',
    );
    await pumpPage(tester, 'Clear location');
    expect(find.text('Clear location'), findsOneWidget);

    await tapCardAction(tester, FilledButton, 'Approve');

    expect(await IsolatedPendingMemories.count('ws-a'), 0);
    final fields = await chatRepository.readProfileFields();
    expect(fields.any((f) => f.key == 'location'), isFalse);
  });

  testWidgets('reject drops a profile entry without touching the profile',
      (tester) async {
    await initState();
    await IsolatedPendingMemories.stageProfile(
      workspaceId: 'ws-a',
      key: 'preferred_name',
      value: 'Alex',
    );
    await pumpPage(tester, 'preferred_name = Alex');

    await tapCardAction(tester, TextButton, 'Reject');

    expect(await IsolatedPendingMemories.count('ws-a'), 0);
    final fields = await chatRepository.readProfileFields();
    expect(fields.any((f) => f.key == 'preferred_name'), isFalse);
  });
}
