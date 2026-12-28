import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/workflow/engine/workflow_engine.dart';
import 'package:solab/features/workflow/engine/workflow_validation.dart';
import 'package:solab/features/workflow/models/workflow_models.dart';

/// 执行引擎契约（2026-10-02）：工作流必须真的能跑出结果，而不只是画布上的
/// 图形。用假 host 驱动，锁住节点语义、变量替换、条件分支与失败终止。
class _FakeHost implements WorkflowExecutorHost {
  _FakeHost({
    this.aiReply = 'AI 输出',
    this.aiThrows = false,
    this.supportsCommands = true,
  });

  final String aiReply;
  final bool aiThrows;
  final List<String> prompts = <String>[];
  final List<String> commands = <String>[];

  @override
  final bool supportsCommands;

  @override
  Future<String> generateText({required String prompt, String? system}) async {
    prompts.add(prompt);
    if (aiThrows) throw StateError('模型不可用');
    return aiReply;
  }

  @override
  Future<String> runCommand(String command) async {
    commands.add(command);
    return 'cmd:$command';
  }
}

WorkflowNode node(
  String id,
  WorkflowNodeType type, {
  Map<String, dynamic> config = const <String, dynamic>{},
}) =>
    WorkflowNode(id: id, type: type, name: id, config: config);

WorkflowEdge edge(String from, String to, {String fromPort = 'out'}) =>
    wfEdge(from, to, fromPort: fromPort);

/// 需要指定输入端口（merge 的 a/b）时用这个。
WorkflowEdge wfEdge(
  String from,
  String to, {
  String fromPort = 'out',
  String toPort = 'in',
}) =>
    WorkflowEdge(
      id: '$from-$to-$fromPort-$toPort',
      fromNodeId: from,
      fromPort: fromPort,
      toNodeId: to,
      toPort: toPort,
    );

/// 2026-10-03 起没有内置模板：这里的样例是「AI 生成器应当产出的形态」——
/// 质量门禁改为钉住样例（结构零问题 + 能跑通 + 有输出）。
List<WorkflowDefinition> _sampleDefinitions() => <WorkflowDefinition>[
  WorkflowDefinition(
    id: 'sample-chain',
    name: '直译审校链',
    nodes: <WorkflowNode>[
      node('s', WorkflowNodeType.start),
      node(
        't',
        WorkflowNodeType.text,
        config: <String, dynamic>{'text': '待处理输入：{{start}}'},
      ),
      node(
        'ai',
        WorkflowNodeType.aiGenerate,
        config: <String, dynamic>{'prompt': '处理下面的内容：{{t}}'},
      ),
      node('o', WorkflowNodeType.output),
    ],
    edges: <WorkflowEdge>[edge('s', 't'), edge('t', 'ai'), edge('ai', 'o')],
  ),
  WorkflowDefinition(
    id: 'sample-branch',
    name: '条件分诊',
    nodes: <WorkflowNode>[
      node('s', WorkflowNodeType.start),
      node(
        'ai',
        WorkflowNodeType.aiGenerate,
        config: <String, dynamic>{'prompt': '判断是否报错：{{start}}，只答 yes 或 no'},
      ),
      node(
        'c',
        WorkflowNodeType.condition,
        config: <String, dynamic>{'expression': 'contains error'},
      ),
      node(
        'fix',
        WorkflowNodeType.text,
        config: <String, dynamic>{'text': '根因与方案：{{ai}}'},
      ),
      node(
        'fine',
        WorkflowNodeType.text,
        config: <String, dynamic>{'text': '未报错：{{ai}}'},
      ),
      node('o', WorkflowNodeType.output),
    ],
    edges: <WorkflowEdge>[
      edge('s', 'ai'),
      edge('ai', 'c'),
      wfEdge('c', 'fix', fromPort: 'true'),
      wfEdge('c', 'fine', fromPort: 'false'),
      edge('fix', 'o'),
      edge('fine', 'o'),
    ],
  ),
];

void main() {
  // HTTP 节点在测试里不许真的出网：内置模板含 HTTP 取样，测试不能靠外网可达。
  setUpAll(() => HttpOverrides.global = _FakeHttpOverrides());

  test('文本 → 输出：变量替换与最终输出', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('t', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '收到：{{s}}'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('s', 't'), edge('t', 'o')],
    );
    final result = await WorkflowEngine(host: _FakeHost()).run(
      definition: flow,
      input: '你好',
    );
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, '收到：你好');
    expect(
      result.logs
          .where((entry) => entry.status == 'success')
          .map((entry) => entry.nodeId),
      <String>['s', 't', 'o'],
      reason: '每个节点一条成功记录（另有 running 记录）',
    );
  });

  test('AI 生成节点：提示词带上游输出（{{start}} 替换）', () async {
    final host = _FakeHost(aiReply: '译文');
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('start', WorkflowNodeType.start),
        node('ai', WorkflowNodeType.aiGenerate,
            config: <String, dynamic>{'prompt': '翻译：{{start}}'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('start', 'ai'), edge('ai', 'o')],
    );
    final result =
        await WorkflowEngine(host: host).run(definition: flow, input: 'hello');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, '译文');
    expect(host.prompts.single, '翻译：hello');
  });

  test('条件分支：true 走 true 口，false 走 false 口', () async {
    WorkflowDefinition branchFlow() => WorkflowDefinition(
          id: 'w',
          name: 'w',
          nodes: <WorkflowNode>[
            node('s', WorkflowNodeType.start),
            node('c', WorkflowNodeType.condition,
                config: <String, dynamic>{'expression': 'contains:错误'}),
            node('yes', WorkflowNodeType.text,
                config: <String, dynamic>{'text': '命中错误分支'}),
            node('no', WorkflowNodeType.text,
                config: <String, dynamic>{'text': '正常分支'}),
          ],
          edges: <WorkflowEdge>[
            edge('s', 'c'),
            edge('c', 'yes', fromPort: 'true'),
            edge('c', 'no', fromPort: 'false'),
          ],
        );

    final hit = await WorkflowEngine(host: _FakeHost())
        .run(definition: branchFlow(), input: '发现错误日志');
    expect(hit.output, '命中错误分支');
    expect(hit.logs.map((entry) => entry.nodeId), isNot(contains('no')));

    final miss = await WorkflowEngine(host: _FakeHost())
        .run(definition: branchFlow(), input: '一切正常');
    expect(miss.output, '正常分支');
    expect(miss.logs.map((entry) => entry.nodeId), isNot(contains('yes')));
  });

  test('条件节点只分流不吃数据：判定进日志，上游文本原样透传（2026-10-05 真机）', () async {
    // 真机场景：用户把「AI 生成 → 条件判断 → 汇聚 → 输出」串成主链，旧实现
    // 把条件的节点输出替换成 "false"，最终只剩「生成结果：false」。
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('c', WorkflowNodeType.condition,
            config: <String, dynamic>{'expression': 'contains:错误'}),
        node('m', WorkflowNodeType.merge),
        node('o', WorkflowNodeType.output,
            config: <String, dynamic>{'template': '生成结果：{{m}}'}),
      ],
      edges: <WorkflowEdge>[
        edge('s', 'c'),
        // 汇聚的入口是 a/b，不是 in。
        wfEdge('c', 'm', fromPort: 'false', toPort: 'a'),
        edge('m', 'o'),
      ],
    );
    final result = await WorkflowEngine(host: _FakeHost())
        .run(definition: flow, input: '一切正常');
    expect(result.ok, isTrue, reason: result.error);
    // 条件判定 false 只用来选边；文本继续走到输出（旧实现这里是 "生成结果：false"）。
    expect(result.output, '生成结果：一切正常');
    // 判定值仍要可查：进运行日志（下游收到的才是原文）。注意日志先有一笔
    // status=running 的占位，取收口那笔。
    final condLog = result.logs.firstWhere(
      (entry) => entry.nodeId == 'c' && entry.status == 'success',
    );
    expect(condLog.output, contains('false'));
    expect(condLog.output, contains('passed through'));
  });

  test('提取：正则捕获组与 JSON 点路径', () {
    expect(
      extract(
        node('e', WorkflowNodeType.extract,
            config: <String, dynamic>{'pattern': r're:"id"\s*:\s*(\d+)'}),
        '{"id": 42, "name": "x"}',
      ),
      '42',
    );
    expect(
      extract(
        node('e', WorkflowNodeType.extract,
            config: <String, dynamic>{'pattern': r'$.data.title'}),
        '{"data": {"title": "标题"}}',
      ),
      '标题',
    );
  });

  test('节点失败即终止本链，错误如实上报', () async {
    final host = _FakeHost(aiThrows: true);
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('ai', WorkflowNodeType.aiGenerate,
            config: <String, dynamic>{'prompt': 'x'}),
        node('after', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '不该执行'},),
      ],
      edges: <WorkflowEdge>[edge('s', 'ai'), edge('ai', 'after')],
    );
    final result = await WorkflowEngine(host: host).run(definition: flow);
    expect(result.ok, isFalse);
    expect(result.error, contains('模型不可用'));
    expect(
      result.logs.map((entry) => entry.nodeId),
      isNot(contains('after')),
      reason: '上游失败后下游不执行',
    );
  });

  test('缺开始节点：结构化拒绝而不是静默跑空', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[node('t', WorkflowNodeType.text)],
      edges: const <WorkflowEdge>[],
    );
    final result = await WorkflowEngine(host: _FakeHost()).run(definition: flow);
    expect(result.ok, isFalse);
    expect(result.error, contains('start'));
  });

  test('样例工作流质量门禁（AI 生成的目标形态）：结构零问题 + 能跑通 + 有输出', () async {
    for (final template in _sampleDefinitions()) {
      // ① 预检连告警都不许有：模板是门面，不能带着缺配置/不可达节点出厂。
      final validation = validateWorkflow(template);
      expect(
        validation.issues,
        isEmpty,
        reason: '样例「${template.name}」不该有预检问题：'
            '${validation.issues.map((issue) => issue.message).join('；')}',
      );
      // ② 结构：id 唯一、恰好一个开始节点、至少有边。
      final ids = template.nodes.map((node) => node.id).toList();
      expect(ids.toSet().length, ids.length, reason: '${template.name} 节点 id 重复');
      expect(
        template.nodes.where((node) => node.type == WorkflowNodeType.start),
        hasLength(1),
        reason: '${template.name} 必须恰好一个开始节点',
      );
      expect(template.edges, isNotEmpty, reason: '${template.name} 必须有连线');
      // ③ 能真的跑完并给出输出（假 host + 假 HTTP）。
      final result = await WorkflowEngine(
        host: _FakeHost(aiReply: 'ok'),
        // SSRF 检查要解析主机名；测试不依赖外网 DNS，固定解析到一个公网地址。
        hostResolver: (_) async => <InternetAddress>[InternetAddress('93.184.216.34')],
      ).run(definition: template, input: 'https://example.com/api');
      expect(
        result.ok,
        isTrue,
        reason: '样例「${template.name}」必须能跑通：${result.error}',
      );
      expect(result.output, isNotEmpty, reason: '${template.name} 要有输出');
    }
  });

  test('汇聚：多入边只跑一次，按边序用分隔符拼接（v1 会跑两遍、后写覆盖）', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('a', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'A'}),
        node('b', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'B'}),
        node('m', WorkflowNodeType.merge,
            config: <String, dynamic>{'separator': ' | '}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[
        edge('s', 'a'),
        edge('s', 'b'),
        wfEdge('a', 'm', toPort: 'a'),
        wfEdge('b', 'm', toPort: 'b'),
        edge('m', 'o'),
      ],
    );
    final result = await WorkflowEngine(host: _FakeHost()).run(definition: flow);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, 'A | B', reason: '两路输入必须真的汇聚到一起');
    expect(
      result.logs.where((entry) => entry.nodeId == 'm' && entry.status == 'running'),
      hasLength(1),
      reason: 'merge 只执行一次（v1 按入边跑了两遍）',
    );
  });

  test('菱形图：共享上游被执行一次，下游各一次', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('t', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '1'}),
        node('l', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '{{t}}2'}),
        node('r', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '{{t}}3'}),
        node('m', WorkflowNodeType.merge),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[
        edge('s', 't'),
        edge('t', 'l'),
        edge('t', 'r'),
        wfEdge('l', 'm', toPort: 'a'),
        wfEdge('r', 'm', toPort: 'b'),
        edge('m', 'o'),
      ],
    );
    final result = await WorkflowEngine(host: _FakeHost()).run(definition: flow);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, '12\n13');
    for (final id in <String>['s', 't', 'l', 'r', 'm', 'o']) {
      expect(
        result.logs.where((entry) => entry.nodeId == id && entry.status == 'running'),
        hasLength(1),
        reason: '节点 $id 只该执行一次',
      );
    }
  });

  test('循环节点：items 表达式优先于上游输入，按行加序号', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('l', WorkflowNodeType.loop,
            config: <String, dynamic>{'items': '甲\n乙'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('s', 'l'), edge('l', 'o')],
    );
    final result = await WorkflowEngine(host: _FakeHost())
        .run(definition: flow, input: '上游内容');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, '1. 甲\n2. 乙');
  });

  test('输出节点空模板 = 原样透传（不二次解析上游里的 {{}}）', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('d', WorkflowNodeType.delay,
            config: <String, dynamic>{'seconds': '0'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[edge('s', 'd'), edge('d', 'o')],
    );
    final result = await WorkflowEngine(host: _FakeHost())
        .run(definition: flow, input: '保留 {{start}} 字面量');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, '保留 {{start}} 字面量');
  });

  test('可取消：中途取消后不再往下跑，结局标 cancelled', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('d', WorkflowNodeType.delay,
            config: <String, dynamic>{'seconds': '1'}),
        node('after', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '不该执行'}),
      ],
      edges: <WorkflowEdge>[edge('s', 'd'), edge('d', 'after')],
    );
    final control = WorkflowRunControl();
    final running = WorkflowEngine(host: _FakeHost())
        .run(definition: flow, control: control);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    control.cancel();
    final result = await running;
    expect(result.cancelled, isTrue);
    expect(result.ok, isFalse);
    expect(result.error, contains('cancelled'));
    expect(result.logs.map((entry) => entry.nodeId), isNot(contains('after')));
  });

  test('步数上限：超过 maxSteps 就中止（防图写错时无限跑）', () async {
    final nodes = <WorkflowNode>[node('n0', WorkflowNodeType.start)];
    final edges = <WorkflowEdge>[];
    for (var i = 1; i < 12; i++) {
      nodes.add(node('n$i', WorkflowNodeType.text,
          config: <String, dynamic>{'text': 'x'}));
      edges.add(edge('n${i - 1}', 'n$i'));
    }
    final result = await WorkflowEngine(host: _FakeHost()).run(
      definition: WorkflowDefinition(
        id: 'w',
        name: 'w',
        nodes: nodes,
        edges: edges,
      ),
      maxSteps: 5,
    );
    expect(result.ok, isFalse);
    expect(result.error, contains('limit'));
    expect(result.steps, 5);
  });

  test('命令节点：宿主未接线时预检拦下，一个节点都不跑', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('c', WorkflowNodeType.command,
            config: <String, dynamic>{'command': 'echo hi'}),
        node('after', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '不该执行'}),
      ],
      edges: <WorkflowEdge>[edge('s', 'c'), edge('c', 'after')],
    );
    final result = await WorkflowEngine(host: _FakeHost(supportsCommands: false))
        .run(definition: flow);
    expect(result.ok, isFalse);
    expect(result.error, contains('command'));
    expect(result.logs, isEmpty, reason: '预检阶段就拒绝，不该有节点执行记录');
  });

  test('命令节点：宿主支持时真的执行', () async {
    final host = _FakeHost();
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('c', WorkflowNodeType.command,
            config: <String, dynamic>{'command': 'echo hi'}),
      ],
      edges: <WorkflowEdge>[edge('s', 'c')],
    );
    final result = await WorkflowEngine(host: host).run(definition: flow);
    expect(result.ok, isTrue, reason: result.error);
    expect(host.commands.single, 'echo hi');
  });

  test('成环：预检拒绝，不静默跳过', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('a', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'a'}),
        node('b', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'b'}),
      ],
      edges: <WorkflowEdge>[
        edge('s', 'a'),
        edge('a', 'b'),
        edge('b', 'a'),
      ],
    );
    final result = await WorkflowEngine(host: _FakeHost()).run(definition: flow);
    expect(result.ok, isFalse);
    expect(result.error, contains('cycle'));
  });

  test('B11：条件死分支的跳过沿出边传播，汇聚节点不再永远等不齐', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('c', WorkflowNodeType.condition,
            config: <String, dynamic>{'expression': 'contains:yes'}),
        node('t', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'T'}),
        node('f', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'F'}),
        node('f2', WorkflowNodeType.text,
            config: <String, dynamic>{'text': 'F2'}),
        node('m', WorkflowNodeType.merge,
            config: <String, dynamic>{'separator': '+'}),
        node('o', WorkflowNodeType.output),
      ],
      edges: <WorkflowEdge>[
        edge('s', 'c'),
        wfEdge('c', 't', fromPort: 'true'),
        wfEdge('c', 'f', fromPort: 'false'),
        edge('f', 'f2'),
        wfEdge('t', 'm', toPort: 'a'),
        wfEdge('f2', 'm', toPort: 'b'),
        edge('m', 'o'),
      ],
    );
    final result = await WorkflowEngine(host: _FakeHost())
        .run(definition: flow, input: 'yes');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.output, 'T', reason: '走 true 侧：merge 只收到活跃入边，且必须执行');
    expect(
      result.logs.where((e) => e.nodeId == 'm' && e.status == 'success'),
      hasLength(1),
    );
  });

  test('上游失败：下游计入 skipped，不会被当成跑过', () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('ai', WorkflowNodeType.aiGenerate,
            config: <String, dynamic>{'prompt': 'x'}),
        node('after', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '不该执行'}),
      ],
      edges: <WorkflowEdge>[edge('s', 'ai'), edge('ai', 'after')],
    );
    final result =
        await WorkflowEngine(host: _FakeHost(aiThrows: true)).run(definition: flow);
    expect(result.skipped, contains('after'));
  });

  test('B10：HTTP 节点拒绝本机/内网目标（不发请求）', () async {
    for (final url in <String>[
      'http://127.0.0.1:8080/x',
      'http://localhost/x',
      'http://169.254.169.254/latest/meta-data',
      'http://192.168.1.10/',
      'http://[::1]/',
    ]) {
      final flow = WorkflowDefinition(
        id: 'w',
        name: 'w',
        nodes: <WorkflowNode>[
          node('s', WorkflowNodeType.start),
          node('h', WorkflowNodeType.httpRequest,
              config: <String, dynamic>{'url': url, 'method': 'GET'}),
        ],
        edges: <WorkflowEdge>[edge('s', 'h')],
      );
      final result = await WorkflowEngine(host: _FakeHost()).run(definition: flow);
      expect(result.ok, isFalse, reason: url);
      expect(result.error, contains('blocked'), reason: url);
    }
  });


  test('C-7: maxDuration caps total wall clock; downstream never runs',
      () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('d', WorkflowNodeType.delay,
            config: <String, dynamic>{'seconds': '5'}),
        node('after', WorkflowNodeType.text,
            config: <String, dynamic>{'text': '不该执行'}),
      ],
      edges: <WorkflowEdge>[edge('s', 'd'), edge('d', 'after')],
    );
    final watch = Stopwatch()..start();
    final result = await WorkflowEngine(host: _FakeHost()).run(
      definition: flow,
      maxDuration: const Duration(milliseconds: 200),
    );
    watch.stop();
    expect(result.ok, isFalse);
    expect(result.timedOut, isTrue);
    expect(result.cancelled, isFalse);
    expect(result.error, contains('200'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(result.logs.map((e) => e.nodeId), isNot(contains('after')));
    expect(result.skipped, contains('after'));
  });

  test('C-7: HTTP send() itself is inside the timeout (hung connect)',
      () async {
    final flow = WorkflowDefinition(
      id: 'w',
      name: 'w',
      nodes: <WorkflowNode>[
        node('s', WorkflowNodeType.start),
        node('h', WorkflowNodeType.httpRequest,
            config: <String, dynamic>{
              'url': 'https://example.com/x',
              'method': 'GET',
            }),
      ],
      edges: <WorkflowEdge>[edge('s', 'h')],
    );
    final watch = Stopwatch()..start();
    final result = await HttpOverrides.runZoned(
      () => WorkflowEngine(
        host: _FakeHost(),
        hostResolver: (_) async =>
            <InternetAddress>[InternetAddress('93.184.216.34')],
        httpTimeout: const Duration(milliseconds: 200),
      ).run(definition: flow),
      createHttpClient: (_) => _HungHttpClient(),
    );
    watch.stop();
    expect(result.ok, isFalse);
    expect(result.error, contains('TimeoutException'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('变量替换：未命中的引用变空串', () {
    expect(interpolate('a{{nope}}b', const <String, String>{}), 'ab');
    expect(
      interpolate('x{{k}}y', const <String, String>{'k': '1'}),
      'x1y',
    );
  });
}

/// 假 HTTP：任何请求都回 200 + 一段 JSON，测试不依赖外网。
class _FakeHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpRequest();

  /// package:http 的 Request.send() 在响应流读完时会 close 客户端。
  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpRequest implements HttpClientRequest {
  @override
  HttpHeaders get headers => _FakeHttpHeaders();

  @override
  List<Cookie> get cookies => const <Cookie>[];

  /// package:http 用 stream.pipe(ioRequest) 投递请求体，pipe 会调 addStream。
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() async => _FakeHttpResponse();

  /// package:http 会设置 followRedirects/maxRedirects/contentLength 等属性；
  /// 这些没有副作用，直接吞掉（取值类的调用仍如实抛错）。
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter || invocation.isMethod) return null;
    return super.noSuchMethod(invocation);
  }
}

class _FakeHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  static final List<int> _body =
      utf8.encode('{"ok":true,"data":{"title":"标题"}}');

  @override
  int get statusCode => 200;

  @override
  int get contentLength => _body.length;

  @override
  HttpHeaders get headers => _FakeHttpHeaders();

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => 'OK';

  @override
  List<RedirectInfo> get redirects => const <RedirectInfo>[];

  @override
  List<Cookie> get cookies => const <Cookie>[];

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  X509Certificate? get certificate => null;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.value(_body).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void forEach(void Function(String name, List<String> values) action) {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter || invocation.isMethod) return null;
    return super.noSuchMethod(invocation);
  }
}

/// HTTP client whose request close() (i.e. connect + send headers) never
/// completes: the pre-C-7 code awaited request.send() outside the timeout,
/// so this hung the node forever.
class _HungHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _HungHttpRequest();

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HungHttpRequest implements HttpClientRequest {
  @override
  HttpHeaders get headers => _FakeHttpHeaders();

  @override
  List<Cookie> get cookies => const <Cookie>[];

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() =>
      Completer<HttpClientResponse>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter || invocation.isMethod) return null;
    return super.noSuchMethod(invocation);
  }
}
