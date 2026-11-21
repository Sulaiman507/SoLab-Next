import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vyuh_node_flow/vyuh_node_flow.dart';

import 'package:solab/features/workflow/models/workflow_models.dart';

/// 画布连线契约：用户 2026-10-01 真机反馈「线连接不上」。这里用桌面 widget
/// 测试把「从输出端口拖到输入端口 → 建立连线」钉死——测试里连不上就是代码
/// 问题，直接调试；测试里连得上才轮到排查真机因素。
void main() {
  testWidgets('从输出端口拖到输入端口能建立连线', (tester) async {
    WorkflowNode nodeOf(String id, Offset position) => WorkflowNode(
          id: id,
          type: WorkflowNodeType.text,
          name: id,
          position: position,
        );

    final a = nodeOf('a', const Offset(100, 100));
    final b = nodeOf('b', const Offset(500, 100));
    final controller = NodeFlowController<WorkflowNode, dynamic>(
      nodes: <Node<WorkflowNode>>[
        Node<WorkflowNode>(
          id: a.id,
          type: a.type.wireName,
          position: a.position,
          data: a,
          size: const Size(176, 84),
          ports: <Port>[
            Port(
              id: 'out',
              name: 'out',
              position: PortPosition.right,
              offset: const Offset(0, 42),
            ),
          ],
        ),
        Node<WorkflowNode>(
          id: b.id,
          type: b.type.wireName,
          position: b.position,
          data: b,
          size: const Size(176, 84),
          ports: <Port>[
            Port(
              id: 'in',
              name: 'in',
              position: PortPosition.left,
              offset: const Offset(0, 42),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NodeFlowEditor<WorkflowNode, dynamic>(
            controller: controller,
            theme: NodeFlowTheme.light,
            nodeBuilder: (context, node) => const SizedBox(width: 176, height: 84),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认视口（原点 1x）：节点 a (100,100) 右端口 = (100+176, 100+42)。
    // 节点 b (500,100) 左端口 = (500, 142)。
    final origin = Offset.zero; // NodeFlowEditor 填满 body，画布原点即屏幕原点
    // 用 vyuh 自己的端口坐标 API（而不是手工推算）——它算出来的就是拖拽命中点。
    final aOut = controller.getPortWorldPosition('a', 'out');
    final bIn = controller.getPortWorldPosition('b', 'in');
    expect(aOut, isNotNull, reason: '端口坐标必须能算出来');
    expect(bIn, isNotNull);
    // 端口必须落在**侧边中部**（y ≈ 节点顶 + 高度/2）：此前 offset 语义用错，
    // 端口跑到顶边，真机拉线对不上（用户 2026-10-01「线连接不上」的根因）。
    expect(aOut!.dy, closeTo(100 + 42, 1), reason: '输出端口应在卡片右侧中部');
    expect(aOut.dx, closeTo(100 + 176 - 4.5, 1));
    final start = origin + aOut;
    final end = origin + bIn!;

    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(8, 0));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(22, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      controller.connections,
      hasLength(1),
      reason: '拖线必须建立连线；'
          '若为空，先查 canStartConnection 的拒绝条件（端口位置/方向/校验）',
    );
    if (controller.connections.isNotEmpty) {
      final connection = controller.connections.single;
      expect(connection.sourceNodeId, 'a');
      expect(connection.sourcePortId, 'out');
      expect(connection.targetNodeId, 'b');
      expect(connection.targetPortId, 'in');
    }
  });

  testWidgets('反向拖（从输入端口开始）也允许（vyuh 支持双向起拖）', (tester) async {
    // 参考实现允许从任一端起拖（n8n/React Flow 都是）；锁住这条以防退化。
    WorkflowNode nodeOf(String id, Offset position) => WorkflowNode(
          id: id,
          type: WorkflowNodeType.text,
          name: id,
          position: position,
        );

    final a = nodeOf('a', const Offset(100, 100));
    final b = nodeOf('b', const Offset(500, 100));
    final controller = NodeFlowController<WorkflowNode, dynamic>(
      nodes: <Node<WorkflowNode>>[
        Node<WorkflowNode>(
          id: a.id,
          type: a.type.wireName,
          position: a.position,
          data: a,
          size: const Size(176, 84),
          ports: <Port>[
            Port(
              id: 'out',
              name: 'out',
              position: PortPosition.right,
              offset: const Offset(0, 42),
            ),
          ],
        ),
        Node<WorkflowNode>(
          id: b.id,
          type: b.type.wireName,
          position: b.position,
          data: b,
          size: const Size(176, 84),
          ports: <Port>[
            Port(
              id: 'in',
              name: 'in',
              position: PortPosition.left,
              offset: const Offset(0, 42),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NodeFlowEditor<WorkflowNode, dynamic>(
            controller: controller,
            theme: NodeFlowTheme.light,
            nodeBuilder: (context, node) => const SizedBox(width: 176, height: 84),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final origin = Offset.zero; // NodeFlowEditor 填满 body，画布原点即屏幕原点
    final start = origin + const Offset(496, 142); // b 的输入端口
    final end = origin + const Offset(280, 142); // a 的输出端口

    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(-8, 0));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-22, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      controller.connections,
      hasLength(1),
      reason: '从输入端起拖也应建立连线（方向自动翻转）',
    );
  });
}
