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
import 'package:solab/l10n/app_localizations.dart';

/// 手机尺寸下的连线契约（用户 2026-10-02 报「画布上点它，怎么都连不上」）。
///
/// 桌面 widget 测试默认 800×600、缩放 1.0，端口命中区 29px —— 怎么测都是绿的。
/// 手机是 390×844，打开内置模板后「适配视图」把缩放压到最小档：
///   * 旧下限 0.3 → 端口圆点屏幕尺寸 13×0.3 = 3.9px，手指物理上点不中；
///   * 而且点端口当时什么都不做（只有「按住拖」一条路）。
/// 这组用例把「缩放下限」和「点选连线」两件事钉死在手机尺寸上。
///
/// 第二批补的是用户紧接着报的「节点拖不动、一碰就弹配置面板」：包把节点点击放在
/// **按下**时回调，接成「打开配置面板」就废掉了拖动；包里也没有 LongPress 手势。
WorkflowNode node(
  String id,
  WorkflowNodeType type,
  String name,
  Offset position,
) => WorkflowNode(id: id, type: type, name: name, position: position);

WorkflowDefinition flow(
  List<WorkflowNode> nodes, [
  List<WorkflowEdge> edges = const <WorkflowEdge>[],
]) => WorkflowDefinition(
  id: 'wf-phone',
  name: '手机流程',
  nodes: nodes,
  edges: edges,
);

/// 360×792 逻辑像素（vivo V2408A 实测：1440×3168 / dpr 4）。
void usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 3168);
  tester.view.devicePixelRatio = 4.0;
  addTearDown(tester.view.reset);
}

Future<void> pumpEditor(
  WidgetTester tester,
  WorkflowDefinition definition,
) async {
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
        child: WorkflowEditorPage(workflow: definition, store: WorkflowStore()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

NodeFlowController<WorkflowNode, dynamic> controllerOf(WidgetTester tester) =>
    tester
        .widget<NodeFlowEditor<WorkflowNode, dynamic>>(
          find.byType(NodeFlowEditor<WorkflowNode, dynamic>),
        )
        .controller;

Finder portFinder(String nodeId, String portId) => find.byWidgetPredicate(
  (widget) =>
      widget is PortWidget &&
      widget.nodeId == nodeId &&
      widget.port.id == portId,
);

Future<void> tapPort(WidgetTester tester, String nodeId, String portId) async {
  await tester.tapAt(tester.getCenter(portFinder(nodeId, portId)));
  await tester.pumpAndSettle();
}

/// 收掉 App 标准通知（顶部 overlay）：既让后续点击不被提示挡住（提示覆盖屏幕
/// 顶部一条，手机小视口下会压到画布），也避免 3 秒自动消失的 Timer 留到测试
/// 结束（pending timer 会判失败）。
Future<void> clearTips(WidgetTester tester) async {
  AppSnackBarManager().dismissAll();
  await tester.pumpAndSettle();
}

/// 「离这个端口最近」的卡片中心（`_NodeCard` 是页面私有类，只能按运行时类型找）。
///
/// 卡片中段远离两侧端口的命中区，用来测拖动最干净。
Offset cardCenterOf(WidgetTester tester, Finder port, {required bool output}) {
  final portCenter = tester.getCenter(port);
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
  return best!.center;
}

/// 内置模板已删（2026-10-03）：编辑器测试用本地样例当夹具。
WorkflowDefinition _sampleFlow() => WorkflowDefinition(
  id: 'sample-editor',
  name: '编辑器样例',
  nodes: <WorkflowNode>[
    const WorkflowNode(
      id: 'start',
      type: WorkflowNodeType.start,
      name: '开始',
      position: Offset(0, 0),
    ),
    const WorkflowNode(
      id: 'n2',
      type: WorkflowNodeType.aiGenerate,
      name: '生成',
      config: <String, dynamic>{'prompt': '写一段话'},
      position: Offset(320, 0),
    ),
    const WorkflowNode(
      id: 'n3',
      type: WorkflowNodeType.output,
      name: '输出',
      position: Offset(640, 0),
    ),
  ],
  edges: <WorkflowEdge>[
    const WorkflowEdge(
      id: 'e1',
      fromNodeId: 'start',
      fromPort: 'out',
      toNodeId: 'n2',
      toPort: 'in',
    ),
    const WorkflowEdge(
      id: 'e2',
      fromNodeId: 'n2',
      fromPort: 'out',
      toNodeId: 'n3',
      toPort: 'in',
    ),
  ],
);

void main() {
  testWidgets('手机打开大图：缩放不压到「端口只有几像素」的档位', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(tester, _sampleFlow());

    final controller = controllerOf(tester);
    // 2026-10-03 起编辑器有标题栏：工作流名称显示在顶部（用户点名要求）。
    final title = find.text(_sampleFlow().name);
    expect(title, findsOneWidget);
    // 旧实现：minZoom=0.3，适配视图直接压到 0.3，端口屏幕上 3.9px。
    expect(
      controller.viewport.zoom,
      greaterThanOrEqualTo(0.55),
      reason: '适配视图的下限必须停在「手指还够得着」的档位',
    );

    final portRect = tester.getRect(portFinder('start', 'out'));
    expect(
      portRect.width,
      greaterThanOrEqualTo(11),
      reason: '端口圆点的屏幕尺寸要看得见（旧值 13×0.3 = 3.9px）',
    );

    // 命中区比圆点大得多：手指偏 24 画布像素（屏幕上不到 15px）仍要算命中。
    final center = controller.getPortWorldPosition('start', 'out');
    expect(center, isNotNull);
    expect(
      controller.hitTestPort(center! + const Offset(24, 0)),
      isNotNull,
      reason: '端口命中区要够到手指：圆点小、命中区必须大',
    );
  });

  testWidgets('点出口 → 点入口：两次点击就能连线', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(60, 120)),
        node('t', WorkflowNodeType.text, '生成', const Offset(420, 120)),
      ]),
    );
    final controller = controllerOf(tester);
    expect(controller.connections, isEmpty);
    expect(
      controller.viewport.zoom,
      lessThan(1.0),
      reason: '这条用例要的就是「缩过之后还能点中」',
    );

    await tapPort(tester, 's', 'out');
    expect(
      find.textContaining('完成连线'),
      findsOneWidget,
      reason: '点了出口要出现「还差一步」的提示',
    );

    await clearTips(tester); // 提示会盖住画布顶部，先收掉再点第二个端口
    await tapPort(tester, 't', 'in');
    expect(
      controller.connections,
      hasLength(1),
      reason: '点选连线必须真的建线（用户报的就是「点它连不上」）',
    );
    final connection = controller.connections.single;
    expect(connection.sourceNodeId, 's');
    expect(connection.sourcePortId, 'out');
    expect(connection.targetNodeId, 't');
    expect(connection.targetPortId, 'in');
    expect(find.textContaining('完成连线'), findsNothing, reason: '连完要收掉提示');

    // 点选连线也要进撤销栈，而且只占一格（连线事件 + 显式记账叠两次就会要按两下）。
    await clearTips(tester); // 顶部通知会盖住标题栏，先收掉再点撤销
    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(
      controllerOf(tester).connections,
      isEmpty,
      reason: '点选出来的线必须一次撤销就回退',
    );
    await clearTips(tester);
  });

  testWidgets('点出口 → 点目标节点卡片也能收口（卡片比端口好点）', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(60, 120)),
        node('m', WorkflowNodeType.merge, '汇聚', const Offset(420, 120)),
      ]),
    );
    final controller = controllerOf(tester);

    await tapPort(tester, 's', 'out');
    final cards = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_NodeCard',
    );
    // 取「汇聚」那张卡片：端口是 start.out 的那张排除掉。
    final outCenter = tester.getCenter(portFinder('s', 'out'));
    Rect? target;
    for (var i = 0; i < cards.evaluate().length; i++) {
      final rect = tester.getRect(cards.at(i));
      if ((rect.center - outCenter).distance > 100) target = rect;
    }
    expect(target, isNotNull, reason: '两张卡片都要在屏幕上');
    await clearTips(tester); // 提示会盖住画布顶部，先收掉再点目标卡片
    await tester.tapAt(target!.center);
    await tester.pumpAndSettle();

    expect(controller.connections, hasLength(1));
    final connection = controller.connections.single;
    expect(connection.targetNodeId, 'm');
    expect(connection.targetPortId, 'a', reason: '汇聚有两个入口，自动挑第一个空的');
    await clearTips(tester);
  });

  testWidgets('同向两端被拒，点回自己的卡片 = 放弃连线', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(<WorkflowNode>[
        // 标题栏占掉约 56px 画布高度：第二张卡片要往上收，避免被底部工具栏
        // 盖住导致点不到（2026-10-03 编辑器加标题栏后的坐标对齐）。
        node('s1', WorkflowNodeType.start, '起点一', const Offset(60, 60)),
        node('s2', WorkflowNodeType.start, '起点二', const Offset(60, 300)),
      ]),
    );
    final controller = controllerOf(tester);

    await tapPort(tester, 's1', 'out');
    await tapPort(tester, 's2', 'out');
    expect(controller.connections, isEmpty, reason: '出口对出口不该建线');
    expect(find.textContaining('两端方向相同'), findsOneWidget);
    await clearTips(tester);

    // 起点还是 s1：点它自己的卡片 = 放弃连线，并打开配置面板（不该建线）。
    final s1Center = tester.getCenter(portFinder('s1', 'out'));
    final cards = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_NodeCard',
    );
    Rect? own;
    for (var i = 0; i < cards.evaluate().length; i++) {
      final rect = tester.getRect(cards.at(i));
      if ((rect.center - s1Center).distance < 200) own = rect;
    }
    expect(own, isNotNull);
    await tester.tapAt(own!.center);
    await tester.pumpAndSettle();

    expect(controller.connections, isEmpty);
    expect(find.text('删除节点'), findsOneWidget, reason: '点回自己的卡片 = 打开配置面板');
    await clearTips(tester);
  });

  testWidgets('节点能拖动，且拖动不会弹配置面板', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(60, 120)),
        node('t', WorkflowNodeType.text, '生成', const Offset(420, 120)),
      ]),
    );
    final controller = controllerOf(tester);
    final before = controller.getNode('s')!.position.value;
    final cardCenter = cardCenterOf(
      tester,
      portFinder('s', 'out'),
      output: true,
    );

    // 慢速拖：按住卡片中段走 120px。
    final gesture = await tester.startGesture(cardCenter);
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(10, 6));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    final after = controllerOf(tester).getNode('s')!.position.value;
    expect(
      (after - before).distance,
      greaterThan(40),
      reason:
          '按住卡片要能把节点拖走（包把节点点击放在按下时回调，'
          '如果那里开了弹窗，节点就永远拖不动）',
    );
    expect(find.text('删除节点'), findsNothing, reason: '拖动过程中不能弹出配置面板');
  });

  testWidgets('轻点卡片：打开配置面板；长按卡片：打开菜单', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(<WorkflowNode>[
        node('s', WorkflowNodeType.start, '起点', const Offset(60, 120)),
        node('t', WorkflowNodeType.text, '生成', const Offset(420, 120)),
      ]),
    );
    final cardCenter = cardCenterOf(
      tester,
      portFinder('s', 'out'),
      output: true,
    );

    await tester.tapAt(cardCenter);
    await tester.pumpAndSettle();
    expect(find.text('删除节点'), findsOneWidget, reason: '抬手时的轻点 = 打开配置面板');

    // 关掉面板，再长按。
    await tester.tapAt(const Offset(180, 120));
    await tester.pumpAndSettle();
    expect(find.text('删除节点'), findsNothing);

    final gesture = await tester.startGesture(cardCenter);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      find.text('复制一份'),
      findsOneWidget,
      reason: '包里没有任何 LongPress 手势，长按菜单得自己接（否则手机上没有复制/删除入口）',
    );
  });

  testWidgets('入口已接线：拒绝并说明原因', (tester) async {
    usePhoneViewport(tester);
    await pumpEditor(
      tester,
      flow(
        <WorkflowNode>[
          node('s1', WorkflowNodeType.start, '起点一', const Offset(60, 60)),
          node('s2', WorkflowNodeType.start, '起点二', const Offset(60, 400)),
          node('t', WorkflowNodeType.text, '生成', const Offset(420, 230)),
        ],
        <WorkflowEdge>[
          WorkflowEdge(
            id: 's1-t',
            fromNodeId: 's1',
            fromPort: 'out',
            toNodeId: 't',
            toPort: 'in',
          ),
        ],
      ),
    );
    final controller = controllerOf(tester);
    expect(controller.connections, hasLength(1));

    await tapPort(tester, 's2', 'out');
    await clearTips(tester); // 提示会盖住画布顶部，先收掉再点入口
    await tapPort(tester, 't', 'in');
    expect(
      controller.connections,
      hasLength(1),
      reason: '一个入口只接一条线（多上游要走「汇聚」节点）',
    );
    expect(find.textContaining('已经接了线'), findsOneWidget);
    await clearTips(tester);
  });
}
