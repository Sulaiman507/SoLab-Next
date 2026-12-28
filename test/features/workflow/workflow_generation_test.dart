import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/workflow/services/workflow_generation.dart';

/// AI 生成工作流的解析与校验契约（2026-10-03 新功能线）。
void main() {
  const validJson = '''
{
  "name": "翻译审校",
  "nodes": [
    {"id": "s", "type": "start", "name": "开始"},
    {"id": "ai", "type": "ai_generate", "name": "直译", "config": {"prompt": "翻译：{{start}}"}},
    {"id": "o", "type": "output", "name": "输出"}
  ],
  "edges": [
    {"id": "s-ai", "fromNodeId": "s", "fromPort": "out", "toNodeId": "ai", "toPort": "in"},
    {"id": "ai-o", "fromNodeId": "ai", "fromPort": "out", "toNodeId": "o", "toPort": "in"}
  ]
}
''';

  test('裸 JSON：解析成功、自动补 id、静态校验通过', () {
    final result = WorkflowGeneration.parse(validJson);
    expect(result.ok, isTrue, reason: result.error);
    final flow = result.flow!;
    expect(flow.name, '翻译审校');
    expect(flow.id, isNotEmpty);
    expect(flow.nodes, hasLength(3));
    expect(flow.nodes[1].config['prompt'], contains('{{start}}'));
  });

  test('edges 回归：AI 的 fromNodeId/toNodeId 键名必须解析出来（不再是 0 条）', () {
    // 2026-10-04 真机「生成的工作流没有连线」：提示词用 fromNodeId/toNodeId，
    // 解析只认 from/to，整批边被静默丢弃。此测试锁死这条链路。
    final result = WorkflowGeneration.parse(validJson);
    expect(result.ok, isTrue, reason: result.error);
    final edges = result.flow!.edges;
    expect(edges, hasLength(2));
    expect(edges[0].fromNodeId, 's');
    expect(edges[0].toNodeId, 'ai');
    expect(edges[0].fromPort, 'out');
    expect(edges[0].toPort, 'in');
    expect(edges[1].fromNodeId, 'ai');
    expect(edges[1].toNodeId, 'o');
  });

  test('edges 兼容：导出格式 from/to 与 source/target 别名都能读', () {
    const raw = '''
{
  "name": "别名",
  "nodes": [
    {"id": "a", "type": "start", "name": "开始"},
    {"id": "b", "type": "output", "name": "输出"}
  ],
  "edges": [
    {"id": "e1", "from": "a", "to": "b"},
    {"id": "e2", "source": "a", "target": "b", "sourcePort": "output", "targetPort": "input"}
  ]
}
''';
    final result = WorkflowGeneration.parse(raw);
    expect(result.ok, isTrue, reason: result.error);
    // e1 与 e2 归一后是同一对端口（out→in），去重后应只剩 1 条。
    expect(result.flow!.edges, hasLength(1));
    expect(result.flow!.edges.single.fromPort, 'out');
    expect(result.flow!.edges.single.toPort, 'in');
  });

  test('坐标全缺省（AI 常见）：自动分层排布，不再全部叠在 (0,0)', () {
    final result = WorkflowGeneration.parse(validJson);
    expect(result.ok, isTrue, reason: result.error);
    final positions = result.flow!.nodes.map((n) => n.position).toList();
    expect(positions.toSet().length, positions.length, reason: '节点坐标不得重复');
    // 纵向分层（手机竖屏一屏看全）：链式图 y 逐层递增，x 同列对齐。
    expect(positions[1].dy, greaterThan(positions[0].dy));
    expect(positions[2].dy, greaterThan(positions[1].dy));
  });

  test('悬挂边与重复边在解析层清理（不进画布/引擎）', () {
    const raw = '''
{
  "name": "脏图",
  "nodes": [
    {"id": "s", "type": "start", "name": "开始"},
    {"id": "o", "type": "output", "name": "输出"}
  ],
  "edges": [
    {"id": "good", "fromNodeId": "s", "fromPort": "out", "toNodeId": "o", "toPort": "in"},
    {"id": "dup", "fromNodeId": "s", "fromPort": "out", "toNodeId": "o", "toPort": "in"},
    {"id": "ghost", "fromNodeId": "s", "fromPort": "out", "toNodeId": "not-exist", "toPort": "in"}
  ]
}
''';
    final result = WorkflowGeneration.parse(raw);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.flow!.edges, hasLength(1));
    expect(result.flow!.edges.single.id, 'good');
  });

  test('代码围栏 + 前后废话：照样能提取', () {
    final raw = '好的，这是你要的工作流：\n```json\n$validJson\n```\n需要我调整吗？';
    final result = WorkflowGeneration.parse(raw);
    expect(result.ok, isTrue, reason: result.error);
  });

  test('无 JSON：结构化失败', () {
    final result = WorkflowGeneration.parse('抱歉，我想不出来。');
    expect(result.ok, isFalse);
    expect(result.error, contains('JSON'));
  });

  test('静态校验不过（缺开始节点）→ 失败并给原因', () {
    final raw = validJson.replaceAll('"type": "start"', '"type": "text"');
    final result = WorkflowGeneration.parse(raw);
    expect(result.ok, isFalse);
    expect(result.error, contains('validation'));
  });

  test('提示词带上 DSL 规格与用户需求（节点类型/端口/JSON 结构）', () {
    final prompt = WorkflowGeneration.buildPrompt('把英文先翻译再总结');
    expect(prompt, contains('ai_generate'));
    expect(prompt, contains('http_request'));
    expect(prompt, contains('condition'));
    expect(prompt, contains('{{start}}'));
    expect(prompt, contains('把英文先翻译再总结'));
    expect(prompt, contains('JSON'));
  });

  test('生成结果里 name 缺省时有兜底名（不空、可存）', () {
    final raw = validJson.replaceFirst('"name": "翻译审校",', '');
    final result = WorkflowGeneration.parse(raw);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.flow!.name.trim(), isNotEmpty);
  });
}
