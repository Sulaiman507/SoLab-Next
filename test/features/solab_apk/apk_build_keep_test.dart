import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 「保留成品」入口（第 12 轮）：\`keepBuild\` 过去写死 keep=true 却全仓零调用者
/// （docs/Solab.md「用户明确要求保留的文件不能被自动清理」因此不可达）。
/// 本文件钉住新的可逆 API \`setBuildKeep\` 与 cleanup_apk_builds 的
/// keep/release 参数：dryRun 只预览不落盘，执行时写台账并真的保住文件。
const _assistant = Assistant(
  id: 'keep-audit',
  name: 'Keep audit',
  localToolIds: <String>[
    LocalToolNames.apkCleanupBuilds,
    LocalToolNames.apkListBuilds,
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory appDataDir;

  setUp(() async {
    appDataDir = await Directory.systemTemp.createTemp('kelivo_keep_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathProviderChannel,
          (call) async => appDataDir.path,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
  });

  test('setBuildKeep 按完整路径标记/取消，重复调用不重复计数', () async {
    SharedPreferences.setMockInitialValues({});
    const output = '/storage/emulated/0/MT2/成品.apk';
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'input.apk',
      output: output,
    );

    expect(await ApkWorkspaceBindingService.setBuildKeep(output, true), 1);
    var builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single['keep'], isTrue);
    // 幂等：已是 keep 不重复写
    expect(await ApkWorkspaceBindingService.setBuildKeep(output, true), 0);

    expect(await ApkWorkspaceBindingService.setBuildKeep(output, false), 1);
    builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single.containsKey('keep'), isFalse);
    // 幂等：本来就没标记
    expect(await ApkWorkspaceBindingService.setBuildKeep(output, false), 0);
  });

  test('setBuildKeep 支持只给文件名；无匹配返回 0 且不动台账', () async {
    SharedPreferences.setMockInitialValues({});
    const output = '/storage/emulated/0/MT2/会员修改.apk';
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'input.apk',
      output: output,
    );

    expect(await ApkWorkspaceBindingService.setBuildKeep('会员修改.apk', true), 1);
    expect(
      (await ApkWorkspaceBindingService.readBuilds()).single['keep'],
      isTrue,
    );

    expect(
      await ApkWorkspaceBindingService.setBuildKeep('/nope/没有这个.apk', true),
      0,
    );
    expect(await ApkWorkspaceBindingService.setBuildKeep('   ', true), 0);
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds, hasLength(1));
    expect(builds.single['output'], output);
  });

  test('cleanupToBaseline 保住 keep=true 的产物、清掉其余中间包', () async {
    final dir = await Directory.systemTemp.createTemp('kelivo_keep_cleanup_');
    addTearDown(() => dir.delete(recursive: true));
    final source = await Directory.systemTemp.createTemp('kelivo_keep_src_');
    addTearDown(() => source.delete(recursive: true));

    final keeper = File(p.join(dir.path, '会员修改_v1.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    // 活动修改目标（activeApkPath）本身就会被保留，必须再记一条把它顶走，
    // 否则这条用例证明不了 keep 标记的作用。
    final active = File(p.join(dir.path, '当前目标_v2.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    final junk = File(p.join(dir.path, '其他_v3.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: dir.path,
    });
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: p.join(source.path, 'src.apk'),
      output: keeper.path,
      operation: 'dex_patch',
    );
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: p.join(source.path, 'src.apk'),
      output: active.path,
      operation: 'dex_patch',
    );
    expect(
      await ApkWorkspaceBindingService.activeApkPath(),
      active.path,
      reason: '第二条 patch 记录把活动目标顶到 active.apk',
    );

    // 注：cleanupToBaseline 收尾会 pruneMissingArtifacts，删掉的记录会被剪枝，
    // 所以「不写 keep 就保不住」的反证只能靠临时改代码（TEMP 反证），
    // 不能在同一条用例里先跑一次无 keep 的清理。
    expect(await ApkWorkspaceBindingService.setBuildKeep(keeper.path, true), 1);
    final deleted = await ApkWorkspaceBindingService.cleanupToBaseline();

    expect(keeper.existsSync(), isTrue, reason: 'keep=true 的产物必须活下来');
    expect(active.existsSync(), isTrue, reason: '活动目标本来就不清');
    expect(junk.existsSync(), isFalse, reason: '未标记的中间包照旧清掉');
    expect(deleted, contains(junk.path));
    expect(deleted, isNot(contains(keeper.path)));
  });

  test('cleanup_apk_builds 的 keep/release：dryRun 不落盘、执行时落盘并保住文件', () async {
    final dir = await Directory.systemTemp.createTemp('kelivo_keep_tool_');
    addTearDown(() => dir.delete(recursive: true));
    final keeper = File(p.join(dir.path, '会员修改_v1.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    final protected = File(p.join(dir.path, '保留的_v3.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    final junk = File(p.join(dir.path, '其他_v2.apk'))
      ..writeAsBytesSync(<int>[0x50]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: dir.path,
    });
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: '/tmp/src.apk',
      output: keeper.path,
      operation: 'dex_patch',
    );

    Future<Map<String, dynamic>> call(Map<String, dynamic> args) async {
      final raw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkCleanupBuilds,
        args,
        _assistant,
      );
      expect(raw, isNotNull);
      return jsonDecode(raw!) as Map<String, dynamic>;
    }

    Set<String> candidatePaths(Map<String, dynamic> res) =>
        (res['candidates'] as List<dynamic>)
            .cast<Map<dynamic, dynamic>>()
            .map((c) => c['path'] as String)
            .toSet();

    // 0) 对照：不带 keep 时，两个未索引中间包都在候选里。
    final control = await call(<String, dynamic>{'dryRun': true});
    expect(
      candidatePaths(control),
      containsAll(<String>[protected.path, junk.path]),
    );

    // 1) dryRun + keep：点名的未索引文件不进候选，台账不动。
    final preview = await call(<String, dynamic>{
      'dryRun': true,
      'keep': <String>[p.basename(protected.path)],
    });
    expect(candidatePaths(preview), isNot(contains(protected.path)));
    expect(candidatePaths(preview), contains(junk.path));
    expect(preview['keepApplied'], isEmpty, reason: '未索引 → 不是台账命中');
    expect(preview['keepUnindexed'], <String>[p.basename(protected.path)]);
    expect(preview.containsKey('keepUnmatched'), isFalse);
    // 第 63 项：payload 里点名的下一步工具必须真存在（曾误写 apk_list_builds）。
    expect(
      preview['keepNote'],
      contains('list_apk_builds'),
      reason: '模型面文案必须点名真实工具 list_apk_builds',
    );
    expect(preview['keepNote'], isNot(contains('apk_list_builds')));
    var builds = await ApkWorkspaceBindingService.readBuilds();
    expect(
      builds.single.containsKey('keep'),
      isFalse,
      reason: 'dryRun 是只读契约，不得写台账',
    );

    // 2) dryRun + keep 台账内的产物：只报告命中，同样不落盘。
    final preview2 = await call(<String, dynamic>{
      'dryRun': true,
      'keep': <String>[p.basename(keeper.path)],
    });
    expect(preview2['keepApplied'], <String>[p.basename(keeper.path)]);
    builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single.containsKey('keep'), isFalse);

    // 3) 执行：keep 写台账 + 保住两个文件，未点名的中间包照删。
    // keep/release 属于「修改参数」，凭证与参数绑定，必须用同一组参数取凭证。
    final keepBoth = <String>[
      p.basename(keeper.path),
      p.basename(protected.path),
    ];
    final preview3 = await call(<String, dynamic>{
      'dryRun': true,
      'keep': keepBoth,
    });
    final exec = await call(<String, dynamic>{
      'dryRun': false,
      'confirm': true,
      'previewToken': preview3['previewToken'],
      'keep': keepBoth,
    });
    expect(exec['ok'], isTrue, reason: jsonEncode(exec));
    expect(keeper.existsSync(), isTrue, reason: 'keep 的产物不能被删');
    expect(protected.existsSync(), isTrue);
    expect(junk.existsSync(), isFalse);
    expect(exec['deleted'], contains(junk.path));
    expect(
      (exec['keepUpdated'] as Map<dynamic, dynamic>)['kept'],
      <String>[p.basename(keeper.path)],
    );
    expect(exec['keepUnindexed'], <String>[p.basename(protected.path)]);
    builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single['keep'], isTrue);

    // 4) release：撤销保护后重新进入候选，执行后台账标记消失。
    final releasePreview = await call(<String, dynamic>{
      'dryRun': true,
      'release': <String>[p.basename(keeper.path), p.basename(protected.path)],
    });
    expect(releasePreview['releaseApplied'], <String>[p.basename(keeper.path)]);
    expect(
      releasePreview['releaseUnmatched'],
      <String>[p.basename(protected.path)],
      reason: '未索引的文件没有标记可撤销',
    );
    expect(candidatePaths(releasePreview), contains(protected.path));

    final released = await call(<String, dynamic>{
      'dryRun': false,
      'confirm': true,
      'previewToken': releasePreview['previewToken'],
      'release': <String>[p.basename(keeper.path), p.basename(protected.path)],
    });
    expect(released['ok'], isTrue);
    // 第 63 项：未命中台账时的补救路径（执行分支才有带 note 的 map）必须点名真实工具。
    expect(
      (released['keepUnmatched'] as Map<dynamic, dynamic>)['note'],
      contains('list_apk_builds'),
      reason: '曾误写 apk_list_builds，模型照着调用会得到 TOOL_NOT_FOUND',
    );
    expect(
      (released['keepUnmatched'] as Map<dynamic, dynamic>)['note'],
      isNot(contains('apk_list_builds')),
    );
    builds = await ApkWorkspaceBindingService.readBuilds();
    expect(
      builds.single.containsKey('keep'),
      isFalse,
      reason: 'release 必须把 keep 标记从台账里去掉',
    );
    expect(protected.existsSync(), isFalse, reason: '撤销保护后不再豁免清理');
    expect(keeper.existsSync(), isTrue, reason: '台账内产物不在默认级候选里');
  });

}
