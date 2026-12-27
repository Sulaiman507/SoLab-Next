import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/backup_portability.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/business_restore_service.dart';
import 'package:solab/core/database/business_settings_router.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/services/backup/data_sync.dart';

Map<String, Object> _workspace(String id, {bool linked = false}) => {
  'id': id,
  'name': id,
  'kind': linked ? 'linked' : 'managed',
  'hostPath': '/source/$id',
  'lastUsedAt': '2026-09-11T00:00:00Z',
};

void main() {
  late AppDatabase database;
  late BusinessRepository repository;
  late ExtensionEntityStore store;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
    store = ExtensionEntityStore(database);
    final prefs = BusinessPreferences(repository);
    for (final key in BackupPortability.devicePreferenceKeys) {
      await prefs.setString(key, 'local-$key');
    }
    await prefs.setString('environment_mirrors_v1', '{}');
    await store.upsert('workspace', 'managed', _workspace('managed'));
    await store.upsert(
      'workspace',
      'linked',
      _workspace('linked', linked: true),
    );
    await store.upsert('externalMounts', 'global', {
      'mounts': [
        {'bookmark': 'local-bookmark', 'sourcePath': '/local/folder'},
      ],
    });
  });

  tearDown(() => database.close());

  test(
    'settings export excludes device data and keeps row identities aligned',
    () async {
      final before = await repository.readSnapshot();
      final exported = await DataSync.exportBusinessSettingsFrom(repository);
      final settings =
          jsonDecode(exported.settingsJson) as Map<String, dynamic>;
      for (final key in BackupPortability.devicePreferenceKeys) {
        expect(settings, isNot(contains(key)));
      }
      expect(settings['environment_mirrors_v1'], '{}');
      final workspaces =
          jsonDecode(settings['workspaces_v1'] as String) as List;
      expect(workspaces.single['id'], 'managed');
      expect(workspaces.single, isNot(contains('hostPath')));
      expect(workspaces.single, isNot(contains('lastUsedAt')));
      expect(exported.entityRowIds['workspaces_v1'], ['managed']);
      BusinessSettingsRouter.normalizeAndRoute(
        settings,
        entityRowIds: exported.entityRowIds,
      );
      expect((await repository.readSnapshot()).preferences, before.preferences);
      expect(await store.get('workspace', 'linked'), isNotNull);
    },
  );

  for (final merge in [false, true]) {
    test(
      '${merge ? 'merge' : 'overwrite'} ignores old device state and preserves local state',
      () async {
        final service = BusinessRestoreService(repository);
        final incoming = <String, Object?>{
          for (final key in BackupPortability.devicePreferenceKeys)
            key: {'old': 'invalid-device-value'},
          'workspaces_v1': jsonEncode([
            _workspace('foreign-linked', linked: true),
            _workspace('foreign-managed'),
          ]),
          'assistants_v1': jsonEncode([
            {'id': 'assistant', 'defaultWorkspaceId': 'foreign-linked'},
          ]),
        };
        if (merge) {
          await service.merge(incoming);
        } else {
          await service.overwrite(incoming);
        }
        final snapshot = await repository.readSnapshot();
        for (final key in BackupPortability.devicePreferenceKeys) {
          expect(snapshot.preferences[key], 'local-$key');
        }
        expect(await store.get('workspace', 'linked'), isNotNull);
        expect(await store.get('workspace', 'foreign-linked'), isNull);
        expect(await store.get('workspace', 'foreign-managed'), isNotNull);
        expect(await store.get('externalMounts', 'global'), isNotNull);
        final settings = await service.exportSettings();
        expect(
          (jsonDecode(settings['assistants_v1'] as String) as List).single,
          isNot(contains('defaultWorkspaceId')),
        );
      },
    );
  }

  test(
    'raw SQLite sanitization removes grants and detaches linked chats only',
    () async {
      for (final id in ['managed', 'linked']) {
        await database.customStatement(
          'INSERT INTO conversation_rows (id, title, created_at, updated_at, extras_json) VALUES (?, ?, 0, 0, ?)',
          [
            id,
            id,
            jsonEncode({
              'workspace.id': id,
              'workspace.cwd': 'src',
              'workspace.tools_used': true,
              'workspace.allowAll': true,
              'other.feature': 'keep',
            }),
          ],
        );
      }
      await BackupPortability.sanitizeDatabase(database);
      expect(await store.get('workspace', 'linked'), isNull);
      expect(await store.get('externalMounts', 'global'), isNull);
      expect(
        (await repository.readSnapshot()).preferences.keys,
        isNot(anyElement(isIn(BackupPortability.devicePreferenceKeys))),
      );
      final rows = await database
          .customSelect('SELECT id, extras_json FROM conversation_rows')
          .get();
      for (final row in rows) {
        final extras = jsonDecode(row.read<String>('extras_json')) as Map;
        expect(extras['other.feature'], 'keep');
        expect(extras, isNot(contains('workspace.allowAll')));
        if (row.read<String>('id') == 'managed') {
          expect(extras['workspace.id'], 'managed');
          expect(extras['workspace.cwd'], 'src');
        } else {
          expect(extras.keys, ['other.feature']);
        }
      }
    },
  );

  group('A-M1 adversarial: WebDAV/S3 secrets never exported', () {
    test(
      'export keeps config but strips password/secretAccessKey/sessionToken',
      () async {
        final prefs = BusinessPreferences(repository);
        await prefs.setString(
          'webdav_config_v1',
          jsonEncode({
            'url': 'https://dav.example.com',
            'username': 'alice',
            'password': 'webdav-live-password',
            'path': 'solab_backups',
          }),
        );
        await prefs.setString(
          's3_config_v1',
          jsonEncode({
            'endpoint': 'https://s3.example.com',
            'region': 'us-east-1',
            'bucket': 'backups',
            'accessKeyId': 'AKIAEXAMPLE',
            'secretAccessKey': 's3-live-secret-key',
            'sessionToken': 's3-live-session-token',
          }),
        );
        final exported = await DataSync.exportBusinessSettingsFrom(repository);
        // Scan the whole exported text, not just fields.
        expect(exported.settingsJson, isNot(contains('webdav-live-password')));
        expect(exported.settingsJson, isNot(contains('s3-live-secret-key')));
        expect(exported.settingsJson, isNot(contains('s3-live-session-token')));
        final settings =
            jsonDecode(exported.settingsJson) as Map<String, dynamic>;
        final webdav =
            jsonDecode(settings['webdav_config_v1'] as String) as Map;
        expect(webdav['url'], 'https://dav.example.com');
        expect(webdav['username'], 'alice');
        expect(webdav, isNot(contains('password')));
        final s3 = jsonDecode(settings['s3_config_v1'] as String) as Map;
        expect(s3['bucket'], 'backups');
        expect(s3, isNot(contains('secretAccessKey')));
        expect(s3, isNot(contains('sessionToken')));
      },
    );

    test(
      'malformed config JSON drops the key instead of leaking or breaking export',
      () async {
        final prefs = BusinessPreferences(repository);
        await prefs.setString(
          'webdav_config_v1',
          '{"password":"webdav-live-password", broken',
        );
        await prefs.setString('s3_config_v1', 'not json s3-live-secret-key');
        final exported = await DataSync.exportBusinessSettingsFrom(repository);
        expect(exported.settingsJson, isNot(contains('webdav-live-password')));
        expect(exported.settingsJson, isNot(contains('s3-live-secret-key')));
        final settings =
            jsonDecode(exported.settingsJson) as Map<String, dynamic>;
        expect(settings, isNot(contains('webdav_config_v1')));
        expect(settings, isNot(contains('s3_config_v1')));
      },
    );
  });
}
