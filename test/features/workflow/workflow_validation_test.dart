import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/workflow/engine/workflow_validation.dart';
import 'package:solab/features/workflow/models/workflow_models.dart';

/// 运行前预检的契约（2026-10-02）：问题必须在跑之前变成结构化清单，
/// 而不是跑到一半才炸在某个节点上。
WorkflowNode n(
  String id,
  WorkflowNodeType type, {
  Map<String, dynamic> config = const <String, dynamic>{},
}) =>
    WorkflowNode(id: id, type: type, name: id, config: config);

WorkflowEdge e(
  String from,
  String to, {
  String fromPort = 'out',
  String toPort = 'in',
}) =>
    WorkflowEdge(
      id: '$from-$to-$fromPort',
      fromNodeId: from,
      fromPort: fromPort,
      toNodeId: to,
      toPort: toPort,
    );

WorkflowDefinition flow(
  List<WorkflowNode> nodes, [
  List<WorkflowEdge> edges = const <WorkflowEdge>[],
]) =>
    WorkflowDefinition(id: 'w', name: 'w', nodes: nodes, edges: edges);

WorkflowIssue? findIssue(WorkflowValidationResult result, String code) {
  for (final issue in result.issues) {
    if (issue.code == code) return issue;
  }
  return null;
}

void main() {
  test('空图：致命 empty_graph', () {
    final result = validateWorkflow(flow(<WorkflowNode>[]));
    expect(result.ok, isFalse);
    expect(findIssue(result, 'empty_graph')!.fatal, isTrue);
  });

  test('缺开始节点：致命，文案点名「开始」', () {
    final result = validateWorkflow(flow(<WorkflowNode>[n('t', WorkflowNodeType.text)]));
    expect(result.ok, isFalse);
    expect(result.fatalMessage, contains('start'));
  });

  test('节点 id 重复：致命', () {
    final result = validateWorkflow(flow(<WorkflowNode>[
      n('s', WorkflowNodeType.start),
      n('x', WorkflowNodeType.text, config: <String, dynamic>{'text': 'a'}),
      n('x', WorkflowNodeType.text, config: <String, dynamic>{'text': 'b'}),
    ]));
    expect(result.ok, isFalse);
    expect(findIssue(result, 'duplicate_node_id'), isNotNull);
  });

  test('悬空边 / 端口对不上 / 自环：都是致命', () {
    expect(
      validateWorkflow(flow(
        <WorkflowNode>[n('s', WorkflowNodeType.start)],
        <WorkflowEdge>[e('s', 'ghost')],
      )).ok,
      isFalse,
    );
    expect(
      validateWorkflow(flow(
        <WorkflowNode>[
          n('s', WorkflowNodeType.start),
          n('t', WorkflowNodeType.text, config: <String, dynamic>{'text': 'x'}),
        ],
        <WorkflowEdge>[e('s', 't', toPort: 'a')],
      )).ok,
      isFalse,
      reason: 'text 节点没有 a 这个输入口',
    );
    expect(
      validateWorkflow(flow(
        <WorkflowNode>[
          n('s', WorkflowNodeType.start),
          n('t', WorkflowNodeType.text, config: <String, dynamic>{'text': 'x'}),
        ],
        <WorkflowEdge>[e('t', 't')],
      )).ok,
      isFalse,
    );
  });

  test('成环：致命（依赖驱动执行下环永远等不到输入齐）', () {
    final result = validateWorkflow(flow(
      <WorkflowNode>[
        n('s', WorkflowNodeType.start),
        n('a', WorkflowNodeType.text, config: <String, dynamic>{'text': 'a'}),
        n('b', WorkflowNodeType.text, config: <String, dynamic>{'text': 'b'}),
      ],
      <WorkflowEdge>[e('s', 'a'), e('a', 'b'), e('b', 'a')],
    ));
    expect(result.ok, isFalse);
    expect(findIssue(result, 'cycle'), isNotNull);
  });

  test('命令节点：宿主未接线是致命，接线后放行', () {
    final graph = flow(
      <WorkflowNode>[
        n('s', WorkflowNodeType.start),
        n('c', WorkflowNodeType.command,
            config: <String, dynamic>{'command': 'echo hi'}),
      ],
      <WorkflowEdge>[e('s', 'c')],
    );
    final blocked = validateWorkflow(graph);
    expect(blocked.ok, isFalse);
    expect(findIssue(blocked, 'command_not_wired')!.fatal, isTrue);

    expect(validateWorkflow(graph, supportsCommands: true).ok, isTrue);
  });

  test('警告项：不可达 / 缺配置 / 条件没接出口 / 多个开始', () {
    final result = validateWorkflow(flow(
      <WorkflowNode>[
        n('s', WorkflowNodeType.start),
        n('s2', WorkflowNodeType.start),
        n('t', WorkflowNodeType.text),
        n('c', WorkflowNodeType.condition,
            config: <String, dynamic>{'expression': 'contains:x'}),
        n('o', WorkflowNodeType.output),
        n('orphan', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'x'}),
      ],
      <WorkflowEdge>[e('s', 't'), e('t', 'c'), e('c', 'o', fromPort: 'true')],
    ));
    expect(result.ok, isTrue, reason: '全是告警，不拦运行');
    expect(findIssue(result, 'unreachable_node'), isNotNull);
    expect(findIssue(result, 'missing_config'), isNotNull);
    expect(findIssue(result, 'multiple_start'), isNotNull);
    expect(findIssue(result, 'cycle'), isNull);
  });

  test('条件节点接了一侧出口就不算「没接」', () {
    final result = validateWorkflow(flow(
      <WorkflowNode>[
        n('s', WorkflowNodeType.start),
        n('c', WorkflowNodeType.condition),
        n('t', WorkflowNodeType.text, config: <String, dynamic>{'text': 'x'}),
      ],
      <WorkflowEdge>[e('s', 'c'), e('c', 't', fromPort: 'false')],
    ));
    expect(findIssue(result, 'condition_no_branch'), isNull);
  });

  test('合法图：ok 且没有致命项', () {
    final result = validateWorkflow(flow(
      <WorkflowNode>[
        n('s', WorkflowNodeType.start),
        n('a', WorkflowNodeType.aiGenerate,
            config: <String, dynamic>{'prompt': '写一句话'}),
        n('o', WorkflowNodeType.output),
      ],
      <WorkflowEdge>[e('s', 'a'), e('a', 'o')],
    ));
    expect(result.ok, isTrue);
    expect(result.fatalMessage, isNull);
  });
}
