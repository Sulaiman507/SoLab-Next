import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/workspace/host_file_tools.dart';
import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

void main() {
  late Directory root;
  late WorkspacePaths paths;
  late List<Mount> mounts;
  const guest = '/mounts/My Notes';
  setUp(() async {
    root = await Directory.systemTemp.createTemp('kelivo_mounts_');
    for (final dir in ['ws', 'chat', 'skills', 'external', 'output']) {
      Directory('${root.path}/$dir').createSync();
    }
    mounts = [
      Mount(host: '${root.path}/external', guest: guest, readOnly: true),
      Mount(host: '${root.path}/output', guest: '/mounts/Output'),
    ];
    paths = WorkspacePaths.sandboxed(
      workspaceHostRoot: '${root.path}/ws',
      sessionHostDir: '${root.path}/chat',
      skillsHostDir: '${root.path}/skills',
      externalMounts: mounts,
      loadExternalMounts: () async => mounts,
    );
    File('${root.path}/external/note.txt').writeAsStringSync('original');
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'maps multiple external roots, preserves workspace and lists mount parent',
    () async {
      final resolved = paths.resolve('$guest/note.txt', cwd: '/workspace');
      expect(resolved.zone, WorkspaceZone.external);
      expect(paths.toModelPath(resolved.hostPath), '$guest/note.txt');
      expect(paths.modelRoot, '/workspace');
      expect(paths.resolve('note.txt', cwd: guest).hostPath, resolved.hostPath);
      expect(paths.mounts, hasLength(6));
      final result = await HostFileTools(paths).listDir('/mounts', depth: 2);
      expect(
        result.entries.map((e) => e.path),
        containsAll([guest, '$guest/note.txt', '/mounts/Output']),
      );
      expect(
        () => paths.resolve('$guest/../Output/file', cwd: '/workspace'),
        throwsA(isA<PathResolutionException>()),
      );
      expect(
        () => paths.resolve('/mounts/Missing/file', cwd: '/workspace'),
        throwsA(isA<PathResolutionException>()),
      );
    },
  );

  test(
    'read-only denies edits, new files and symlink aliases; reads and writable mounts work',
    () async {
      final tools = HostFileTools(paths);
      expect(
        (await tools.readFile('$guest/note.txt')).text,
        contains('original'),
      );
      await expectLater(
        tools.writeFile('$guest/new.txt', 'bad'),
        throwsA(isA<HostFileException>()),
      );
      await expectLater(
        tools.editFile('$guest/note.txt', 'original', 'bad'),
        throwsA(isA<HostFileException>()),
      );
      Link('${root.path}/ws/alias').createSync('${root.path}/external');
      await expectLater(
        tools.writeFile('/workspace/alias/note.txt', 'bad'),
        throwsA(isA<HostFileException>()),
      );
      expect(
        File('${root.path}/external/note.txt').readAsStringSync(),
        'original',
      );
      await tools.writeFile('/mounts/Output/result.txt', 'ok');
      expect(File('${root.path}/output/result.txt').readAsStringSync(), 'ok');
    },
  );

  test(
    'existing tools refresh permission changes and fail closed after unmount',
    () async {
      final tools = HostFileTools(paths);
      mounts = [Mount(host: '${root.path}/external', guest: guest)];
      await tools.writeFile('$guest/note.txt', 'allowed');
      mounts = [
        Mount(host: '${root.path}/external', guest: guest, readOnly: true),
      ];
      await expectLater(
        tools.writeFile('$guest/note.txt', 'bad'),
        throwsA(isA<HostFileException>()),
      );
      mounts = [];
      expect((await tools.listDir('/mounts')).entries, isEmpty);
      await expectLater(
        tools.readFile('$guest/note.txt'),
        throwsA(isA<PathResolutionException>()),
      );
      expect(
        File('${root.path}/external/note.txt').readAsStringSync(),
        'allowed',
      );
    },
  );

  // E-M02: direct（native）也必须携带外部挂载——runtimeMounts/runtimeView
  // 带 /mounts，落在挂载里的默认 cwd 不回落，refresh 在 native 上也生效。
  test('direct/native paths carry external mounts into the runtime', () async {
    var current = mounts;
    final native = WorkspacePaths.native(
      workspaceHostRoot: '${root.path}/ws',
      sessionHostDir: '${root.path}/chat',
      skillsHostDir: '${root.path}/skills',
      externalMounts: current,
      loadExternalMounts: () async => current,
    );
    expect(
      native.runtimeMounts.map((mount) => mount.guest),
      containsAll([guest, '/mounts/Output']),
    );
    expect(
      native.runtimeView().resolve('$guest/note.txt', cwd: '/workspace').zone,
      WorkspaceZone.external,
    );
    expect(native.runtimeCwd('${root.path}/external'), guest);
    expect(native.runtimeCwdInfo('${root.path}/external').fellBack, isFalse);
    expect(native.isReadOnlyPath('${root.path}/external/note.txt'), isTrue);
    current = [Mount(host: '${root.path}/output', guest: '/mounts/Output')];
    await native.refreshExternalMounts();
    expect(
      native.runtimeMounts.map((mount) => mount.guest),
      isNot(contains(guest)),
    );
    expect(native.runtimeView().externalMounts.map((mount) => mount.guest), [
      '/mounts/Output',
    ]);
  });

  // E-M07 adversarial: a writable mount aliasing the skills parent, the
  // workspace parent, or a folder inside a zone is dropped, so writes
  // through /mounts/<alias> cannot reach the read-only skills zone; a
  // plain sibling mount still works.
  test('E-M07: mounts aliasing zone roots are dropped', () async {
    final aliasPaths = WorkspacePaths.sandboxed(
      workspaceHostRoot: '${root.path}/ws',
      sessionHostDir: '${root.path}/chat',
      skillsHostDir: '${root.path}/skills',
      externalMounts: [
        // Parent of skills (and of every other zone here).
        Mount(host: root.path, guest: '/mounts/Parent'),
        // Skills itself, writable.
        Mount(host: '${root.path}/skills', guest: '/mounts/SkillsAlias'),
        // Inside the workspace.
        Mount(host: '${root.path}/ws', guest: '/mounts/WsAlias'),
        // Legit sibling.
        Mount(host: '${root.path}/output', guest: '/mounts/Output'),
      ],
    );
    expect(aliasPaths.externalMounts.map((m) => m.guest), ['/mounts/Output']);
    expect(
      aliasPaths.runtimeMounts.map((m) => m.guest),
      isNot(contains('/mounts/Parent')),
    );
    expect(
      () => aliasPaths.resolve(
        '/mounts/Parent/skills/evil.txt',
        cwd: '/workspace',
      ),
      throwsA(isA<PathResolutionException>()),
    );
    // Classification: skills host path stays skills (read-only), never
    // re-labelled external, even via resolveReal on the host path.
    expect(aliasPaths.isReadOnlyPath('${root.path}/skills/x.txt'), isTrue);
    expect(
      await aliasPaths.zoneOfHostPath('${root.path}/skills/x.txt'),
      WorkspaceZone.skills,
    );
    expect(
      aliasPaths.toModelPath('${root.path}/skills/x.txt'),
      '/skills/x.txt',
    );
    // Refresh path sanitizes too.
    final refreshed = WorkspacePaths.sandboxed(
      workspaceHostRoot: '${root.path}/ws',
      sessionHostDir: '${root.path}/chat',
      skillsHostDir: '${root.path}/skills',
      loadExternalMounts: () async => [
        Mount(host: root.path, guest: '/mounts/Parent'),
      ],
    );
    await refreshed.refreshExternalMounts();
    expect(refreshed.externalMounts, isEmpty);
  });
}
