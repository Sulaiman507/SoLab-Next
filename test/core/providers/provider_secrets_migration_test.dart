import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/business_settings_router.dart';
import 'package:solab/core/models/backup.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// M4 回归：旧版明文密钥在启动时搬进 secure storage，内存里照常可用，
/// prefs / SQLite 里只剩脱敏配置；重启后仍能从 secure storage 恢复。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late BusinessRepository repository;
  late InMemorySecretsBackend backend;
  late ProviderSecretsStore store;

  Map<String, Object?> legacySeed() => {
    'provider_configs_v1': jsonEncode({
      'OpenAI': {
        'id': 'OpenAI',
        'enabled': true,
        'name': 'OpenAI',
        'apiKey': 'sk-live-openai-123',
        'baseUrl': 'https://api.openai.com/v1',
        'serviceAccountJson': '{"private_key":"sa-live"}',
        'proxyEnabled': true,
        'proxyType': 'http',
        'proxyHost': 'proxy.example',
        'proxyPort': '8080',
        'proxyUsername': 'proxy-user',
        'proxyPassword': 'proxy-pass-live',
        'apiKeys': [
          {
            'id': 'key_1',
            'key': 'sk-multi-1',
            'name': 'k1',
            'isEnabled': true,
            'priority': 1,
            'usage': {
              'totalRequests': 0,
              'successfulRequests': 0,
              'failedRequests': 0,
              'consecutiveFailures': 0,
            },
            'status': 'active',
            'createdAt': 1,
            'updatedAt': 1,
          },
          {
            'id': 'key_2',
            'key': 'sk-multi-2',
            'name': 'k2',
            'isEnabled': true,
            'priority': 2,
            'usage': {
              'totalRequests': 0,
              'successfulRequests': 0,
              'failedRequests': 0,
              'consecutiveFailures': 0,
            },
            'status': 'active',
            'createdAt': 1,
            'updatedAt': 1,
          },
        ],
        'oauthProvider': 'chatgpt',
        'oauthCredentials': {
          'accessToken': 'at-live',
          'refreshToken': 'rt-live',
          'expiresAt': '2030-01-01T00:00:00.000Z',
          'sessionId': 'sess-1',
        },
        'models': ['gpt-4o'],
      },
      'SoLabIN': {
        'id': 'SoLabIN',
        'enabled': true,
        'name': 'SoLabIN',
        'apiKey': 'kelivo',
        'baseUrl': 'https://text.pollinations.ai/openai',
      },
      'DeepSeek': {
        'id': 'DeepSeek',
        'enabled': true,
        'name': 'DeepSeek',
        'apiKey': 'sk-deepseek-live',
        'baseUrl': 'https://api.deepseek.com/v1',
      },
    }),
    'mcp_server_token_v2': 'tok-live-mcp-0123456789abcdef',
    'global_proxy_password_v1': 'proxy-pass-live',
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
    await repository.replaceSnapshot(
      BusinessSettingsRouter.normalizeAndRoute(legacySeed()),
    );
    backend = InMemorySecretsBackend();
    store = ProviderSecretsStore(backend: backend);
  });

  tearDown(() async {
    await database.close();
  });

  Future<SettingsProvider> loadSettings() async {
    final settings = SettingsProvider(
      BusinessPreferences(repository),
      secretsStore: store,
    );
    await settings.loaded;
    return settings;
  }

  Future<String?> storedPreference(String key) async {
    final fresh = BusinessPreferences(repository);
    await fresh.load();
    return fresh.getString(key);
  }

  Future<Map<String, dynamic>> storedProviderConfigs() async {
    final raw = await storedPreference('provider_configs_v1');
    expect(raw, isNotNull);
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  test('legacy plaintext secrets migrate to secure storage and keep working',
      () async {
    final settings = await loadSettings();

    // 内存里照常可用：密钥没丢，不用重填。
    final openAi = settings.getProviderConfig('OpenAI');
    expect(openAi.apiKey, 'sk-live-openai-123');
    expect(openAi.serviceAccountJson, '{"private_key":"sa-live"}');
    expect(openAi.proxyPassword, 'proxy-pass-live');
    expect(openAi.apiKeys, hasLength(2));
    expect(openAi.apiKeys![0].key, 'sk-multi-1');
    expect(openAi.apiKeys![1].key, 'sk-multi-2');
    expect(openAi.oauthCredentials?.accessToken, 'at-live');
    expect(openAi.oauthCredentials?.refreshToken, 'rt-live');
    expect(settings.mcpServerToken, 'tok-live-mcp-0123456789abcdef');
    expect(settings.globalProxyPassword, 'proxy-pass-live');

    // 密钥进了 secure storage。
    final stored = await store.readProviderSecrets('OpenAI');
    expect(stored.apiKey, 'sk-live-openai-123');
    expect(stored.serviceAccountJson, '{"private_key":"sa-live"}');
    expect(stored.proxyPassword, 'proxy-pass-live');
    expect(
      jsonDecode(stored.apiKeysJson!) as Map<String, dynamic>,
      {'key_1': 'sk-multi-1', 'key_2': 'sk-multi-2'},
    );
    expect(stored.oauthJson, contains('rt-live'));
    expect(await store.readMcpToken(), 'tok-live-mcp-0123456789abcdef');
    expect(await store.readGlobalProxyPassword(), 'proxy-pass-live');

    // prefs / SQLite 里只剩脱敏配置。
    final persisted = await storedProviderConfigs();
    final persistedOpenAi = persisted['OpenAI'] as Map<String, dynamic>;
    expect(persistedOpenAi, isNot(contains('apiKey')));
    expect(persistedOpenAi, isNot(contains('serviceAccountJson')));
    expect(persistedOpenAi, isNot(contains('proxyPassword')));
    expect(persistedOpenAi, isNot(contains('oauthCredentials')));
    final persistedKeys = persistedOpenAi['apiKeys'] as List;
    expect((persistedKeys[0] as Map), isNot(contains('key')));
    expect((persistedKeys[1] as Map), isNot(contains('key')));
    expect(await storedPreference('mcp_server_token_v2'), isNull);
    expect(await storedPreference('global_proxy_password_v1'), isNull);

    // SoLabIN 的公开演示 key 不是密钥：不进 secure storage，内存里照常是它。
    expect(settings.getProviderConfig('SoLabIN').apiKey, 'kelivo');
    expect((await store.readProviderSecrets('SoLabIN')).isEmpty, isTrue);
  });

  test('restart restores secrets from secure storage, not plaintext prefs',
      () async {
    final first = await loadSettings();
    expect(first.getProviderConfig('OpenAI').apiKey, 'sk-live-openai-123');

    // 模拟重启：新实例 + 新 prefs 视图，secure storage（backend）同一个。
    final restarted = await loadSettings();
    expect(restarted.getProviderConfig('OpenAI').apiKey, 'sk-live-openai-123');
    expect(
      restarted.getProviderConfig('OpenAI').apiKeys![0].key,
      'sk-multi-1',
    );
    expect(
      restarted.getProviderConfig('OpenAI').oauthCredentials?.refreshToken,
      'rt-live',
    );
    expect(restarted.mcpServerToken, 'tok-live-mcp-0123456789abcdef');
    expect(restarted.globalProxyPassword, 'proxy-pass-live');
    expect(restarted.getProviderConfig('SoLabIN').apiKey, 'kelivo');
  });

  test('setProviderConfig writes the new key to secure storage, not prefs',
      () async {
    final settings = await loadSettings();
    final updated = settings
        .getProviderConfig('OpenAI')
        .copyWith(apiKey: 'sk-rotated-999');
    await settings.setProviderConfig('OpenAI', updated);

    expect(settings.getProviderConfig('OpenAI').apiKey, 'sk-rotated-999');
    expect(
      (await store.readProviderSecrets('OpenAI')).apiKey,
      'sk-rotated-999',
    );
    final persistedOpenAi =
        (await storedProviderConfigs())['OpenAI'] as Map<String, dynamic>;
    expect(persistedOpenAi, isNot(contains('apiKey')));
    expect(
      jsonEncode(await storedProviderConfigs()),
      isNot(contains('sk-rotated-999')),
    );
  });

  test('clearing a key in an explicit save deletes it from secure storage',
      () async {
    final settings = await loadSettings();
    final cleared = settings
        .getProviderConfig('OpenAI')
        .copyWith(apiKey: '');
    await settings.setProviderConfig('OpenAI', cleared);

    expect(settings.getProviderConfig('OpenAI').apiKey, '');
    expect(
      (await store.readProviderSecrets('OpenAI')).apiKey,
      isEmpty,
    );
  });

  test('removing a provider deletes its secrets', () async {
    final settings = await loadSettings();
    expect(
      (await store.readProviderSecrets('DeepSeek')).apiKey,
      'sk-deepseek-live',
    );
    await settings.removeProviderConfig('DeepSeek');

    expect(settings.providerConfigs.containsKey('DeepSeek'), isFalse);
    expect(
      (await store.readProviderSecrets('DeepSeek')).isEmpty,
      isTrue,
    );
  });

  test('MCP token lifecycle stays in secure storage', () async {
    final settings = await loadSettings();
    expect(settings.mcpServerToken, 'tok-live-mcp-0123456789abcdef');

    await settings.regenerateMcpServerToken();
    final fresh = settings.mcpServerToken;
    expect(fresh, isNot('tok-live-mcp-0123456789abcdef'));
    expect(fresh.length, 32);
    expect(await store.readMcpToken(), fresh);
    expect(await storedPreference('mcp_server_token_v2'), isNull);

    await settings.setMcpServerAuthEnabled(false);
    expect(settings.mcpServerToken, isEmpty);
    expect(await store.readMcpToken(), isEmpty);
    expect(settings.mcpServerAuthEnabled, isFalse);

    await settings.setMcpServerAuthEnabled(true);
    expect(settings.mcpServerToken.length, 32);
    expect(await store.readMcpToken(), settings.mcpServerToken);
  });

  test('global proxy password writes go to secure storage', () async {
    final settings = await loadSettings();
    await settings.setGlobalProxyPassword('new-proxy-pw');
    expect(settings.globalProxyPassword, 'new-proxy-pw');
    expect(await store.readGlobalProxyPassword(), 'new-proxy-pw');
    expect(await storedPreference('global_proxy_password_v1'), isNull);

    await settings.setGlobalProxyPassword('');
    expect(await store.readGlobalProxyPassword(), isEmpty);
  });

  test(
    'A-M1: legacy WebDAV/S3 plaintext secrets migrate to secure storage',
    () async {
      await repository.replaceSnapshot(
        BusinessSettingsRouter.normalizeAndRoute({
          'webdav_config_v1': jsonEncode({
            'url': 'https://dav.example.com',
            'username': 'alice',
            'password': 'webdav-live-password',
            'path': 'solab_backups',
          }),
          's3_config_v1': jsonEncode({
            'endpoint': 'https://s3.example.com',
            'bucket': 'backups',
            'accessKeyId': 'AKIAEXAMPLE',
            'secretAccessKey': 's3-live-secret-key',
            'sessionToken': 's3-live-session-token',
          }),
        }),
      );

      final settings = await loadSettings();
      // In memory the configs keep working without re-entering secrets.
      expect(settings.webDavConfig.url, 'https://dav.example.com');
      expect(settings.webDavConfig.password, 'webdav-live-password');
      expect(settings.s3Config.bucket, 'backups');
      expect(settings.s3Config.secretAccessKey, 's3-live-secret-key');
      expect(settings.s3Config.sessionToken, 's3-live-session-token');

      // Secrets are in secure storage...
      expect(await store.readWebDavPassword(), 'webdav-live-password');
      expect(await store.readS3SecretAccessKey(), 's3-live-secret-key');
      expect(await store.readS3SessionToken(), 's3-live-session-token');

      // ...and scrubbed from the stored prefs configs.
      final storedWebdav = await storedPreference('webdav_config_v1');
      expect(storedWebdav, isNot(contains('webdav-live-password')));
      expect(jsonDecode(storedWebdav!), isNot(contains('password')));
      final storedS3 = await storedPreference('s3_config_v1');
      expect(storedS3, isNot(contains('s3-live-secret-key')));
      expect(storedS3, isNot(contains('s3-live-session-token')));

      // Restart restores from secure storage.
      final restarted = await loadSettings();
      expect(restarted.webDavConfig.password, 'webdav-live-password');
      expect(restarted.s3Config.secretAccessKey, 's3-live-secret-key');

      // Saving a new config never writes the secret back to prefs, and
      // clearing it deletes the secure-storage slot.
      await restarted.setWebDavConfig(
        const WebDavConfig(url: 'https://dav2.example.com', password: 'new-pw'),
      );
      expect(await store.readWebDavPassword(), 'new-pw');
      expect(
        await storedPreference('webdav_config_v1'),
        isNot(contains('new-pw')),
      );
      await restarted.setS3Config(
        const S3Config(bucket: 'b2', secretAccessKey: 'new-secret'),
      );
      expect(await store.readS3SecretAccessKey(), 'new-secret');
      expect(await store.readS3SessionToken(), '');
      expect(
        await storedPreference('s3_config_v1'),
        isNot(contains('new-secret')),
      );
    },
  );
}
