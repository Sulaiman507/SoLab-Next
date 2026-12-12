import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/backup_portability.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/business_settings_router.dart';
import 'package:solab/core/services/backup/data_sync.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

const _liveApiKey = 'sk-live-openai-123';
const _liveServiceAccount = '{"private_key":"sa-live"}';
const _liveProxyPassword = 'proxy-pass-live';
const _liveMcpToken = 'tok-live-mcp-0123456789abcdef';
const _liveAsrKey = 'sk-live-asr-456';
const _liveTtsKey = 'sk-live-tts-789';
const _liveSearchKey = 'sk-live-search-012';
const _liveSearchExtraKey = 'sk-live-search-extra-1';
const _liveMcpHeader = 'Bearer tok-live-mcp-header-abcdef';
const _liveMcpOauthToken = 'at-mcp-live-0123456789';
const _liveMcpClientSecret = 'cs-mcp-live-0123456789';

Map<String, dynamic> _providerJson() => {
  'id': 'OpenAI',
  'enabled': true,
  'name': 'OpenAI',
  'apiKey': _liveApiKey,
  'baseUrl': 'https://api.openai.com/v1',
  'serviceAccountJson': _liveServiceAccount,
  'proxyEnabled': true,
  'proxyType': 'http',
  'proxyHost': 'proxy.example',
  'proxyPort': '8080',
  'proxyUsername': 'proxy-user',
  'proxyPassword': _liveProxyPassword,
  'apiKeys': [
    {'id': 'key_1', 'key': 'sk-multi-1', 'name': 'k1'},
    {'id': 'key_2', 'key': 'sk-multi-2', 'name': 'k2'},
  ],
  'oauthProvider': 'chatgpt',
  'oauthCredentials': {
    'accessToken': 'at-live',
    'refreshToken': 'rt-live',
    'expiresAt': '2030-01-01T00:00:00.000Z',
    'sessionId': 'sess-1',
  },
  'models': ['gpt-4o'],
};

void main() {
  late AppDatabase database;
  late BusinessRepository repository;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
    await repository.replaceSnapshot(
      BusinessSettingsRouter.normalizeAndRoute({
        'provider_configs_v1': jsonEncode({'OpenAI': _providerJson()}),
        'mcp_server_token_v2': _liveMcpToken,
        'global_proxy_password_v1': _liveProxyPassword,
        'asr_services_v1': jsonEncode([
          {'id': 'asr-1', 'kind': 'openai_realtime', 'apiKey': _liveAsrKey},
        ]),
        'search_services_v1': jsonEncode([
          {
            'id': 'search-1',
            'type': 'tavily',
            'apiKey': _liveSearchKey,
            'apiKeys': [_liveSearchExtraKey],
          },
        ]),
        'mcp_servers_v1': jsonEncode([
          {
            'id': 'mcp-1',
            'name': 'remote',
            'transport': 'sse',
            'enabled': true,
            'url': 'https://mcp.example/sse',
            'headers': {'Authorization': _liveMcpHeader},
            'oauth': {'accessToken': _liveMcpOauthToken},
            'oauthClient': {'clientSecret': _liveMcpClientSecret},
            'tools': [],
          },
        ]),
        'tts_services_v1': jsonEncode([
          {'id': 'tts-1', 'apiKey': _liveTtsKey},
        ]),
      }),
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('scrubProviderConfigJson removes every secret and keeps the rest',
      () async {
    final scrubbed = ProviderSecretsStore.scrubProviderConfigJson(
      _providerJson(),
    );
    expect(
      ProviderSecretsStore.providerConfigJsonHasSecrets(_providerJson()),
      isTrue,
    );
    expect(ProviderSecretsStore.providerConfigJsonHasSecrets(scrubbed), isFalse);
    expect(scrubbed['id'], 'OpenAI');
    expect(scrubbed['name'], 'OpenAI');
    expect(scrubbed['baseUrl'], 'https://api.openai.com/v1');
    expect(scrubbed['proxyHost'], 'proxy.example');
    expect(scrubbed['proxyUsername'], 'proxy-user');
    expect(scrubbed['models'], ['gpt-4o']);
    expect(scrubbed, isNot(contains('apiKey')));
    expect(scrubbed, isNot(contains('serviceAccountJson')));
    expect(scrubbed, isNot(contains('proxyPassword')));
    expect(scrubbed, isNot(contains('oauthCredentials')));
    final apiKeys = scrubbed['apiKeys'] as List;
    expect(apiKeys.length, 2);
    expect((apiKeys[0] as Map)['id'], 'key_1');
    expect((apiKeys[0] as Map), isNot(contains('key')));
    expect((apiKeys[1] as Map)['id'], 'key_2');
    expect((apiKeys[1] as Map), isNot(contains('key')));
  });

  test('portable snapshot carries no live secret anywhere', () async {
    final portable = BackupPortability.portable(
      await repository.readSnapshot(),
    );
    final encoded = jsonEncode({
      'entities': {
        for (final entry in portable.entities.entries)
          entry.key.name: [
            for (final row in entry.value) row.payload,
          ],
      },
      'preferences': portable.preferences,
    });
    for (final secret in [
      _liveApiKey,
      _liveServiceAccount,
      _liveProxyPassword,
      _liveMcpToken,
      _liveAsrKey,
      _liveTtsKey,
      // 审计 F3：搜索 key 与远程 MCP 凭据也剥掉 (backup_portability)。
      _liveSearchKey,
      _liveSearchExtraKey,
      _liveMcpHeader,
      _liveMcpOauthToken,
      _liveMcpClientSecret,
      'sk-multi-1',
      'sk-multi-2',
      'at-live',
      'rt-live',
    ]) {
      expect(encoded, isNot(contains(secret)), reason: 'leaked: $secret');
    }
    // 非密钥字段必须还在：恢复后厂家配置可用，只差重填密钥。
    final providers = portable.entities.values
        .expand((rows) => rows)
        .where((row) => row.id == 'OpenAI');
    expect(providers, hasLength(1));
    final provider =
        jsonDecode(providers.single.payload) as Map<String, dynamic>;
    expect(provider['name'], 'OpenAI');
    expect(provider['baseUrl'], 'https://api.openai.com/v1');
    expect(provider['proxyHost'], 'proxy.example');
    expect(provider['models'], ['gpt-4o']);
    // 审计 F3：搜索服务与远程 MCP 服务器本身保留，只剥掉密钥字段。
    final searchRows = portable.entities.values
        .expand((rows) => rows)
        .where((row) => row.id == 'search-1');
    expect(searchRows, hasLength(1));
    final search = jsonDecode(searchRows.single.payload) as Map<String, dynamic>;
    expect(search['type'], 'tavily');
    expect(search, isNot(contains('apiKey')));
    expect(search, isNot(contains('apiKeys')));
    final mcpRows = portable.entities.values
        .expand((rows) => rows)
        .where((row) => row.id == 'mcp-1');
    expect(mcpRows, hasLength(1));
    final mcp = jsonDecode(mcpRows.single.payload) as Map<String, dynamic>;
    expect(mcp['name'], 'remote');
    expect(mcp['url'], 'https://mcp.example/sse');
    expect(mcp, isNot(contains('headers')));
    expect(mcp, isNot(contains('oauth')));
    expect(mcp, isNot(contains('oauthClient')));
    expect(portable.preferences, isNot(contains('mcp_server_token_v2')));
    expect(portable.preferences, isNot(contains('global_proxy_password_v1')));
  });

  test('scrubbed search service and MCP server rows still validate', () {
    // 审计 F3：脱敏后的行（无 apiKey / 无 headers）必须能通过恢复校验，
    // 否则备份脱敏了却无法恢复。
    expect(
      () => BusinessSettingsRouter.normalizeAndRoute({
        'search_services_v1': jsonEncode([
          {
            'id': 'search-1',
            'type': 'tavily',
            'url': 'https://api.tavily.com/search',
          },
        ]),
        'mcp_servers_v1': jsonEncode([
          {
            'id': 'mcp-1',
            'name': 'remote',
            'transport': 'sse',
            'enabled': true,
            'url': 'https://mcp.example/sse',
            'tools': [],
          },
        ]),
      }),
      returnsNormally,
    );
  });

  test('exported backup settings JSON contains no live key', () async {
    final exported = await DataSync.exportBusinessSettingsFrom(repository);
    for (final secret in [
      _liveApiKey,
      _liveServiceAccount,
      _liveProxyPassword,
      _liveMcpToken,
      _liveAsrKey,
      _liveTtsKey,
      // 审计 F3：搜索 key 与远程 MCP 凭据同样不得出现在导出的 JSON 里。
      _liveSearchKey,
      _liveSearchExtraKey,
      _liveMcpHeader,
      _liveMcpOauthToken,
      _liveMcpClientSecret,
      'sk-multi-1',
      'rt-live',
    ]) {
      expect(
        exported.settingsJson,
        isNot(contains(secret)),
        reason: 'leaked: $secret',
      );
    }
    final settings =
        jsonDecode(exported.settingsJson) as Map<String, dynamic>;
    final providers =
        jsonDecode(settings['provider_configs_v1'] as String)
            as Map<String, dynamic>;
    final openAi = providers['OpenAI'] as Map<String, dynamic>;
    expect(openAi['name'], 'OpenAI');
    expect(openAi, isNot(contains('apiKey')));
    // 恢复该备份仍能通过校验（脱敏后的厂家 JSON 形状合法）。
    BusinessSettingsRouter.normalizeAndRoute(settings);
  });

  test('sanitizeDatabase strips provider secrets from raw SQLite rows',
      () async {
    await BackupPortability.sanitizeDatabase(database);
    final snapshot = await repository.readSnapshot();
    final encoded = jsonEncode({
      for (final entry in snapshot.entities.entries)
        entry.key.name: [for (final row in entry.value) row.payload],
      'preferences': snapshot.preferences,
    });
    for (final secret in [
      _liveApiKey,
      _liveServiceAccount,
      _liveProxyPassword,
      _liveMcpToken,
      'sk-multi-1',
      'rt-live',
    ]) {
      expect(encoded, isNot(contains(secret)), reason: 'leaked: $secret');
    }
  });
}
