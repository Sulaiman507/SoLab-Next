import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';

/// 造一个可编排的循环驱动：按脚本回放模型输出，并记录下发给模型的工具声明。
class _FakeDriver {
  _FakeDriver(this.script);

  final List<SubAgentStep> Function() script;

  final List<List<Map<String, dynamic>>> toolDeclarations = <List<Map<String, dynamic>>>[];
  final List<String> invoked = <String>[];
  final List<Map<String, dynamic>> toolResults = <Map<String, dynamic>>[];
  int _call = 0;

  SubAgentLoopDriver get driver => SubAgentLoopDriver(
        step: ({required messages, required tools}) async {
          toolDeclarations.add(tools);
          final steps = script();
          if (steps.isEmpty) return const SubAgentStep(text: '（空脚本）');
          // 脚本用尽后重复最后一步（无上限后只作兜底，不再验证步数上限）。
          return steps[_call < steps.length ? _call++ : steps.length - 1];
        },
        invokeTool: (name, args) async {
          invoked.add(name);
          final result = '{"ok":true,"echo":"$name"}';
          toolResults.add(<String, dynamic>{'name': name, 'content': result});
          return result;
        },
        definitionFor: (name) => <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{'name': name, 'parameters': <String, dynamic>{}},
        },
      );
}

SubAgentToolCall _call(String name, [Map<String, dynamic>? args]) =>
    SubAgentToolCall(id: 'c_$name', name: name, arguments: args ?? <String, dynamic>{});

Future<SubAgentLoopResult> _run(
  _FakeDriver fake, {
  Set<SubAgentCategory> categories = const <SubAgentCategory>{SubAgentCategory.read},
  String? conversationId,
}) =>
    runSubAgentLoop(
      driver: fake.driver,
      categories: categories,
      systemPrompt: 'system',
      userPrompt: 'task',
      conversationId: conversationId,
    );

void main() {
  setUp(SessionModeRuntime.reset);
  tearDown(SessionModeRuntime.reset);

  test('两轮：先查资料再给结论（工具真的被执行）', () async {
    final fake = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]),
          const SubAgentStep(text: '结论：清单是空的'),
        ]);
    final result = await _run(fake);
    expect(result.ok, isTrue);
    expect(result.text, '结论：清单是空的');
    expect(result.steps, 2);
    expect(result.transcript.map((call) => call.name), [LocalToolNames.todoRead]);
    expect(fake.invoked, [LocalToolNames.todoRead]);
  });

  test('下发给模型的工具只含授予类别（read 不含变更类）', () async {
    final fake = _FakeDriver(() => [const SubAgentStep(text: 'done')]);
    await _run(fake);
    final declared = fake.toolDeclarations.single
        .map((definition) => (definition['function'] as Map)['name'].toString())
        .toSet();
    expect(declared, contains(LocalToolNames.todoRead));
    expect(declared, isNot(contains(LocalToolNames.apkSign)));
    expect(declared, isNot(contains(LocalToolNames.todoWrite)));
  });

  test('未授予的工具调用被结构化拒绝，不会执行', () async {
    final fake = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.apkSign)]),
          const SubAgentStep(text: '改用只读路径'),
        ]);
    final result = await _run(fake);
    expect(result.ok, isTrue);
    expect(fake.invoked, isEmpty);
    expect(result.transcript.map((call) => call.name), [LocalToolNames.apkSign]);
  });

  test('变更类工具：build 模式下拒绝，/goal 下放行（todo_write 不算变更类，始终可用）', () async {
    final writeOnly = <SubAgentCategory>{SubAgentCategory.write};

    final blocked = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.apkSign)]),
          const SubAgentStep(text: '收到拒绝'),
        ]);
    await _run(blocked, categories: writeOnly);
    expect(blocked.invoked, isEmpty, reason: '后台没有审批界面，非免审批模式下不得执行产物类工具');

    // 会话模式按会话查：策略写在这个会话上，循环必须带同一个 id。
    SessionModeRuntime.apply(
      'conv-sub-loop',
      const SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好'),
    );
    final allowed = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.apkSign)]),
          const SubAgentStep(text: '签完了'),
        ]);
    await _run(allowed, categories: writeOnly, conversationId: 'conv-sub-loop');
    expect(allowed.invoked, [LocalToolNames.apkSign]);

    // 任务清单是会话态、不是产物：即使在 build 模式也允许子代理维护。
    final todo = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.todoWrite, {'todos': <dynamic>[]})]),
          const SubAgentStep(text: '清单已更新'),
        ]);
    await _run(todo, categories: writeOnly);
    expect(todo.invoked, [LocalToolNames.todoWrite]);
  });

  test('无上限：一直要工具就一直跑，直到模型自己给结论', () async {
    // 用户定案 2026-12-04：子代理循环无上限——旧的 maxSteps 已拆除。
    // 脚本前 10 步一直要工具，第 11 步给结论：10 步必须全跑完才收口。
    var step = 0;
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        step++;
        if (step <= 10) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        return const SubAgentStep(text: '结论：查完了');
      },
      invokeTool: (name, args) async => '{"ok":true}',
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
    );
    expect(result.ok, isTrue);
    expect(result.text, '结论：查完了');
    expect(result.steps, 11);
  });

  test('驱动自己抛 TimeoutException 时按 timeout 收口', () async {
    // 整体预算已拆除（用户定案 2026-12-04）：不再有「整轮超时」。
    // 但驱动自己抛出的 TimeoutException（如 provider 层）仍按 timeout 收口。
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async =>
          throw TimeoutException('model call timed out'),
      invokeTool: (name, args) async => '{"ok":true}',
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
    );
    expect(result.status, SubAgentStatus.timeout);
    expect(result.error, contains('timed out'));
  });

  test('消息线格式钉死：assistant.tool_calls + tool 消息不带 name', () async {
    final seen = <Map<String, dynamic>>[];
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        if (messages.length <= 2) {
          return SubAgentStep(toolCalls: [
            _call(LocalToolNames.todoRead, <String, dynamic>{'x': 1}),
          ]);
        }
        seen.addAll(messages);
        return const SubAgentStep(text: 'ok');
      },
      invokeTool: (name, args) async => '{"ok":true}',
    );
    await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
    );

    final assistant = seen.firstWhere((message) => message['role'] == 'assistant');
    final calls = (assistant['tool_calls'] as List).cast<Map>();
    final call = calls.single;
    expect(call['id'], 'c_${LocalToolNames.todoRead}');
    expect(call['type'], 'function');
    final function = call['function'] as Map;
    expect(function['name'], LocalToolNames.todoRead);
    // arguments 必须是 JSON 字符串（OpenAI 约定），不是 Map。
    expect(function['arguments'], isA<String>());
    expect(jsonDecode(function['arguments'] as String), <String, dynamic>{'x': 1});

    final tool = seen.firstWhere((message) => message['role'] == 'tool');
    expect(tool['tool_call_id'], 'c_${LocalToolNames.todoRead}');
    expect(tool.containsKey('name'), isFalse, reason: '严格网关拒收带 name 的 tool 消息');
    expect(tool['content'], isA<String>());
  });

  test('工具抛异常不炸循环，转成结构化 tool_failed', () async {
    final seen = <String>[];
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        if (messages.length <= 2) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        // 第二步把上一条 tool 结果带回来，验证循环确实把结果喂回去了。
        seen.add(messages.last['content']?.toString() ?? '');
        return const SubAgentStep(text: 'ok');
      },
      invokeTool: (name, args) async => throw StateError('boom'),
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
    );
    expect(result.ok, isTrue);
    expect(seen.single, contains('tool_failed'));
  });

  test('用户中止：第一个步骤边界就收口，一次模型请求都不发', () async {
    final fake = _FakeDriver(() => [
          SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]),
        ]);
    final result = await runSubAgentLoop(
      driver: fake.driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
      isCancelled: () => true,
    );
    expect(result.status, SubAgentStatus.cancelled);
    expect(result.steps, 0);
    expect(result.transcript, isEmpty);
    expect(result.error, contains('ran 0 steps'));
    expect(fake.toolDeclarations, isEmpty, reason: '中止后不应发出模型请求');
  });

  test('用户中止：本轮跑完就停，不再发下一轮模型请求', () async {
    var cancelled = false;
    var stepCalls = 0;
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        stepCalls++;
        return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
      },
      invokeTool: (name, args) async {
        cancelled = true;
        return '{"ok":true}';
      },
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
      isCancelled: () => cancelled,
    );
    expect(result.status, SubAgentStatus.cancelled);
    expect(result.steps, 1);
    expect(stepCalls, 1);
    expect(result.transcript.length, 1);
  });

  test('单工具超时分档与 MCP 同表（Perf M3）', () {
    expect(
      subagentToolTimeoutFor(LocalToolNames.jadxDecompile, <String, dynamic>{}),
      const Duration(minutes: 15),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.soAnalyze, <String, dynamic>{}),
      const Duration(minutes: 15),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.apkRebuild, <String, dynamic>{}),
      const Duration(minutes: 15),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.runWorkflow, <String, dynamic>{}),
      const Duration(minutes: 15),
    );
    expect(
      subagentToolTimeoutFor(
        LocalToolNames.apkAnalyzeWorkspace,
        <String, dynamic>{},
      ),
      const Duration(minutes: 15),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.todoRead, <String, dynamic>{}),
      const Duration(seconds: 45),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.file, <String, dynamic>{
        'action': 'read',
      }),
      const Duration(seconds: 15),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.file, <String, dynamic>{
        'action': 'write',
      }),
      const Duration(seconds: 45),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.clipboard, <String, dynamic>{}),
      const Duration(seconds: 5),
    );
    expect(
      subagentToolTimeoutFor(LocalToolNames.todoRead, <String, dynamic>{
        'async': true,
      }),
      const Duration(minutes: 15),
    );
  });

  test('工具挂住：按单工具超时回 tool_timeout，循环继续收口，不吃掉整轮预算', () async {
    final seen = <String>[];
    final started = DateTime.now();
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        if (messages.length <= 2) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        seen.add(messages.last['content']?.toString() ?? '');
        return const SubAgentStep(text: '收到超时，改用窄范围重试');
      },
      invokeTool: (name, args) => Completer<String>().future, // 永不回包
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
      toolTimeoutOverride: const Duration(milliseconds: 50),
    );
    expect(result.ok, isTrue);
    expect(result.text, '收到超时，改用窄范围重试');
    expect(seen.single, contains('tool_timeout'));
    expect(seen.single, contains('"ok":false'));
    // 注入的 50ms 超时生效：整轮远快于 5s 预算就收口了。
    expect(
      DateTime.now().difference(started),
      lessThan(const Duration(seconds: 2)),
    );
  });

  test('连续多个挂住的工具：每次都按单工具超时回执，不吃掉整轮', () async {
    // 整体预算已拆除（用户定案 2026-12-04）：连续挂住的工具不再累计消耗
    // 整轮预算；每个只按自己的分档超时回执，循环继续直到模型给结论。
    final seen = <String>[];
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        if (messages.length <= 2) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        seen.add(messages.last['content']?.toString() ?? '');
        if (seen.length < 3) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        return const SubAgentStep(text: '三次超时后改道完成');
      },
      invokeTool: (name, args) => Completer<String>().future, // 永不回包
    );
    final started = DateTime.now();
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
      toolTimeoutOverride: const Duration(milliseconds: 50),
    );
    expect(result.ok, isTrue);
    expect(result.text, '三次超时后改道完成');
    expect(seen, hasLength(3));
    expect(seen.every((content) => content.contains('tool_timeout')), isTrue);
    expect(
      DateTime.now().difference(started),
      lessThan(const Duration(seconds: 2)),
    );
  });

  test('驱动自己抛 TimeoutException 也转成 tool_timeout，不是 tool_failed', () async {
    final seen = <String>[];
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        if (messages.length <= 2) {
          return SubAgentStep(toolCalls: [_call(LocalToolNames.todoRead)]);
        }
        seen.add(messages.last['content']?.toString() ?? '');
        return const SubAgentStep(text: 'ok');
      },
      invokeTool: (name, args) async =>
          throw TimeoutException('native timed out'),
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{SubAgentCategory.read},
      systemPrompt: 'system',
      userPrompt: 'task',
    );
    expect(result.ok, isTrue);
    expect(seen.single, contains('tool_timeout'));
    expect(seen.single, isNot(contains('tool_failed')));
  });

  test('用户中止：同一批工具里，还没开始的那些不再执行', () async {
    var cancelled = false;
    final invoked = <String>[];
    final driver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async => SubAgentStep(
        toolCalls: [
          _call(LocalToolNames.todoRead),
          _call(LocalToolNames.todoWrite, {'todos': <dynamic>[]}),
        ],
      ),
      invokeTool: (name, args) async {
        invoked.add(name);
        cancelled = true;
        return '{"ok":true}';
      },
    );
    final result = await runSubAgentLoop(
      driver: driver,
      categories: const <SubAgentCategory>{
        SubAgentCategory.read,
        SubAgentCategory.write,
      },
      systemPrompt: 'system',
      userPrompt: 'task',
      isCancelled: () => cancelled,
    );
    expect(result.status, SubAgentStatus.cancelled);
    expect(result.steps, 1);
    expect(invoked, [LocalToolNames.todoRead]);
    expect(
      result.transcript.map((call) => call.name),
      [LocalToolNames.todoRead],
      reason: '未执行的调用不进 transcript',
    );
  });
}
