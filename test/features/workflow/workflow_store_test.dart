import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/workflow/models/workflow_models.dart';
import 'package:solab/features/workflow/services/workflow_store.dart';

/// 工作流定义的序列化与存储契约（2026-10-01 新功能线）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('定义 JSON 往返：节点/连线/配置/坐标都保真', () {
    const flow = WorkflowDefinition(
      id: 'wf1',
      name: '测试流',
      nodes: <WorkflowNode>[
        WorkflowNode(id: 'n1', type: WorkflowNodeType.start, name: '开始'),
        WorkflowNode(
          id: 'n2',
          type: WorkflowNodeType.aiGenerate,
          name: '生成',
          config: <String, dynamic>{'prompt': '写一段话'},
        ),
      ],
      edges: <WorkflowEdge>[
        WorkflowEdge(
          id: 'e1',
          fromNodeId: 'n1',
          fromPort: 'out',
          toNodeId: 'n2',
          toPort: 'in',
        ),
      ],
    );

    final decoded = WorkflowDefinition.decode(flow.encode());
    expect(decoded, isNotNull);
    expect(decoded!.name, '测试流');
    expect(decoded.nodes, hasLength(2));
    expect(decoded.nodes[1].type, WorkflowNodeType.aiGenerate);
    expect(decoded.nodes[1].config['prompt'], '写一段话');
    expect(decoded.edges.single.fromPort, 'out');
  });

  test('条件分支有两个输出端口、合并有两个输入端口（引擎与画布同源）', () {
    expect(WorkflowNodeType.condition.outputPorts, <String>['true', 'false']);
    expect(WorkflowNodeType.merge.inputPorts, <String>['a', 'b']);
    expect(WorkflowNodeType.start.inputPorts, isEmpty);
    expect(WorkflowNodeType.end.outputPorts, isEmpty);
  });

  test('存储：保存/读取/覆盖/删除（2026-10-03 起没有内置模板，全是用户数据）', () async {
    final store = WorkflowStore();
    const flow = WorkflowDefinition(id: 'wf-a', name: 'A');

    await store.save(flow);
    expect((await store.all()), hasLength(1));
    expect((await store.byId('wf-a'))!.name, 'A');

    await store.save(flow.copyWith(name: 'A2'));
    expect(
      (await store.all()),
      hasLength(1),
      reason: '同 id 覆盖而不是追加',
    );
    expect((await store.byId('wf-a'))!.name, 'A2');
    expect((await store.byId('wf-a'))!.updatedAt, greaterThan(0));

    await store.save(const WorkflowDefinition(id: 'wf-b', name: 'B'));
    expect((await store.all()), hasLength(2));

    await store.delete('wf-a');
    final left = await store.all();
    expect(left, hasLength(1));
    expect(left.map((flow) => flow.id), contains('wf-b'));
    expect(
      left.map((flow) => flow.id),
      isNot(contains('wf-a')),
      reason: '没有内置模板兜底：删掉就是删掉',
    );
  });

  test('脏数据下 save/delete 不再抛（此前返回 const [] 会炸在 insert）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      WorkflowStore.prefsKey: '{not json',
    });
    final store = WorkflowStore();
    await store.save(const WorkflowDefinition(id: 'wf-x', name: 'X'));
    await store.delete('wf-x');
    final left = await store.all();
    expect(left, isEmpty, reason: '脏数据被写路径冲掉；没有内置模板兜底');
  });

  test('空库即空列表（没有内置模板；AI 生成/手建后才有条目）', () async {
    expect(await WorkflowStore().all(), isEmpty);
  });

  test('单开关：enabled 往返持久化，缺键回落为开', () async {
    final store = WorkflowStore();
    await store.save(
      const WorkflowDefinition(id: 'wf-off', name: '关掉的', enabled: false),
    );
    expect((await store.byId('wf-off'))!.enabled, isFalse);
    expect(await store.enabled(), isEmpty, reason: '关掉的不进对话面清单');

    // 老数据（无 enabled 键）回落为开。
    SharedPreferences.setMockInitialValues(<String, Object>{
      WorkflowStore.prefsKey:
          '[{"id":"wf-old","name":"老数据","nodes":[],"edges":[]}]',
    });
    expect((await WorkflowStore().byId('wf-old'))!.enabled, isTrue);
  });
}
