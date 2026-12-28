import '../../../l10n/app_localizations.dart';
import '../models/workflow_models.dart';

/// 工作流静态校验（运行前预检）。
///
/// 与引擎同源放在 engine/ 下：编辑器「运行」前、`run_workflow` 工具被调用时、
/// 以及测试都吃这一套判据——问题在跑之前就变成结构化清单，而不是跑到一半
/// 才炸在某个节点上。
///
/// 两级判据：
/// - **fatal**：拒绝运行（空图 / 缺开始节点 / 悬空边 / 端口对不上 / 自环 /
///   成环 / 命令节点且当前环境没接线）；
/// - **warning**：照跑，但编辑器要在运行面板里提示（条件分支没接出口、
///   节点缺必填配置、不可达节点、多个开始节点）。
class WorkflowIssue {
  const WorkflowIssue({
    required this.code,
    required this.message,
    this.nodeId,
    this.fatal = false,
  });

  /// 稳定错误码（工具面按码分流，不解析文案）。
  final String code;

  /// 面向人的说明（UI 直接显示；引擎的致命错误也用这几条拼）。
  final String message;

  /// 出问题的节点（图级问题为 null）。
  final String? nodeId;

  final bool fatal;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'message': message,
        if (nodeId != null) 'nodeId': nodeId,
        'fatal': fatal,
      };
}

class WorkflowValidationResult {
  const WorkflowValidationResult(this.issues);

  final List<WorkflowIssue> issues;

  /// 没有 fatal 问题即可运行。
  bool get ok => !issues.any((issue) => issue.fatal);

  List<WorkflowIssue> get fatalIssues =>
      <WorkflowIssue>[for (final issue in issues) if (issue.fatal) issue];

  List<WorkflowIssue> get warnings =>
      <WorkflowIssue>[for (final issue in issues) if (!issue.fatal) issue];

  /// 致命问题的合并文案（引擎 result.error 与工具面 message 共用）。
  String? get fatalMessage {
    final fatal = fatalIssues;
    if (fatal.isEmpty) return null;
    return fatal.map((issue) => issue.message).join('；');
  }
}

/// 节点类型必填的配置键（缺失只告警：引擎多数节点有兜底语义，但用户多半是
/// 忘了填）。
const Map<WorkflowNodeType, String> _requiredConfigKey =
    <WorkflowNodeType, String>{
  WorkflowNodeType.text: 'text',
  WorkflowNodeType.aiGenerate: 'prompt',
  WorkflowNodeType.httpRequest: 'url',
  WorkflowNodeType.extract: 'pattern',
};

/// 校验一条工作流。[supportsCommands] 由宿主给出：App 侧沙盒未接线时为 false，
/// 此时图里的命令节点是 fatal，而不是跑到那个节点才抛异常。
WorkflowValidationResult validateWorkflow(
  WorkflowDefinition definition, {
  bool supportsCommands = false,
  AppLocalizations? l10n,
}) {
  final issues = <WorkflowIssue>[];

  if (definition.nodes.isEmpty) {
    return WorkflowValidationResult(<WorkflowIssue>[
      WorkflowIssue(
        code: 'empty_graph',
        message: l10n?.workflowValidationEmptyGraph ?? 'The workflow has no nodes',
        fatal: true,
      ),
    ]);
  }

  final nodesById = <String, WorkflowNode>{};
  final duplicateIds = <String>{};
  for (final node in definition.nodes) {
    if (nodesById.containsKey(node.id)) {
      duplicateIds.add(node.id);
    } else {
      nodesById[node.id] = node;
    }
  }
  for (final id in duplicateIds) {
    issues.add(WorkflowIssue(
      code: 'duplicate_node_id',
      message: l10n?.workflowValidationDuplicateNodeId(id) ?? 'Duplicate node id: $id',
      nodeId: id,
      fatal: true,
    ));
  }

  final starts = <WorkflowNode>[
    for (final node in definition.nodes)
      if (node.type == WorkflowNodeType.start) node,
  ];
  if (starts.isEmpty) {
    issues.add(WorkflowIssue(
      code: 'missing_start',
      message: l10n?.workflowValidationMissingStart ?? 'The workflow has no start node',
      fatal: true,
    ));
  } else if (starts.length > 1) {
    issues.add(WorkflowIssue(
      code: 'multiple_start',
      message: l10n?.workflowValidationMultipleStart(starts.length) ?? 'There are ${starts.length} start nodes; each would run its own chain',
      nodeId: starts.first.id,
    ));
  }

  final outgoing = <String, List<WorkflowEdge>>{};
  final incoming = <String, List<WorkflowEdge>>{};
  for (final edge in definition.edges) {
    final from = nodesById[edge.fromNodeId];
    final to = nodesById[edge.toNodeId];
    if (from == null || to == null) {
      issues.add(WorkflowIssue(
        code: 'edge_unknown_node',
        message:
            l10n?.workflowValidationEdgeUnknownNode(
              edge.id,
              from == null ? edge.fromNodeId : edge.toNodeId,
            ) ??
            'Edge ${edge.id} points to a node that does not exist'
                ' (${from == null ? edge.fromNodeId : edge.toNodeId})',
        nodeId: from == null ? edge.toNodeId : edge.fromNodeId,
        fatal: true,
      ));
      continue;
    }
    if (edge.fromNodeId == edge.toNodeId) {
      issues.add(WorkflowIssue(
        code: 'self_edge',
        message: l10n?.workflowValidationSelfEdge(edge.id, from.name) ?? 'Edge ${edge.id} connects "${from.name}" to itself',
        nodeId: from.id,
        fatal: true,
      ));
      continue;
    }
    if (!from.type.outputPorts.contains(edge.fromPort)) {
      issues.add(WorkflowIssue(
        code: 'edge_unknown_port',
        message: l10n?.workflowValidationNoOutputPort(from.name, edge.fromPort) ?? '"${from.name}" has no output port ${edge.fromPort}',
        nodeId: from.id,
        fatal: true,
      ));
      continue;
    }
    if (!to.type.inputPorts.contains(edge.toPort)) {
      issues.add(WorkflowIssue(
        code: 'edge_unknown_port',
        message: l10n?.workflowValidationNoInputPort(to.name, edge.toPort) ?? '"${to.name}" has no input port ${edge.toPort}',
        nodeId: to.id,
        fatal: true,
      ));
      continue;
    }
    (outgoing[edge.fromNodeId] ??= <WorkflowEdge>[]).add(edge);
    (incoming[edge.toNodeId] ??= <WorkflowEdge>[]).add(edge);
  }

  // 成环：依赖驱动执行下，环上的节点永远等不到输入齐，必须提前拒绝
  // （不能像 v1 那样静默跳过）。
  final visiting = <String>{};
  final done = <String>{};
  var hasCycle = false;
  void visit(String id) {
    if (hasCycle || done.contains(id)) return;
    if (!visiting.add(id)) {
      hasCycle = true;
      final node = nodesById[id];
      issues.add(WorkflowIssue(
        code: 'cycle',
        message: l10n?.workflowValidationCycle(node?.name ?? id) ?? 'The workflow has a cycle: ${node?.name ?? id} leads back to itself',
        nodeId: id,
        fatal: true,
      ));
      return;
    }
    for (final edge in outgoing[id] ?? const <WorkflowEdge>[]) {
      visit(edge.toNodeId);
    }
    visiting.remove(id);
    done.add(id);
  }

  for (final start in starts) {
    visit(start.id);
  }

  // 可达性：只有从「开始」节点走得到的节点才会被执行。
  final reachable = <String>{};
  final queue = <String>[for (final start in starts) start.id];
  while (queue.isNotEmpty) {
    final id = queue.removeLast();
    if (!reachable.add(id)) continue;
    for (final edge in outgoing[id] ?? const <WorkflowEdge>[]) {
      queue.add(edge.toNodeId);
    }
  }

  for (final node in definition.nodes) {
    if (!reachable.contains(node.id)) {
      issues.add(WorkflowIssue(
        code: 'unreachable_node',
        message: l10n?.workflowValidationUnreachableNode(node.name) ?? '"${node.name}" is unreachable from the start node and will not run',
        nodeId: node.id,
      ));
      continue;
    }
    if (node.type == WorkflowNodeType.command && !supportsCommands) {
      issues.add(WorkflowIssue(
        code: 'command_not_wired',
        message: l10n?.workflowValidationCommandNotWired(node.name) ?? '"${node.name}" is a command node and needs a sandbox (not wired in this environment)',
        nodeId: node.id,
        fatal: true,
      ));
    }
    if (node.type == WorkflowNodeType.condition) {
      final branches = <String>{
        for (final edge in outgoing[node.id] ?? const <WorkflowEdge>[])
          edge.fromPort,
      };
      if (!branches.contains('true') && !branches.contains('false')) {
        issues.add(WorkflowIssue(
          code: 'condition_no_branch',
          message: l10n?.workflowValidationConditionNoBranch(node.name) ?? 'Condition node "${node.name}" has neither true nor false output connected',
          nodeId: node.id,
        ));
      }
    }
    final requiredKey = _requiredConfigKey[node.type];
    if (requiredKey != null) {
      final value = node.config[requiredKey]?.toString().trim() ?? '';
      if (value.isEmpty) {
        issues.add(WorkflowIssue(
          code: 'missing_config',
          message: l10n?.workflowValidationMissingConfig(node.name, requiredKey) ?? '"${node.name}" is missing "$requiredKey"',
          nodeId: node.id,
        ));
      }
    }
  }

  return WorkflowValidationResult(issues);
}
