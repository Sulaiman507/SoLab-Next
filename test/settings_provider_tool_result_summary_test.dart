import "support/business_test_harness.dart";
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider tool result summary toggle', () {
    test('defaults to enabled (用户 2026-10-04：默认关等于没有反馈)', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.showToolResultSummary, isTrue);
    });

    test('loads persisted value (including an explicit opt-out)', () async {
      final harness = await createBusinessTestHarness(
        initial: {'display_show_tool_result_summary_v1': false},
      );
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.showToolResultSummary, isFalse);
    });

    test('persists mode changes to preferences', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      // 默认已是 true，所以先关掉再开回来（两次都要落盘）。
      await settings.setShowToolResultSummary(false);

      expect(settings.showToolResultSummary, isFalse);
      final prefs = harness.preferences;
      expect(prefs.getBool('display_show_tool_result_summary_v1'), isFalse);

      await settings.setShowToolResultSummary(true);
      expect(settings.showToolResultSummary, isTrue);
      expect(prefs.getBool('display_show_tool_result_summary_v1'), isTrue);
    });
  });
}
