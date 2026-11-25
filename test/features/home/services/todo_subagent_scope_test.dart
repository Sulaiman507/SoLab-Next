import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_runner.dart';
import 'package:solab/features/home/services/todo_store.dart';

/// 审计 M7：子代理的 todo 清单必须与主代理隔离。
///
/// 作用域键：主代理 = 裸 `conversationId`（与 M7 之前完全一致，旧数据零迁移）；
/// 子代理单次派发 = `conversationId::subagent:<runId>`。同一作用域内仍是整表
/// 替换 + 后写覆盖；跨作用域互不干扰。断言一律走工具面回读（todo_write →
/// todo_read），键级断言才直接读 store。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Assistant assistantWithTodoTools() => Assistant(
    id: 'a-todo',
    name: 'Todo Assist',
    localToolIds: const <String>[
      LocalToolNames.todoWrite,
      LocalToolNames.todoRead,
    ],
  );

  Future<Map<String, dynamic>> write(
    List<Map<String, String>> todos, {
    String conversationId = 'c-scope',
    String? runId,
  }) async {
    Future<String?> call() => LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoWrite,
      <String, dynamic>{'todos': todos},
      assistantWithTodoTools(),
      conversationId: conversationId,
    );
    final raw = runId == null
        ? await call()
        : await SubAgentTodoScope.run(runId, call);
    expect(raw, isNotNull);
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> read({
    String conversationId = 'c-scope',
    String? runId,
  }) async {
    Future<String?> call() => LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoRead,
      <String, dynamic>{},
      assistantWithTodoTools(),
      conversationId: conversationId,
    );
    final raw = runId == null
        ? await call()
        : await SubAgentTodoScope.run(runId, call);
    expect(raw, isNotNull);
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  List<String> texts(Map<String, dynamic> decoded) =>
      ((decoded['todos'] as List)
              .map((entry) => (entry as Map<String, dynamic>)['text'] as String)
              .toList(growable: false));

  /// 注意：`LocalToolsService` 的静态 handler 持有第一个创建的
  /// SharedPreferences 实例（`setMockInitialValues` 不会换掉它），所以
  /// handler 侧的状态会在整个文件里残留——每个测试必须用自己唯一的会话 id，
  /// 且键级断言只走工具面回读（见 todo_scope_test 的同款警告）。
  Future<Map<String, dynamic>> prefsMap() async {
    final prefs = await SharedPreferences.getInstance();
    // 直读缓存会看到旧实例的快照：先 reload 拿到平台侧的最新值。
    await prefs.reload();
    final raw = prefs.getString(TodoStore.prefsKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SessionModeRuntime.reset();
    LocalToolsService.conversationFallbackResolver = null;
  });

  tearDown(() => LocalToolsService.conversationFallbackResolver = null);

  test('作用域键：主代理裸会话 id，子代理带 runId 后缀，互不相撞', () {
    expect(TodoStore.mainScope('c-1'), 'c-1');
    expect(
      TodoStore.subAgentScope('c-1', 'sub-9-patcher'),
      'c-1::subagent:sub-9-patcher',
    );
    expect(TodoStore.isSubAgentScope('c-1'), isFalse);
    expect(
      TodoStore.isSubAgentScope('c-1::subagent:sub-9-patcher'),
      isTrue,
    );
  });

  test('子代理 todo_write 不吃掉主代理的清单', () async {
    const conversationId = 'c-m7-1';
    final mainWritten = await write(const <Map<String, String>>[
      {'text': '主线第一步', 'status': 'in_progress'},
      {'text': '主线第二步', 'status': 'pending'},
    ], conversationId: conversationId);
    expect(mainWritten['scope'], 'main');

    final subWritten = await write(
      const <Map<String, String>>[
        {'text': '子代理自己的事', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-1-patcher',
    );
    expect(subWritten['scope'], 'subagent');

    final mainBack = await read(conversationId: conversationId);
    expect(mainBack['scope'], 'main');
    expect(
      texts(mainBack),
      const <String>['主线第一步', '主线第二步'],
      reason: '子代理整表替换后，主代理清单必须原样',
    );

    final subBack = await read(
      conversationId: conversationId,
      runId: 'sub-1-patcher',
    );
    expect(subBack['scope'], 'subagent');
    expect(texts(subBack), const <String>['子代理自己的事']);

    // 键级：两份清单各占自己的键（经平台侧实读，非缓存快照）。
    final stored = await prefsMap();
    expect(
      (stored[conversationId] as List)
          .map((entry) => (entry as Map<String, dynamic>)['text'])
          .toList(),
      const <String>['主线第一步', '主线第二步'],
    );
    expect(
      (stored['$conversationId::subagent:sub-1-patcher'] as List)
          .map((entry) => (entry as Map<String, dynamic>)['text'])
          .toList(),
      const <String>['子代理自己的事'],
    );
  });

  test('主代理 todo_write 不吃掉子代理的清单', () async {
    const conversationId = 'c-m7-2';
    await write(
      const <Map<String, String>>[
        {'text': '子代理自己的事', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-1-patcher',
    );
    await write(const <Map<String, String>>[
      {'text': '主线第一步', 'status': 'done'},
    ], conversationId: conversationId);

    final subBack = await read(
      conversationId: conversationId,
      runId: 'sub-1-patcher',
    );
    expect(
      texts(subBack),
      const <String>['子代理自己的事'],
      reason: '主代理整表替换后，子代理清单必须原样',
    );
  });

  test('子代理 todo_read 只看到自己的清单，看不到父清单', () async {
    const conversationId = 'c-m7-3';
    await write(const <Map<String, String>>[
      {'text': '主线第一步', 'status': 'in_progress'},
    ], conversationId: conversationId);

    final empty = await read(
      conversationId: conversationId,
      runId: 'sub-2-reader',
    );
    expect(empty['scope'], 'subagent');
    expect(texts(empty), isEmpty, reason: '子代理刚进来时自己的清单是空的');

    await write(
      const <Map<String, String>>[
        {'text': '子代理自己的事', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-2-reader',
    );
    final own = await read(
      conversationId: conversationId,
      runId: 'sub-2-reader',
    );
    expect(texts(own), const <String>['子代理自己的事']);
    expect(
      texts(own),
      isNot(contains('主线第一步')),
      reason: '父清单不应对子代理可见',
    );
  });

  test('旧数据（裸会话键）天然属于主代理，子代理读不到', () async {
    // M7 之前的写法与主代理写完全同键：裸会话 id 直存。旧数据就是这样来的，
    // 所以这里用主代理面写一遍当“旧数据”，再验两边可见性。
    const conversationId = 'c-m7-legacy';
    await write(const <Map<String, String>>[
      {'text': '旧清单第一步', 'status': 'done'},
    ], conversationId: conversationId);
    expect(
      (await prefsMap()).containsKey(conversationId),
      isTrue,
      reason: '主代理清单必须落在裸会话键上（旧格式）',
    );

    final mainBack = await read(conversationId: conversationId);
    expect(mainBack['scope'], 'main');
    expect(texts(mainBack), const <String>['旧清单第一步']);

    final subBack = await read(
      conversationId: conversationId,
      runId: 'sub-3-late',
    );
    expect(subBack['scope'], 'subagent');
    expect(texts(subBack), isEmpty);
  });

  test('同一作用域内仍是整表替换 + 后写覆盖', () async {
    const conversationId = 'c-m7-4';
    await write(
      const <Map<String, String>>[
        {'text': '子代理第一版', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-4-replace',
    );
    await write(
      const <Map<String, String>>[
        {'text': '子代理第二版', 'status': 'done'},
      ],
      conversationId: conversationId,
      runId: 'sub-4-replace',
    );
    expect(
      texts(await read(conversationId: conversationId, runId: 'sub-4-replace')),
      const <String>['子代理第二版'],
    );

    await write(const <Map<String, String>>[
      {'text': '主线第一版', 'status': 'pending'},
    ], conversationId: conversationId);
    await write(const <Map<String, String>>[
      {'text': '主线第二版', 'status': 'done'},
    ], conversationId: conversationId);
    expect(texts(await read(conversationId: conversationId)), const <String>['主线第二版']);
  });

  test('同会话并发的两个子代理各写各的清单', () async {
    const conversationId = 'c-m7-5';
    await write(
      const <Map<String, String>>[
        {'text': 'A 的事', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-5-a',
    );
    await write(
      const <Map<String, String>>[
        {'text': 'B 的事', 'status': 'pending'},
      ],
      conversationId: conversationId,
      runId: 'sub-5-b',
    );
    expect(
      texts(await read(conversationId: conversationId, runId: 'sub-5-a')),
      const <String>['A 的事'],
    );
    expect(
      texts(await read(conversationId: conversationId, runId: 'sub-5-b')),
      const <String>['B 的事'],
    );
    expect(texts(await read(conversationId: conversationId)), isEmpty);
  });

  test('嵌套子代理换自己的作用域，返回后外层作用域自动恢复', () async {
    const conversationId = 'c-m7-6';
    await write(const <Map<String, String>>[
      {'text': '主线第一步', 'status': 'pending'},
    ], conversationId: conversationId);
    await SubAgentTodoScope.run('sub-6-outer', () async {
      await write(const <Map<String, String>>[
        {'text': '外层子代理的事', 'status': 'pending'},
      ], runId: null, conversationId: conversationId);
      // 注意：这里直接用 Zone 嵌套，不再经 SubAgentTodoScope.run——
      // 内层 run 会换上自己的 runId。
      await SubAgentTodoScope.run('sub-6-inner', () async {
        await write(const <Map<String, String>>[
          {'text': '内层子代理的事', 'status': 'pending'},
        ], conversationId: conversationId);
        expect(
          texts(await read(conversationId: conversationId)),
          const <String>['内层子代理的事'],
          reason: '内层读到的必须是自己的清单',
        );
      });
      // 回到外层：外层清单还在，内层的碰不到。
      expect(
        texts(await read(conversationId: conversationId)),
        const <String>['外层子代理的事'],
      );
    });
    expect(
      texts(await read(conversationId: conversationId)),
      const <String>['主线第一步'],
    );
  });

  test('clear 只删指定作用域的键，主代理清单不动', () async {
    final store = TodoStore();
    await store.write('c-wipe', const <TodoItem>[
      TodoItem(text: '主线', status: TodoStatus.pending),
    ]);
    await store.write('c-wipe::subagent:sub-7-x', const <TodoItem>[
      TodoItem(text: '子代理草稿', status: TodoStatus.pending),
    ]);

    await store.clear('c-wipe::subagent:sub-7-x');
    expect(
      (await store.read('c-wipe')).map((item) => item.text).toList(),
      const <String>['主线'],
    );
    expect(await store.read('c-wipe::subagent:sub-7-x'), isEmpty);

    // 不存在的键：直接返回，不抛错。
    await store.clear('c-wipe::subagent:sub-missing');
    expect(
      (await store.read('c-wipe')).map((item) => item.text).toList(),
      const <String>['主线'],
    );
  });

  test('整条 runner 链路：子代理写自己的清单，主代理清单 intact，跑完草稿被清', () async {
    await write(const <Map<String, String>>[
      {'text': '主线第一步', 'status': 'in_progress'},
    ], conversationId: 'c-runner');

    Map<String, dynamic>? writeResult;
    Map<String, dynamic>? readBackInRun;
    var step = 0;
    final runner = SubAgentRunner();
    runner.loopDriver = SubAgentLoopDriver(
      allowedToolIds: <String>{
        LocalToolNames.todoWrite,
        LocalToolNames.todoRead,
      },
      step: ({required messages, required tools}) async {
        step++;
        if (step == 1) {
          return const SubAgentStep(
            toolCalls: <SubAgentToolCall>[
              SubAgentToolCall(
                id: 'call-1',
                name: LocalToolNames.todoWrite,
                arguments: <String, dynamic>{
                  'todos': <Map<String, String>>[
                    {'text': '子代理跑中的事', 'status': 'pending'},
                  ],
                },
              ),
            ],
          );
        }
        return const SubAgentStep(text: '子代理做完了');
      },
      invokeTool: (name, args) async {
        final raw = await LocalToolsService.tryHandleToolCall(
          name,
          Map<String, dynamic>.from(args),
          assistantWithTodoTools(),
          conversationId: 'c-runner',
        );
        writeResult = raw == null
            ? null
            : jsonDecode(raw) as Map<String, dynamic>;
        final back = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.todoRead,
          <String, dynamic>{},
          assistantWithTodoTools(),
          conversationId: 'c-runner',
        );
        readBackInRun = back == null
            ? null
            : jsonDecode(back) as Map<String, dynamic>;
        return raw ?? '{"ok":false,"error":"tool_unavailable"}';
      },
      definitionFor: (name) => <String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{'name': name},
      },
    );

    final outcome = await runner.run(
      SubAgentRunRequest(
        definition: const SubAgentDefinition(
          id: 'general',
          name: 'General',
          description: 'test subagent',
        ),
        task: '记一下待办',
        conversationId: 'c-runner',
        categoriesOverride: const {
          SubAgentCategory.read,
          SubAgentCategory.write,
        },
        maxStepsOverride: 4,
        timeoutMsOverride: 10000,
      ),
    );
    expect(outcome.ok, isTrue, reason: outcome.error ?? outcome.text);

    // 跑中：子代理写进的是自己的作用域，读回的也是自己的，看不到主线。
    expect(writeResult, isNotNull);
    expect(writeResult!['ok'], isTrue);
    expect(writeResult!['scope'], 'subagent');
    expect(readBackInRun, isNotNull);
    expect(readBackInRun!['scope'], 'subagent');
    expect(texts(readBackInRun!), const <String>['子代理跑中的事']);

    // 跑完：主代理清单原样，本轮的作用域键被清掉（只查本会话前缀——文件里
    // 前面的测试用裸 Zone 模拟作用域、不走 runner，没有跑完清理）。
    final mainBack = await read(conversationId: 'c-runner');
    expect(mainBack['scope'], 'main');
    expect(texts(mainBack), const <String>['主线第一步']);
    final keys = (await prefsMap()).keys.toList();
    expect(
      keys.where(
        (key) => key.startsWith('c-runner${TodoStore.subAgentSeparator}'),
      ),
      isEmpty,
      reason: '跑完要清掉本轮的作用域键，免得 prefs 无限攒键：$keys',
    );
  });
}
