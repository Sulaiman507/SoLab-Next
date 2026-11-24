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
    // 注意：搜索服务（searchService）不在此列——恢复校验要求 tavily/exa 等
    // 类型的 apiKey 必填，剥掉会让整份备份无法恢复；那是另一处待修（见报告），
    // 不在这里顺手改校验规则。
    entities[BusinessEntityKind.ttsService] = [
      for (final row in source.entities[BusinessEntityKind.ttsService]!)
        row.copyWith(
          payload: jsonEncode(
            Map<String, dynamic>.from(
                  jsonDecode(row.payload) as Map<String, dynamic>,
                )
                ..remove('apiKey'),
          ),
        ),
    ];
    final preferences = {...source.preferences}
      ..removeWhere((key, _) => devicePreferenceKeys.contains(key))
      // 设备级密钥不随备份走：MCP token 可重新生成，代理密码重填。
      ..removeWhere(
        (key, _) => ProviderSecretsStore.secretPreferenceKeys.contains(key),
      );
    _scrubServiceListPreference(preferences, 'asr_services_v1');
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
