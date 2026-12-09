import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/health_data_type.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/assistant/widgets/health_data_settings_view.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/theme/theme_factory.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 健康数据设置视图的行为回归（取自上游 0bca735fd 的测试，2026-09-21 并入）。
///
/// **本仓适配**：`IosSwitch` 在本仓读 `SettingsProvider`（触感/提示音开关），
/// 上游同款控件不读——所以这里比上游多一层 `ChangeNotifierProvider`，
/// 否则点开关会抛 `ProviderNotFoundException`（不是行为差异，是宿主差异）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsProvider settings;

  setUp(() async {
    settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await settings.loaded;
  });
  tearDown(() => settings.dispose());

  Widget wrap(Widget child) => ChangeNotifierProvider.value(
    value: settings,
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildLightTheme(null),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('category pills switch the visible type list', (tester) async {
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: true,
          selectedIds: HealthDataTypeIds.defaultSelected,
          availableIds: HealthDataTypeIds.all,
          onToggleMaster: (_) {},
          onToggleType: (_, _) {},
          onEnableAll: () {},
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('Sleep'), findsNothing);

    await tester.tap(find.byKey(const Key('health_category_rest')));
    await tester.pumpAndSettle();

    expect(find.text('Sleep'), findsOneWidget);
    expect(find.text('Resting'), findsOneWidget);
    expect(find.text('Steps'), findsNothing);
  });

  testWidgets('toggling a type reports the id to the callback', (tester) async {
    final toggled = <(String, bool)>[];
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: true,
          selectedIds: HealthDataTypeIds.defaultSelected,
          availableIds: HealthDataTypeIds.all,
          onToggleMaster: (_) {},
          onToggleType: (id, enabled) => toggled.add((id, enabled)),
          onEnableAll: () {},
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('health_type_steps')));
    await tester.pumpAndSettle();

    expect(toggled, [(HealthDataTypeIds.steps, false)]);
  });

  testWidgets('menstrual flow is off by default and can be selected', (
    tester,
  ) async {
    final toggled = <(String, bool)>[];
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: true,
          selectedIds: HealthDataTypeIds.defaultSelected,
          availableIds: HealthDataTypeIds.all,
          onToggleMaster: (_) {},
          onToggleType: (id, enabled) => toggled.add((id, enabled)),
          onEnableAll: () {},
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final category = find.byKey(const Key('health_category_reproductive'));
    await tester.ensureVisible(category);
    await tester.pumpAndSettle();
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(find.text('Menstrual flow'), findsOneWidget);
    await tester.tap(find.byKey(const Key('health_type_menstrual_flow')));
    expect(toggled, [(HealthDataTypeIds.menstrualFlow, true)]);
  });

  testWidgets('unsupported types are hidden from counts and pills', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: true,
          selectedIds: HealthDataTypeIds.defaultSelected,
          availableIds: HealthDataTypeIds.withoutOsVersionGate,
          onToggleMaster: (_) {},
          onToggleType: (_, _) {},
          onEnableAll: () {},
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('6/17 on'), findsOneWidget);
    expect(find.text('Sunlight'), findsNothing);
  });

  testWidgets('tapping Enable all reports the callback', (tester) async {
    var enabledAll = 0;
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: false,
          selectedIds: HealthDataTypeIds.defaultSelected,
          availableIds: HealthDataTypeIds.all,
          onToggleMaster: (_) {},
          onToggleType: (_, _) {},
          onEnableAll: () => enabledAll++,
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('health_enable_all')));
    await tester.pumpAndSettle();

    expect(enabledAll, 1);
  });

  testWidgets('Enable all is disabled when every available type is on', (
    tester,
  ) async {
    var enabledAll = 0;
    await tester.pumpWidget(
      wrap(
        HealthDataSettingsView(
          masterEnabled: true,
          selectedIds: HealthDataTypeIds.all,
          availableIds: HealthDataTypeIds.all,
          onToggleMaster: (_) {},
          onToggleType: (_, _) {},
          onEnableAll: () => enabledAll++,
          onDisableAll: () {},
          onOpenSystemSettings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('health_enable_all')));
    await tester.pumpAndSettle();

    expect(enabledAll, 0);
  });
}
