import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/assistant/pages/assistant_settings_edit_page.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/ios_switch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_sliders/sliders.dart';

import '../../support/business_test_harness.dart';
import '../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  testWidgets(
    'static toggle persists and position dragging only writes on release',
    (tester) async {
      final assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await awaitLoadedInRunAsync(assistants.loaded);
      final id = await assistants.addAssistant(name: 'Gradient');
      await assistants.setCurrentAssistant(id);
      await assistants.updateAssistant(
        assistants.currentAssistant!.copyWith(useGradientBackground: true),
      );
      final settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
      await awaitLoadedInRunAsync(settings.loaded);
      addTearDown(assistants.dispose);
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Consumer<AssistantProvider>(
                  builder: (_, value, child) => AssistantGradientSettings(
                    assistant: value.currentAssistant!,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final initialPhase = assistants.currentAssistant!.gradientBackgroundPhase;
      expect(find.text('Static mode'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Gradient background')).dx,
        tester.getTopLeft(find.text('Static mode')).dx,
      );
      expect(
        tester.getBottomRight(find.byType(IosSwitch).first).dx,
        tester.getBottomRight(find.byType(IosSwitch).last).dx,
      );
      expect(
        tester.getCenter(find.text('Gradient background')).dy,
        tester.getCenter(find.byType(IosSwitch).first).dy,
      );
      expect(
        tester.getCenter(find.text('Static mode')).dy,
        tester.getCenter(find.byType(IosSwitch).last).dy,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byType(IosSwitch).last);
      await tester.pumpAndSettle();
      expect(assistants.currentAssistant!.gradientBackgroundAnimated, isFalse);
      expect(
        assistants.currentAssistant!.gradientBackgroundPhase,
        closeTo(initialPhase + 3, 0.05),
      );
      final frozen = assistants.currentAssistant!.gradientBackgroundPhase;
      await tester.tap(find.text('Another frame'));
      await tester.pumpAndSettle();
      expect(
        assistants.currentAssistant!.gradientBackgroundPhase,
        isNot(frozen),
      );
      expect(assistants.currentAssistant!.gradientBackgroundAnimated, isFalse);
      final horizontal = tester.widget<SfSlider>(find.byType(SfSlider).first);
      horizontal.onChanged!(0.6);
      await tester.pump();
      expect(assistants.currentAssistant!.gradientBackgroundOffsetX, 0);
      expect(tester.widget<SfSlider>(find.byType(SfSlider).first).value, 0.6);
      horizontal.onChangeEnd!(0.6);
      await tester.pumpAndSettle();
      expect(assistants.currentAssistant!.gradientBackgroundOffsetX, 0.6);
      final vertical = tester.widget<SfSlider>(find.byType(SfSlider).last);
      vertical.onChanged!(-0.4);
      await tester.pump();
      expect(assistants.currentAssistant!.gradientBackgroundOffsetY, 0);
      vertical.onChangeEnd!(-0.4);
      await tester.pumpAndSettle();
      expect(assistants.currentAssistant!.gradientBackgroundOffsetY, -0.4);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );
}
