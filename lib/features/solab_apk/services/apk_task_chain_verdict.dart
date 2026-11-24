/// 链式命令的**判定分级**（报告 2-20）。
///
/// 背景：`FIELD_CANDIDATE_MINE` 过去只有 `failureReason` 与一段自然语言
/// `llmJudgment`。真机实测里模型面对「零候选」时只能自己猜：是「本包没有这个
/// 功能」，还是「语义描述不够具体」，还是「探针坏了」——三种情况的正确动作完全
/// 不同，却没有任何机器可读判据。
///
/// 这里把判定收敛成三档 + 一个不可用档，纯函数、可单测：
///  - `candidates_found`：有候选，继续 FIELD_STATE_LOCATE；
///  - `inconclusive`   ：有候选类但拿不到字段体（证据不全，补证据而不是下结论）；
///  - `not_applicable` ：探针跑完且零线索 → **不适用**，不许硬给结论或编字段；
///  - `probe_unavailable`：探针本身不可用 → 连「适用与否」都判不了，先修环境。
enum TaskChainVerdict {
  candidatesFound('candidates_found', true),
  inconclusive('inconclusive', true),
  notApplicable('not_applicable', false),
  probeUnavailable('probe_unavailable', false);

  const TaskChainVerdict(this.wire, this.applicable);

  /// 对外字段值（`verdict`）。
  final String wire;

  /// 本轮能否凭这条链下结论。
  final bool applicable;
}

/// 判定 + 原因码 + 文案的单一事实源。
abstract final class TaskChainVerdicts {
  TaskChainVerdicts._();

  /// 原因码（`verdictReason`）。
  static const String reasonCandidatesFound = 'CANDIDATES_FOUND';
  static const String reasonOutlineUnavailable = 'OUTLINE_UNAVAILABLE';
  static const String reasonSemanticNotFound = 'SEMANTIC_NOT_FOUND';
  static const String reasonProbeUnavailable = 'PROBE_UNAVAILABLE';

  /// 语义挖掘的三档判定。
  ///
  /// [hasCandidates] 有没有最终字段候选；[outlineFailed] 命中了候选类但字段体
  /// 全拿不到。探针不可用请直接走 [probeUnavailable]。
  static ({TaskChainVerdict verdict, String reason}) classifyFieldCandidates({
    required bool hasCandidates,
    required bool outlineFailed,
  }) {
    if (hasCandidates) {
      return (
        verdict: TaskChainVerdict.candidatesFound,
        reason: reasonCandidatesFound,
      );
    }
    if (outlineFailed) {
      return (
        verdict: TaskChainVerdict.inconclusive,
        reason: reasonOutlineUnavailable,
      );
    }
    return (
      verdict: TaskChainVerdict.notApplicable,
      reason: reasonSemanticNotFound,
    );
  }

  /// 链结果的**统一语义**（`outcome`，报告 2-22）。
  ///
  /// 过去只有 `ok` + 可选 `failureReason`：`ok:true` 既可能是「拿到结论」，也可能是
  /// 「跑完了但没候选（failureReason 非空）」。调用方得自己拼「ok 且 failureReason
  /// 为空」这个启发式，写错就把「不完整」当「完成」——真机复测里正是这么被误读的。
  ///
  /// 取值：
  ///  - `failed`        工具/参数失败（ok=false），failureReason 是根因码；
  ///  - `not_applicable` 明确判定不适用（verdict=not_applicable/probe_unavailable）；
  ///  - `incomplete`    跑完了但证据不全（failureReason 非空或 verdict=inconclusive）；
  ///  - `succeeded`     有结论可用。
  static String outcomeFor({
    required bool ok,
    String? failureReason,
    String? verdict,
  }) {
    if (!ok) return 'failed';
    final v = (verdict ?? '').trim();
    if (v == TaskChainVerdict.notApplicable.wire ||
        v == TaskChainVerdict.probeUnavailable.wire) {
      return 'not_applicable';
    }
    if (v == TaskChainVerdict.inconclusive.wire) return 'incomplete';
    if ((failureReason ?? '').trim().isNotEmpty) return 'incomplete';
    return 'succeeded';
  }

  /// 判定说明（`verdictMessage`）：必须写清「这不是功能不存在的证据」。
  static String messageFor(TaskChainVerdict verdict) => switch (verdict) {
    TaskChainVerdict.candidatesFound =>
      'Field candidates produced; continue locating with FIELD_STATE_LOCATE.',
    TaskChainVerdict.inconclusive =>
      'Hit candidate classes but could not read their field bodies (possibly inlined / obfuscated / interface fields): evidence is incomplete,'
          'so no conclusion can be drawn this round; run FIELD_STATE_LOCATE once more or retry with different keywords.',
    TaskChainVerdict.probeUnavailable =>
      'Probe unavailable (DexKit produced no results), so it cannot be judged whether this semantic exists in this package.',
    TaskChainVerdict.notApplicable =>
      'The fixed chain ran but found no field-name / string clues for this semantic in the package.'
          'This does not mean the feature does not exist: the semantic description may be too vague, the target APK may be wrong,'
          'or the feature may not be exposed through field names / text.',
  };

  /// 不可用/不适用时给调用方的可执行出口。
  static List<String> nextActionsFor(TaskChainVerdict verdict) =>
      switch (verdict) {
        TaskChainVerdict.probeUnavailable => const <String>[
          'First confirm the environment and workspace are ready (analyze_apk_workspace / get_workspace_policy), then rerun this chain',
          'If it still fails with a healthy environment, explore freely (decide the tools yourself from the goal; call get_solab_tool_map when unsure) or search keywords directly with dex_search',
          'Do not report a probe failure as "this semantic does not exist"',
        ],
        TaskChainVerdict.notApplicable => const <String>[
          'Add a more specific semantic description (including UI text / class-name fragments / switch names) and rerun this chain',
          'Confirm the currently bound APK is the target package (boundApk from get_apk_project_info)',
          'Explore freely (decide the tools yourself from the goal; call get_solab_tool_map when unsure), or search on-screen text / keywords directly with dex_search',
          'Do not claim the feature does not exist just because there are zero candidates, and do not invent fields',
        ],
        TaskChainVerdict.inconclusive => const <String>[
          'Run FIELD_STATE_LOCATE on the candidate class (pass className) to get field write evidence',
          'Rerun this chain with 2-3 keywords closer to the business meaning',
        ],
        TaskChainVerdict.candidatesFound => const <String>[
          'Pick one candidate, then switch to FIELD_STATE_LOCATE (className + field/fieldLocator)',
        ],
      };
}
