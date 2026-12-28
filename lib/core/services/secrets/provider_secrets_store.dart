import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 密钥后端抽象：生产用 flutter_secure_storage，测试用内存实现。
/// 抽象出来是因为 secure storage 是平台通道，单元测试里无法直接用。
abstract class SecretsBackend {
  /// A-m12: false when values live only in process memory. Callers must
  /// not scrub plaintext copies believing secrets are durably stored.
  bool get isDurable => true;

  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// 生产后端：Android 上用 EncryptedSharedPreferences（API 23+）。
///
/// 平台通道缺失时（单元测试、未注册插件的环境）回退到进程内内存存储：
/// 真机上插件一定存在，不会走到这里；回退只是为了让不注入后端也能跑，
/// 密钥在这种环境下本来就只活在进程里。
final class FlutterSecureStorageSecretsBackend implements SecretsBackend {
  FlutterSecureStorageSecretsBackend({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // flutter_secure_storage 10+ encrypts on Android by default
            // (AES-GCM + RSA key wrapping); the old encryptedSharedPreferences
            // flag was removed, so plain AndroidOptions() keeps the same
            // encrypted behavior.
            aOptions: AndroidOptions(),
          );

  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = <String, String>{};
  bool _fallbackActive = false;

  @override
  bool get isDurable => !_fallbackActive;

  // A-m12: no permanent latch. Every operation re-tries the plugin, so a
  // transient registration delay recovers; values written to memory
  // during the outage are migrated to secure storage on first success,
  // and reads check memory first until migrated.
  Future<void> _migrateMemoryFallback() async {
    if (_memoryFallback.isEmpty) return;
    for (final entry in _memoryFallback.entries.toList()) {
      await _storage.write(key: entry.key, value: entry.value);
      _memoryFallback.remove(entry.key);
    }
  }

  Future<T> _withFallback<T>(
    Future<T> Function() run,
    T Function() fallback, {
    String? memoryKey,
  }) async {
    try {
      await _migrateMemoryFallback();
      final result = await run();
      _fallbackActive = false;
      return result;
    } on MissingPluginException {
      _fallbackActive = true;
      return fallback();
    }
  }

  @override
  Future<String?> read(String key) => _withFallback(
    () async => _memoryFallback[key] ?? await _storage.read(key: key),
    () => _memoryFallback[key],
  );

  @override
  Future<void> write(String key, String value) => _withFallback(
    () => _storage.write(key: key, value: value),
    () => _memoryFallback[key] = value,
  );

  @override
  Future<void> delete(String key) => _withFallback(
    () => _storage.delete(key: key),
    () => _memoryFallback.remove(key),
  );
}

/// 仅测试用：内存后端，与平台通道无关。
final class InMemorySecretsBackend implements SecretsBackend {
  final Map<String, String> values = <String, String>{};

  // Explicitly injected backend (tests): scrubbing against it is the
  // caller's intent. Only the unrequested production fallback above is
  // non-durable.
  @override
  bool get isDurable => true;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// 一个厂家名下的全部密钥槽位。空字符串表示「没有密钥」。
final class ProviderSecrets {
  const ProviderSecrets({
    this.apiKey = '',
    this.serviceAccountJson,
    this.proxyPassword,
    this.apiKeysJson,
    this.oauthJson,
  });

  final String apiKey;
  final String? serviceAccountJson;
  final String? proxyPassword;

  /// 多密钥列表的 JSON 编码（每个元素的 `key` 字段即一条密钥）。
  final String? apiKeysJson;

  /// OAuth 凭据的 JSON 编码（含 accessToken / refreshToken）。
  final String? oauthJson;

  bool get isEmpty =>
      apiKey.isEmpty &&
      (serviceAccountJson == null || serviceAccountJson!.isEmpty) &&
      (proxyPassword == null || proxyPassword!.isEmpty) &&
      (apiKeysJson == null || apiKeysJson!.isEmpty) &&
      (oauthJson == null || oauthJson!.isEmpty);
}

/// 密钥在 secure storage 里的键名 + 备份脱敏的纯函数。
///
/// 注意：备份脱敏必须是纯函数（只处理已解码的 JSON），不能依赖
/// SettingsProvider——备份管线（BackupPortability / BusinessSettingsRouter）
/// 在数据库层跑，不能反向依赖 provider 层。
final class ProviderSecretsStore {
  ProviderSecretsStore({SecretsBackend? backend})
    : _backend = backend ?? FlutterSecureStorageSecretsBackend();

  final SecretsBackend _backend;

  /// A-m12: see [SecretsBackend.isDurable].
  bool get isDurable => _backend.isDurable;

  /// MCP 服务端 token 在 secure storage 里的键。
  static const String mcpTokenKey = 'mcp_server_token';

  /// 全局代理密码在 secure storage 里的键。
  static const String globalProxyPasswordKey = 'global_proxy_password';

  /// WebDAV 备份密码在 secure storage 里的键（A-M1：不再明文存 prefs）。
  static const String webDavPasswordKey = 'webdav_password';

  /// S3 secretAccessKey / sessionToken 在 secure storage 里的键（A-M1）。
  static const String s3SecretAccessKeyKey = 's3_secret_access_key';
  static const String s3SessionTokenKey = 's3_session_token';

  /// 备份里必须整键删掉的偏好键（设备级密钥，不随备份走）。
  static const Set<String> secretPreferenceKeys = {
    'mcp_server_token_v2',
    'global_proxy_password_v1',
  };

  static String _slotKey(String providerId, String field) {
    // 厂家 id 由用户输入，不能直接拼进键名（可能含空格/斜杠等）。
    final encoded = base64Url.encode(utf8.encode(providerId));
    return 'provider_secret_${encoded}_$field';
  }

  static String providerSecretKey(String providerId, String field) =>
      _slotKey(providerId, field);

  Future<ProviderSecrets> readProviderSecrets(String providerId) async {
    final apiKey = await _backend.read(_slotKey(providerId, 'apiKey')) ?? '';
    final serviceAccountJson = await _backend.read(
      _slotKey(providerId, 'serviceAccountJson'),
    );
    final proxyPassword = await _backend.read(
      _slotKey(providerId, 'proxyPassword'),
    );
    final apiKeysJson = await _backend.read(_slotKey(providerId, 'apiKeys'));
    final oauthJson = await _backend.read(_slotKey(providerId, 'oauth'));
    return ProviderSecrets(
      apiKey: apiKey,
      serviceAccountJson: serviceAccountJson,
      proxyPassword: proxyPassword,
      apiKeysJson: apiKeysJson,
      oauthJson: oauthJson,
    );
  }

  /// 写回非空密钥；空槽位保持原值不动（不删除）。
  ///
  /// 「清空密钥」必须走 [deleteProviderSecrets] 或 [saveProviderSecrets]
  /// 的 `clearEmpty: true`，由调用方在确认是用户显式保存时才传——
  /// 备份恢复/合并等被动写入绝不能因为新配置里密钥为空就把现存密钥删掉。
  Future<void> saveProviderSecrets(
    String providerId,
    ProviderSecrets secrets, {
    bool clearEmpty = false,
  }) async {
    await _writeSlot(
      _slotKey(providerId, 'apiKey'),
      secrets.apiKey,
      clearEmpty: clearEmpty,
    );
    await _writeSlot(
      _slotKey(providerId, 'serviceAccountJson'),
      secrets.serviceAccountJson,
      clearEmpty: clearEmpty,
    );
    await _writeSlot(
      _slotKey(providerId, 'proxyPassword'),
      secrets.proxyPassword,
      clearEmpty: clearEmpty,
    );
    await _writeSlot(
      _slotKey(providerId, 'apiKeys'),
      secrets.apiKeysJson,
      clearEmpty: clearEmpty,
    );
    await _writeSlot(
      _slotKey(providerId, 'oauth'),
      secrets.oauthJson,
      clearEmpty: clearEmpty,
    );
  }

  Future<void> _writeSlot(
    String key,
    String? value, {
    required bool clearEmpty,
  }) async {
    if (value == null || value.isEmpty) {
      if (clearEmpty) await _backend.delete(key);
      return;
    }
    await _backend.write(key, value);
  }

  /// 厂家被删除时删掉它名下的全部密钥。
  Future<void> deleteProviderSecrets(String providerId) async {
    for (final field in const [
      'apiKey',
      'serviceAccountJson',
      'proxyPassword',
      'apiKeys',
      'oauth',
    ]) {
      await _backend.delete(_slotKey(providerId, field));
    }
  }

  Future<String> readMcpToken() async => await _backend.read(mcpTokenKey) ?? '';

  Future<void> writeMcpToken(String token) async {
    if (token.isEmpty) {
      await _backend.delete(mcpTokenKey);
      return;
    }
    await _backend.write(mcpTokenKey, token);
  }

  Future<String> readGlobalProxyPassword() async =>
      await _backend.read(globalProxyPasswordKey) ?? '';

  Future<void> writeGlobalProxyPassword(String password) async {
    if (password.isEmpty) {
      await _backend.delete(globalProxyPasswordKey);
      return;
    }
    await _backend.write(globalProxyPasswordKey, password);
  }

  Future<String> readWebDavPassword() async =>
      await _backend.read(webDavPasswordKey) ?? '';

  Future<void> writeWebDavPassword(String password) async {
    if (password.isEmpty) {
      await _backend.delete(webDavPasswordKey);
      return;
    }
    await _backend.write(webDavPasswordKey, password);
  }

  Future<String> readS3SecretAccessKey() async =>
      await _backend.read(s3SecretAccessKeyKey) ?? '';

  Future<void> writeS3SecretAccessKey(String secret) async {
    if (secret.isEmpty) {
      await _backend.delete(s3SecretAccessKeyKey);
      return;
    }
    await _backend.write(s3SecretAccessKeyKey, secret);
  }

  Future<String> readS3SessionToken() async =>
      await _backend.read(s3SessionTokenKey) ?? '';

  Future<void> writeS3SessionToken(String token) async {
    if (token.isEmpty) {
      await _backend.delete(s3SessionTokenKey);
      return;
    }
    await _backend.write(s3SessionTokenKey, token);
  }

  // ===== 备份脱敏（纯函数）=====

  /// 一条厂家配置 JSON 里的密钥字段名。
  static const Set<String> providerSecretFields = {
    'apiKey',
    'serviceAccountJson',
    'proxyPassword',
    'oauthCredentials',
  };

  /// 删掉一条厂家配置里的全部密钥，保留其余字段（供备份导出用）。
  /// 多密钥列表保留条目本身，只清空每条的 `key`。
  static Map<String, dynamic> scrubProviderConfigJson(
    Map<String, dynamic> json,
  ) {
    final scrubbed = Map<String, dynamic>.from(json);
    for (final field in providerSecretFields) {
      scrubbed.remove(field);
    }
    final apiKeys = scrubbed['apiKeys'];
    if (apiKeys is List) {
      scrubbed['apiKeys'] = [
        for (final entry in apiKeys)
          if (entry is Map)
            Map<String, dynamic>.from(entry)..remove('key')
          else
            entry,
      ];
    }
    return scrubbed;
  }

  /// 一条厂家配置 JSON 里是否还含任何密钥（备份断言用）。
  static bool providerConfigJsonHasSecrets(Map<String, dynamic> json) {
    for (final field in providerSecretFields) {
      final value = json[field];
      if (value is String && value.isNotEmpty) return true;
      if (value is Map && value.isNotEmpty) return true;
    }
    final apiKeys = json['apiKeys'];
    if (apiKeys is List) {
      for (final entry in apiKeys) {
        if (entry is Map) {
          final key = entry['key'];
          if (key is String && key.isNotEmpty) return true;
        }
      }
    }
    return false;
  }

  /// F12: extract every secret from one imported provider config and
  /// return (scrubbedConfig, secrets). Third-party importers (Chatbox /
  /// Cherry) must stash the secrets in secure storage and commit only
  /// the scrubbed config — otherwise imported live keys sit in plaintext
  /// in SQLite until the next cold-start migration.
  static (Map<String, dynamic>, ProviderSecrets) extractProviderSecrets(
    Map<String, dynamic> json,
  ) {
    String text(String field) {
      final value = json[field];
      return value is String ? value : '';
    }

    final apiKeyMap = <String, String>{};
    final apiKeys = json['apiKeys'];
    if (apiKeys is List) {
      for (final entry in apiKeys) {
        if (entry is Map) {
          final id = entry['id']?.toString() ?? '';
          final key = entry['key']?.toString() ?? '';
          if (id.isNotEmpty && key.isNotEmpty) apiKeyMap[id] = key;
        }
      }
    }
    final oauth = json['oauthCredentials'];
    final secrets = ProviderSecrets(
      apiKey: text('apiKey'),
      serviceAccountJson: text('serviceAccountJson').isEmpty
          ? null
          : text('serviceAccountJson'),
      proxyPassword: text('proxyPassword').isEmpty
          ? null
          : text('proxyPassword'),
      apiKeysJson: apiKeyMap.isEmpty ? null : jsonEncode(apiKeyMap),
      oauthJson: oauth is Map && oauth.isNotEmpty ? jsonEncode(oauth) : null,
    );
    return (scrubProviderConfigJson(json), secrets);
  }

  /// F12: stash imported provider secrets in secure storage and return
  /// the scrubbed provider map that is safe to commit to SQLite.
  /// Existing stored secrets win over empty imported slots
  /// ([saveProviderSecrets] never clears on empty), so a merge import
  /// without keys cannot wipe keys already on device.
  Future<Map<String, Map<String, dynamic>>> stashImportedProviders(
    Map<String, Map<String, dynamic>> providers,
  ) async {
    final scrubbed = <String, Map<String, dynamic>>{};
    for (final entry in providers.entries) {
      final (clean, secrets) = extractProviderSecrets(entry.value);
      if (!secrets.isEmpty) {
        await saveProviderSecrets(entry.key, secrets);
      }
      scrubbed[entry.key] = clean;
    }
    return scrubbed;
  }

  /// 删掉一个服务列表（ASR / TTS / 搜索服务）每条里的 `apiKey`。
  /// 这些服务配置同样含可计费密钥，不能随备份走。
  static List<Map<String, dynamic>> scrubServiceListApiKeys(
    List<Map<String, dynamic>> services,
  ) => [
    for (final service in services)
      Map<String, dynamic>.from(service)..remove('apiKey'),
  ];
}
