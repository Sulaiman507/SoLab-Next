import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/solab_apk/services/apk_task_chain_service.dart';

/// 审计 M-03：VERIFY_ARTIFACT 曾从未过滤的全局台账解析目标——隔离工作区内
/// 会验证/汇报别的空间的产物。修复后：台账按 workspaceId 过滤 + 解析出的
/// 目标必须落在当前隔离根内，否则拒绝（`isolated_target_outside_root`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory rootA;
  late Directory rootB;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    rootA = await Directory.systemTemp.createTemp('m03_ws_a_');
    rootB = await Directory.systemTemp.createTemp('m03_ws_b_');
    // 台账的 exists 由 readBuilds() 按真实 stat 重算——文件必须真实存在，
    // 否则条目会被标注 missing ويتجاهلها回退循环。
    File('${rootA.path}/app.apk').createSync();
    File('${rootB.path}/app.apk').createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('solab/workspace'),
          (call) async =>
              <String, Object?>{'ok': false, 'error': 'unmocked'},
        );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('solab/workspace'),
          null,
        );
    try {
      await rootA.delete(recursive: true);
    } catch (_) {}
    try {
      await rootB.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> seedBuilds(List<Map<String, dynamic>> builds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('apk_mod_build_index_v1', jsonEncode(builds));
  }

  Future<Map<String, dynamic>> runVerify({required bool isolated}) {
    return ProjectScope.run(
      'ws-A',
      rootA.path,
      () => ApkTaskChainService.run(
        command: ApkTaskChainService.verifyArtifact,
        args: <String, dynamic>{},
      ),
      force: true,
      isolated: isolated,
    );
  }

  test('隔离工作区：台账里只有别的空间的产物时不汇报它', () async {
    await seedBuilds([
      <String, dynamic>{
        'output': '${rootB.path}/app.apk',
        'source': '${rootB.path}/app.apk',
        'signed': true,
        'exists': true,
        'workspaceId': 'ws-B',
      },
    ]);
    final result = await runVerify(isolated: true);
    // 台账过滤层已把外空间条目滤掉——结果里 anywhere 不应出现根外路径。
    expect(jsonEncode(result), isNot(contains('${rootB.path}/app.apk')));
  });

  test('隔离工作区：显式传根外 apkPath 时拒绝', () async {
    final result = await ProjectScope.run(
      'ws-A',
      rootA.path,
      () => ApkTaskChainService.run(
        command: ApkTaskChainService.verifyArtifact,
        args: <String, dynamic>{'apkPath': '${rootB.path}/app.apk'},
      ),
      force: true,
      isolated: true,
    );
    expect(result['ok'], isFalse);
    expect(result['error'], 'isolated_target_outside_root');
  });

  test('非隔离工作区：同一台账可验证（行为不变）', () async {
    await seedBuilds([
      <String, dynamic>{
        'output': '${rootB.path}/app.apk',
        'source': '${rootB.path}/app.apk',
        'signed': true,
        'exists': true,
        'workspaceId': 'ws-B',
      },
    ]);
    final result = await runVerify(isolated: false);
    expect(result['error'], isNull);
    final probes = result['probes'] as List;
    expect(probes.first['target'], '${rootB.path}/app.apk');
  });

  test('隔离工作区：本空间的产物正常验证', () async {
    await seedBuilds([
      <String, dynamic>{
        'output': '${rootA.path}/app.apk',
        'source': '${rootA.path}/app.apk',
        'signed': true,
        'exists': true,
        'workspaceId': 'ws-A',
      },
    ]);
    final result = await runVerify(isolated: true);
    expect(result['error'], isNull);
    final probes = result['probes'] as List;
    expect(probes.first['target'], '${rootA.path}/app.apk');
  });
}
