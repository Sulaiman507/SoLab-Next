import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory appDataDir;

  setUp(() async {
    // 报告存 AppData 文件（path_provider 指向临时目录）。
    appDataDir = await Directory.systemTemp.createTemp('kelivo_binding_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          return appDataDir.path;
        });
  });

  tearDown(() {
    // 经验浮现钩子必须逐测复位，避免污染其他测试的 resume state。
    ApkWorkspaceBindingService.verifiedExperiencePeek = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
  });

  test('taskResumeState surfaces verifiedExperience when hook hits', () async {
    SharedPreferences.setMockInitialValues({});
    ApkWorkspaceBindingService.verifiedExperiencePeek = () async =>
        <String, dynamic>{
          'availability': 'active',
          'title': '会员布尔置假',
          'appId': 'com.example.app',
        };
    final state = await ApkWorkspaceBindingService.taskResumeState();
    expect(state['verifiedExperience'], isNotNull);
    expect(
      (state['verifiedExperience'] as Map)['title'],
      '会员布尔置假',
    );
  });

  test('taskResumeState omits verifiedExperience on null/throw', () async {
    SharedPreferences.setMockInitialValues({});
    // 钩子未装：无键
    var state = await ApkWorkspaceBindingService.taskResumeState();
    expect(state.containsKey('verifiedExperience'), isFalse);
    // 钩子返回 null（无命中）：无键
    ApkWorkspaceBindingService.verifiedExperiencePeek = () async => null;
    state = await ApkWorkspaceBindingService.taskResumeState();
    expect(state.containsKey('verifiedExperience'), isFalse);
    // 钩子抛错：浮现是增强不是依赖，吞掉不影响其余键
    ApkWorkspaceBindingService.verifiedExperiencePeek =
        () async => throw StateError('boom');
    state = await ApkWorkspaceBindingService.taskResumeState();
    expect(state.containsKey('verifiedExperience'), isFalse);
    expect(state.containsKey('recentToolCheckpoints'), isTrue);
  });

  test('work directory uses one shared binding value', () async {
    SharedPreferences.setMockInitialValues({});

    await ApkWorkspaceBindingService.setWorkDir('/storage/emulated/0/MT2');
    expect(
      await ApkWorkspaceBindingService.workDir(),
      '/storage/emulated/0/MT2',
    );

    await ApkWorkspaceBindingService.clearWorkDir();
    expect(await ApkWorkspaceBindingService.workDir(), isNull);
  });

  test('build index registers signed builds directly', () async {
    SharedPreferences.setMockInitialValues({});

    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'input.apk',
      output: '/storage/emulated/0/MT2/会员修改.apk',
    );

    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single['output'], '/storage/emulated/0/MT2/会员修改.apk');
    expect(builds.single['signed'], isTrue);
    expect(builds.single['kind'], 'build');
  });

  test('re-registering a signed output keeps one current artifact record', () async {
    SharedPreferences.setMockInitialValues({});
    const output = '/storage/emulated/0/MT2/成品.apk';

    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'first.apk',
      output: output,
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'second.apk',
      output: output,
    );

    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds, hasLength(1));
    expect(builds.single['input'], 'second.apk');
    expect(builds.single['pendingMemoryStatus'], 'awaiting_user_verification');
  });

  test('signed build keeps the patch lineage root source', () async {
    final directory = await Directory.systemTemp.createTemp('kelivo_signed_');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final patched = File(
      '${directory.path}${Platform.pathSeparator}patched.apk',
    );
    final signed = File('${directory.path}${Platform.pathSeparator}signed.apk');
    await source.writeAsBytes([0x50]);
    await patched.writeAsBytes([0x50]);
    await signed.writeAsBytes([0x50]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: source.path,
      output: patched.path,
      operation: 'so_patch_into_apk',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: patched.path,
      output: signed.path,
    );

    final builds = await ApkWorkspaceBindingService.readBuilds();
    final build = builds.firstWhere((item) => item['output'] == signed.path);
    expect(build['rootSource'], source.path);
    expect(build['input'], patched.path);
    expect(build['pendingMemoryStatus'], 'awaiting_user_verification');
    expect(await patched.exists(), isTrue);
  });

  // D19/D20（2026-09-21 独立复验）：同名成品被重签覆盖时，挂在旧路径上的
  // 修改打点过去会静默消失（复验方实测数据丢失）。现在必须：①打点合并保留；
  // ②被取代的记录留档，而不是蒸发。
  test('re-signing over the same output keeps earlier pending changes', () async {
    final directory = await Directory.systemTemp.createTemp('kelivo_overwrite_');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final signed = File('${directory.path}${Platform.pathSeparator}成品.apk');
    await source.writeAsBytes([0x50]);
    await signed.writeAsBytes([0x50]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    // 第一次签名 → 在成品上打点（走 stagePendingChange：按 active 路径登记）
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: source.path,
      output: signed.path,
      outputSha256: 'sha-first',
    );
    await ApkWorkspaceBindingService.setActiveApkPath(signed.path);
    await ApkWorkspaceBindingService.stagePendingChange({
      'locator': 'zip_entry:lib/arm64-v8a/libapp.so@0xc8721c',
      'status': 'patched',
    });

    // 第二次签名到**同一路径**（复验方场景）
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: source.path,
      output: signed.path,
      outputSha256: 'sha-second',
    );

    final builds = await ApkWorkspaceBindingService.readBuilds();
    final current = builds.firstWhere((item) => item['output'] == signed.path);
    final locators = <String>[
      for (final change in (current['pendingChanges'] as List? ?? const []))
        if (change is Map) (change['locator'] ?? '').toString(),
    ];
    expect(
      locators,
      contains('zip_entry:lib/arm64-v8a/libapp.so@0xc8721c'),
      reason: '覆盖前的打点必须合并保留（D20：过去被静默丢弃）',
    );
    expect(current['overwroteSamePath'], isTrue, reason: '覆盖必须可自证');
    final superseded = current['supersededRecords'] as List?;
    expect(superseded, isNotNull);
    expect(superseded!.length, 1);
    expect(
      (superseded.single as Map)['outputSha256'],
      'sha-first',
      reason: '被取代记录的指纹要留档，便于追溯"上一版是什么"',
    );
  });

  test('first sign to a fresh path reports no overwrite', () async {
    SharedPreferences.setMockInitialValues({});
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'in.apk',
      output: '/tmp/out/成品.apk',
    );
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.single.containsKey('overwroteSamePath'), isFalse);
    expect(builds.single['pendingMemoryStatus'], 'awaiting_user_verification');
  });

  test('verified success cleanup keeps only original and final artifact', () async {
    final directory = await Directory.systemTemp.createTemp('solab_verified_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final patched = File(
      '${directory.path}${Platform.pathSeparator}temp${Platform.pathSeparator}patched.apk',
    );
    final signed = File(
      '${directory.path}${Platform.pathSeparator}out${Platform.pathSeparator}signed.apk',
    );
    final noise = File(
      '${directory.path}${Platform.pathSeparator}SoLab${Platform.pathSeparator}cache.bin',
    );
    // M1：与中间包同目录的用户笔记——旧 clean() 会整目录递归删掉它。
    final tempNote = File(
      '${directory.path}${Platform.pathSeparator}temp${Platform.pathSeparator}notes.txt',
    );
    for (final file in [source, patched, signed, noise, tempNote]) {
      await file.parent.create(recursive: true);
      await file.writeAsBytes([0x50]);
    }
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: source.path,
      output: patched.path,
      operation: 'so_patch_into_apk',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: patched.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();
    expect(result['ok'], isTrue);
    expect(await source.exists(), isTrue);
    expect(await signed.exists(), isTrue);
    expect(await patched.exists(), isFalse);
    // M1（2026-11-24 审计）：无台账归属的用户文件一律不动——旧断言
    // （noise 被删）锁的是「不在 kept 里就删」的旧语义，已随修复失效。
    expect(await noise.exists(), isTrue, reason: '无归属的用户文件不得删');
    expect(await tempNote.exists(), isTrue, reason: '中间包同目录的用户笔记不得删');
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds, hasLength(1));
    expect(builds.single['output'], signed.path);
  });

  test('verified success cleanup never deletes another app bare APK or user files', () async {
    // M1：根级布局 + 护栏只认目录——第二个 App 的原包以裸文件
    // other_v2.apk（名字还像生成型 _v2）躺在工作目录根下；旧 clean()
    // 会在第一个 App 验证成功时把它连同用户笔记一起删掉。
    final directory = await Directory.systemTemp.createTemp('solab_m1_root_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final sep = Platform.pathSeparator;
    String pathOf(String name) => '${directory.path}$sep$name';
    final originalA = File(pathOf('origA.apk'));
    final intermediateA = File(pathOf('midA_dexpatch.apk'));
    final signedA = File(pathOf('finalA_signed.apk'));
    final otherOriginal = File(pathOf('other_v2.apk'));
    final note = File(pathOf('notes.txt'));
    for (final file in [originalA, intermediateA, signedA, otherOriginal]) {
      await file.writeAsBytes([0x50]);
    }
    await note.writeAsString('user note');
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: originalA.path,
      output: intermediateA.path,
      operation: 'patch_apk_dex_methods',
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: intermediateA.path,
      output: signedA.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue, reason: '$result');
    expect(await intermediateA.exists(), isFalse, reason: '本链中间包应清');
    expect(await originalA.exists(), isTrue, reason: '原包保留');
    expect(await signedA.exists(), isTrue, reason: '成品保留');
    expect(await otherOriginal.exists(), isTrue,
        reason: '别的 App 的原包（裸文件、零台账归属）不得删');
    expect(await note.exists(), isTrue, reason: '用户文件不得删');
    expect(
      (result['skippedUnownedGenerated'] as List?) ?? const [],
      containsAll([otherOriginal.path, note.path]),
      reason: '无归属文件应在返回值里登记为故意跳过',
    );
  });

  test('verified success cleanup keeps keep=true intermediates', () async {
    // M2：用户明确 pin 住的中间包，验证后清理也不得删。
    final directory = await Directory.systemTemp.createTemp('solab_m2_keep_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final sep = Platform.pathSeparator;
    String pathOf(String name) => '${directory.path}$sep$name';
    final original = File(pathOf('orig.apk'));
    final intermediate = File(pathOf('mid_dexpatch.apk'));
    final signed = File(pathOf('final_signed.apk'));
    for (final file in [original, intermediate, signed]) {
      await file.writeAsBytes([0x50]);
    }
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: original.path,
      output: intermediate.path,
      operation: 'patch_apk_dex_methods',
    );
    expect(
      await ApkWorkspaceBindingService.setBuildKeep(intermediate.path, true),
      1,
    );
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: intermediate.path,
      output: signed.path,
    );

    final result =
        await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

    expect(result['ok'], isTrue, reason: '$result');
    expect(await intermediate.exists(), isTrue, reason: 'keep=true 不得删');
    expect(await original.exists(), isTrue);
    expect(await signed.exists(), isTrue);
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(
      builds.any((b) => b['output'] == intermediate.path),
      isTrue,
      reason: '被保留产物的台账条目也应保留',
    );
  });

  test(
    'SO write-back signing preserves the original across intermediate cleanup',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'solab_so_chain_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final source = File('${directory.path}${Platform.pathSeparator}demo.apk');
      final prepared = File(
        '${directory.path}${Platform.pathSeparator}demo_dexpatch.apk',
      );
      final structural = File(
        '${directory.path}${Platform.pathSeparator}demo_structural.apk',
      );
      final signed = File(
        '${directory.path}${Platform.pathSeparator}demo_signed.apk',
      );
      for (final file in [source, prepared, structural, signed]) {
        await file.writeAsBytes([0x50]);
      }
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });

      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: source.path,
        output: prepared.path,
        operation: 'signature_compatibility_normal',
      );
      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: prepared.path,
        output: structural.path,
        operation: 'so_patch_into_apk',
      );
      await ApkWorkspaceBindingService.recordSignedBuild(
        source: structural.path,
        output: signed.path,
      );
      final result =
          await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();

      expect(result['ok'], isTrue);
      expect(result['kept'], containsAll([source.path, signed.path]));
      expect(await source.exists(), isTrue);
      expect(await signed.exists(), isTrue);
      expect(await prepared.exists(), isFalse);
      expect(await structural.exists(), isFalse);
    },
  );

  test('missing build and file records can be pruned', () async {
    SharedPreferences.setMockInitialValues({});
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'input.apk',
      output: '/storage/emulated/0/MT2/missing.apk',
    );
    await ApkWorkspaceBindingService.recordFileArtifact(
      path: '/storage/emulated/0/MT2/missing.txt',
      operation: 'delete',
    );

    expect(
      await ApkWorkspaceBindingService.countMissingArtifacts(),
      <String, int>{'builds': 1, 'files': 1},
    );
    expect(
      await ApkWorkspaceBindingService.pruneMissingArtifacts(),
      <String, int>{'builds': 1, 'files': 1},
    );
    expect(await ApkWorkspaceBindingService.readBuilds(), isEmpty);
    expect(await ApkWorkspaceBindingService.readFileArtifacts(), isEmpty);
  });

  test('forgetArtifact removes the build record with its pending draft', () async {
    // 回归锁：file delete 冲销簿记时，挂在被删产物上的
    // pendingMemoryDraft/pendingMemoryStatus 随宿主记录一并消失
    //（复测实测残留「待验证修改」陈账）。草稿无独立 artifactPath，
    // 生命周期完全绑定宿主 build 记录。
    SharedPreferences.setMockInitialValues({});
    await ApkWorkspaceBindingService.recordSignedBuild(
      source: 'input.apk',
      output: '/ws/app-signed.apk',
    );
    // D6（2026-09-21）：返回体从 bool 改为 {status, inherited, ...}，断言随之
    // 收紧——不仅要"暂存成功"，还要确认这是**新方案**（未继承既有结论）。
    final staged = await ApkWorkspaceBindingService.stagePendingMemoryDraft({
      'title': 't',
      'solution': 's',
      'targets': <String>['Lcom/x/A;->m()V'],
    });
    expect(staged, isNotNull);
    expect(staged!['status'], 'awaiting_user_verification');
    expect(staged['inherited'], isFalse);
    // 宿主在，草稿在
    final before = await ApkWorkspaceBindingService.readBuilds();
    expect(
      before.single['pendingMemoryStatus'],
      'awaiting_user_verification',
    );

    expect(
      await ApkWorkspaceBindingService.forgetArtifact('/ws/app-signed.apk'),
      1,
    );
    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds, isEmpty, reason: '宿主记录连同草稿一并移除');
  });

  test(
    'active APK, builds and file artifacts are isolated by conversation',
    () async {
      final directory = await Directory.systemTemp.createTemp('kelivo_scope_');
      addTearDown(() => directory.delete(recursive: true));
      final first = File('${directory.path}${Platform.pathSeparator}first.apk');
      final second = File(
        '${directory.path}${Platform.pathSeparator}second.apk',
      );
      await first.writeAsBytes([0x50]);
      await second.writeAsBytes([0x50]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });

      await ApkWorkspaceBindingService.runInScope('conv-a', () async {
        await ApkWorkspaceBindingService.setActiveApkPath(first.path);
        await ApkWorkspaceBindingService.recordFileArtifact(
          path: first.path,
          operation: 'write',
        );
      });
      await ApkWorkspaceBindingService.runInScope('conv-b', () async {
        expect(await ApkWorkspaceBindingService.activeApkPath(), isNull);
        expect(await ApkWorkspaceBindingService.readFileArtifacts(), isEmpty);
        await ApkWorkspaceBindingService.setActiveApkPath(second.path);
      });
      await ApkWorkspaceBindingService.runInScope('conv-a', () async {
        expect(await ApkWorkspaceBindingService.activeApkPath(), first.path);
        expect(
          (await ApkWorkspaceBindingService.readFileArtifacts())
              .single['exists'],
          isTrue,
        );
        await first.delete();
        expect(
          (await ApkWorkspaceBindingService.readFileArtifacts())
              .single['exists'],
          isFalse,
        );
      });
    },
  );

  test('工具进度和 SO 产物可续接且按会话隔离', () async {
    final directory = await Directory.systemTemp.createTemp('kelivo_resume_');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final patched = File(
      '${directory.path}${Platform.pathSeparator}patched.apk',
    );
    final so = File('${directory.path}${Platform.pathSeparator}patched.so');
    await source.writeAsBytes([0x50]);
    await patched.writeAsBytes([0x51]);
    await so.writeAsBytes([0x7f, 0x45, 0x4c, 0x46]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    await ApkWorkspaceBindingService.runInScope('conv-a', () async {
      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: source.path,
        output: patched.path,
        operation: 'patch_apk_dex_methods',
      );
      await ApkWorkspaceBindingService.stagePendingChange({
        'locator': 'Lx/Vip;->level()I',
        'operation': 'force_return_constant',
      });
      await ApkWorkspaceBindingService.recordFileArtifact(
        path: so.path,
        source: patched.path,
        operation: 'so_build',
        metadata: const {'sourceEntry': 'lib/arm64-v8a/libapp.so'},
      );
      await ApkWorkspaceBindingService.recordToolCheckpoint(
        tool: 'dex_search',
        arguments: const {'action': 'auto', 'methodName': 'level'},
        result: '{"ok":true,"qualifiedId":"Lx/Vip;->level()I","returned":1}',
      );

      final state = await ApkWorkspaceBindingService.taskResumeState();
      expect(state['activeApk'], patched.path);
      final pending =
          (state['activeArtifact'] as Map)['pendingChanges'] as List;
      expect(pending, hasLength(2));
      expect(
        pending.whereType<Map>().any(
          (item) => item['locator'] == 'Lx/Vip;->level()I',
        ),
        isTrue,
      );
      expect((state['latestSoArtifact'] as Map)['path'], so.path);
      expect(state['recentToolCheckpoints'], hasLength(1));
      expect(state['hasResumableState'], isTrue);
    });

    await ApkWorkspaceBindingService.runInScope('conv-b', () async {
      final state = await ApkWorkspaceBindingService.taskResumeState();
      expect(state['activeApk'], isNull);
      expect(state['latestSoArtifact'], isNull);
      expect(state['recentToolCheckpoints'], isEmpty);
      expect(state['hasResumableState'], isFalse);
    });
  });

  test('构建台账跨作用域共享（互斥双模），resume 接管仍按会话隔离', () async {
    // 2026-09-13 互斥双模复查：agent 会话与 mcp-host 是互斥模式但共享同一
    // 工作目录的物理产物链。台账（含挂在其上的 pendingChanges 笔记）必须
    // 跨面可见；resume 兜底接管仍按 scope 戳隔离，新会话不接别会话的链。
    final directory = await Directory.systemTemp.createTemp('kelivo_dual_');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final patched = File(
      '${directory.path}${Platform.pathSeparator}patched.apk',
    );
    await source.writeAsBytes([0x50]);
    await patched.writeAsBytes([0x51]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    await ApkWorkspaceBindingService.runInScope('conv-a', () async {
      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: source.path,
        output: patched.path,
        operation: 'patch_apk_dex_methods',
      );
      await ApkWorkspaceBindingService.stagePendingChange({
        'locator': 'Lx/Vip;->level()I',
        'operation': 'force_return_constant',
      });
    });

    // MCP 面（mcp-host 作用域）：台账与笔记可见，且可在同一条链上续做。
    await ApkWorkspaceBindingService.runInScope('mcp-host', () async {
      final builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds, hasLength(1));
      expect(builds.single['output'], patched.path);
      expect(builds.single['scope'], 'conv-a');
      await ApkWorkspaceBindingService.setActiveApkPath(patched.path);
      expect(
        await ApkWorkspaceBindingService.stagePendingChange({
          'locator': 'Ly/Ad;->show()V',
          'operation': 'force_return_void',
        }),
        isTrue,
        reason: '跨模式应能在同一条台账条目上继续登记修改',
      );
      final changes =
          (await ApkWorkspaceBindingService.readBuilds()).single['pendingChanges']
              as List;
      // 1 条自动登记（patch_apk_dex_methods）+ conv-a 1 条 + mcp-host 1 条。
      expect(changes, hasLength(3));
    });

    // 新会话（conv-b）resume 仍干净：不自动接管 conv-a 的链。
    await ApkWorkspaceBindingService.runInScope('conv-b', () async {
      final state = await ApkWorkspaceBindingService.taskResumeState();
      expect(state['activeApk'], isNull);
      expect(state['hasResumableState'], isFalse);
    });

    // 原会话（conv-a）resume 仍能接管自己的链。
    await ApkWorkspaceBindingService.runInScope('conv-a', () async {
      final state = await ApkWorkspaceBindingService.taskResumeState();
      expect(state['activeApk'], patched.path);
    });
  });

  test('patch artifacts discard the replaced managed intermediate', () async {
    final directory = await Directory.systemTemp.createTemp('kelivo_patch_');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}${Platform.pathSeparator}source.apk');
    final outputDir = Directory(
      '${directory.path}${Platform.pathSeparator}kelivo_output',
    );
    await outputDir.create();
    final first = File('${outputDir.path}${Platform.pathSeparator}first.apk');
    final latest = File('${outputDir.path}${Platform.pathSeparator}latest.apk');
    await source.writeAsBytes([0x50]);
    await first.writeAsBytes([0x50]);
    await latest.writeAsBytes([0x50]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });

    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: source.path,
      output: first.path,
      operation: 'patch_apk_dex_methods',
    );
    final deleted = await ApkWorkspaceBindingService.recordPatchArtifact(
      source: first.path,
      output: latest.path,
      operation: 'patch_apk_manifest',
    );

    expect(deleted, [first.path]);
    expect(await source.exists(), isTrue);
    expect(await first.exists(), isFalse);
    expect(await latest.exists(), isTrue);
    expect(await ApkWorkspaceBindingService.activeApkPath(), latest.path);
    expect(await ApkWorkspaceBindingService.readBuilds(), hasLength(1));
  });

  test(
    'signature dependency follows the chain and missing files are marked',
    () async {
      final directory = await Directory.systemTemp.createTemp('kelivo_chain_');
      addTearDown(() => directory.delete(recursive: true));
      final source = File(
        '${directory.path}${Platform.pathSeparator}source.apk',
      );
      final outputDir = Directory(
        '${directory.path}${Platform.pathSeparator}kelivo_output',
      );
      await outputDir.create();
      final prepared = File(
        '${outputDir.path}${Platform.pathSeparator}prepared.apk',
      );
      final patched = File(
        '${outputDir.path}${Platform.pathSeparator}patched.apk',
      );
      await source.writeAsBytes([0x50]);
      await prepared.writeAsBytes([0x50]);
      await patched.writeAsBytes([0x50]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });

      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: source.path,
        output: prepared.path,
        operation: 'signature_compatibility_normal',
      );
      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: prepared.path,
        output: patched.path,
        operation: 'so_patch_into_apk',
      );

      var builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds.single['signatureCompatibility'], 'normal');
      expect(builds.single['modificationInputReady'], isTrue);
      expect(builds.single['eligibleAsNextInput'], isTrue);

      await patched.delete();
      builds = await ApkWorkspaceBindingService.readBuilds();
      expect(builds.single['exists'], isFalse);
      expect(builds.single['state'], 'missing');
      expect(builds.single['eligibleAsNextInput'], isFalse);
    },
  );

  test(
    'current report can be cleared when the work directory changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ApkWorkspaceService.saveReport({'fileName': 'old.apk'});

      await ApkWorkspaceService.clearReport();

      expect(await ApkWorkspaceService.readReport(), isNull);
    },
  );

  test(
    'workspace APK discovery is shared by the Agent and workbench',
    () async {
      final directory = await Directory.systemTemp.createTemp('kelivo_apk_');
      addTearDown(() => directory.delete(recursive: true));
      await File(
        '${directory.path}${Platform.pathSeparator}sample.apk',
      ).writeAsBytes([0x50, 0x4b]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });

      final apks = await ApkWorkspaceBindingService.listApks();

      expect(apks.single['name'], 'sample.apk');
    },
  );

  group('一级自动清理（改完即清中间包，免确认）', () {
    test('签名落地后删除全部生成型中间包，保留原包/成品/分析目录', () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_auto_clean_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final sep = Platform.pathSeparator;
      String pathOf(String name) => '${directory.path}$sep$name';
      final original = File(pathOf('原始.apk'));
      final intermediate = File(pathOf('app_dexpatch.apk'));
      final structural = File(pathOf('app_structural.apk'));
      final oldSigned = File(pathOf('app_1_signed.apk'));
      final signed = File(pathOf('最终_signed.apk'));
      final analysisDir = Directory(pathOf('分析目录'));
      final note = File(pathOf('说明.md'));
      for (final file in [original, intermediate, structural, oldSigned, signed]) {
        await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
      }
      await analysisDir.create();
      await note.writeAsString('保留');

      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      // M5：删除必须有台账血缘背书。直接种台账链（原包→中间包→结构包→
      // 旧成品→本次成品），active 故意不指本次成品（与 F-03 跨链口径一致），
      // 于是本次成品的直接输入不进 keeps，三件中间产物都按链祖先删；
      // 空台账的情形另见 M5 单测（一个也不删）。
      await ApkWorkspaceBindingService.replaceBuilds([
        {
          'output': signed.path,
          'input': oldSigned.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'build',
          'signed': true,
          'timestamp': 4,
        },
        {
          'output': oldSigned.path,
          'input': structural.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'build',
          'signed': true,
          'timestamp': 3,
        },
        {
          'output': structural.path,
          'input': intermediate.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'patch',
          'signed': false,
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
      ]);
      // 登记链：rootSource=原包，上一版本签名产物就是本次的“中间包”
      await ApkWorkspaceBindingService.cleanupIntermediateArtifacts(
        outputPath: signed.path,
      );

      expect(await intermediate.exists(), isFalse);
      expect(await structural.exists(), isFalse);
      expect(await oldSigned.exists(), isFalse,
          reason: '旧版成品是本轮的中间包，应清理');
      expect(await original.exists(), isTrue, reason: '原包必须保留');
      expect(await signed.exists(), isTrue, reason: '当前成品必须保留');
      expect(await analysisDir.exists(), isTrue, reason: '分析目录保留等确认后清理');
      expect(await note.exists(), isTrue, reason: '非生成文件不动');
    });

    test('台账为空时一级清理一个也不删（M5 fail-closed）', () async {
      // M5：新装/清数据后台账为空，签名后也不得按生成型命名删文件——
      // 用户自建的 app_v2.apk 同样匹配 _v\d+，零台账证据时不得动它。
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_auto_clean_empty_ledger_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final sep = Platform.pathSeparator;
      String pathOf(String name) => '${directory.path}$sep$name';
      final original = File(pathOf('原始.apk'));
      final userFile = File(pathOf('app_v2.apk'));
      final intermediate = File(pathOf('app_dexpatch.apk'));
      final signed = File(pathOf('最终_signed.apk'));
      for (final file in [original, userFile, intermediate, signed]) {
        await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
      }
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      // 故意不登记任何台账条目。

      final deleted =
          await ApkWorkspaceBindingService.cleanupIntermediateArtifacts(
            outputPath: signed.path,
          );

      expect(deleted, isEmpty, reason: '空台账不得按名删任何文件');
      expect(await userFile.exists(), isTrue, reason: '用户自建文件不得删');
      expect(await intermediate.exists(), isTrue,
          reason: '名字像中间包但零台账证据，也不得删');
      expect(await original.exists(), isTrue);
      expect(await signed.exists(), isTrue);
    });

    test('一级清理保留 keep=true 的链中间包、仍删同链其余中间包（M2）', () async {
      // M2：两条链并行（F-03 口径），A 链是本次签名链，B 链是 active 链；
      // A 链中间包 a_v1 被用户 pin 住，a_v2 不 pin。
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_auto_clean_keep_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final sep = Platform.pathSeparator;
      String pathOf(String name) => '${directory.path}$sep$name';
      final original = File(pathOf('原始.apk'));
      final chainAv1 = File(pathOf('app_A_v1.apk'));
      final chainAv2 = File(pathOf('app_A_v2.apk'));
      final chainAOut = File(pathOf('app_A_signed.apk'));
      final chainBv1 = File(pathOf('app_B_v1.apk'));
      final chainBOut = File(pathOf('app_B_signed.apk'));
      for (final file in [original, chainAv1, chainAv2, chainAOut, chainBv1, chainBOut]) {
        await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
      }
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      await ApkWorkspaceBindingService.replaceBuilds([
        {
          'output': chainAOut.path,
          'input': chainAv2.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'build',
          'signed': true,
          'timestamp': 5,
        },
        {
          'output': chainAv2.path,
          'input': chainAv1.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'patch',
          'signed': false,
          'timestamp': 4,
        },
        {
          'output': chainAv1.path,
          'input': original.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'patch',
          'signed': false,
          'timestamp': 3,
        },
        {
          'output': chainBOut.path,
          'input': chainBv1.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'build',
          'signed': true,
          'timestamp': 2,
        },
        {
          'output': chainBv1.path,
          'input': original.path,
          'source': original.path,
          'rootSource': original.path,
          'kind': 'patch',
          'signed': false,
          'timestamp': 1,
        },
      ]);
      await ApkWorkspaceBindingService.setActiveApkPath(chainBOut.path);
      expect(
        await ApkWorkspaceBindingService.setBuildKeep(chainAv1.path, true),
        1,
      );

      await ApkWorkspaceBindingService.cleanupIntermediateArtifacts(
        outputPath: chainAOut.path,
      );

      expect(await chainAv1.exists(), isTrue, reason: 'keep=true 不得删');
      expect(await chainAv2.exists(), isFalse, reason: '同链未 pin 的中间包应清');
      expect(await chainBv1.exists(), isTrue, reason: '另一条链的中间包保留');
      expect(await chainBOut.exists(), isTrue, reason: '另一条链的成品保留');
      expect(await chainAOut.exists(), isTrue, reason: '本次成品保留');
      expect(await original.exists(), isTrue, reason: '原包保留');
    });

    test('并行双链：签名链的自动清理不许删另一条链的中间包（报告 F-03）', () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_auto_clean_chain_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final sep = Platform.pathSeparator;
      String pathOf(String name) => '${directory.path}$sep$name';
      final original = File(pathOf('原始.apk'));
      final chainA = File(pathOf('app_A_v1.apk'));
      final chainAOut = File(pathOf('app_A_signed.apk'));
      final chainB = File(pathOf('app_B_v1.apk'));
      final chainBOut = File(pathOf('app_B_signed.apk'));
      for (final file in [original, chainA, chainAOut, chainB, chainBOut]) {
        await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
      }
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      // 两条链都登记：A 链（本次签名）与 B 链（另一条并行链）。
      await ApkWorkspaceBindingService.recordSignedBuild(
        source: chainA.path,
        output: chainAOut.path,
      );
      await ApkWorkspaceBindingService.recordSignedBuild(
        source: chainB.path,
        output: chainBOut.path,
      );

      await ApkWorkspaceBindingService.cleanupIntermediateArtifacts(
        outputPath: chainAOut.path,
      );

      expect(await chainA.exists(), isFalse, reason: '本链中间包应清');
      expect(await chainB.exists(), isTrue,
          reason: '另一条链的中间包不在本链祖先上，不许跨链删（F-03）');
      expect(await chainBOut.exists(), isTrue, reason: '另一条链的成品保留');
      expect(await chainAOut.exists(), isTrue, reason: '本次成品保留');
      expect(await original.exists(), isTrue, reason: '原包保留');
    });

    test('命名判定只认生成后缀，普通 apk 不动', () {
      expect(
        ApkWorkspaceBindingService.isGeneratedArtifactName('app_dexpatch.apk'),
        isTrue,
      );
      expect(
        ApkWorkspaceBindingService.isGeneratedArtifactName('万能乐器_signed.apk'),
        isTrue,
      );
      expect(
        ApkWorkspaceBindingService.isGeneratedArtifactName('原始.apk'),
        isFalse,
      );
      expect(
        ApkWorkspaceBindingService.isGeneratedArtifactName('会员修改.apk'),
        isFalse,
      );
    });
  });

  group('D5 验证后清理按源包分层（可复用缓存不陪葬）', () {
    /// 造一个"完整 patch + verify 收尾"的现场：原包 + 签名成品 + 台账，
    /// 外加 <工作目录>/SoLab/blutter/v1（jobs/results/索引）与 SoLab/cache
    /// 两处昂贵派生数据，以及一个一次性中间包。
    Future<
      ({Directory dir, File original, File signed, File intermediate})
    >
    prepareScene() async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_d5_layered_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final sep = Platform.pathSeparator;
      String pathOf(String name) => '${directory.path}$sep$name';

      final original = File(pathOf('原包.apk'));
      final signed = File(pathOf('原包_signed.apk'));
      final intermediate = File(pathOf('app_dexpatch.apk'));
      for (final file in [original, signed, intermediate]) {
        await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0x11, 0x22]);
      }
      // 昂贵派生数据：blutter 产物（含 result.json 与索引）与派生缓存
      final blutterResult = File(
        '${directory.path}$sep'
        'SoLab${sep}blutter${sep}v1${sep}results${sep}abc123${sep}result.json',
      );
      await blutterResult.parent.create(recursive: true);
      await blutterResult.writeAsString('{"status":"succeeded"}');
      final index = File(
        '${directory.path}$sep'
        'SoLab${sep}blutter${sep}v1${sep}results${sep}abc123'
        '${sep}function-index.bin',
      );
      await index.writeAsBytes(List<int>.filled(64, 7));
      final dexioCache = File(
        '${directory.path}$sep'
        'SoLab${sep}cache${sep}dexio${sep}pool.bin',
      );
      await dexioCache.parent.create(recursive: true);
      await dexioCache.writeAsBytes(List<int>.filled(32, 9));

      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      // 登记原包→中间包→成品的签名链（cleanup 依赖 finalBuild 与 rootSource
      // 解析原包）。中间包必须进台账：M1 修复后，无台账归属的文件一律不删，
      // 不登记它就测不到“中间包被清”。
      await ApkWorkspaceBindingService.recordPatchArtifact(
        source: original.path,
        output: intermediate.path,
        operation: 'patch_apk_dex_methods',
      );
      await ApkWorkspaceBindingService.recordSignedBuild(
        source: intermediate.path,
        output: signed.path,
      );
      await ApkWorkspaceBindingService.setActiveApkPath(signed.path);
      // fixture 自检：确认昂贵派生数据在 cleanup 之前确实存在（区分"没造出来"
      // 与"被 cleanup 删了"）。
      expect(
        await blutterResult.exists(),
        isTrue,
        reason: 'fixture 未建立: ${blutterResult.path}',
      );
      return (
        dir: directory,
        original: original,
        signed: signed,
        intermediate: intermediate,
      );
    }

    test('可复用层（blutter 产物 / functionIndex / 派生缓存）在验证后存活', () async {
      final scene = await prepareScene();
      final result = await ApkWorkspaceBindingService
          .cleanupAfterVerifiedSuccess();

      expect(result['ok'], isTrue, reason: '$result');
      // 一次性中间包该走
      expect(await scene.intermediate.exists(), isFalse);
      // 原包与成品保留
      expect(await scene.original.exists(), isTrue);
      expect(await scene.signed.exists(), isTrue);
      // 昂贵派生数据必须活着——这是"同一 APK 追问不必重算"的前提
      final sep = Platform.pathSeparator;
      final blutterRoot = Directory('${scene.dir.path}${sep}SoLab${sep}blutter');
      final cacheRoot = Directory('${scene.dir.path}${sep}SoLab${sep}cache');
      expect(await blutterRoot.exists(), isTrue, reason: 'blutter: $result');
      expect(await cacheRoot.exists(), isTrue, reason: 'cache: $result');
      expect(
        File(
          // 注意 blutter 根是 <工作目录>/SoLab/blutter/v1（带版本段）
          '${blutterRoot.path}${sep}v1${sep}results${sep}abc123'
          '${sep}result.json',
        ).existsSync(),
        isTrue,
        reason: 'blutter 结果文件应随可复用层一并存活：$result',
      );
      expect(
        File(
          '${blutterRoot.path}${sep}v1${sep}results${sep}abc123'
          '${sep}function-index.bin',
        ).existsSync(),
        isTrue,
        reason: 'functionIndex 必须存活，否则重跑 blutter 会重新建索引',
      );
      expect(
        result['preservedReusable'],
        isA<List<dynamic>>().having((l) => l.length, 'count', 2),
      );
    });

    test('源包内容变化时旧缓存被丢弃（只在源包变化或过期时清）', () async {
      final scene = await prepareScene();
      final sep = Platform.pathSeparator;
      // 第一轮：留下归属记录（sourceSha256 = 当前原包）
      await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();
      final blutterRoot = Directory('${scene.dir.path}${sep}SoLab${sep}blutter');
      expect(await blutterRoot.exists(), isTrue);

      // 源包被换掉（重打包/换包）→ sha256 变化 → 旧缓存对新源包无效
      await scene.original.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0xaa, 0xbb]);
      final second = await ApkWorkspaceBindingService
          .cleanupAfterVerifiedSuccess();

      expect(second['droppedReusable'], isA<List<dynamic>>());
      expect((second['droppedReusable'] as List).isNotEmpty, isTrue);
      expect(await blutterRoot.exists(), isFalse);
    });
  });
}
