import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/business_settings_router.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';
import 'package:solab/theme/palettes.dart';
import 'package:solab/theme/system_ui_mode.dart';

/// Stage 7 batch 2: S-1 desktop search wiring, S-2 dark green + gold
/// identity default with dynamic color off by default, S-3 immersive
/// full-screen default-on with a persisted escape-hatch toggle.
/// Palette text contrast itself is enforced for every palette by
/// palettes_contrast_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late BusinessRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await database.close();
  });

  SettingsProvider makeSettings() => SettingsProvider(
    BusinessPreferences(repository),
    secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()),
  );

  test('fresh settings: identity palette, dynamic off, immersive on', () async {
    final settings = makeSettings();
    await settings.loaded;

    expect(settings.themePaletteId, ThemePalettes.defaultId);
    expect(settings.useDynamicColor, isFalse);
    expect(settings.immersiveMode, isTrue);
  });

  test('saved choices are preserved, not force-migrated', () async {
    await repository.replaceSnapshot(
      BusinessSettingsRouter.normalizeAndRoute({
        'theme_palette_v1': 'blue',
        'use_dynamic_color_v1': true,
        SettingsProvider.immersiveModeKey: false,
      }),
    );
    final settings = makeSettings();
    await settings.loaded;

    expect(settings.themePaletteId, 'blue');
    expect(settings.useDynamicColor, isTrue);
    expect(settings.immersiveMode, isFalse);
  });

  test('default palette is deep green with gold accents', () {
    final light = ThemePalettes.defaultPalette.light;
    final dark = ThemePalettes.defaultPalette.dark;

    // Deep green primary (green channel dominant, dark).
    expect(light.primary, const Color(0xFF0B4F36));
    expect(light.primary.g, greaterThan(light.primary.r));
    expect(light.primary.g, greaterThan(light.primary.b));
    // Gold secondary in both brightnesses (red >= green >> blue).
    for (final scheme in [light, dark]) {
      expect(scheme.secondary.r, greaterThan(scheme.secondary.b));
      expect(scheme.secondary.g, greaterThan(scheme.secondary.b));
    }
    expect(dark.secondary, const Color(0xFFE3C878));
    expect(ThemePalettes.byId('default'), ThemePalettes.defaultPalette);
  });

  test('immersive mapping: on = immersiveSticky, off = edgeToEdge', () {
    expect(systemUiModeForImmersive(true), SystemUiMode.immersiveSticky);
    expect(systemUiModeForImmersive(false), SystemUiMode.edgeToEdge);
  });

  test('setImmersiveMode applies the mode and persists it', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });

    final settings = makeSettings();
    await settings.loaded;
    await settings.setImmersiveMode(false);

    expect(settings.immersiveMode, isFalse);
    final modeCalls = calls
        .where((c) => c.method == 'SystemChrome.setEnabledSystemUIMode')
        .toList();
    expect(modeCalls, hasLength(1));
    expect(modeCalls.single.arguments, 'SystemUiMode.edgeToEdge');

    // A fresh provider over the same storage sees the saved value.
    final reloaded = makeSettings();
    await reloaded.loaded;
    expect(reloaded.immersiveMode, isFalse);
  });

  test('S-1: desktop layout wires search callbacks directly, no dead bus', () {
    final layout = File(
      'lib/features/home/pages/home_desktop_layout.dart',
    ).readAsStringSync();
    expect(layout, contains('onEnterGlobalSearch: onEnterGlobalSearch'));
    expect(layout, contains('onExitGlobalSearch: onExitGlobalSearch'));
    expect(layout, isNot(contains('ChatActionBus')));

    final homePage = File(
      'lib/features/home/pages/home_page.dart',
    ).readAsStringSync();
    // Mobile and desktop both bind the controller directly.
    expect(
      'enterGlobalSearchMode(preserveQuery: false)'.allMatches(homePage),
      hasLength(2),
    );
    expect(
      File('lib/desktop/hotkeys/chat_action_bus.dart').existsSync(),
      isFalse,
    );
  });
}
