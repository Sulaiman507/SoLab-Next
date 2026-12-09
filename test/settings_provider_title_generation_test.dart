import "support/business_test_harness.dart";
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider title generation', () {
    test('defaults to no title model with generation enabled', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.titleModelProvider, isNull);
      expect(settings.titleModelId, isNull);
      // Title generation is its own toggle, default on, independent of
      // whether a dedicated title model is selected.
      expect(settings.isTitleGenerationEnabled, isTrue);
    });

    test('enables title generation after a model is selected', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      await settings.setTitleModel('OpenAI', 'gpt-4o-mini');

      expect(settings.isTitleGenerationEnabled, isTrue);
      expect(settings.titleModelKey, 'OpenAI::gpt-4o-mini');
    });

    test('clears the title model but keeps generation enabled on reset', () async {
      final harness = await createBusinessTestHarness(
        initial: {'title_model_v1': 'OpenAI::gpt-4o-mini'},
      );
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      expect(settings.isTitleGenerationEnabled, isTrue);

      await settings.resetTitleModel();

      // resetTitleModel() clears the dedicated model and deliberately leaves
      // generation enabled (the toggle is separate from the model choice).
      expect(settings.titleModelProvider, isNull);
      expect(settings.isTitleGenerationEnabled, isTrue);
      expect(harness.preferences.getString('title_model_v1'), isNull);
    });
  });
}
