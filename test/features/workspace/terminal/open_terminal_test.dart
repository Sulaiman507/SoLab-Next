import 'dart:async';
import 'dart:io';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/models/workspace_binding.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';
import 'package:solab/features/workspace/terminal/open_terminal.dart';
import 'package:solab/features/workspace/terminal/terminal_page.dart';
import 'package:solab/features/workspace/terminal/terminal_session_manager.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/snackbar.dart';
import 'package:solab/theme/theme_factory.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';
import 'fake_workspace_runtime.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => p.join(path, 'cache');

  @override
  Future<String?> getTemporaryPath() async => p.join(path, 'tmp');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;
  late AppDatabase database;
  late WorkspaceProvider workspaces;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('kelivo_open_terminal_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1;').getSingle();
    workspaces = WorkspaceProvider(store: ExtensionEntityStore(database));
    await workspaces.loaded;
  });

  tearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    await database.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<BuildContext> pumpShell(
    WidgetTester tester, {
    required WorkspaceRuntimeProvider runtimeProvider,
    required TerminalSessionManager manager,
    ChatService? chatService,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
          ),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
          ChangeNotifierProvider<ChatService>(
            create: (_) => chatService ?? ChatService(),
          ),
          ChangeNotifierProvider<WorkspaceRuntimeProvider>.value(
            value: runtimeProvider,
          ),
          ChangeNotifierProvider<TerminalSessionManager>.value(value: manager),
        ],
        child: MaterialApp(
          theme: buildLightTheme(null),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AppSnackBarOverlay(child: Scaffold(body: SizedBox())),
        ),
      ),
    );
    await tester.pump();
    return tester.element(find.byType(Scaffold));
  }

  testWidgets('stale not-ready cache still opens when status() is ready', (
    tester,
  ) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Verify'),
    );
    if (workspace == null) fail('workspace create failed');

    final runtime = FakeWorkspaceRuntime(ready: true);
    final runtimeProvider = WorkspaceRuntimeProvider()
      ..register(runtime)
      ..lastStatus = const RuntimeStatus(
        ready: false,
        reason: 'rootfs_not_installed',
        engine: 'ish',
        sandboxed: true,
      );
    final manager = TerminalSessionManager(setWakelock: (_) async {});
    addTearDown(() async {
      await manager.closeAll();
      manager.dispose();
    });

    late Completer<void> sessionOpened;
    void onSession() {
      if (manager.sessions.isNotEmpty && !sessionOpened.isCompleted) {
        sessionOpened.complete();
      }
    }

    manager.addListener(onSession);
    final context = await pumpShell(
      tester,
      runtimeProvider: runtimeProvider,
      manager: manager,
    );
    late Future<void> opening;
    // openTerminal awaits Navigator.push; do not wait for the route to pop.
    await tester.runAsync(() async {
      sessionOpened = Completer<void>();
      opening = openTerminal(context, workspaceId: workspace.id);
      await sessionOpened.future.timeout(const Duration(seconds: 10));
      // Let openTerminal resume from manager.open and enqueue the route.
      await Future<void>.delayed(Duration.zero);
      manager.removeListener(onSession);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(runtime.statusCalls, greaterThan(0));
    expect(runtimeProvider.lastStatus?.ready, isTrue);
    expect(find.byType(TerminalPage), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.runAsync(() => opening);
  });

  testWidgets('genuinely not-ready status shows a snackbar', (tester) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Verify'),
    );
    if (workspace == null) fail('workspace create failed');

    final runtime = FakeWorkspaceRuntime(
      ready: false,
      reason: 'rootfs_not_installed',
    );
    final runtimeProvider = WorkspaceRuntimeProvider()
      ..register(runtime)
      ..lastStatus = const RuntimeStatus(
        ready: true,
        engine: 'ish',
        sandboxed: true,
      );
    final manager = TerminalSessionManager(setWakelock: (_) async {});
    addTearDown(() async {
      await manager.closeAll();
      manager.dispose();
    });

    final context = await pumpShell(
      tester,
      runtimeProvider: runtimeProvider,
      manager: manager,
    );
    await tester.runAsync(() {
      return openTerminal(context, workspaceId: workspace.id);
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(find.byType(TerminalPage), findsNothing);
    expect(runtimeProvider.lastStatus?.ready, isFalse);
    expect(find.text('rootfs_not_installed'), findsOneWidget);
  });

  testWidgets('E-C2：direct 模式终端带挂载、cwd 是 guest 词表', (tester) async {
    final hostRoot =
        Directory(p.join(tempDir.path, 'direct-root'))
          ..createSync(recursive: true);
    final workspace = await tester.runAsync(
      () => workspaces.create(
        name: 'Direct',
        envMode: WorkspaceEnvMode.direct,
        hostPath: hostRoot.path,
      ),
    );
    if (workspace == null) fail('workspace create failed');

    final chatService = ChatService();
    chatService.newConversationExtras =
        (_) => WorkspaceBinding(workspaceId: workspace.id).applyTo({});
    await tester.runAsync(
      () => chatService.createConversation(title: 'E-C2'),
    );
    addTearDown(() async => chatService.close());

    final runtime = FakeWorkspaceRuntime(ready: true);
    final runtimeProvider = WorkspaceRuntimeProvider()..register(runtime);
    final manager = TerminalSessionManager(setWakelock: (_) async {});
    addTearDown(() async {
      await manager.closeAll();
      manager.dispose();
    });

    late Completer<void> sessionOpened;
    void onSession() {
      if (manager.sessions.isNotEmpty && !sessionOpened.isCompleted) {
        sessionOpened.complete();
      }
    }

    manager.addListener(onSession);
    final context = await pumpShell(
      tester,
      runtimeProvider: runtimeProvider,
      manager: manager,
      chatService: chatService,
    );
    late Future<void> opening;
    // openTerminal awaits Navigator.push; do not wait for the route to pop.
    await tester.runAsync(() async {
      sessionOpened = Completer<void>();
      opening = openTerminal(context);
      await sessionOpened.future.timeout(const Duration(seconds: 10));
      // Let openTerminal resume from manager.open and enqueue the route.
      await Future<void>.delayed(Duration.zero);
      manager.removeListener(onSession);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(TerminalPage), findsOneWidget);
    // PTY 收到的必须是运行时视图：挂载包含 /workspace، وcwd 是 guest 路径，
    // 不是宿主路径（direct 模式下 ctx.paths.mounts 为空、ctx.cwd 是宿主路径）。
    expect(runtime.lastMounts, isNotNull);
    expect(
      runtime.lastMounts!.map((mount) => mount.guest),
      contains('/workspace'),
    );
    expect(
      runtime.lastMounts!
          .firstWhere((mount) => mount.guest == '/workspace')
          .host,
      hostRoot.path,
    );
    expect(runtime.lastCwd, '/workspace');

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.runAsync(() => opening);
  });
}
