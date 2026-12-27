import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/models/workspace_binding.dart';
import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/utils/mcp_structured_image.dart';
import 'package:solab/utils/sandbox_path_resolver.dart';

import '../../../support/claude_test_api.dart' show FakePathProviderPlatform;

/// Audit MCP C1: a LAN MCP client must not read shared storage outside
/// the workspace zones just because the default workspace is direct
/// (non-sandboxed). Containment is a property of the caller surface:
/// MCP-surface read tools refuse `zone == outside` regardless of
/// `sandboxed`, unless the user explicitly opted in (default off).
/// In-app direct reads and inside-zone reads are unchanged.
void main() {
  late Directory tmp;
  late Directory workspaceDir;
  late Directory sessionDir;
  late Directory skillsDir;
  late Directory outsideDir;
  late File insideFile;
  late File outsideFile;
  late PathProviderPlatform originalPaths;
  final service = WorkspaceToolsService();

  const secret = 'OUTSIDE-SECRET-CONTENT';

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('mcp_c1_');
    workspaceDir = Directory(p.join(tmp.path, 'ws'))..createSync();
    sessionDir = Directory(p.join(tmp.path, 'session'))..createSync();
    Directory(p.join(sessionDir.path, 'outputs')).createSync();
    skillsDir = Directory(p.join(tmp.path, 'skills'))..createSync();
    outsideDir = Directory(p.join(tmp.path, 'shared'))..createSync();
    insideFile = File(p.join(workspaceDir.path, 'inside.txt'))
      ..writeAsStringSync('inside needle\n');
    outsideFile = File(p.join(outsideDir.path, 'secret.txt'))
      ..writeAsStringSync('$secret needle\n');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProviderPlatform(tmp.path);
    SandboxPathResolver.debugSetDirs(docsDir: tmp.path);
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPaths;
    SandboxPathResolver.debugSetDirs();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  WorkspaceToolContext ctx({
    bool sandboxed = false,
    ToolCallerSurface surface = ToolCallerSurface.mcp,
    bool optIn = false,
  }) {
    return WorkspaceToolContext(
      workspace: Workspace(
        id: 'ws1',
        name: 'Test',
        kind: WorkspaceKind.managed,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      binding: const WorkspaceBinding(workspaceId: 'ws1', allowAll: true),
      paths: sandboxed
          ? WorkspacePaths.sandboxed(
              workspaceHostRoot: workspaceDir.path,
              sessionHostDir: sessionDir.path,
              skillsHostDir: skillsDir.path,
            )
          : WorkspacePaths.native(
              workspaceHostRoot: workspaceDir.path,
              sessionHostDir: sessionDir.path,
              skillsHostDir: skillsDir.path,
            ),
      sessionDir: sessionDir,
      outputsDir: Directory(p.join(sessionDir.path, 'outputs')),
      conversationId: WorkspaceToolsService.mcpHostConversationId,
      callerSurface: surface,
      allowOutsideZoneRead: optIn,
    );
  }

  Future<ClientToolResult> call(
    WorkspaceToolContext context,
    String tool,
    Map<String, dynamic> args,
  ) async => ClientToolResult.fromHandler(
    await service.handle(context, tool, args, toolCallId: 'c1-$tool'),
  );

  bool isError(ClientToolResult r) {
    try {
      final decoded = jsonDecode(r.content);
      return decoded is Map && decoded['ok'] == false;
    } on FormatException {
      return false;
    }
  }

  group('MCP surface, direct workspace, opt-in off (default)', () {
    test('read_file outside is denied and leaks nothing', () async {
      final r = await call(ctx(), 'read_file', {'path': outsideFile.path});
      expect(isError(r), isTrue);
      expect(r.content, contains('path_outside'));
      expect(r.content, isNot(contains(secret)));
    });

    test('read_file via .. escape is denied', () async {
      final r = await call(ctx(), 'read_file', {
        'path': '../shared/secret.txt',
      });
      expect(isError(r), isTrue);
      expect(r.content, isNot(contains(secret)));
    });

    test('read_file inside the workspace still works', () async {
      final r = await call(ctx(), 'read_file', {'path': insideFile.path});
      expect(isError(r), isFalse);
      expect(r.content, contains('inside needle'));
    });

    test('list_dir outside is denied', () async {
      final r = await call(ctx(), 'list_dir', {'path': outsideDir.path});
      expect(isError(r), isTrue);
      expect(r.content, isNot(contains('secret.txt')));
    });

    test('list_dir inside still works', () async {
      final r = await call(ctx(), 'list_dir', {'path': workspaceDir.path});
      expect(isError(r), isFalse);
      expect(r.content, contains('inside.txt'));
    });

    test('glob rooted outside is denied', () async {
      final r = await call(ctx(), 'glob', {
        'pattern': '*.txt',
        'path': outsideDir.path,
      });
      expect(isError(r), isTrue);
      expect(r.content, isNot(contains('secret.txt')));
    });

    test('grep on an outside file is denied', () async {
      final r = await call(ctx(), 'grep', {
        'pattern': 'needle',
        'path': outsideFile.path,
      });
      expect(isError(r), isTrue);
      expect(r.content, isNot(contains(secret)));
    });

    test('grep inside still finds inside matches', () async {
      final r = await call(ctx(), 'grep', {
        'pattern': 'needle',
        'path': workspaceDir.path,
      });
      expect(isError(r), isFalse);
      expect(r.content, contains('inside.txt'));
    });

    test('view_image outside is denied', () async {
      final image = img.Image(width: 4, height: 4);
      img.fill(image, color: img.ColorRgb8(0, 0, 255));
      final outsidePng = File(p.join(outsideDir.path, 'pic.png'))
        ..writeAsBytesSync(img.encodePng(image));
      final r = await call(ctx(), 'view_image', {'path': outsidePng.path});
      expect(isError(r), isTrue);
      expect(r.content, contains('outside the workspace zones'));
    });

    test('symlink inside pointing outside is not followed by walks', () async {
      Link(
        p.join(workspaceDir.path, 'link-secret.txt'),
      ).createSync(outsideFile.path);
      Link(
        p.join(workspaceDir.path, 'link-shared'),
      ).createSync(outsideDir.path);

      final listed = await call(ctx(), 'list_dir', {
        'path': workspaceDir.path,
        'depth': 3,
      });
      expect(listed.content, contains('inside.txt'));
      expect(listed.content, isNot(contains('link-secret')));
      expect(listed.content, isNot(contains('secret.txt')));

      final globbed = await call(ctx(), 'glob', {
        'pattern': '*.txt',
        'path': workspaceDir.path,
      });
      expect(globbed.content, contains('inside.txt'));
      expect(globbed.content, isNot(contains('link-secret')));

      final grepped = await call(ctx(), 'grep', {
        'pattern': 'needle',
        'path': workspaceDir.path,
      });
      expect(grepped.content, contains('inside.txt'));
      expect(grepped.content, isNot(contains(secret)));

      // Directly naming the symlink resolves outside and is denied.
      final read = await call(ctx(), 'read_file', {
        'path': p.join(workspaceDir.path, 'link-secret.txt'),
      });
      expect(isError(read), isTrue);
      expect(read.content, isNot(contains(secret)));
    });
  });

  group('opt-in and other surfaces keep their behavior', () {
    test('MCP with opt-in on reads outside (direct workspace)', () async {
      final r = await call(ctx(optIn: true), 'read_file', {
        'path': outsideFile.path,
      });
      expect(isError(r), isFalse);
      expect(r.content, contains(secret));

      final listed = await call(ctx(optIn: true), 'list_dir', {
        'path': outsideDir.path,
      });
      expect(listed.content, contains('secret.txt'));
    });

    test('opt-in never punches through a sandboxed workspace', () async {
      final r = await call(ctx(sandboxed: true, optIn: true), 'read_file', {
        'path': outsideFile.path,
      });
      expect(isError(r), isTrue);
      expect(r.content, isNot(contains(secret)));
    });

    test('in-app direct reads outside are unchanged', () async {
      final r = await call(ctx(surface: ToolCallerSurface.inApp), 'read_file', {
        'path': outsideFile.path,
      });
      expect(isError(r), isFalse);
      expect(r.content, contains(secret));

      final listed = await call(
        ctx(surface: ToolCallerSurface.inApp),
        'list_dir',
        {'path': outsideDir.path},
      );
      expect(listed.content, contains('secret.txt'));
    });

    test('default context surface is inApp (existing sites unchanged)', () {
      final bare = WorkspaceToolContext(
        workspace: Workspace(
          id: 'ws1',
          name: 'Test',
          kind: WorkspaceKind.managed,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
        binding: const WorkspaceBinding(workspaceId: 'ws1'),
        paths: WorkspacePaths.native(
          workspaceHostRoot: workspaceDir.path,
          sessionHostDir: sessionDir.path,
          skillsHostDir: skillsDir.path,
        ),
        sessionDir: sessionDir,
        outputsDir: Directory(p.join(sessionDir.path, 'outputs')),
      );
      expect(bare.callerSurface, ToolCallerSurface.inApp);
      expect(bare.outsideZoneReadDenied, isFalse);
      expect(
        bare
            .copyWith(callerSurface: ToolCallerSurface.mcp)
            .outsideZoneReadDenied,
        isTrue,
      );
      expect(
        bare
            .copyWith(
              callerSurface: ToolCallerSurface.mcp,
              allowOutsideZoneRead: true,
            )
            .outsideZoneReadDenied,
        isFalse,
      );
    });

    test('sandboxed in-app walks also skip escaping symlinks', () async {
      Link(
        p.join(workspaceDir.path, 'link-secret.txt'),
      ).createSync(outsideFile.path);
      final grepped = await call(
        ctx(sandboxed: true, surface: ToolCallerSurface.inApp),
        'grep',
        {'pattern': 'needle', 'path': '/workspace'},
      );
      expect(grepped.content, isNot(contains(secret)));
    });
  });
}
