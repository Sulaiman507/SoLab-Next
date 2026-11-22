/// 子 Agent 引入门槛（§20.2）。
///
/// 文档原话：只有在满足若干条件时才引入子 Agent，并且「没有可靠的单 Agent，
/// 不进入 P3」。所以这不是「要不要做」的开关，而是一道**可检查的门**：
/// 哪些条件是结构上已经满足的，哪些必须由人来判断。
///
/// 关键立场：「单 Agent 内核已经稳定」这条**系统不能自己给自己发合格证**。
/// 这里只把可量化的证据摆出来，由人确认。
library;

import 'task_runtime.dart';

/// 单条条件的判定。
enum ConditionStatus {
  /// 结构上已经具备，且有代码/测试为证。
  met('met', 'Met'),

  /// 还不具备。
  notMet('not_met', 'Not met'),

  /// 得由人拍板（系统无法自证）。
  needsJudgement('needs_judgement', 'Needs human judgement');

  const ConditionStatus(this.id, this.label);
  final String id;
  final String label;
}

class ReadinessCondition {
  /// 对应文档里的哪一条。
  final String requirement;
  final ConditionStatus status;

  /// 判定依据（代码位置、测试名、或实测量）。
  final String evidence;

  const ReadinessCondition({
    required this.requirement,
    required this.status,
    this.evidence = '',
  });

  Map<String, Object?> toJson() => {
        'requirement': requirement,
        'status': status.id,
        'evidence': evidence,
      };
}

/// 就绪度评估结果。
class SubagentReadiness {
  final List<ReadinessCondition> conditions;

  /// 当前任务的实测量，供人判断「内核稳不稳」。
  final Map<String, Object?> measurements;

  const SubagentReadiness({
    this.conditions = const [],
    this.measurements = const {},
  });

  List<ReadinessCondition> get blockers =>
      conditions.where((c) => c.status == ConditionStatus.notMet).toList();

  List<ReadinessCondition> get pendingJudgement => conditions
      .where((c) => c.status == ConditionStatus.needsJudgement)
      .toList();

  /// 是否可以开始引入 LLM 子 Agent。
  ///
  /// 有阻塞项、或还有人没拍板的条件时为 false——**系统不自证稳定**。
  bool get canIntroduce =>
      blockers.isEmpty && pendingJudgement.isEmpty;

  Map<String, Object?> toJson() => {
        'canIntroduce': canIntroduce,
        'conditions': [for (final c in conditions) c.toJson()],
        'blockers': [for (final b in blockers) b.requirement],
        'pendingJudgement':
            [for (final p in pendingJudgement) p.requirement],
        'measurements': measurements,
      };
}

/// 门槛评估器。
class SubagentGate {
  SubagentGate(this._runtime);

  final TaskRuntime _runtime;

  /// [stabilityConfirmed] 由人给出：单 Agent 内核是否已经稳定。
  /// 不传就视为「还没拍板」。
  Future<SubagentReadiness> evaluate({
    required String taskId,
    bool? stabilityConfirmed,
  }) async {
    final task = await _runtime.get(taskId);
    final metrics = await _runtime.metrics.collect(taskId);
    final conflicts = (await _runtime.evidence.loadConflicts(taskId))
        .where((c) => c.resolvedBy.isEmpty)
        .length;

    final conditions = <ReadinessCondition>[
      // 这几条是结构性的，代码里已经具备
      const ReadinessCondition(
        requirement: 'A sub-task can define its inputs and outputs independently',
        status: ConditionStatus.met,
        evidence: 'workers.dart: RouteExploreContext (input) / WorkerResult (output)',
      ),
      const ReadinessCondition(
        requirement: 'Sub-task results can be handed over in a structured form',
        status: ConditionStatus.met,
        evidence: 'WorkerResult hands over fixed fields per §20.4 (including cost and open issues)',
      ),
      const ReadinessCondition(
        requirement: 'A sub-task has an explicit budget',
        status: ConditionStatus.met,
        evidence: 'Sub-probes run in the main loop; cost is charged to TaskBudget (§12.3)',
      ),
      const ReadinessCondition(
        requirement: 'A sub-task failure does not contaminate the main task',
        status: ConditionStatus.met,
        evidence: 'RouteWorker.guard collects exceptions as status=failed; other routes continue',
      ),
      const ReadinessCondition(
        requirement: 'A sub-task has explicit termination conditions',
        status: ConditionStatus.met,
        evidence: 'Probe cost cap + stop when the task budget is exhausted',
      ),
      const ReadinessCondition(
        requirement: 'A sub-task owns an independent context',
        status: ConditionStatus.needsJudgement,
        evidence: 'The current Worker is a deterministic engine and holds no conversation context; '
            'switching to an LLM sub-agent needs its context boundary designed explicitly',
      ),
      ReadinessCondition(
        requirement: 'The single-agent core is already stable',
        status: stabilityConfirmed == true
            ? ConditionStatus.met
            : ConditionStatus.needsJudgement,
        evidence: stabilityConfirmed == true
            ? 'Confirmed by a human'
            : 'The system cannot certify its own stability; a human decides after reviewing the measurements',
      ),
    ];

    return SubagentReadiness(
      conditions: conditions,
      measurements: {
        ...metrics.toJson(),
        'unresolvedConflicts': conflicts,
        if (task != null) 'status': task.status.label,
        if (task != null) 'phase': task.phase.id,
      },
    );
  }
}
