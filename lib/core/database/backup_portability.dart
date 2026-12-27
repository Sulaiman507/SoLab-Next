import 'dart:convert';

import '../services/secrets/provider_secrets_store.dart';
import 'app_database.dart';
import 'business_data.dart';
import 'business_repository.dart';

/// Device state stays in SQLite at runtime, but must not travel in a backup.
final class BackupPortability {
  BackupPortability._();

  static const devicePreferenceKeys = {
    'desktop_scheduled_tasks_v1',
    'scheduled_task_results_v1',
    'environment_state_v1',
    'environment_disk_usage_v1',
    'environment_rootfs_selection_v1',
    'environment_proot_options_v1',
    'environment_variables_v1',
  };

  static bool _isLinked(BusinessEntityValue row) =>
      (jsonDecode(row.payload) as Map)['kind'] == 'linked';

  static BusinessSnapshot portable(BusinessSnapshot source) {
    final workspaces = source.entities[BusinessEntityKind.workspace]!;
    final linkedIds = {for (final row in workspaces.where(_isLinked)) row.id};
    final entities = {...source.entities};
    entities[BusinessEntityKind.workspace] = [
      for (final row in workspaces)
        if (!_isLinked(row))
          row.copyWith(
            payload: jsonEncode(
              Map<String, dynamic>.from(jsonDecode(row.payload) as Map)
                ..remove('hostPath')
                ..remove('lastUsedAt'),
            ),
          ),
    ];
    entities[BusinessEntityKind.assistant] = [
      for (final row in source.entities[BusinessEntityKind.assistant]!)
        _withoutLinkedDefault(row, linkedIds),
    ];
    // 备份不带密钥：厂家配置里的 apiKey / serviceAccountJson / 代理密码 /
    // OAuth 凭据只活在 secure storage 里，导出时整段删掉（恢复后需重填）。
    entities[BusinessEntityKind.provider] = [
      for (final row in source.entities[BusinessEntityKind.provider]!)
        row.copyWith(
          payload: jsonEncode(
            ProviderSecretsStore.scrubProviderConfigJson(
              jsonDecode(row.payload) as Map<String, dynamic>,
            ),
          ),
        ),
    ];
    // TTS 服务配置同样含 apiKey，导出时只清密钥字段，保留服务本身。
    entities[BusinessEntityKind.ttsService] = [
      for (final row in source.entities[BusinessEntityKind.ttsService]!)
        row.copyWith(
          payload: jsonEncode(
            Map<String, dynamic>.from(
              jsonDecode(row.payload) as Map<String, dynamic>,
            )..remove('apiKey'),
          ),
        ),
    ];
    // 搜索服务（审计 F3）：tavily/exa 等行的 apiKey 与轮换池 apiKeys
    // 也是可计费密钥，导出时剥掉；服务本身保留，恢复后重新填 key 即可
    //（恢复校验不再要求 apiKey 必填，见 business_settings_router）。
    entities[BusinessEntityKind.searchService] = [
      for (final row in source.entities[BusinessEntityKind.searchService]!)
        row.copyWith(
          payload: jsonEncode(
            Map<String, dynamic>.from(
                jsonDecode(row.payload) as Map<String, dynamic>,
              )
              ..remove('apiKey')
              ..remove('apiKeys'),
          ),
        ),
    ];
    // 远程 MCP 服务器（审计 F3）：headers 里常带 Authorization，oauth /
    // oauthClient 里是 token 与注册凭据——导出时剥掉；服务器本身保留，恢复
    // 后重新连接/授权即可。注意：stdio 服务器的 env 也可能带密钥，但不在
    // F3 范围内（记作后续事项）。
    entities[BusinessEntityKind.mcpServer] = [
      for (final row in source.entities[BusinessEntityKind.mcpServer]!)
        row.copyWith(
          payload: jsonEncode(
            Map<String, dynamic>.from(
                jsonDecode(row.payload) as Map<String, dynamic>,
              )
              ..remove('headers')
              ..remove('oauth')
              ..remove('oauthClient'),
          ),
        ),
    ];
    // 备份断言（审计 B-M4/F3）：脱敏结果必须可验证——只要一行脱敏后仍带
    // 密钥，导出/恢复必须大声失败而不是悄悄把密钥写进备份。以后给厂家配置
    // 加新密钥字段却忘了更新 scrub 时，这就是第一道防线。
    for (final row in entities[BusinessEntityKind.provider]!) {
      final json = jsonDecode(row.payload) as Map<String, dynamic>;
      if (ProviderSecretsStore.providerConfigJsonHasSecrets(json)) {
        throw StateError(
          'Backup would leak provider secrets (provider ${json['id']}); refusing to export',
        );
      }
    }
    for (final row in entities[BusinessEntityKind.searchService]!) {
      final json = jsonDecode(row.payload) as Map<String, dynamic>;
      if (json.containsKey('apiKey') || json.containsKey('apiKeys')) {
        throw StateError(
          'Backup would leak search-service keys (service ${json['id']}); refusing to export',
        );
      }
    }
    for (final row in entities[BusinessEntityKind.mcpServer]!) {
      final json = jsonDecode(row.payload) as Map<String, dynamic>;
      if (json.containsKey('headers') ||
          json.containsKey('oauth') ||
          json.containsKey('oauthClient')) {
        throw StateError(
          'Backup would leak MCP credentials (server ${json['id']}); refusing to export',
        );
      }
    }
    final preferences = {...source.preferences}
      ..removeWhere((key, _) => devicePreferenceKeys.contains(key))
      // 设备级密钥不随备份走：MCP token 可重新生成，代理密码重填。
      ..removeWhere(
        (key, _) => ProviderSecretsStore.secretPreferenceKeys.contains(key),
      );
    _scrubServiceListPreference(preferences, 'asr_services_v1');
    // A-M1 remainder: WebDAV password and S3 secretAccessKey/sessionToken
    // are live credentials; the config travels, the secrets do not (they
    // live in secure storage on the device, re-entered after restore).
    _scrubConfigPreference(preferences, 'webdav_config_v1', const {'password'});
    _scrubConfigPreference(preferences, 's3_config_v1', const {
      'secretAccessKey',
      'sessionToken',
    });
    // Refusing assertion, same pattern as provider/search/MCP above: if a
    // secret field somehow survives scrubbing, fail the export loudly
    // instead of writing the credential into the backup file.
    for (final (key, fields) in const [
      ('webdav_config_v1', {'password'}),
      ('s3_config_v1', {'secretAccessKey', 'sessionToken'}),
    ]) {
      final raw = preferences[key];
      if (raw == null) continue;
      final decoded = raw is String ? jsonDecode(raw) : null;
      if (decoded is Map && fields.any(decoded.containsKey)) {
        throw StateError(
          'Backup would leak backup-target credentials ($key); refusing to export',
        );
      }
    }
    return BusinessSnapshot(entities: entities, preferences: preferences);
  }

  /// 把一个服务列表偏好（JSON 数组字符串）里每条的 `apiKey` 清掉。
  static void _scrubServiceListPreference(
    Map<String, Object> preferences,
    String key,
  ) {
    final raw = preferences[key];
    if (raw is! String || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final services = <Map<String, dynamic>>[];
      var changed = false;
      for (final entry in decoded) {
        if (entry is Map) {
          services.add(Map<String, dynamic>.from(entry));
          changed = true;
        }
      }
      // 只有全是 Map 的标准列表才重写；混杂的旧数据保持原样，不拦导出。
      if (changed && services.length == decoded.length) {
        preferences[key] = jsonEncode(
          ProviderSecretsStore.scrubServiceListApiKeys(services),
        );
      }
    } catch (_) {
      // 解不出的旧数据不拦导出；asr_services 本身不是密钥载体主键。
    }
  }

  /// Strips secret fields from a JSON-object config preference, keeping the
  /// rest of the config (URL/bucket/region/...). A value that does not
  /// decode to a JSON object is dropped entirely: it cannot be proven
  /// secret-free, and a malformed config must neither leak nor break the
  /// whole export (A-M1).
  static void _scrubConfigPreference(
    Map<String, Object> preferences,
    String key,
    Set<String> secretFields,
  ) {
    final raw = preferences[key];
    if (raw == null) return;
    if (raw is! String || raw.isEmpty) {
      preferences.remove(key);
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        preferences.remove(key);
        return;
      }
      final config = Map<String, dynamic>.from(decoded);
      var changed = false;
      for (final field in secretFields) {
        if (config.remove(field) != null) changed = true;
      }
      if (changed) preferences[key] = jsonEncode(config);
    } catch (_) {
      preferences.remove(key);
    }
  }

  static BusinessEntityValue _withoutLinkedDefault(
    BusinessEntityValue row,
    Set<String> linkedIds,
  ) {
    final payload = Map<String, dynamic>.from(jsonDecode(row.payload) as Map);
    if (!linkedIds.contains(payload['defaultWorkspaceId'])) return row;
    payload.remove('defaultWorkspaceId');
    return row.copyWith(payload: jsonEncode(payload));
  }

  /// Preserve the target's environment and linked folders during overwrite.
  static BusinessSnapshot preserveDeviceState(
    BusinessSnapshot incoming,
    BusinessSnapshot local,
  ) {
    final linked = local.entities[BusinessEntityKind.workspace]!
        .where(_isLinked)
        .toList();
    final linkedIds = {for (final row in linked) row.id};
    return BusinessSnapshot(
      entities: {
        ...incoming.entities,
        BusinessEntityKind.workspace: [
          ...linked,
          for (final row in incoming.entities[BusinessEntityKind.workspace]!)
            if (!linkedIds.contains(row.id)) row,
        ],
      },
      preferences: {
        ...incoming.preferences,
        for (final key in devicePreferenceKeys)
          if (local.preferences.containsKey(key)) key: local.preferences[key]!,
      },
    );
  }

  /// Only call on a temporary database, never the live database. This also
  /// handles old backups whose raw SQLite payload still has device-only rows.
  static Future<void> sanitizeDatabase(AppDatabase database) async {
    // Erase removed payloads from SQLite cells as well as its logical rows.
    await database.customStatement('PRAGMA secure_delete = ON;');
    await database.transaction(() async {
      await BusinessRepository(database).transformSnapshot(portable);
      await database.customStatement(
        "DELETE FROM extension_entity_rows WHERE kind = 'externalMounts';",
      );
      // Chat history remains readable, but imported chats cannot inherit a
      // directory grant or silently authorize shell execution on this device.
      await database.customStatement('''
        UPDATE conversation_rows SET extras_json = CASE
          WHEN json_extract(extras_json, '\$."workspace.id"') IS NOT NULL
            AND NOT EXISTS (
              SELECT 1 FROM extension_entity_rows
              WHERE kind = 'workspace'
                AND id = json_extract(extras_json, '\$."workspace.id"')
            )
          THEN json_remove(extras_json, '\$."workspace.id"',
            '\$."workspace.cwd"', '\$."workspace.tools_used"',
            '\$."workspace.allowAll"')
          ELSE json_remove(extras_json, '\$."workspace.allowAll"')
        END
        WHERE json_valid(extras_json)
          AND (json_type(extras_json, '\$."workspace.id"') IS NOT NULL
            OR json_type(extras_json, '\$."workspace.allowAll"') IS NOT NULL);
      ''');
    });
  }
}
