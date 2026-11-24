import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/runtime/models/tool_result.dart';
import 'package:solab/features/runtime/recovery.dart';

/// 内存类拒绝的归因回归（2026-09-15 真机）：
/// NATIVE_PRESSURED 一度落到 unknown 分支，nextActions 只给「原因不明：先查
/// 任务状态与最近的证据」——执行端拿不到任何能自救的动作，只能盲目重试。
ToolEnvelope _fail(String code, [String message = '']) => ToolEnvelope.failure(
  tool: 'so_analyze',
  code: code,
  message: message.isEmpty ? code : message,
);

void main() {
  test('内存水位拒绝归到 memoryPressure，而不是 unknown', () {
    expect(
      RecoveryEngine.classify(_fail('NATIVE_PRESSURED', '服务进程内存水位过高')),
      FailurePattern.memoryPressure,
    );
    expect(
      RecoveryEngine.classify(_fail('MEM_PRESSURED', '服务进程堆压力过大')),
      FailurePattern.memoryPressure,
    );
    // 无结构化错误码、只有正文时按关键词兜底
    expect(
      RecoveryEngine.classify(_fail('unknown_code', '服务进程内存水位过高（PSS 900MB）')),
      FailurePattern.memoryPressure,
    );
  });

  test('超预算拒绝归到 inputTooLarge', () {
    expect(
      RecoveryEngine.classify(
        _fail('INPUT_TOO_LARGE', '本次进堆数据 232.0 MiB 超过预算'),
      ),
      FailurePattern.inputTooLarge,
    );
  });

  test('恢复方案给出可执行动作，而不是「原因不明」', () {
    final memory = RecoveryEngine.plan(FailurePattern.memoryPressure);
    // 2026-11-24：恢复文案在中文扫荡后改为英文，旧中文断言恒不匹配。
    expect(memory.strategy, contains('retry'));
    expect(memory.strategy, contains('restart'));
    expect(memory.nextActions, isNotEmpty);
    expect(memory.strategy, isNot(contains('原因不明')));

    final oversize = RecoveryEngine.plan(FailurePattern.inputTooLarge);
    expect(oversize.strategy, contains('granularity'));
    expect(oversize.strategy, contains('so_patch_into_apk'));
    expect(oversize.lesson, isNotEmpty);
  });

  test('其它未知码仍走 unknown 兜底（不误扩新分支）', () {
    expect(
      RecoveryEngine.classify(_fail('SOMETHING_ELSE', '完全未知的失败')),
      FailurePattern.unknown,
    );
  });

  // ---- 2026-09-19 全量复测：真实错误码词表 ----
  // 改造前 `stale_report` / `PATH_OUTSIDE_WORKSPACE` / `TARGET_NOT_FOUND` 这些
  // handler 真实错误码全部落到 unknown，MCP 侧 nextActions 只有
  // 「原因不明：先查任务状态与最近的证据」（实测 22 条响应如此）。
  test('handler 真实错误码能分类，不再一律 unknown', () {
    expect(
      RecoveryEngine.classify(_fail('stale_report', '当前报告已失效，请重新分析后再导出。')),
      FailurePattern.stateNotReady,
    );
    expect(
      RecoveryEngine.classify(_fail('report_not_ready', '当前没有可导出的报告')),
      FailurePattern.stateNotReady,
    );
    expect(
      RecoveryEngine.classify(_fail('TARGET_NOT_FOUND', '未在 DEX 中找到目标方法')),
      FailurePattern.targetMissing,
    );
    expect(
      RecoveryEngine.classify(_fail('METHOD_NOT_FOUND', '未在 DEX 中找到方法')),
      FailurePattern.targetMissing,
    );
    expect(
      RecoveryEngine.classify(_fail('no_match', '本次预览 0 命中')),
      FailurePattern.targetMissing,
    );
    expect(
      RecoveryEngine.classify(_fail('PATH_OUTSIDE_WORKSPACE', '路径越界')),
      FailurePattern.paramError,
    );
    expect(
      RecoveryEngine.classify(_fail('invalid_apk_path', 'APK 目标不存在')),
      FailurePattern.paramError,
    );
    expect(
      RecoveryEngine.classify(_fail('LOOP_DETECTED', '同参已执行过')),
      FailurePattern.repeatedCall,
    );
    expect(
      RecoveryEngine.classify(_fail('tool_not_found', 'TOOL_NOT_FOUND')),
      FailurePattern.toolUnavailable,
    );
    expect(
      RecoveryEngine.classify(_fail('EDIT_SESSION_NOT_FOUND', '会话不在')),
      FailurePattern.stateNotReady,
    );
    expect(
      RecoveryEngine.classify(
        _fail('STRUCTURAL_FAILED', 'IllegalStateException'),
      ),
      FailurePattern.toolException,
    );
  });

  test('targetMissing 方案给出可执行参数（照抄即可反查）', () {
    final plan = RecoveryEngine.plan(
      FailurePattern.targetMissing,
      tool: 'dex_xref',
      args: {
        'target':
            'Lzhou/notes/scroll/MainActivity;->getCurrentAppIcon()Ljava/lang/String;',
        'path': '/storage/emulated/0/Ai/app.apk',
      },
    );
    // 2026-11-24：恢复文案在中文扫荡后改为英文，旧中文断言恒不匹配。
    expect(plan.strategy, contains('real qualifiedId'));
    expect(plan.nextActions, contains('dex_xref'));
    expect(plan.nextActions, contains('dex_search'));
    expect(plan.arguments['dex_search']?['keywords'], isNotEmpty);
    // 第 64 项：只给 keywords/limit 是发不得的——dex_search 的 path 是必填，
    // 参数守卫会在分发前判 missing_argument。建议参数必须能直接重发。
    expect(
      plan.arguments['dex_search']?['path'],
      '/storage/emulated/0/Ai/app.apk',
    );
  });

  test('MCP 面动作名被翻译，Agent 面控制动作名原样透传（第 72 项）', () {
    final mcp = RecoveryEngine.actionsForFace(const [
      'task_status',
      'request_confirmation',
      'plan_probes',
      'so_analyze',
    ], mcp: true);
    expect(mcp, contains('mcp_task_status'));
    expect(mcp, contains('get_solab_tool_map'));
    expect(mcp, contains('so_analyze'));
    expect(mcp, isNot(contains('request_confirmation')));
    expect(mcp, isNot(contains('task_status')));

    // 第 72 项：运行时控制面已在 Agent 面发布（schema 由 RuntimeTools.defs 单一
    // 来源生成、_toolHandlers 分派到 RuntimeTools.handle），动作名即真名，
    /// 不再翻译成 get_agent_runtime_guide / ask_user_input_v0 这类替身。
    final agent = RecoveryEngine.actionsForFace(const [
      'task_status',
      'request_confirmation',
    ], mcp: false);
    expect(agent, contains('task_status'));
    expect(agent, contains('request_confirmation'));
    expect(agent, isNot(contains('get_agent_runtime_guide')));
    expect(agent, isNot(contains('ask_user_input_v0')));
  });

  test('只在 Agent 面发布的控制动作在 MCP 面被丢弃（第 72 项）', () {
    const agentOnly = <String>[
      'task_update',
      'patch_plan',
      'dry_run_patch',
      'evidence_query',
      'verify_apk',
      'workspace_cleanup',
      'request_confirmation',
    ];
    for (final action in agentOnly) {
      expect(
        RecoveryEngine.faceName(action, mcp: false),
        action,
        reason: action,
      );
      expect(
        RecoveryEngine.faceName(action, mcp: true),
        isNull,
        reason: action,
      );
    }
    // agent 面不再把 task_update 丢掉，只丢弃真正没有工具的动作名。
    expect(
      RecoveryEngine.actionsForFace(const [
        'task_update',
        'so_analyze',
      ], mcp: false),
      const <String>['task_update', 'so_analyze'],
    );
  });

  test('未知码仍然兜底，但不再说「原因不明」', () {
    final plan = RecoveryEngine.plan(FailurePattern.unknown);
    expect(plan.strategy, isNot(contains('原因不明')));
    expect(plan.nextActions, isNotEmpty);
  });

  test('A7 value_calc 链断错误归到参数类，不再 unknown', () {
    expect(
      RecoveryEngine.classify(_fail('STEP_FAILED', 'steps[1] 缺少 action')),
      FailurePattern.paramError,
    );
    expect(
      RecoveryEngine.classify(
        _fail('INVALID_STEP_REF', 'steps[0] references step 0'),
      ),
      FailurePattern.paramError,
    );
  });
}
