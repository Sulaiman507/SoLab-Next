import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 原包命名启发式回归：用户导入的原包可能本来就带 _v1 / _signed 这类后缀。
/// `_resolveOriginalPath` 不能因此认不出原包而整场放弃清理（original_apk_missing），
/// 也不能在台账只声明了派生名中间包时把它当原包留下、把别的文件删掉。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory appDataDir;
  late Directory workspace;

  setUp(() async {
    appDataDir = await Directory.systemTemp.createTemp('kelivo_orig_name_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          return appDataDir.path;
        });
    workspace = await Directory.systemTemp.createTemp('solab_orig_name_');
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    for (final dir in [appDataDir, workspace]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  File apk(String name) =>
      File('${workspace.path}${Platform.pathSeparator}$name');

  Future<void> seed(List<String> names) async {
    for (final name in names) {
      await apk(name).writeAsBytes([0x50]);
    }
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: workspace.path,
    });
  }

  test('original named like an intermediate (_v1) is still recognized', () async {
    final original = apk('demo_v1.apk');
    final intermediate = apk('demo_v1_dexpatch.apk');
    final signed = apk('demo_v1_signed.apk');
    await seed(['demo_v1.apk', 'demo_v1_dexpatch.apk', 'demo_v1_signed.apk']);
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: original.path,
      output: intermediate.path,
      operation: 'smali_patch',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: intermediate.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue, reason: 'error=${result['error']}');
    expect(result['kept'], containsAll([original.path, signed.path]));
    expect(await original.exists(), isTrue);
    expect(await signed.exists(), isTrue);
    expect(await intermediate.exists(), isFalse);
  });

  test('original named like a signed artifact (_signed) is still recognized',
      () async {
    final original = apk('app_signed.apk');
    final intermediate = apk('app_signed_dexpatch.apk');
    final signed = apk('app_signed_final_signed.apk');
    await seed([
      'app_signed.apk',
      'app_signed_dexpatch.apk',
      'app_signed_final_signed.apk',
    ]);
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: original.path,
      output: intermediate.path,
      operation: 'smali_patch',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: intermediate.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue, reason: 'error=${result['error']}');
    expect(result['kept'], containsAll([original.path, signed.path]));
    expect(await original.exists(), isTrue);
    expect(await intermediate.exists(), isFalse);
  });

  test('a derived-looking intermediate is not adopted when the root is gone',
      () async {
    final stale = apk('demo_dexpatch.apk');
    final signed = apk('demo_signed.apk');
    await seed(['demo_dexpatch.apk', 'demo_signed.apk']);
    final ghost =
        '${workspace.path}${Platform.pathSeparator}ghost_original.apk';
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: ghost,
      output: stale.path,
      operation: 'smali_patch',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: stale.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isFalse);
    expect(result['error'], 'original_apk_missing');
    // 拒绝清理时必须一个文件都不动（fail-safe 的落点）。
    expect(await stale.exists(), isTrue);
    expect(await signed.exists(), isTrue);
  });

  test('plain-named original keeps the historic cleanup semantics', () async {
    final original = apk('demo.apk');
    final intermediate = apk('demo_dexpatch.apk');
    final signed = apk('demo_signed.apk');
    await seed(['demo.apk', 'demo_dexpatch.apk', 'demo_signed.apk']);
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: original.path,
      output: intermediate.path,
      operation: 'smali_patch',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: intermediate.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue, reason: 'error=${result['error']}');
    expect(await original.exists(), isTrue);
    expect(await signed.exists(), isTrue);
    expect(await intermediate.exists(), isFalse);
  });
}
