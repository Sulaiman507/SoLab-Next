import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/workflow/services/workflow_generation_stream.dart';

/// 流式增量解析器契约（2026-10-04：生成要实时上画布）。
void main() {
  const json =
      '{"name":"翻译审校",'
      '"nodes":['
      '{"id":"s","type":"start","name":"开始"},'
      '{"id":"ai","type":"ai_generate","name":"直译","config":{"prompt":"翻译：{{start}}"}},'
      '{"id":"o","type":"output","name":"输出"}'
      '],'
      '"edges":['
      '{"id":"s-ai","fromNodeId":"s","fromPort":"out","toNodeId":"ai","toPort":"in"},'
      '{"id":"ai-o","fromNodeId":"ai","fromPort":"out","toNodeId":"o","toPort":"in"}'
      ']}';

  test('小块喂入：节点/连线按序发出，不重复、不提前', () {
    final parser = WorkflowStreamParser();
    final names = <String>[];
    final nodeIds = <String>[];
    final edgeKeys = <String>[];
    for (var i = 0; i < json.length; i += 5) {
      final end = (i + 5) > json.length ? json.length : i + 5;
      for (final event in parser.feed(json.substring(i, end))) {
        switch (event) {
          case WorkflowNameEvent(:final name):
            names.add(name);
          case WorkflowNodeEvent(:final node):
            nodeIds.add(node.id);
          case WorkflowEdgeEvent(:final edge):
            edgeKeys.add('${edge.fromNodeId}->${edge.toNodeId}');
          case WorkflowProgressEvent():
          case WorkflowDoneEvent():
            break;
        }
      }
    }
    expect(names, <String>['翻译审校']);
    expect(nodeIds, <String>['s', 'ai', 'o']);
    expect(edgeKeys, <String>['s->ai', 'ai->o']);
  });

  test('一次性喂入围栏文本：段落定位正确，前后废话不干扰', () {
    final parser = WorkflowStreamParser();
    final nodeIds = <String>[];
    final edgeKeys = <String>[];
    for (final event in parser.feed('好的，这是结果：\n```json\n$json\n```\n还要调整吗？')) {
      switch (event) {
        case WorkflowNodeEvent(:final node):
          nodeIds.add(node.id);
        case WorkflowEdgeEvent(:final edge):
          edgeKeys.add('${edge.fromNodeId}->${edge.toNodeId}');
        case WorkflowNameEvent():
        case WorkflowProgressEvent():
        case WorkflowDoneEvent():
          break;
      }
    }
    expect(nodeIds, <String>['s', 'ai', 'o']);
    expect(edgeKeys, <String>['s->ai', 'ai->o']);
  });

  test('半个节点不上屏：对象未闭合前不发事件', () {
    final parser = WorkflowStreamParser();
    final half =
        '{"name":"半截","nodes":[{"id":"s","type":"start","name":"开';
    final events = parser.feed(half);
    expect(events.whereType<WorkflowNodeEvent>(), isEmpty);
  });

  test('节点名不冒充工作流名（顶层 name 只在 nodes 之前取）', () {
    final parser = WorkflowStreamParser();
    final events = parser.feed(
      '{"nodes":[{"id":"s","type":"start","name":"开始"}],"name":"真名字"}',
    );
    expect(events.whereType<WorkflowNameEvent>(), isEmpty,
        reason: 'name 在 nodes 之后时不提前上屏，由整段解析兜底');
  });

  test('节点自带 name 不误当工作流名', () {
    final parser = WorkflowStreamParser();
    // 无顶层 name，直接进 nodes：第一个节点名不该被当成工作流名。
    final events = parser.feed(
      '{"nodes":[{"id":"s","type":"start","name":"开始"}]}',
    );
    expect(events.whereType<WorkflowNameEvent>(), isEmpty);
    expect(events.whereType<WorkflowNodeEvent>().map((e) => e.node.id),
        <String>['s']);
  });
}
