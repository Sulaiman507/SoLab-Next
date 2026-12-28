import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/services/network/url_target_guard.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';
import 'package:solab/core/services/workspace/isolated_workspace_gate.dart';
import 'package:solab/core/services/workspace/project_scope.dart';

import '../../../tool/regen_schema_goldens_test.dart' as regen;

/// Stage 9 batch 1 adversarial tests: A5/A7/F12/F14/MN-4.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A5 symlink containment', () {
    late Directory root;
    late Directory outside;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('stage9_root_');
      outside = await Directory.systemTemp.createTemp('stage9_out_');
      await File(p.join(outside.path, 'secret.apk')).writeAsString('x');
      await Link(p.join(root.path, 'escape')).create(outside.path);
      await File(p.join(root.path, 'inside.apk')).writeAsString('y');
    });
    tearDown(() async {
      await root.delete(recursive: true);
      await outside.delete(recursive: true);
    });

    test('gate denies a path through a symlink to outside', () {
      ProjectScope.run('ws-a', root.path, () {
        final denied = IsolatedWorkspaceGate.check('apk_archive', {
          'apkPath': p.join(root.path, 'escape', 'secret.apk'),
        });
        expect(denied, isNotNull);
        expect(denied!['error'], 'isolated_workspace_path_denied');
      }, isolated: true);
    });

    test('gate denies a not-yet-existing output under the symlink', () {
      ProjectScope.run('ws-a', root.path, () {
        final denied = IsolatedWorkspaceGate.check('apk_rebuild', {
          'outputApk': p.join(root.path, 'escape', 'new.apk'),
        });
        expect(denied, isNotNull);
      }, isolated: true);
    });

    test('gate still allows real inside paths (existing and new)', () {
      ProjectScope.run('ws-a', root.path, () {
        expect(
          IsolatedWorkspaceGate.check('apk_archive', {
            'apkPath': p.join(root.path, 'inside.apk'),
          }),
          isNull,
        );
        expect(
          IsolatedWorkspaceGate.check('apk_rebuild', {
            'outputApk': p.join(root.path, 'sub', 'new.apk'),
          }),
          isNull,
        );
      }, isolated: true);
    });

    test('allowsAmbientTarget denies symlink escape', () {
      ProjectScope.run('ws-a', root.path, () {
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget(
            p.join(root.path, 'escape', 'secret.apk'),
          ),
          isFalse,
        );
        expect(
          IsolatedWorkspaceGate.allowsAmbientTarget(
            p.join(root.path, 'inside.apk'),
          ),
          isTrue,
        );
      }, isolated: true);
    });
  });

  group('A7 stale activeId fails closed', () {
    tearDown(ProjectScope.clearActive);

    MemoryEntry tagged() => MemoryEntry(
      id: 'm1',
      scope: MemoryScope.assistant,
      assistantId: 'a1',
      type: MemoryType.identity,
      content: 'x',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      extraJson: const {'projectId': 'ws-stale'},
    );

    test('isolated + no explicit id + stale activeId = invisible', () {
      ProjectScope.activeId = 'ws-stale';
      expect(tagged().visibleInProject(null, isolated: true), isFalse);
      expect(tagged().visibleInProject('', isolated: true), isFalse);
    });

    test('explicit id and live zone binding still work', () {
      ProjectScope.activeId = 'ws-other';
      expect(tagged().visibleInProject('ws-stale', isolated: true), isTrue);
      ProjectScope.run('ws-stale', '/ws', () {
        expect(tagged().visibleInProject(null, isolated: true), isTrue);
      }, isolated: true);
    });
  });

  group('F12 imported provider secrets', () {
    test('extract scrubs every secret field, keeps the rest', () {
      final (clean, secrets) = ProviderSecretsStore.extractProviderSecrets({
        'id': 'p1',
        'name': 'P',
        'apiKey': 'sk-live-1',
        'serviceAccountJson': '{"private_key":"x"}',
        'proxyPassword': 'pw',
        'oauthCredentials': {'accessToken': 'at', 'refreshToken': 'rt'},
        'apiKeys': [
          {'id': 'k1', 'key': 'sk-live-2', 'label': 'main'},
        ],
      });
      expect(ProviderSecretsStore.providerConfigJsonHasSecrets(clean), isFalse);
      expect(clean['name'], 'P');
      expect(secrets.apiKey, 'sk-live-1');
      expect(secrets.proxyPassword, 'pw');
      expect(secrets.apiKeysJson, contains('sk-live-2'));
      expect(secrets.oauthJson, contains('rt'));
    });

    test('stash writes secure storage and returns scrubbed map', () async {
      final backend = InMemorySecretsBackend();
      final store = ProviderSecretsStore(backend: backend);
      final scrubbed = await store.stashImportedProviders({
        'p1': {'id': 'p1', 'apiKey': 'sk-live-9'},
        'p2': {'id': 'p2', 'name': 'no key'},
      });
      expect(scrubbed['p1'], isNot(contains('apiKey')));
      final stored = await store.readProviderSecrets('p1');
      expect(stored.apiKey, 'sk-live-9');
      // Merge import without a key must not wipe the stored key.
      await store.stashImportedProviders({
        'p1': {'id': 'p1', 'name': 'renamed'},
      });
      expect((await store.readProviderSecrets('p1')).apiKey, 'sk-live-9');
    });
  });

  group('F14 Teredo / local-use NAT64 unwrap', () {
    bool pub(List<int> bytes) => UrlTargetGuard.isPublicAddress(
      InternetAddress.fromRawAddress(Uint8List.fromList(bytes)),
    );

    test('Teredo embedding loopback/private is not public', () {
      // 2001:0000:<server 8.8.8.8>:<flags/port>:<client XOR>
      // client 127.0.0.1 XOR ff = 128.255.255.254
      expect(
        pub([0x20, 0x01, 0, 0, 8, 8, 8, 8, 0, 0, 0, 0, 128, 255, 255, 254]),
        isFalse,
      );
      // client 192.168.0.1 XOR ff = 63.87.255.254
      expect(
        pub([0x20, 0x01, 0, 0, 8, 8, 8, 8, 0, 0, 0, 0, 63, 87, 255, 254]),
        isFalse,
      );
      // client 8.8.4.4 XOR ff = 247.247.251.251 -> public
      expect(
        pub([0x20, 0x01, 0, 0, 8, 8, 8, 8, 0, 0, 0, 0, 247, 247, 251, 251]),
        isTrue,
      );
    });

    test('local-use NAT64 embedding private is not public', () {
      expect(
        pub([0, 0x64, 0xff, 0x9b, 0, 1, 0, 0, 0, 0, 0, 0, 10, 0, 0, 5]),
        isFalse,
      );
      expect(
        pub([0, 0x64, 0xff, 0x9b, 0, 1, 0, 0, 0, 0, 0, 0, 8, 8, 8, 8]),
        isTrue,
      );
    });
  });

  group('MN-4 regen package root', () {
    test('finds root from a nested subdirectory', () {
      final root = regen.findPackageRoot(
        p.join(Directory.current.path, 'test', 'tool'),
      );
      expect(File(p.join(root, 'pubspec.yaml')).existsSync(), isTrue);
      expect(
        File(
          p.join(
            root,
            'test/features/home/services/__goldens/tool_schemas.sha256',
          ),
        ).existsSync(),
        isTrue,
      );
    });

    test('fails loudly outside the repo', () {
      expect(
        () => regen.findPackageRoot(Directory.systemTemp.path),
        throwsStateError,
      );
    });
  });
}
