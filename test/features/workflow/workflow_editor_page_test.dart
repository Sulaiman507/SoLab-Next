import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyuh_node_flow/vyuh_node_flow.dart';

import 'package:solab/features/workflow/models/workflow_models.dart';
import 'package:solab/features/workflow/pages/workflow_editor_page.dart';
import 'package:solab/shared/widgets/snackbar.dart';
import 'package:solab/features/workflow/services/workflow_store.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';

/// 编辑器行为契约（2026-10-02 审核）。
///
/// 撤销/重做是自研快照栈（vyuh_node_flow 没有官方 history 插件），此前压栈
/// 时机写反了——压进去的是「改完」的状态，UI 上看不出问题，点撤销却原地踏步。
/// 这里用**真页面**把「加节点 → 撤销 → 重做」钉死；顺带锁运行面板的起始输入
/// 与命令节点的运行前预检。
WorkflowNode node(
  String id,
  WorkflowNodeType type,
  String name, [
  Offset position = Offset.zero,
]) => WorkflowNode(id: id, type: type, name: name, position: position);

WorkflowEdge edge(String from, String to) => WorkflowEdge(
  id: '$from-$to',
  fromNodeId: from,
  fromPort: 'out',
  toNodeId: to,
  toPort: 'in',
);

WorkflowDefinition definition(
  List<WorkflowNode> nodes, [
  List<WorkflowEdge> edges = const <WorkflowEdge>[],
]) =>
    WorkflowDefinition(id: 'wf-test', name: '测试流', nodes: nodes, edges: edges);

/// 直接从编辑器 widget 上取 controller：撤销会换 controller，所以每次都要重取。
NodeFlowController<WorkflowNode, dynamic> controllerOf(WidgetTester tester) =>
    tester
        .widget<NodeFlowEditor<WorkflowNode, dynamic>>(
          find.byType(NodeFlowEditor<WorkflowNode, dynamic>),
        )
        .controller;

/// 收掉 App 标准通知（顶部 overlay）：避免 3 秒自动消失的 Timer 留到测试结束
/// （pending timer 会判失败），也防止提示挡住后续点击。
Future<void> clearTips(WidgetTester tester) async {
  AppSnackBarManager().dismissAll();
  await tester.pumpAndSettle();
}

Future<void> pumpEditor(WidgetTester tester, WorkflowDefinition flow) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      // 通知走 App 标准样式（顶部 overlay）——测试按仓库惯例包一层才能断言。
      home: AppSnackBarOverlay(
        child: WorkflowEditorPage(workflow: flow, store: WorkflowStore()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('添加节点后撤销能回退、重做能回来', (tester) async {
    await pumpEditor(
      tester,
      definition(
        <WorkflowNode>[
          node('s', WorkflowNodeType.start, '起点'),
          node('t', WorkflowNodeType.text, '生成'),
        ],
        <WorkflowEdge>[edge('s', 't')],
      ),
    );
    expect(controllerOf(tester).nodes.length, 2);

    await tester.tap(find.byIcon(Lucide.Plus));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '文本'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).nodes.length, 3, reason: '添加节点要真的进画布');

    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(
      controllerOf(tester).nodes.length,
      2,
      reason: '撤销必须真的回退（压栈时机错了就会原地踏步）',
    );

    await tester.tap(find.byTooltip('重做'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).nodes.length, 3, reason: '重做要能回来');
  });

  testWidgets('运行面板：有起始输入，且命令节点在运行前就被预检拦下', (tester) async {
    await pumpEditor(
      tester,
      definition(
        <WorkflowNode>[
          node('s', WorkflowNodeType.start, '起点'),
          node('c', WorkflowNodeType.command, '跑命令'),
        ],
        <WorkflowEdge>[edge('s', 'c')],
      ),
    );

    await tester.tap(find.byTooltip('运行'));
    await tester.pumpAndSettle();
    expect(
      find.text('起始输入（可选）'),
      findsOneWidget,
      reason: '内置 AI 模板要吃 input，运行面板必须给入口',
    );

    await tester.tap(find.widgetWithText(FilledButton, '运行'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('还不能运行'),
      findsOneWidget,
      reason: '命令节点没接线：预检阶段就拒绝，不该跑起来再失败',
    );
    await clearTips(tester);
  });

  testWidgets('运行面板：纯本地工作流能跑完并给出结果', (tester) async {
    await pumpEditor(
      tester,
      definition(
        <WorkflowNode>[
          node('s', WorkflowNodeType.start, '起点'),
          node('t', WorkflowNodeType.text, '生成'),
        ],
        <WorkflowEdge>[edge('s', 't')],
      ),
    );
    await tester.tap(find.byTooltip('运行'));
    await tester.pumpAndSettle();
    // 文本节点没填内容只会有告警（missing_config），不该拦运行。
    await tester.tap(find.widgetWithText(FilledButton, '运行'));
    await tester.pumpAndSettle();
    // 两处都会报完成：运行面板的收口摘要 + 标准通知。
    expect(find.textContaining('运行完成'), findsWidgets);
    await clearTips(tester);
  });

  // ---------------------------------------------------------------------------
  // 连线（用户 2026-10-01 报「线连接不上」）。此前只有独立画布的测试，测的不是
  // 真页面里的端口配置；这一组直接在 WorkflowEditorPage 上拖**真实端口控件**。
  //
  // 注意：getPortWorldPosition 给的是模型坐标（不是屏幕坐标），拿它去算拖拽
  // 起点会跑偏（我第一版就栽在这）。所以这里直接按 PortWidget 取渲染中心——
  // 那才是真正的手势命中点。
  // ---------------------------------------------------------------------------

  Finder portFinder(String nodeId, String portId) => find.byWidgetPredicate(
    (widget) =>
        widget is PortWidget &&
        widget.nodeId == nodeId &&
        widget.port.id == portId,
  );

  /// 拖线：先来一小段位移把手势"唤醒"，再分步走到目标端口。
  ///
  /// 注意 [nudge] 必须从总位移里扣掉——第一版没扣，落点比端口多出 12px，
  /// 超出端口的吸附半径（PortSnapDistance 默认 8）就掉不上，测试假红。
  Future<void> dragPort(WidgetTester tester, Offset from, Offset to) async {
    const nudge = Offset(12, 0);
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(nudge);
    await tester.pump(const Duration(milliseconds: 50));
    const steps = 12;
    final delta = (to - from - nudge) / steps.toDouble();
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(delta);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  /// 节点卡片在屏幕上的矩形（_NodeCard 是页面私有类，按运行时类型找；
  /// 两张卡片时按「与端口中心最近」匹配，不依赖树的顺序）。
  Rect cardRectNear(
    WidgetTester tester,
    Offset portCenter, {
    required bool output,
  }) {
    final cards = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_NodeCard',
    );
    Rect? best;
    var bestScore = double.infinity;
    for (var i = 0; i < cards.evaluate().length; i++) {
      final rect = tester.getRect(cards.at(i));
      final score =
          (rect.center.dy - portCenter.dy).abs() +
          (output
              ? (rect.right - portCenter.dx).abs()
              : (rect.left - portCenter.dx).abs());
      if (score < bestScore) {
        bestScore = score;
        best = rect;
      }
    }
    return best!;
  }

  testWidgets('真页面：拖端口能建连线，且端口落在卡片侧边中部', (tester) async {
    await pumpEditor(
      tester,
      definition(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(80, 140)),
        node('t', WorkflowNodeType.text, '生成', const Offset(620, 140)),
      ]),
    );
    expect(controllerOf(tester).connections, isEmpty, reason: '这条测的就是"连得上"');
    expect(portFinder('s', 'out'), findsOneWidget);
    expect(portFinder('t', 'in'), findsOneWidget);

    final outCenter = tester.getCenter(portFinder('s', 'out'));
    final inCenter = tester.getCenter(portFinder('t', 'in'));
    // 用户看得见的判据：端口圆点必须在卡片侧边的垂直中线上。
    expect(
      outCenter.dy,
      closeTo(cardRectNear(tester, outCenter, output: true).center.dy, 1.5),
      reason: '输出端口要落在卡片右侧中部',
    );
    expect(
      inCenter.dy,
      closeTo(cardRectNear(tester, inCenter, output: false).center.dy, 1.5),
      reason: '输入端口要落在卡片左侧中部',
    );

    await dragPort(tester, outCenter, inCenter);

    final after = controllerOf(tester);
    expect(
      after.connections,
      hasLength(1),
      reason: '真页面必须连得上（用户报的"线连接不上"就是这条）',
    );
    final connection = after.connections.single;
    expect(connection.sourceNodeId, 's');
    expect(connection.sourcePortId, 'out');
    expect(connection.targetNodeId, 't');
    expect(connection.targetPortId, 'in');
  });

  testWidgets('真页面：反向拖（从输入端起拖）也能连上', (tester) async {
    await pumpEditor(
      tester,
      definition(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(80, 140)),
        node('t', WorkflowNodeType.text, '生成', const Offset(620, 140)),
      ]),
    );
    await dragPort(
      tester,
      tester.getCenter(portFinder('t', 'in')),
      tester.getCenter(portFinder('s', 'out')),
    );
    expect(
      controllerOf(tester).connections,
      hasLength(1),
      reason: '从输入端起拖也要能连（方向自动翻转）',
    );
  });

  testWidgets('真页面：一个入口只接一条线（第二条被拒）', (tester) async {
    await pumpEditor(
      tester,
      definition(<WorkflowNode>[
        node('s1', WorkflowNodeType.start, '起点一', const Offset(80, 60)),
        node('s2', WorkflowNodeType.start, '起点二', const Offset(80, 380)),
        node('t', WorkflowNodeType.text, '生成', const Offset(680, 220)),
      ]),
    );
    await dragPort(
      tester,
      tester.getCenter(portFinder('s1', 'out')),
      tester.getCenter(portFinder('t', 'in')),
    );
    expect(controllerOf(tester).connections, hasLength(1), reason: '第一条要能建');

    await dragPort(
      tester,
      tester.getCenter(portFinder('s2', 'out')),
      tester.getCenter(portFinder('t', 'in')),
    );
    expect(
      controllerOf(tester).connections,
      hasLength(1),
      reason: '第二个上游必须被拒：多上游要走 merge 节点，否则引擎的"入边到齐"语义会被悄悄破坏',
    );
  });

  testWidgets('真页面：选中连线后能用「删除连线」删掉（移动端没有 Delete 键）', (tester) async {
    await pumpEditor(
      tester,
      definition(
        <WorkflowNode>[
          node('s', WorkflowNodeType.start, '起点', const Offset(80, 140)),
          node('t', WorkflowNodeType.text, '生成', const Offset(620, 140)),
        ],
        <WorkflowEdge>[edge('s', 't')],
      ),
    );
    final controller = controllerOf(tester);
    expect(controller.connections, hasLength(1));
    controller.selectConnection(controller.connections.single.id);
    await tester.pumpAndSettle();
    expect(find.text('删除连线'), findsOneWidget, reason: '选中连线要出现删除入口');

    await tester.tap(find.text('删除连线'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).connections, isEmpty, reason: '删除后连线要真的没了');
  });
}
