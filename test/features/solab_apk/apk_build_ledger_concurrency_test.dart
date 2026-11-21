import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 台账并发写回归（2026-09-28 审查 P1-2）：
/// readBuilds → 改 → _writeBuilds 不是原子操作。修复前两个并发 recorder 各自
/// 读到同一份数组，后写的整份覆盖前者 → 先登记的产物链条目静默丢失
/// （违反 R3「产物链绑定以本地台账为准」）。修复后所有写入口走
/// _withBuildsLock 排队（且锁内嵌套调用不死锁）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('并发登记的多个产物全部留在台账里（不互相覆盖）', () async {
    final directory = await Directory.systemTemp.createTemp('solab_ledger_cc_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    const count = 12;
    final outputs = <String>[
      for (var i = 0; i < count; i++)
        '${directory.path}${Platform.pathSeparator}out_$i.apk',
    ];
    // 全部同步发起（不 await），制造读-改-写重叠窗口。
    final pending = <Future<void>>[
      for (final output in outputs)
        ApkWorkspaceBindingService.recordPatchArtifact(
          source: '${directory.path}${Platform.pathSeparator}source.apk',
          output: output,
          operation: 'patch_apk_manifest',
        ),
    ];
    await Future.wait(pending);

    final builds = await ApkWorkspaceBindingService.readBuilds();
    final recorded = builds.map((b) => b['output']).toSet();
    for (final output in outputs) {
      expect(recorded.contains(output), isTrue, reason: '丢失产物链条目: $output');
    }
    expect(builds, hasLength(count));
  });

  test('锁内嵌套调用不死锁（recordSignedBuild 内部会再写台账）', () async {
    final directory = await Directory.systemTemp.createTemp('solab_ledger_re_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    final signed = '${directory.path}${Platform.pathSeparator}demo_signed.apk';
    // 修复前这里的嵌套写会等自己的锁 → 永久挂起，被 timeout 捕获。
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: '${directory.path}${Platform.pathSeparator}demo.apk',
      output: signed,
    ).timeout(const Duration(seconds: 10));
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single['output'], signed);
    expect(builds.single['signed'], isTrue);
  });

  test('并发的两个 recordSignedBuild 都留在台账里（active 指向最后一次）', () async {
    final directory = await Directory.systemTemp.createTemp('solab_ledger_sb_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final sep = Platform.pathSeparator;
    final original = '${directory.path}$sep原包.apk';
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    final first = '${directory.path}$sep原包_signed.apk';
    final second = '${directory.path}$sep原包_v2_signed.apk';
    // 同一时刻发起两次签名登记：修复前第二次会读到空台账并把第一条盖掉。
    await Future.wait(<Future<void>>[
      ApkWorkspaceBindingService.recordSignedBuild(
        source: original,
        output: first,
      ).timeout(const Duration(seconds: 15)),
      ApkWorkspaceBindingService.recordSignedBuild(
        source: original,
        output: second,
      ).timeout(const Duration(seconds: 15)),
    ]);

    final builds = await ApkWorkspaceBindingService.readBuilds();
    final recorded = builds.map((b) => b['output']).toSet();
    expect(recorded.contains(first), isTrue, reason: '第一条签名条目被并发写丢');
    expect(recorded.contains(second), isTrue, reason: '第二条签名条目被并发写丢');
    final active = await ApkWorkspaceBindingService.activeApkPath();
    expect(<String?>[first, second].contains(active), isTrue);
  });
}
