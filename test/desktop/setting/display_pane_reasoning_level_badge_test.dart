import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/desktop/desktop_settings_page.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/ios_switch.dart';

import '../../support/business_test_harness.dart';
import '../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  testWidgets('desktop chat item display toggles reasoning level badge', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    addTearDown(settings.dispose);
    await awaitLoadedInRunAsync(settings.loaded);
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopSettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reasoningBadge = find.text('Show reasoning level on the button');
    await tester.scrollUntilVisible(
      reasoningBadge,
      300,
      scrollable: find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(settings.showReasoningLevelBadge, isFalse);
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: reasoningBadge, matching: find.byType(Row)).first,
        matching: find.byType(IosSwitch),
      ),
    );
    await tester.pumpAndSettle();
    expect(settings.showReasoningLevelBadge, isTrue);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
