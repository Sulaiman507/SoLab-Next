import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/runtime/artifact_store.dart';
import 'package:solab/features/runtime/capability_manifest.dart';
import 'package:solab/features/runtime/models/task.dart';

/// 工具名归一契约（2026-09-28 审查 D1）。
///
/// 运行时的高风险门控、成本表与产物分类都以**真实发布名**为键：
/// \`ToolBridge.invoke(tool:) -> CapabilityManifest.denialReason/highRisk/costOf\`
/// 与 \`ArtifactStore.producingTools/kindForTool\` 全部拿调用时的工具名直接查表。
/// 历史缺陷：这些表里写的是 solab-app 的旧名 \`sign_apk\`，而工作台发布名是
/// \`apk_sign\`（见 [LocalToolNames.apkSign]），于是
///   * \`allowSigning\` 检查永不触发（签名可以绕过授权）；
///   * 单次签名只记 1 点预算而不是 8；
///   * 签名产物落成 \`ArtifactKind.other\`，不进产物链。
/// 本测试把「表里必须是发布名」钉住，防止旧名回潮。
void main() {
  group('CapabilityManifest 以发布名索引', () {
    test('签名工具是 apk_sign，不再是 solab-app 的 sign_apk', () {
      expect(LocalToolNames.apkSign, 'apk_sign');
      expect(CapabilityManifest.highRisk.containsKey('sign_apk'), isFalse,
          reason: 'sign_apk 是 solab-app 旧名，工作台永远匹配不上');
      expect(CapabilityManifest.highRisk[LocalToolNames.apkSign], 'allowSigning');
    });

    test('签名成本为 8（BEHAVIOR_VERIFY 档），不再是默认 1', () {
      expect(CapabilityManifest.costOf(LocalToolNames.apkSign), 8);
    });

    test('签名在 modify / deliver 阶段可见', () {
      expect(CapabilityManifest.forPhase(TaskPhase.modify),
          contains(LocalToolNames.apkSign));
      expect(CapabilityManifest.forPhase(TaskPhase.deliver),
          contains(LocalToolNames.apkSign));
    });

    test('高风险表里其余工具名与 LocalToolNames 一致', () {
      const expected = <String, String>{
        'patch_apk_dex_methods': 'allowModification',
        'patch_apk_dex_strings': 'allowModification',
        'patch_apk_manifest': 'allowModification',
        'signature_bypass': 'allowModification',
        'so_patch_into_apk': 'allowModification',
        'apk_rebuild': 'allowModification',
      };
      for (final e in expected.entries) {
        expect(CapabilityManifest.highRisk[e.key], e.value, reason: e.key);
      }
    });
  });

  group('工具名白名单不再藏起真实能力（2026-09-28 §6.4 复核）', () {
    test('高风险表的每个键都是真实发布名', () {
      for (final key in CapabilityManifest.highRisk.keys) {
        expect(LocalToolNames.all, contains(key),
            reason: '高风险表里的 $key 不是发布名，门控永远命中不了');
      }
    });

    test('阶段清单里不再出现旧名 / 幽灵名', () {
      const ghosts = <String>{
        'sign_apk',
        'install_apk',
        'list_apks',
        'get_report',
        'file_ops',
      };
      for (final phase in TaskPhase.values) {
        expect(CapabilityManifest.forPhase(phase).intersection(ghosts), isEmpty,
            reason: phase.id);
      }
    });

    test('阶段清单里的发布名都真实存在', () {
      // 白名单里允许三类内部名：引擎动作、analyzer 的两种拼写。
      // 其余条目必须是工作台真实发布的工具名，否则 filterByPhase 会把
      // 真实能力一起裁掉。
      const internal = <String>{
        'set_work_dir',
        'analyze_apk',
        'scan_signature_check',
        'list_lib_entries',
        'field_xref',
        'analyzer.find_field_usage',
        'analyzer_find_field_usage',
      };
      for (final phase in TaskPhase.values) {
        for (final tool in CapabilityManifest.forPhase(phase)) {
          if (internal.contains(tool)) continue;
          expect(LocalToolNames.all, contains(tool),
              reason: '${phase.id} 阶段的白名单里混进了非发布名：$tool');
        }
      }
    });

    test('分析/改包阶段带上真实工具：analyze_apk_workspace、file、装机链', () {
      expect(CapabilityManifest.forPhase(TaskPhase.analyze),
          contains(LocalToolNames.apkAnalyzeWorkspace));
      expect(CapabilityManifest.forPhase(TaskPhase.prepare),
          contains(LocalToolNames.file));
      expect(CapabilityManifest.forPhase(TaskPhase.modify),
          contains(LocalToolNames.file));
      expect(CapabilityManifest.forPhase(TaskPhase.modify),
          contains(LocalToolNames.runTaskCommand));
      expect(CapabilityManifest.forPhase(TaskPhase.deliver),
          contains(LocalToolNames.apkCleanupBuilds));
    });
  });

  group('安装授权按参数门控（2026-09-28 §18.3 复核）', () {
    const noInstall = TaskConstraints(
      allowModification: true,
      allowSigning: true,
    );
    const withInstall = TaskConstraints(allowInstall: true);

    test('run_task_command 只有在 install=true 时才要 allowInstall', () {
      expect(
        CapabilityManifest.denialReason(LocalToolNames.runTaskCommand, noInstall,
            args: const {'install': true}),
        isNotNull,
      );
      expect(
        CapabilityManifest.denialReason(LocalToolNames.runTaskCommand, noInstall,
            args: const {'install': false}),
        isNull,
      );
      // 不带 install 参数：签名/结构验证本身不是装机，不该被拦。
      expect(
        CapabilityManifest.denialReason(
            LocalToolNames.runTaskCommand, noInstall),
        isNull,
      );
      expect(
        CapabilityManifest.denialReason(
            LocalToolNames.runTaskCommand, withInstall,
            args: const {'install': true}),
        isNull,
      );
    });

    test('apk_sign(install:true) 既要签名授权也要装机授权', () {
      expect(
        CapabilityManifest.denialReason(LocalToolNames.apkSign, noInstall,
            args: const {'install': true}),
        isNotNull,
        reason: '已授权签名但未授权装机时不能放行安装',
      );
      expect(
        CapabilityManifest.denialReason(LocalToolNames.apkSign, noInstall),
        isNull,
      );
      expect(
        CapabilityManifest.denialReason(LocalToolNames.apkSign,
            const TaskConstraints(allowSigning: true, allowInstall: true),
            args: const {'install': true}),
        isNull,
      );
    });

    test('安装参数只对装机链生效，其它工具不受影响', () {
      expect(
        CapabilityManifest.denialReason(LocalToolNames.apkReport, noInstall,
            args: const {'install': true}),
        isNull,
      );
    });

    test('幽灵名 install_apk 不在门控表里，也不再假装修了门', () {
      expect(CapabilityManifest.highRisk.containsKey('install_apk'), isFalse);
      expect(
        CapabilityManifest.denialReason('install_apk', noInstall,
            args: const {'install': true}),
        isNull,
        reason: 'install_apk 不是工具名，门控应落在真实装机入口的参数上',
      );
    });
  });

  group('ArtifactStore 以发布名分类产物', () {
    test('apk_sign 的产物是 signedApk 且算产出工具', () {
      expect(ArtifactStore.kindForTool(LocalToolNames.apkSign),
          ArtifactKind.signedApk);
      expect(ArtifactStore.producingTools, contains(LocalToolNames.apkSign));
      expect(ArtifactStore.producingTools.contains('sign_apk'), isFalse);
    });

    test('其余产出工具名与发布名一致', () {
      expect(ArtifactStore.kindForTool(LocalToolNames.apkRebuild),
          ArtifactKind.builtApk);
      for (final t in const [
        LocalToolNames.apkPatchDex,
        LocalToolNames.apkPatchDexStrings,
        LocalToolNames.apkPatchManifest,
        LocalToolNames.apkSignatureBypass,
        LocalToolNames.soPatchIntoApk,
      ]) {
        expect(ArtifactStore.kindForTool(t), ArtifactKind.patchedApk, reason: t);
      }
    });
  });
}
