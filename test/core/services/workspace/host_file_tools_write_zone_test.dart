import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/services/workspace/host_file_tools.dart';
import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

/// The zone rule is enforced in two places on purpose: the tool layer turns it
/// into a structured error (skills_readonly / path_outside) before asking for
/// approval, and [HostFileTools] — the lowest layer every writer funnels
/// through — throws a [HostFileException]. A caller that skipped
/// WorkspaceToolsService._approveWrite therefore still cannot write into the
/// read-only skills zone, nor (sandboxed) outside the workspace.
void main() {
  late Directory tmp;
  late Directory workspace;
  late Directory session;
  late Directory skills;
  late Directory scratch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('kelivo_write_zone_');
    workspace = Directory(p.join(tmp.path, 'ws'))..createSync();
    session = Directory(p.join(tmp.path, 'session'))..createSync();
    skills = Directory(p.join(tmp.path, 'skills'))..createSync();
    scratch = Directory(p.join(tmp.path, 'scratch'))..createSync();
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  /// The scratch override keeps [tmp] itself outside every zone, so paths that
  /// merely look local still classify as outside (same fixture as
  /// workspace_paths_test.dart's symlink case).
  WorkspacePaths sandboxedPaths() => IOOverrides.runZoned(
    () => WorkspacePaths.sandboxed(
      workspaceHostRoot: workspace.path,
      sessionHostDir: session.path,
      skillsHostDir: skills.path,
    ),
    getSystemTempDirectory: () => scratch,
  );

  WorkspacePaths nativePaths() => IOOverrides.runZoned(
    () => WorkspacePaths.native(
      workspaceHostRoot: workspace.path,
      sessionHostDir: session.path,
      skillsHostDir: skills.path,
    ),
    getSystemTempDirectory: () => scratch,
  );

  test('sandboxed writes and edits inside the workspace still succeed', () async {
    final tools = HostFileTools(sandboxedPaths());
    final written = await tools.writeFile(
      'notes/a.txt',
      'hello',
      cwd: '/workspace',
    );
    expect(written.created, isTrue);
    expect(
      File(p.join(workspace.path, 'notes', 'a.txt')).readAsStringSync(),
      'hello',
    );
    final edited = await tools.editFile(
      'notes/a.txt',
      'hello',
      'world',
      cwd: '/workspace',
    );
    expect(edited.changed, isTrue);
    expect(edited.updated, 'world');
  });

  test('the skills zone is read-only to sandboxed writers', () async {
    final tools = HostFileTools(sandboxedPaths());
    await expectLater(
      tools.writeFile('/skills/demo/SKILL.md', 'nope', cwd: '/workspace'),
      throwsA(isA<HostFileException>()),
    );
    await expectLater(
      tools.editFile('/skills/demo/SKILL.md', 'a', 'b', cwd: '/workspace'),
      throwsA(isA<HostFileException>()),
    );
    expect(File(p.join(skills.path, 'demo', 'SKILL.md')).existsSync(), isFalse);
  });

  test('a symlink escaping the workspace cannot be written through', () async {
    final outsideFile = File(p.join(tmp.path, 'outside.txt'))
      ..writeAsStringSync('secret');
    await Link(p.join(workspace.path, 'escape')).create(outsideFile.path);

    await expectLater(
      HostFileTools(sandboxedPaths()).writeFile(
        '/workspace/escape',
        'overwritten',
        cwd: '/workspace',
      ),
      throwsA(isA<HostFileException>()),
    );
    expect(outsideFile.readAsStringSync(), 'secret');
  });

  test('native mode keeps an approved write outside the workspace', () async {
    // Outside writes in native mode are decided by the tool layer's approval
    // gate, not by the zone predicate, so the low layer must keep working.
    final target = p.join(tmp.path, 'native-outside.txt');
    final written = await HostFileTools(
      nativePaths(),
    ).writeFile(target, 'ok', cwd: workspace.path);
    expect(written.created, isTrue);
    expect(File(target).readAsStringSync(), 'ok');
  });

  test('the skills zone is read-only in native mode too', () async {
    await expectLater(
      HostFileTools(nativePaths()).writeFile(
        p.join(skills.path, 'demo', 'SKILL.md'),
        'nope',
        cwd: workspace.path,
      ),
      throwsA(isA<HostFileException>()),
    );
    expect(File(p.join(skills.path, 'demo', 'SKILL.md')).existsSync(), isFalse);
  });

  test('isWritableZone answers for the mode it is asked about', () {
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.workspace), isTrue);
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.chat), isTrue);
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.tmp), isTrue);
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.external), isTrue);
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.skills), isFalse);
    expect(WorkspacePaths.isWritableZone(WorkspaceZone.outside), isFalse);
    expect(
      WorkspacePaths.isWritableZone(WorkspaceZone.outside, sandboxed: false),
      isTrue,
    );
    expect(sandboxedPaths().zoneAllowsWrite(WorkspaceZone.outside), isFalse);
    expect(nativePaths().zoneAllowsWrite(WorkspaceZone.outside), isTrue);
    expect(sandboxedPaths().zoneAllowsWrite(WorkspaceZone.skills), isFalse);
    expect(nativePaths().zoneAllowsWrite(WorkspaceZone.skills), isFalse);
  });
}
