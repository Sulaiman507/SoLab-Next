import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 多 App 统一根下的收尾清理「越界删数」防护（2026-09-29）。
///
/// 根级文件过去只凭命名正则判中间包：用户放进统一根的 我的备份_signed.apk
/// 会与 SoLab 自己的中间包一起被物理删除，不可恢复。现在加台账归属双条件
/// （命名像中间包 + 台账里有 signed != true 的 output 记录），且签名成品
/// （任一 App 的交付物）永不在根级按名删除——本文件锁死这条语义。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('kelivo_root_gate_');
  });

  tearDown(() async {
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  test('统一根只删台账归属的未签名中间包，用户文件与外 App 成品留存', () async {
    // 别的 App 的工作区 → 触发「多 App 统一根」判定（≥2 个 input/work/out 标记）。
    for (final marker in const ['input', 'work', 'out']) {
      await Directory(
        p.join(root.path, 'OtherApp', marker),
      ).create(recursive: true);
    }

    final original = File(p.join(root.path, '源包.apk'));
    final intermediate = File(p.join(root.path, '源包_dexpatch.apk'));
    final finalApk = File(p.join(root.path, '源包_signed.apk'));
    final userFile = File(p.join(root.path, '我的备份_signed.apk'));
    final foreignFinal = File(p.join(root.path, '别的App_signed.apk'));
    for (final file in [
      original,
      intermediate,
      finalApk,
      userFile,
      foreignFinal,
    ]) {
      await file.writeAsBytes(const [0x50, 0x4b, 0x03, 0x04]);
    }

    final otherOut = p.join(root.path, 'OtherApp', 'out', 'x.apk');
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: root.path,
      'apk_mod_build_index_v1': jsonEncode([
        {
          'output': finalApk.path,
          'input': intermediate.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'build',
          'signed': true,
          'modificationInputReady': true,
          'timestamp': 2,
        },
        {
          'output': intermediate.path,
          'input': original.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'patch',
          'signed': false,
          'timestamp': 1,
        },
        {
          'output': foreignFinal.path,
          'input': otherOut,
          'rootSource': otherOut,
          'kind': 'build',
          'signed': true,
          'timestamp': 0,
        },
      ]),
    });
    await ApkWorkspaceBindingService.setActiveApkPath(finalApk.path);

    final result = await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue);
    expect(await intermediate.exists(), isFalse, reason: '台账归属的中间包要清掉');
    expect(await finalApk.exists(), isTrue, reason: '当前成品保留');
    expect(await original.exists(), isTrue, reason: '原包保留');
    expect(
      await userFile.exists(),
      isTrue,
      reason: '用户自建文件（命名像中间包）不得按名删除',
    );
    expect(
      await foreignFinal.exists(),
      isTrue,
      reason: '别的 App 的签名成品不得按名删除',
    );
    final skipped =
        (result['skippedUnownedGenerated'] as List?)?.cast<String>() ??
            const <String>[];
    expect(skipped, contains(userFile.path));
    // 别的 App 的签名成品不在 skipped 里：它是台账有归属的签名成品
    // （signed == true），按 M16 口径进 kept、不是“无归属跳过”——
    // 旧断言在 M16（2026-11-24，每条链的签名成品都进 kept）落地后即已
    // 过时（旧代码同样失败，已在副本上验证）；“成品留存”本身由上面的
    // exists 断言锁死。
    expect(skipped, isNot(contains(foreignFinal.path)));
  });
}
