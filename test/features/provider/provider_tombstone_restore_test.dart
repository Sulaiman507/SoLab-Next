import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/provider/widgets/restore_deleted_providers_sheet.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  test('删除内置厂家留下墓碑；恢复后墓碑消失、配置与顺序表回归', () async {
    final harness = await createBusinessTestHarness(initial: const {});
    final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await settings.loaded;

    const key = 'DeepSeek';
    settings.ensureProviderConfig(key, defaultName: key);
    expect(settings.isProviderDeleted(key), isFalse);

    await settings.removeProviderConfig(key);
    expect(settings.isProviderDeleted(key), isTrue, reason: '删除内置厂家必须留下墓碑');
    expect(settings.deletedBuiltInProviderKeys, contains(key));
    expect(settings.providerConfigs.containsKey(key), isFalse);
    expect(
      harness.preferences.getStringList('deleted_builtin_providers_v1'),
      contains(key),
      reason: '墓碑要真的落盘，否则重启后内置厂家又冒出来',
    );

    await settings.restoreBuiltInProvider(key);
    expect(
      settings.isProviderDeleted(key),
      isFalse,
      reason: '恢复必须清掉墓碑，否则目录依旧隐藏这个内置厂家（单向门）',
    );
    expect(settings.deletedBuiltInProviderKeys, isNot(contains(key)));
    expect(
      settings.providerConfigs.containsKey(key),
      isTrue,
      reason: '恢复要重新播种默认配置，目录条目才是可用的',
    );
    expect(settings.providersOrder, contains(key));
    final tombstone =
        harness.preferences.getStringList('deleted_builtin_providers_v1') ??
        const <String>[];
    expect(tombstone, isNot(contains(key)), reason: '清墓碑同样要落盘');
  });

  test('恢复只作用于内置厂家：自定义厂家不受影响', () async {
    final harness = await createBusinessTestHarness(initial: const {});
    final settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await settings.loaded;

    const key = '我的自定义厂家';
    settings.ensureProviderConfig(key, defaultName: key);
    await settings.restoreBuiltInProvider(key);

    expect(settings.providerConfigs.containsKey(key), isTrue);
    expect(settings.deletedBuiltInProviderKeys, isEmpty);
  });

  testWidgets('恢复面板列出被删除的内置厂家并回传选择', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await showRestoreDeletedProvidersSheet(
                    context,
                    items: const [
                      (key: 'DeepSeek', name: 'DeepSeek'),
                      (key: 'Gemini', name: 'Gemini'),
                    ],
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('restore-provider-DeepSeek')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('restore-provider-Gemini')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('restore-provider-DeepSeek')),
        matching: find.byType(TextButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(picked, 'DeepSeek');
  });
}
