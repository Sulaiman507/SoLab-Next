import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_toolchain_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// M-11: ApkToolchainService.fileOps injects allowedRoots for the native
/// containment check. Non-isolated calls carry resolutionRoots(); isolated
/// workspaces carry only the isolated root (the global workbench dir is
/// outside the isolation boundary); a caller-supplied allowedRoots key is
/// always overwritten.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workbench;
  late Directory isolatedRoot;
  late List<Map<Object?, Object?>> requests;

  const channel = MethodChannel('solab/workspace');

  setUp(() async {
    workbench = await Directory.systemTemp.createTemp('file_ops_roots_wb_');
    isolatedRoot = await Directory.systemTemp.createTemp('file_ops_roots_iso_');
    requests = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'fileOps');
          requests.add(Map<Object?, Object?>.from(call.arguments as Map));
          return <String, dynamic>{'ok': true, 'action': 'read'};
        });
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: workbench.path,
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await workbench.exists()) await workbench.delete(recursive: true);
    if (await isolatedRoot.exists()) {
      await isolatedRoot.delete(recursive: true);
    }
  });

  test('non-isolated fileOps carries resolutionRoots', () async {
    final result = await ApkToolchainService.fileOps({
      'action': 'read',
      'path': '${workbench.path}/a.txt',
    });
    expect(result.ok, isTrue);
    expect(requests, hasLength(1));
    expect(requests.single['allowedRoots'], [workbench.path]);
  });

  test('caller-supplied allowedRoots is overwritten', () async {
    await ApkToolchainService.fileOps({
      'action': 'read',
      'path': '${workbench.path}/a.txt',
      'allowedRoots': ['/'],
    });
    expect(requests.single['allowedRoots'], [workbench.path]);
  });

  test('isolated workspace carries only the isolated root', () async {
    await ApkWorkspaceBindingService.runInWorkspaceRoot(
      isolatedRoot.path,
      () => ApkToolchainService.fileOps({
        'action': 'read',
        'path': '${isolatedRoot.path}/a.txt',
      }),
      id: 'iso-1',
      force: true,
      isolated: true,
    );
    expect(requests.single['allowedRoots'], [isolatedRoot.path]);
  });
}
