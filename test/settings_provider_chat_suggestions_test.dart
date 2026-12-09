import "support/business_test_harness.dart";
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider chat suggestions', () {
    test('defaults suggestion model to disabled', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.suggestionModelProvider, isNull);
      expect(settings.suggestionModelId, isNull);
      expect(settings.suggestionModelKey, isNull);
      expect(
        settings.suggestionPrompt,
        SettingsProvider.defaultSuggestionPrompt,
      );
    });

    test('persists selected suggestion model and prompt', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      await settings.setSuggestionModel('OpenAI', 'gpt-test');
      await settings.setSuggestionPrompt('Custom {content} {locale}');

      expect(settings.suggestionModelProvider, 'OpenAI');
      expect(settings.suggestionModelId, 'gpt-test');
      expect(settings.suggestionModelKey, 'OpenAI::gpt-test');
      expect(settings.suggestionPrompt, 'Custom {content} {locale}');

      final prefs = harness.preferences;
      expect(prefs.getString('suggestion_model_v1'), 'OpenAI::gpt-test');
      expect(
        prefs.getString('suggestion_prompt_v1'),
        'Custom {content} {locale}',
      );
    });

    test('defaults suggestion tap to auto-send', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.insertSuggestionOnTapOnly, isFalse);
    });

    test('loads and persists insert-only suggestion tap mode', () async {
      final harness = await createBusinessTestHarness(
        initial: {'suggestion_insert_on_tap_only_v1': true},
      );
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.insertSuggestionOnTapOnly, isTrue);

      await settings.setInsertSuggestionOnTapOnly(false);

      expect(settings.insertSuggestionOnTapOnly, isFalse);
      final prefs = harness.preferences;
      expect(prefs.getBool('suggestion_insert_on_tap_only_v1'), isFalse);
    });

    test(
      'clears suggestion model when provider selection is cleared',
      () async {
        final harness = await createBusinessTestHarness(
          initial: {'suggestion_model_v1': 'OpenAI::gpt-test'},
        );
        final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

        await settings.loaded;
        await settings.clearSelectionsForProvider('OpenAI');

        expect(settings.suggestionModelProvider, isNull);
        expect(settings.suggestionModelId, isNull);
        final prefs = harness.preferences;
        expect(prefs.getString('suggestion_model_v1'), isNull);
      },
    );

    test('selecting a suggestion model enables generation right away', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      expect(settings.isSuggestionGenerationEnabled, isFalse);

      await settings.setSuggestionModel('OpenAI', 'gpt-test');

      expect(settings.isSuggestionGenerationEnabled, isTrue);
      expect(
        harness.preferences.getBool('suggestion_generation_enabled_v1'),
        isTrue,
      );
    });

    test('resetting the suggestion model keeps generation in follow-chat mode', () async {
      // Product semantics (settings_provider.dart): a null suggestion model
      // follows the current chat when the feature is enabled, so
      // resetSuggestionModel clears the explicit model AND enables
      // generation; disableSuggestionGeneration is the separate opt-out.
      final harness = await createBusinessTestHarness(
        initial: {'suggestion_model_v1': 'OpenAI::gpt-test'},
      );
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;
      expect(settings.isSuggestionGenerationEnabled, isTrue);

      await settings.resetSuggestionModel();

      expect(settings.suggestionModelId, isNull);
      expect(settings.isSuggestionGenerationEnabled, isTrue);
      expect(harness.preferences.getString('suggestion_model_v1'), isNull);
      expect(
        harness.preferences.getBool('suggestion_generation_enabled_v1'),
        isTrue,
      );

      await settings.disableSuggestionGeneration();

      expect(settings.isSuggestionGenerationEnabled, isFalse);
      expect(
        harness.preferences.getBool('suggestion_generation_enabled_v1'),
        isFalse,
      );
    });

    test('an explicit opt-out survives an already configured model', () async {
      final harness = await createBusinessTestHarness(
        initial: {
          'suggestion_model_v1': 'OpenAI::gpt-test',
          'suggestion_generation_enabled_v1': false,
        },
      );
      final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));

      await settings.loaded;

      expect(settings.isSuggestionGenerationEnabled, isFalse);
    });
  });
}
