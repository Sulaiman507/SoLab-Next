import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/workflow/engine/workflow_engine.dart';
import 'package:solab/features/workflow/models/workflow_models.dart';
import 'package:solab/features/workflow/services/workflow_store.dart';
import 'package:solab/features/workflow/services/workflow_tools_handler.dart';

/// run_workflow 工具信封的契约（2026-10-02 审核：这个 handler 此前零测试）。
class _FakeHost implements WorkflowExecutorHost {
  _FakeHost(this.reply);

  final String reply;

  @override
  bool get supportsCommands => false;

  @override
  Future<String> generateText({required String prompt, String? system}) async =>
      reply;

  @override
  Future<String> runCommand(String command) async =>
      throw StateError('unused');
}

WorkflowNode node(
  String id,
  WorkflowNodeType type, {
  Map<String, dynamic> config = const <String, dynamic>{},
}) =>
    WorkflowNode(id: id, type: type, name: id, config: config);

WorkflowEdge edge(String from, String to) => WorkflowEdge(
      id: '$from-$to',
      fromNodeId: from,
      fromPort: 'out',
      toNodeId: to,
      toPort: 'in',
    );

/// 纯本地工作流（不需要模型调用口就能跑完）。
WorkflowDefinition localFlow() => WorkflowDefinition(
      id: 'wf-local',
      name: '本地流',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('t', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '收到：{{s}}'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('s', 't'), edge('t', 'o')],
    );

/// 需要模型调用口的工作流。
WorkflowDefinition aiFlow() => WorkflowDefinition(
      id: 'wf-ai',
      name: 'AI 流',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('a', WorkflowNodeType.aiGenerate,
            config: <String, dynamic>{'prompt': '翻译：{{s}}'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('s', 'a'), edge('a', 'o')],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<Map<String, dynamic>> call(
    WorkflowToolsHandler handler,
    Map<String, dynamic> args, {
    String? conversationId,
  }) async =>
      jsonDecode(
        await handler.handle(args, conversationId: conversationId),
      ) as Map<String, dynamic>;

  test('不带参数 = 列清单（2026-10-03 起全是用户工作流：空库给空清单）', () async {
    final payload = await call(
      WorkflowToolsHandler(store: WorkflowStore()),
      <String, dynamic>{},
    );
    expect(payload['ok'], isTrue);
    expect(payload['workflows'], isEmpty);
  });

  test('单开关：关掉的流不进清单，直接点名跑给 workflow_disabled', () async {
    final store = WorkflowStore();
    await store.save(localFlow().copyWith(enabled: false));
    // 清单为空（模型只看到开着的）。
    final listed = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{},
    );
    expect(listed['ok'], isTrue);
    expect(listed['workflows'], isEmpty);

    // 点名跑关掉的流：专用错误码 + 让用户去页面打开的指引。
    final run = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': '本地流'},
    );
    expect(run['ok'], isFalse);
    expect(run['error'], 'workflow_disabled');
    expect(run['nextActions'], isNotEmpty);

    // 打开后同一调用能跑。
    final flow = await store.byId('wf-local');
    await store.save(flow!.copyWith(enabled: true));
    final reopened = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': '本地流', 'input': '你好'},
    );
    expect(reopened['ok'], isTrue, reason: reopened['message']?.toString());
  });

  test('未知工作流：结构化拒绝 + 可用清单', () async {
    final store = WorkflowStore();
    await store.save(localFlow());
    final payload = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': '不存在的流'},
    );
    expect(payload['ok'], isFalse);
    expect(payload['error'], 'unknown_workflow');
    expect(payload['availableWorkflows'], isNotEmpty);
  });

  test('没有 host 也能跑纯本地工作流（HTML/文本类节点不依赖外部能力）', () async {
    final store = WorkflowStore();
    await store.save(localFlow());
    final payload = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': '本地流', 'input': '你好'},
    );
    expect(payload['ok'], isTrue, reason: payload['message']?.toString());
    expect(payload['output'], '收到：你好');
    expect(payload['steps'], greaterThan(0));
    expect(payload['trail'], isNotEmpty);
  });

  test('AI 节点缺模型调用口：错误码仍是 workflow_engine_unavailable', () async {
    final store = WorkflowStore();
    await store.save(aiFlow());
    final payload = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': 'AI 流', 'input': 'hi'},
    );
    expect(payload['ok'], isFalse);
    expect(payload['error'], 'workflow_engine_unavailable');
    expect(payload['nextActions'], isNotEmpty);
  });

  test('host 按会话隔离：注册的会话用自己的模型，别的会话回落兜底', () async {
    final store = WorkflowStore();
    await store.save(aiFlow());
    final handler = WorkflowToolsHandler(store: store);
    handler.registerHost('c1', _FakeHost('来自 c1 的模型'));

    final mine = await call(
      handler,
      <String, dynamic>{'workflow': 'AI 流', 'input': 'hi'},
      conversationId: 'c1',
    );
    expect(mine['ok'], isTrue, reason: mine['message']?.toString());
    expect(mine['output'], '来自 c1 的模型');

    final other = await call(
      handler,
      <String, dynamic>{'workflow': 'AI 流', 'input': 'hi'},
      conversationId: 'c2',
    );
    expect(
      other['error'],
      'workflow_engine_unavailable',
      reason: '别的会话不该偷用 c1 的模型',
    );
  });


  WorkflowDefinition delayFlow() => WorkflowDefinition(
        id: 'wf-delay',
        name: '延迟流',
        nodes: <WorkflowNode>[
          node('s', WorkflowNodeType.start),
          node('d', WorkflowNodeType.delay,
              config: <String, dynamic>{'seconds': '5'}),
          node('o', WorkflowNodeType.output),
        ],
        edges: <WorkflowEdge>[edge('s', 'd'), edge('d', 'o')],
      );

  test('C-7: tool path wall-clock cap surfaces timedOut', () async {
    final store = WorkflowStore();
    await store.save(delayFlow());
    final handler = WorkflowToolsHandler(store: store);
    final payload = jsonDecode(
      await handler.handle(
        <String, dynamic>{'workflow': '延迟流'},
        conversationId: 'c1',
        maxDuration: const Duration(milliseconds: 200),
      ),
    ) as Map<String, dynamic>;
    expect(payload['ok'], isFalse);
    expect(payload['timedOut'], isTrue);
    expect(WorkflowToolsHandler.toolPathMaxDuration,
        const Duration(minutes: 10));
  });

  test('C-7: cancelForConversation stops a tool-launched workflow',
      () async {
    final store = WorkflowStore();
    await store.save(delayFlow());
    final handler = WorkflowToolsHandler(store: store);
    final running = handler.handle(
      <String, dynamic>{'workflow': '延迟流'},
      conversationId: 'c1',
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(handler.cancelForConversation('other'), 0);
    expect(handler.cancelForConversation('c1'), 1);
    final payload =
        jsonDecode(await running) as Map<String, dynamic>;
    expect(payload['ok'], isFalse);
    expect(payload['cancelled'], isTrue);
    // Registry cleaned up after the run settles.
    expect(handler.cancelForConversation('c1'), 0);
  });

  test('失败时 trail 逐节点带错误，并如实报 skipped', () async {
    final store = WorkflowStore();
    await store.save(aiFlow());
    final payload = await call(
      WorkflowToolsHandler(store: store),
      <String, dynamic>{'workflow': 'AI 流', 'input': 'hi'},
    );
    final trail = payload['trail'] as List<dynamic>;
    final failed = trail.cast<Map<String, dynamic>>().where(
          (entry) => entry['status'] == 'failed',
        );
    expect(failed, isNotEmpty);
    expect(failed.first['error'], isNotNull);
    expect(payload['skipped'], isNotEmpty, reason: '被挡住的输出节点要如实上报');
  });
}
