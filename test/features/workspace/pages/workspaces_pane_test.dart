import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';

import 'package:flutter/services.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/features/workspace/widgets/files/file_browser.dart';
import 'package:solab/features/workspace/pages/workspace_files_desktop_layout.dart';
import 'package:solab/features/workspace/widgets/workspace_tools_pane.dart';
import 'package:solab/shared/widgets/ios_switch.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/features/workspace/pages/workspaces_page.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/form_sheet.dart';
import 'package:solab/shared/widgets/ios_settings_rows.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// file_picker 13 fake: the static FilePicker methods delegate to
/// FilePickerPlatform.instance, so the fake implements the platform
/// interface (unused methods throw, as in the real default implementation).
class _FolderPickerPlatform
    with MockPlatformInterfaceMixin
    implements FilePickerPlatform {
  String? folder;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => folder;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickFile() has not been implemented.');
  }

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickFiles() has not been implemented.');
  }

  @override
  Future<List<String>> pickFileAndDirectoryPaths({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) {
    throw UnimplementedError(
      'pickFileAndDirectoryPaths() has not been implemented.',
    );
  }

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickDirectory() has not been implemented.');
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('saveFile() has not been implemented.');
  }

  @override
  Future<void> clearTemporaryFiles() {
    throw UnimplementedError('clearTemporaryFiles() has not been implemented.');
  }

  @override
  Future<void> skipEntitlementsChecks() {
    throw UnimplementedError(
      'skipEntitlementsChecks() has not been implemented.',
    );
  }
}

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

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

/// 弹窗里的「名称」输入框。
///
/// 不能再用 `find.byType(TextField)`：默认工作区常驻后，桌面布局里的搜索框也是
/// TextField，`enterText` 会报 `Too many elements`。
Finder _nameField() {
  final desktopName = find.byKey(const ValueKey('workspace-desktop-name'));
  if (desktopName.evaluate().isNotEmpty) return desktopName;
  return find.descendant(
    of: find.byType(FormSheet),
    matching: find.byType(TextField),
  );
}

Future<void> _settleSheet(WidgetTester tester) async {
  await tester.pump();
  // 有界 pump（不用 pumpAndSettle）：默认工作区常驻后，桌面布局里的
  // DropdownButton/搜索框会一直安排帧，pumpAndSettle 必然超时；弹窗动画走完即可。
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

Future<void> _tapFormConfirm(WidgetTester tester, Key key) async {
  final confirm = find
      .descendant(of: find.byKey(key), matching: find.byType(GestureDetector))
      .last;
  await tester.ensureVisible(confirm);
  await tester.pump();
  await tester.tap(confirm);
}

Future<void> _awaitIo(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  await _pumpUi(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;
  late AppDatabase database;
  late WorkspaceProvider workspaces;

  setUp(() async {
    FilePickerPlatform.instance = _FolderPickerPlatform();
    tempDir = Directory.systemTemp.createTempSync('kelivo_workspaces_pane_');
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

  /// 用户自己建的工作区（排除常驻、不可删除的默认工作区）。
  /// 用户 2026-10-04：默认工作区永远在列表里，所以「列表为空」这类断言要按它排除。
  List<Workspace> userWorkspaces() => workspaces.workspaces
      .where((workspace) => !workspace.isDefault)
      .toList(growable: false);

  Widget harness() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        ),
        ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Padding(padding: EdgeInsets.all(16), child: WorkspacesPane()),
        ),
      ),
    );
  }

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  ]) {
    testWidgets(
      'workspace tools persist independently on $platform',
      (tester) async {
        const haptics = MethodChannel('haptic_feedback');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(haptics, (_) async => true);
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(haptics, null),
        );
        final desktop = platform == TargetPlatform.macOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1100, 800)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late Workspace first;
        late Workspace second;
        await tester.runAsync(() async {
          first = await workspaces.create(name: 'First');
          second = await workspaces.create(name: 'Second');
          final root = await workspaces.hostRootFor(first);
          await File(p.join(root, 'README.txt')).writeAsString('hello');
        });
        await tester.pumpWidget(harness());
        await _pumpUi(tester);
        await tester.tap(find.byKey(WorkspacesPane.itemKey(first.id)));
        await _awaitIo(
          tester,
          () => find.text('README.txt').evaluate().isNotEmpty,
        );
        final tabs = find.byKey(const ValueKey('workspace-detail-tabs'));
        final l10n = AppLocalizations.of(tester.element(tabs))!;
        Future<void> selectTab(String title) async {
          await tester.tap(
            find.descendant(of: tabs, matching: find.text(title)),
          );
          await tester.pumpAndSettle();
        }

        await selectTab(l10n.workspaceToolsTitle);
        final toggle = find.byKey(WorkspaceToolsPane.toggleKey('read_file'));
        expect(tester.widget<IosSwitch>(toggle).value, isTrue);
        await tester.tap(toggle);
        await _awaitIo(
          tester,
          () => !workspaces.byId(first.id)!.isToolEnabled('read_file'),
        );
        expect(tester.widget<IosSwitch>(toggle).value, isFalse);
        expect(workspaces.byId(second.id)!.isToolEnabled('read_file'), isTrue);
        await tester.runAsync(() async {
          final reloaded = WorkspaceProvider(
            store: ExtensionEntityStore(database),
          );
          await reloaded.loaded;
          expect(reloaded.byId(first.id)!.isToolEnabled('read_file'), isFalse);
          expect(reloaded.byId(second.id)!.isToolEnabled('read_file'), isTrue);
          reloaded.dispose();
        });
        await selectTab(l10n.workspaceEntryFiles);
        expect(find.text('README.txt'), findsOneWidget);
        await selectTab(l10n.workspaceToolsTitle);
        expect(tester.widget<IosSwitch>(toggle).value, isFalse);
        await tester.tap(toggle);
        await _awaitIo(
          tester,
          () => workspaces.byId(first.id)!.isToolEnabled('read_file'),
        );
        expect(tester.widget<IosSwitch>(toggle).value, isTrue);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'native desktop creates a managed workspace below the desktop breakpoint',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(harness());
      await _pumpUi(tester);
      await tester.tap(find.byKey(WorkspacesPane.createKey));
      await _settleSheet(tester);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.enterText(_nameField(), 'Native workspace');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _awaitIo(tester, () => userWorkspaces().isNotEmpty);
      expect(userWorkspaces().single.name, 'Native workspace');
      expect(find.byType(DesktopWorkspaceFiles), findsOneWidget);
      await _awaitIo(
        tester,
        () => find.byType(FileBrowser).evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop links an existing folder and keeps invalid input editable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 660);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final folder = Directory(p.join(tempDir.path, 'Linked project'))
        ..createSync();
      File(
        p.join(folder.path, 'existing.txt'),
      ).writeAsStringSync('keep this file');
      await tester.pumpWidget(harness());
      await _pumpUi(tester);
      await tester.tap(find.byKey(WorkspacesPane.createKey));
      await _settleSheet(tester);
      await tester.enterText(_nameField(), 'Linked project');
      await tester.tap(
        find.byKey(const ValueKey('workspace-desktop-kind-linked')),
      );
      await tester.pump();
      final pathField = find.descendant(
        of: find.byKey(const ValueKey('workspace-desktop-path')),
        matching: find.byType(TextField),
      );
      await tester.enterText(pathField, 'missing-relative-folder');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('workspaces-create-confirm')));
      await _pumpUi(tester);
      expect(
        find.byKey(const ValueKey('workspace-desktop-create-error')),
        findsOneWidget,
      );
      expect(userWorkspaces(), isEmpty);
      await tester.enterText(pathField, folder.path);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('workspaces-create-confirm')));
      await _awaitIo(tester, () => userWorkspaces().isNotEmpty);
      expect(userWorkspaces().single.kind, WorkspaceKind.linked);
      expect(userWorkspaces().single.hostPath, folder.path);
      await _awaitIo(
        tester,
        () => find
            .byKey(FileBrowser.itemKey('existing.txt'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byKey(FileBrowser.itemKey('existing.txt')), findsOneWidget);
      expect(
        File(p.join(folder.path, 'existing.txt')).readAsStringSync(),
        'keep this file',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop folder picker can cancel and then link using the folder name',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previousPicker = FilePickerPlatform.instance;
      final picker = _FolderPickerPlatform();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previousPicker);
      await tester.pumpWidget(harness());
      await _pumpUi(tester);
      await tester.tap(find.byKey(WorkspacesPane.createKey));
      await _settleSheet(tester);
      await tester.tap(
        find.byKey(const ValueKey('workspace-desktop-kind-linked')),
      );
      await tester.pump();
      await tester.tap(find.text('Link folder'));
      await _pumpUi(tester);
      expect(
        find.byKey(const ValueKey('workspace-desktop-create-error')),
        findsNothing,
      );
      expect(userWorkspaces(), isEmpty);
      final folder = Directory(p.join(tempDir.path, 'Picked folder'))
        ..createSync();
      picker.folder = folder.path;
      await tester.tap(find.text('Link folder'));
      await _pumpUi(tester);
      expect(find.text('Picked folder'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('workspaces-create-confirm')));
      await _awaitIo(tester, () => userWorkspaces().isNotEmpty);
      expect(userWorkspaces().single.hostPath, folder.path);
      expect(userWorkspaces().single.name, 'Picked folder');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop create actions remain visible in a short window and Escape cancels',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(820, 420);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(harness());
      await _pumpUi(tester);
      await tester.tap(find.byKey(WorkspacesPane.createKey));
      await _settleSheet(tester);
      await tester.enterText(_nameField(), 'Short window');
      await tester.pump();
      final confirm = find.byKey(const ValueKey('workspaces-create-confirm'));
      expect(confirm.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settleSheet(tester);
      expect(confirm, findsNothing);
      expect(userWorkspaces(), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop manager filters and switches files without pushing a page',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Workspace alpha;
      late Workspace beta;
      await tester.runAsync(() async {
        alpha = await workspaces.create(name: 'App redesign');
        beta = await workspaces.create(name: 'Research notes');
        final root = await workspaces.hostRootFor(alpha);
        Directory(p.join(root, 'src')).createSync();
        File(p.join(root, 'README.md')).writeAsStringSync('# App redesign');
        File(p.join(root, 'package.json')).writeAsStringSync('{}');
        final secondRoot = await workspaces.hostRootFor(beta);
        File(p.join(secondRoot, 'notes.md')).writeAsStringSync('# Research');
      });
      await tester.pumpWidget(harness());
      await _awaitIo(
        tester,
        () =>
            find.byKey(FileBrowser.itemKey('README.md')).evaluate().isNotEmpty,
      );
      expect(find.byKey(FileBrowser.itemKey('README.md')), findsOneWidget);
      await tester.runAsync(
        () => workspaces.update(alpha.copyWith(name: 'Z app redesign')),
      );
      await tester.pump();
      expect(
        tester
            .widget<DesktopWorkspaceFiles>(find.byType(DesktopWorkspaceFiles))
            .workspace
            .id,
        alpha.id,
      );
      await tester.tap(find.byKey(WorkspacesPane.itemKey(beta.id)));
      await _awaitIo(
        tester,
        () => find.byKey(FileBrowser.itemKey('notes.md')).evaluate().isNotEmpty,
      );
      expect(find.byKey(FileBrowser.itemKey('notes.md')), findsOneWidget);
      expect(find.byKey(FileBrowser.itemKey('README.md')), findsNothing);
      expect(find.byType(Scaffold), findsOneWidget);
      final search = find.descendant(
        of: find.byKey(const ValueKey('workspace-desktop-search')),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'research');
      await tester.pump();
      expect(find.byKey(WorkspacesPane.itemKey(alpha.id)), findsNothing);
      expect(find.byKey(WorkspacesPane.itemKey(beta.id)), findsOneWidget);
      tester.view.physicalSize = const Size(600, 650);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-desktop-select')),
        findsOneWidget,
      );
      expect(find.byKey(FileBrowser.itemKey('notes.md')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('creates renames and deletes a workspace', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await _pumpUi(tester);

    // 默认工作区（用户 2026-10-04：常驻、不可删除）永远在列表里，所以这里不再是
    // 空状态。
    expect(find.byKey(WorkspacesPane.emptyKey), findsNothing);
    expect(
      find.byKey(WorkspacesPane.itemKey(Workspace.defaultId)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(WorkspacesPane.createKey));
    await _settleSheet(tester);
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<FormSheetActions>(find.byType(FormSheetActions)).onConfirm,
      isNull,
    );
    await tester.enterText(_nameField(), 'Alpha');
    await tester.pump();
    final createConfirm = find.byKey(
      const ValueKey<String>('workspaces-create-confirm'),
    );
    expect(tester.widget<FormSheetActions>(createConfirm).onConfirm, isNotNull);
    await _tapFormConfirm(
      tester,
      const ValueKey<String>('workspaces-create-confirm'),
    );
    await _awaitIo(tester, () => workspaces.workspaces.length >= 2);

    expect(userWorkspaces(), hasLength(1));
    final created = workspaces.workspaces.firstWhere(
      (workspace) => workspace.name == 'Alpha',
    );
    final id = created.id;
    expect(find.byKey(WorkspacesPane.itemKey(id)), findsOneWidget);
    expect(find.byType(IosNavRow), findsWidgets);

    final iconFinder = find.descendant(
      of: find.byKey(WorkspacesPane.itemKey(id)),
      matching: find.byIcon(Lucide.FolderCode),
    );
    expect(iconFinder, findsOneWidget);
    expect(tester.widget<Icon>(iconFinder).size, 20);
    final wellBox = tester.widget<SizedBox>(
      find.ancestor(of: iconFinder, matching: find.byType(SizedBox)).first,
    );
    expect(wellBox.width, 36);
    expect(wellBox.child, isA<Icon>());
    expect(wellBox.child, isNot(isA<Container>()));
    expect(wellBox.child, isNot(isA<DecoratedBox>()));

    await tester.ensureVisible(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await tester.tap(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await _settleSheet(tester);
    await _tapVisible(tester, find.text('Rename'));
    await _pumpUi(tester);
    await tester.enterText(_nameField(), 'Beta');
    await tester.pump();
    await _tapFormConfirm(
      tester,
      const ValueKey<String>('workspace-prompt-confirm'),
    );
    await _awaitIo(tester, () => workspaces.byId(id)?.name == 'Beta');

    expect(workspaces.byId(id)?.name, 'Beta');
    expect(find.text('Beta'), findsWidgets);

    await tester.ensureVisible(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await tester.tap(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await _settleSheet(tester);
    await _tapVisible(tester, find.text('Delete'));
    await _pumpUi(tester);
    await tester.tap(
      find.byKey(const ValueKey<String>('workspace-confirm-accept')),
    );
    await _awaitIo(
      tester,
      () => workspaces.byId(id) == null,
    );

    // 默认工作区还在（不可删除），所以列表不空、空状态不出现。
    expect(workspaces.byId(Workspace.defaultId), isNotNull);
    expect(userWorkspaces(), isEmpty);
    expect(find.byKey(WorkspacesPane.emptyKey), findsNothing);
  });

  testWidgets('ellipsis menu exposes rename settings and delete', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await _pumpUi(tester);
    await tester.tap(find.byKey(WorkspacesPane.createKey));
    await _settleSheet(tester);
    await tester.enterText(_nameField(), 'Alpha');
    await tester.pump();
    await _tapFormConfirm(
      tester,
      const ValueKey<String>('workspaces-create-confirm'),
    );
    await _awaitIo(tester, () => userWorkspaces().isNotEmpty);

    final id = userWorkspaces().single.id;
    await tester.ensureVisible(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await tester.tap(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await _settleSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byKey(WorkspacesPane.listKey)),
    )!;
    expect(find.text(l10n.workspaceFilesRename), findsOneWidget);
    expect(find.text(l10n.workspacesSettings), findsOneWidget);
    expect(find.text(l10n.workspaceFilesDelete), findsOneWidget);
  });

  testWidgets('showHeader false hides the in-pane create button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
          ),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: WorkspacesPane(showHeader: false),
            ),
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    expect(find.byKey(WorkspacesPane.createKey), findsNothing);
    // 默认工作区常驻，空状态不再出现（列表里至少有一条）。
    expect(find.byKey(WorkspacesPane.emptyKey), findsNothing);
    expect(
      find.byKey(WorkspacesPane.itemKey(Workspace.defaultId)),
      findsOneWidget,
    );
  });

  testWidgets('create sheet height follows content and shifts with insets', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await _pumpUi(tester);

    await tester.tap(find.byKey(WorkspacesPane.createKey));
    await _settleSheet(tester);

    final closed = tester.getSize(find.byType(FormSheet)).height;
    expect(closed, lessThanOrEqualTo(900 * 0.9 + 1));
    expect(closed, greaterThan(120));

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final open = tester.getSize(find.byType(FormSheet)).height;
    // The sheet grows by the keyboard inset, but never past its 90% of
    // screen max height (showFormSheet caps at 0.9 * 900 = 810). The
    // isolated-workspace row made the closed sheet tall enough (527.6)
    // that closed + 300 = 827.6 would exceed the cap.
    expect(open, closeTo(math.min(closed + 300, 900 * 0.9), 2));

    const keyboardTop = 600.0;
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThan(keyboardTop),
    );
    expect(
      tester.getRect(find.byType(FormSheetActions)).bottom,
      lessThanOrEqualTo(keyboardTop + 0.5),
    );
  });

  testWidgets('workspaces dialog lists the pinned default workspace', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
          ),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: GestureDetector(
                    onTap: () => openWorkspacesPage(context),
                    child: const Text('open-workspaces'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await _pumpUi(tester);
    await tester.tap(find.text('open-workspaces'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final l10n = AppLocalizations.of(
      tester.element(find.text('open-workspaces')),
    )!;
    // 默认工作区常驻且不可删除：对话框里一定看得到它，空状态不再出现。
    expect(find.byKey(WorkspacesPane.emptyKey), findsNothing);
    expect(find.text('默认工作区'), findsWidgets);
    expect(find.text(l10n.workspaceMgmtNewWorkspace), findsWidgets);
  });

  testWidgets('workspace settings row uses default working directory label', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await _pumpUi(tester);
    await tester.tap(find.byKey(WorkspacesPane.createKey));
    await _settleSheet(tester);
    await tester.enterText(_nameField(), 'Alpha');
    await tester.pump();
    await _tapFormConfirm(
      tester,
      const ValueKey<String>('workspaces-create-confirm'),
    );
    await _awaitIo(tester, () => userWorkspaces().isNotEmpty);

    final id = userWorkspaces().single.id;
    await tester.ensureVisible(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await tester.tap(find.byKey(WorkspacesPane.itemMoreKey(id)));
    await _settleSheet(tester);
    await _tapVisible(tester, find.text('Settings'));
    await _settleSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byKey(WorkspacesPane.listKey)),
    )!;
    expect(l10n.workspacesDefaultCwd, l10n.workspaceMgmtPickCwdTitle);
    expect(find.text(l10n.workspacesDefaultCwd), findsOneWidget);
  });

  test('WorkspaceMgmtIconWell symbol is gone', () {
    final page = File(
      'lib/features/workspace/pages/workspaces_page.dart',
    ).readAsStringSync();
    final settings = File(
      'lib/features/workspace/pages/workspace_settings_page.dart',
    ).readAsStringSync();
    final basic = File(
      'lib/features/assistant/pages/assistant_settings_edit_basic_tab.dart',
    ).readAsStringSync();
    expect(page.contains('WorkspaceMgmtIconWell'), isFalse);
    expect(settings.contains('WorkspaceMgmtIconWell'), isFalse);
    expect(basic.contains('WorkspaceMgmtIconWell'), isFalse);
    expect(page.contains('showWorkspaceSheetOrDialog'), isFalse);
  });
}
