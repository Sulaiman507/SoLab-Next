import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/core/services/workspace/isolated_workspace_gate.dart';
import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';

// Audit B-M2: MCP always resolved the default workspace, which is never
// isolated, so the isolation gate could never engage on the MCP surface
// and MCP memories were always global. The server-side selector (MCP
// page, default = default workspace) must make an isolated selection
// actually contain MCP calls: gate denial for outside file/APK paths,
// forced sandbox for the workspace family, per-project memory tagging.
// No selection must be byte-for-byte the historical behavior.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  // Stable app-data dir for the whole file: the MCP server enables file
  // logging under path_provider's directory and flushes it on stop(), so
  // it must outlive every per-test temp dir.
  late Directory appData;
  late Directory tmp;
  late Directory defaultRoot;
  late Directory isoRoot;
  late Directory plainRoot;
  late Directory outsideDir;
  late WorkspaceProvider provider;
  late Workspace isolated;
  late Workspace plain;
  late Workspace rootlessIsolated;

  // Saved process-wide resolvers, restored after every test.
  late WorkspaceProvider? Function()? savedProviderResolver;
  late WorkspaceRuntimeProvider? Function()? savedRuntimeResolver;
  late WorkspaceToolsService? Function()? savedSharedResolver;
  late Future<String?> Function({String? workspaceRoot})? savedWorkRootResolver;
  late String? Function()? savedWorkspaceIdResolver;
  late String? savedActiveId;

  setUpAll(() async {
    appData = await Directory.systemTemp.createTemp('mcp_bm2_appdata_');
  });

  tearDownAll(() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (await appData.exists()) await appData.delete(recursive: true);
  });

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('mcp_bm2_');
    defaultRoot = Directory(p.join(tmp.path, 'default'))..createSync();
    isoRoot = Directory(p.join(tmp.path, 'iso'))..createSync();
    plainRoot = Directory(p.join(tmp.path, 'plain'))..createSync();
    outsideDir = Directory(p.join(tmp.path, 'outside'))..createSync();
    File(p.join(isoRoot.path, 'inside.txt')).writeAsStringSync('iso-inside');
    File(
      p.join(outsideDir.path, 'secret.txt'),
    ).writeAsStringSync('OUTSIDE-SECRET');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => appData.path,
        );
    database = AppDatabase(NativeDatabase.memory());
    provider = WorkspaceProvider(store: ExtensionEntityStore(database));
    await provider.loaded;
    final def = provider.byId(Workspace.defaultId)!;
    await provider.update(def.copyWith(hostPath: defaultRoot.path));
    isolated = await provider.create(
      name: 'Iso',
      kind: WorkspaceKind.linked,
      hostPath: isoRoot.path,
      // Direct on purpose: isolation must force the sandbox anyway (A2).
      envMode: WorkspaceEnvMode.direct,
      isolated: true,
    );
    plain = await provider.create(
      name: 'Plain',
      kind: WorkspaceKind.linked,
      hostPath: plainRoot.path,
      envMode: WorkspaceEnvMode.direct,
    );
    rootlessIsolated = await provider.create(
      name: 'RootlessIso',
      kind: WorkspaceKind.linked,
      isolated: true,
    );

    savedProviderResolver = WorkspaceToolsService.workspaceProviderResolver;
    savedRuntimeResolver = WorkspaceToolsService.runtimeProviderResolver;
    savedSharedResolver = WorkspaceToolsService.sharedInstanceResolver;
    savedWorkRootResolver = WorkspaceToolsService.effectiveWorkRootResolver;
    savedWorkspaceIdResolver = McpHttpServer.workspaceIdResolver;
    savedActiveId = ProjectScope.activeId;
    WorkspaceToolsService.workspaceProviderResolver = () => provider;
    WorkspaceToolsService.runtimeProviderResolver = () =>
        WorkspaceRuntimeProvider();
    WorkspaceToolsService.sharedInstanceResolver = () =>
        WorkspaceToolsService();
    WorkspaceToolsService.effectiveWorkRootResolver = null;
    McpHttpServer.workspaceIdResolver = null;
    ProjectScope.activeId = null;
  });

  tearDown(() async {
    WorkspaceToolsService.workspaceProviderResolver = savedProviderResolver;
    WorkspaceToolsService.runtimeProviderResolver = savedRuntimeResolver;
    WorkspaceToolsService.sharedInstanceResolver = savedSharedResolver;
    WorkspaceToolsService.effectiveWorkRootResolver = savedWorkRootResolver;
    McpHttpServer.workspaceIdResolver = savedWorkspaceIdResolver;
    ProjectScope.activeId = savedActiveId;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await database.close();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('resolution', () {
    test('no selection: historical default behavior, exactly', () async {
      for (final selection in <String?>[null, '', '  ', 'default']) {
        final project = await WorkspaceToolsService.resolveDefaultProject(
          workspaceProvider: provider,
          workspaceId: selection,
        );
        expect(project.id, isNull, reason: '$selection');
        expect(project.root, defaultRoot.path, reason: '$selection');
        expect(project.isolated, isFalse, reason: '$selection');
      }
      final ctx = await WorkspaceToolsService.resolveDefault(
        workspaceProvider: provider,
        runtimeProvider: WorkspaceRuntimeProvider(),
      );
      expect(ctx, isNotNull);
      expect(ctx!.workspace.id, Workspace.defaultId);
      expect(ctx.workspace.isolated, isFalse);
    });

    test('isolated selection: real id, root, and isolated flag', () async {
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
        workspaceId: isolated.id,
      );
      expect(project.id, isolated.id);
      expect(project.root, isoRoot.path);
      expect(project.isolated, isTrue);

      // The gate engages inside the zone _runTool pushes.
      ProjectScope.run(
        project.id,
        project.root,
        () {
          expect(ProjectScope.currentId, isolated.id);
          expect(ProjectScope.currentIsolated, isTrue);
          final denied = IsolatedWorkspaceGate.check('file', {
            'path': p.join(outsideDir.path, 'secret.txt'),
          });
          expect(denied?['error'], 'isolated_workspace_path_denied');
          expect(
            IsolatedWorkspaceGate.check('file', {
              'path': p.join(isoRoot.path, 'inside.txt'),
            }),
            isNull,
          );
          // Memories written on this surface are tagged with the project,
          // not left global and not leaked to another project.
          expect(
            MemoryRepository.withProjectTag(
              type: MemoryType.identity,
              extraJson: null,
            ),
            <String, dynamic>{'projectId': isolated.id},
          );
        },
        force: true,
        isolated: project.isolated,
      );
    });

    test('isolated selection forces the sandbox even when direct', () async {
      final ctx = await WorkspaceToolsService.resolveDefault(
        workspaceProvider: provider,
        runtimeProvider: WorkspaceRuntimeProvider(),
        workspaceId: isolated.id,
      );
      expect(ctx, isNotNull);
      expect(ctx!.workspace.id, isolated.id);
      expect(ctx.paths.sandboxed, isTrue);
      expect(ctx.paths.workspaceHostRoot, isoRoot.path);
    });

    test(
      'plain selection: tagged id, not isolated, direct stays direct',
      () async {
        final project = await WorkspaceToolsService.resolveDefaultProject(
          workspaceProvider: provider,
          workspaceId: plain.id,
        );
        expect(project.id, plain.id);
        expect(project.root, plainRoot.path);
        expect(project.isolated, isFalse);
        final ctx = await WorkspaceToolsService.resolveDefault(
          workspaceProvider: provider,
          runtimeProvider: WorkspaceRuntimeProvider(),
          workspaceId: plain.id,
        );
        expect(ctx!.workspace.id, plain.id);
        expect(ctx.paths.sandboxed, isFalse);
      },
    );

    test('stale selection (deleted workspace) falls back to default', () async {
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
        workspaceId: 'deleted-workspace-id',
      );
      expect(project.id, isNull);
      expect(project.root, defaultRoot.path);
      expect(project.isolated, isFalse);
      final ctx = await WorkspaceToolsService.resolveDefault(
        workspaceProvider: provider,
        runtimeProvider: WorkspaceRuntimeProvider(),
        workspaceId: 'deleted-workspace-id',
      );
      expect(ctx!.workspace.id, Workspace.defaultId);
    });

    test('rootless isolated selection fails closed, never widens', () async {
      final project = await WorkspaceToolsService.resolveDefaultProject(
        workspaceProvider: provider,
        workspaceId: rootlessIsolated.id,
      );
      // Identity and isolation survive; only the root is unresolved, so
      // the gate denies instead of silently using the default workspace.
      expect(project.id, rootlessIsolated.id);
      expect(project.root, isNull);
      expect(project.isolated, isTrue);
      ProjectScope.run(
        project.id,
        project.root,
        () {
          final denied = IsolatedWorkspaceGate.check('file', {
            'path': p.join(isoRoot.path, 'inside.txt'),
          });
          expect(denied?['error'], 'isolated_workspace_root_unresolved');
        },
        force: true,
        isolated: project.isolated,
      );
      // The workspace family gets no context (workspace_not_bound),
      // not the default workspace's context.
      final ctx = await WorkspaceToolsService.resolveDefault(
        workspaceProvider: provider,
        runtimeProvider: WorkspaceRuntimeProvider(),
        workspaceId: rootlessIsolated.id,
      );
      expect(ctx, isNull);
    });
  });

  group('over real MCP HTTP', () {
    final server = McpHttpServer.instance;
    late int port;

    setUpAll(() async {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      port = probe.port;
      await probe.close();
      server.configure(port: port, token: '');
      expect(await server.start(), isTrue);
    });

    tearDownAll(server.stop);

    Future<String> callText(
      String name, [
      Map<String, dynamic> arguments = const <String, dynamic>{},
    ]) async {
      final response = await _call(port, 'tools/call', <String, dynamic>{
        'name': name,
        'arguments': arguments,
      });
      return _toolText(response);
    }

    test('isolated selection: outside file path is gate-denied', () async {
      McpHttpServer.workspaceIdResolver = () => isolated.id;
      final text = await callText(LocalToolNames.file, {
        'action': 'read',
        'path': p.join(outsideDir.path, 'secret.txt'),
      });
      expect(text, contains('isolated_workspace_path_denied'));
      expect(text, isNot(contains('OUTSIDE-SECRET')));

      // .. escape and /workspace alias escape are denied too.
      final escape = await callText(LocalToolNames.file, {
        'action': 'read',
        'path': '../outside/secret.txt',
      });
      expect(escape, contains('isolated_workspace_path_denied'));
      final alias = await callText(LocalToolNames.file, {
        'action': 'read',
        'path': '/workspace/../outside/secret.txt',
      });
      expect(alias, contains('isolated_workspace_path_denied'));
    });

    test('isolated selection: workspace family cannot escape either', () async {
      McpHttpServer.workspaceIdResolver = () => isolated.id;
      final outside = await callText('read_file', {
        'path': p.join(outsideDir.path, 'secret.txt'),
      });
      expect(outside, isNot(contains('OUTSIDE-SECRET')));
      final guestEscape = await callText('read_file', {
        'path': '/workspace/../outside/secret.txt',
      });
      expect(guestEscape, isNot(contains('OUTSIDE-SECRET')));
      // Sandboxed paths are guest paths: /workspace is the iso root.
      final inside = await callText('read_file', {
        'path': '/workspace/inside.txt',
      });
      expect(inside, contains('iso-inside'));
    });

    test('isolated selection: tool_batch cannot smuggle an escape', () async {
      McpHttpServer.workspaceIdResolver = () => isolated.id;
      final text = await callText(LocalToolNames.toolBatch, {
        'calls': [
          {
            'tool': 'file',
            'args': {
              'action': 'read',
              'path': p.join(outsideDir.path, 'secret.txt'),
            },
          },
        ],
      });
      expect(text, contains('isolated_workspace_path_denied'));
      expect(text, isNot(contains('OUTSIDE-SECRET')));
    });

    test('no selection: gate does not engage (historical behavior)', () async {
      McpHttpServer.workspaceIdResolver = null;
      final text = await callText(LocalToolNames.file, {
        'action': 'read',
        'path': p.join(outsideDir.path, 'secret.txt'),
      });
      expect(text, isNot(contains('isolated_workspace')));
    });

    test('switching the selection applies to the next call', () async {
      String? selection;
      McpHttpServer.workspaceIdResolver = () => selection;
      final args = {
        'action': 'read',
        'path': p.join(outsideDir.path, 'secret.txt'),
      };
      expect(
        await callText(LocalToolNames.file, args),
        isNot(contains('isolated_workspace')),
      );
      selection = isolated.id;
      expect(
        await callText(LocalToolNames.file, args),
        contains('isolated_workspace_path_denied'),
      );
      selection = null;
      expect(
        await callText(LocalToolNames.file, args),
        isNot(contains('isolated_workspace')),
      );
    });
  });
}

Future<Map<String, dynamic>> _call(
  int port,
  String method,
  Map<String, dynamic> params,
) async {
  final body = jsonEncode(<String, dynamic>{
    'jsonrpc': '2.0',
    'id': 1,
    'method': method,
    'params': params,
  });
  final socket = await Socket.connect('127.0.0.1', port);
  try {
    socket.write(
      'POST /mcp HTTP/1.0\r\n'
      'Host: 127.0.0.1:$port\r\n'
      'Content-Type: application/json\r\n'
      'Content-Length: ${utf8.encode(body).length}\r\n'
      '\r\n'
      '$body',
    );
    final raw = await utf8.decoder.bind(socket).join();
    final separator = raw.indexOf('\r\n\r\n');
    final payload = raw.substring(separator + 4);
    if (payload.trim().isEmpty) return <String, dynamic>{};
    return jsonDecode(payload) as Map<String, dynamic>;
  } finally {
    socket.destroy();
  }
}

String _toolText(Map<String, dynamic> response) {
  final result = response['result'];
  if (result is Map) {
    final content = result['content'];
    if (content is List && content.isNotEmpty) {
      final first = content.first;
      if (first is Map && first['text'] is String) {
        return first['text'] as String;
      }
    }
    return jsonEncode(result);
  }
  return jsonEncode(response);
}
