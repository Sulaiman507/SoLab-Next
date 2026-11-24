/// 第 62 项：恢复建议里的工具名必须是模型面上真实可调用的名字。
///
/// 第 72 项更新（2026-09-29）：运行时控制面已真正接到 Agent 面：
/// - `lib/features/chat/runtime_tools.dart` 的 12 个 def 由
///   `lib/features/home/services/local_tool_schemas.dart:2797+` 单一来源生成 schema；
/// - `lib/features/home/services/local_tools_service.dart` 的 `_toolHandlers`
///   把它分派到 `RuntimeTools.handle`（`scopeKey` = 会话 id / workbench）；
/// - MCP 面仍不发布这些名字（那张面另有 `mcp_task_status`）；
/// - 而 `lib/features/runtime/runtime_bridge.dart` 会把 nextActions 原样并入
///   模型可见 JSON —— 所以 agent 面透传真名、MCP 面才需要翻译或丢弃。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/recovery.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_tools.dart';

void main() {
  /// 运行时控制面的动作名：第 72 项起在 Agent 面有真实工具承载
  /// （`LocalToolNames.runtimeControl`），MCP 面仍没有。
  const runtimeActions = <String>{
    'task_status',
    'task_update',
    'evidence_query',
    'artifact_read',
    'patch_plan',
    'dry_run_patch',
    'plan_probes',
    'verify_apk',
    'collect_delivery',
    'request_confirmation',
    'workspace_cleanup',
  };

  const patterns = <String>[
    FailurePattern.paramError,
    FailurePattern.outputTruncated,
    FailurePattern.unsupportedArtifact,
    FailurePattern.noEvidenceOnRoute,
    FailurePattern.indexFailure,
    FailurePattern.previewMismatch,
    FailurePattern.buildFailure,
    FailurePattern.signFailure,
    FailurePattern.verifyFailure,
    FailurePattern.highRiskDenied,
    FailurePattern.dryRunFailed,
    FailurePattern.multiDexIncomplete,
    FailurePattern.evidenceConflict,
    FailurePattern.budgetExhausted,
    FailurePattern.memoryPressure,
    FailurePattern.inputTooLarge,
    FailurePattern.toolException,
    FailurePattern.targetMissing,
    FailurePattern.stateNotReady,
    FailurePattern.repeatedCall,
    FailurePattern.toolUnavailable,
    FailurePattern.unknown,
  ];

  /// agent 面真实可调用的名字：本地工具注册表 + analyzer 的发布名。
  final agentCallable = <String>{
    ...LocalToolNames.all,
    ...AnalyzerToolNames.all.map(AnalyzerToolNames.publishedName),
  };

  /// MCP 面真实可调用的名字：再多两个面级系统工具。
  final mcpCallable = <String>{
    ...agentCallable,
    LocalToolNames.toolBatch,
    'mcp_task_status',
  };

  test('每个失败模式 × 每个阶段：agent 面建议都是真工具名', () {
    var checked = 0;
    for (final pattern in patterns) {
      final plan = RecoveryEngine.plan(pattern);
      for (final phase in TaskPhase.values) {
        final actions = RecoveryEngine.actionsForFace(
          RecoveryEngine.filterByPhase(plan.nextActions, phase),
          mcp: false,
        );
        for (final action in actions) {
          checked++;
          // 第 72 项：运行时控制面已在 agent 面发布，动作名即真名 ⇒ 不再断言
          // 「不得透出运行时动作」，只要求每个建议都是真工具名。
          expect(
            agentCallable.contains(action),
            isTrue,
            reason: '$pattern/$phase 建议了不存在的工具 $action',
          );
        }
      }
    }
    // 兜底：至少真的走满了每个模式 × 每个阶段（filterByPhase 空时会兜底给
    // task_status → 第 72 项起在 agent 面就是真名，所以总数不为 0）。
    expect(
      checked,
      greaterThanOrEqualTo(patterns.length * TaskPhase.values.length),
    );
  });

  test('运行时控制面动作名已全部登记为 Agent 面工具（第 72 项）', () {
    for (final name in runtimeActions) {
      expect(LocalToolNames.runtimeControl, contains(name), reason: name);
      expect(agentCallable, contains(name), reason: name);
    }
    expect(LocalToolNames.runtimeControl.length, runtimeActions.length);
  });

  test('MCP 面建议也都能被 MCP 客户端调用，且不再出现 agent 面名字', () {
    for (final pattern in patterns) {
      final plan = RecoveryEngine.plan(pattern);
      for (final phase in TaskPhase.values) {
        final actions = RecoveryEngine.actionsForFace(
          RecoveryEngine.filterByPhase(plan.nextActions, phase),
          mcp: true,
        );
        for (final action in actions) {
          expect(
            mcpCallable.contains(action),
            isTrue,
            reason: '$pattern/$phase MCP 面建议了不存在的工具 $action',
          );
          expect(action, isNot('ask_user_input_v0'), reason: '$pattern/$phase');
        }
      }
    }
  });

  test('faceName：agent 面控制动作即真名，MCP 面翻译或丢弃', () {
    // 第 72 项：11 个运行时控制工具都已在 Agent 面发布 ⇒ 动作名原样透传。
    for (final name in LocalToolNames.runtimeControl) {
      expect(RecoveryEngine.faceName(name, mcp: false), name, reason: name);
    }
    // MCP 面：有等价物的翻译，没有等价物的丢弃。
    expect(
      RecoveryEngine.faceName('task_status', mcp: true),
      'mcp_task_status',
    );
    expect(RecoveryEngine.faceName('artifact_read', mcp: true), 'file');
    expect(RecoveryEngine.faceName('plan_probes', mcp: true), 'get_solab_tool_map');
    expect(RecoveryEngine.faceName('request_confirmation', mcp: true), isNull);
    expect(RecoveryEngine.faceName('verify_apk', mcp: true), isNull);
    expect(RecoveryEngine.faceName('workspace_cleanup', mcp: true), isNull);
    // 已经是真名的动作原样透传。
    expect(RecoveryEngine.faceName('dex_xref', mcp: false), 'dex_xref');
  });
}
