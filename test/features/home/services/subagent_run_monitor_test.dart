import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_run_monitor.dart';
import 'package:solab/features/home/services/subagent_runner.dart';

void main() {
  setUp(SubAgentRunMonitor.instance.clear);
  tearDown(SubAgentRunMonitor.instance.clear);

  test('监看生命周期：开始/更新/结束，结束即摘除', () {
    final monitor = SubAgentRunMonitor.instance;
    expect(monitor.hasActive, isFalse);

    monitor.begin(id: 'r1', agent: 'general', label: '审核');
    expect(monitor.hasActive, isTrue);
    expect(monitor.active.single.title, contains('general'));
    expect(monitor.active.single.title, contains('审核'));

    var notified = 0;
    monitor.addListener(() => notified++);
    monitor.updateStage('r1', 'step 2/8');
    expect(monitor.active.single.title, contains('step 2/8'));
    expect(notified, 1);
    // 同一个 stage 不重复通知。
    monitor.updateStage('r1', 'step 2/8');
    expect(notified, 1);
    // 未知 id 不炸也不通知。
    monitor.updateStage('nope', 'x');
    expect(notified, 1);

    monitor.finish('r1');
    expect(monitor.hasActive, isFalse);
    expect(notified, 2);
    monitor.removeListener(() {});
  });

  test('运行器把在跑的实例挂到监看上，跑完摘干净', () async {
    final gate = Completer<void>();
    final runner = SubAgentRunner(
      generator: ({required prompt, required systemPrompt, required conversationId}) async {
        await gate.future;
        return 'done';
      },
    );
    final future = runner.run(SubAgentRunRequest(
      definition: const SubAgentDefinition(
        id: 'reviewer',
        name: 'Reviewer',
        description: 'review',
      ),
      task: '看看',
      label: '复核',
      conversationId: 'c-monitor',
    ));
    await Future<void>.delayed(Duration.zero);
    expect(SubAgentRunMonitor.instance.hasActive, isTrue);
    expect(SubAgentRunMonitor.instance.active.single.agent, 'reviewer');

    gate.complete();
    await future;
    expect(SubAgentRunMonitor.instance.hasActive, isFalse);
  });

  test('失败/超时也要摘除监看项', () async {
    final runner = SubAgentRunner(
      generator: ({required prompt, required systemPrompt, required conversationId}) async =>
          throw StateError('boom'),
    );
    final outcome = await runner.run(SubAgentRunRequest(
      definition: const SubAgentDefinition(id: 'x', name: 'X', description: 'x'),
      task: '炸一下',
      conversationId: 'c-monitor-2',
    ));
    expect(outcome.ok, isFalse);
    expect(SubAgentRunMonitor.instance.hasActive, isFalse);
  });

  test("监看面板的中止：按实例标记、幂等、跑完摘除后失效", () {
    final monitor = SubAgentRunMonitor.instance;
    expect(monitor.requestCancel('nope'), isFalse, reason: '不存在的实例不能报中止成功');

    monitor.begin(id: 'r1', agent: 'general', label: 'a', conversationId: 'c1');
    monitor.begin(id: 'r2', agent: 'general', label: 'b', conversationId: 'c2');
    monitor.begin(id: 'r3', agent: 'general', label: 'c');

    expect(monitor.isCancelRequested('r1'), isFalse);
    expect(monitor.requestCancel('r1'), isTrue);
    expect(monitor.isCancelRequested('r1'), isTrue);
    expect(monitor.requestCancel('r1'), isTrue, reason: '重复点击不算失败');
    expect(monitor.isCancelRequested('r2'), isFalse, reason: '按实例标记，不牵连同会话其他实例以外的对象');

    // 会话级停止：只标本会话，空 id / 未知会话都不误伤。
    expect(monitor.requestCancelForConversation('c2'), 1);
    expect(monitor.requestCancelForConversation('c2'), 0, reason: '已标记的不重复计数');
    expect(monitor.requestCancelForConversation(null), 0);
    expect(monitor.requestCancelForConversation(''), 0);
    expect(monitor.isCancelRequested('r2'), isTrue);
    expect(monitor.isCancelRequested('r3'), isFalse, reason: '没有会话 id 的实例只能手动中止');

    monitor.finish('r1');
    expect(monitor.isCancelRequested('r1'), isFalse, reason: '跑完摘除后不残留中止态');
  });

  test("中止：带工具循环在步骤边界收口，不再发模型请求", () async {
    final runner = SubAgentRunner();
    var stepCalls = 0;
    runner.loopDriver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        stepCalls++;
        return SubAgentStep(
          toolCalls: [
            SubAgentToolCall(
              id: 'c1',
              name: LocalToolNames.todoRead,
              arguments: const <String, dynamic>{},
            ),
          ],
        );
      },
      invokeTool: (name, args) async {
        // 工具执行期间，用户在监看面板按了「中止」。
        for (final run in SubAgentRunMonitor.instance.active) {
          SubAgentRunMonitor.instance.requestCancel(run.id);
        }
        return '{"ok":true}';
      },
      definitionFor: (name) => <String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{'name': name, 'parameters': <String, dynamic>{}},
      },
    );
    final outcome = await runner.run(SubAgentRunRequest(
      definition: const SubAgentDefinition(
        id: 'reviewer',
        name: 'Reviewer',
        description: 'review',
        maxSteps: 8,
      ),
      task: '一直要工具',
      conversationId: 'c-cancel-loop',
    ));
    expect(outcome.status, SubAgentStatus.cancelled);
    expect(outcome.steps, 1);
    expect(stepCalls, 1, reason: '中止后不再发下一次模型请求');
    expect(outcome.toolCalls, [LocalToolNames.todoRead]);
    expect(SubAgentRunMonitor.instance.hasActive, isFalse);
    expect(SubAgentRunner.runningCount('c-cancel-loop'), 0, reason: '中止也要归还并发名额');
  });

  test("中止：单发生成口丢弃回包，报 cancelled 而不是 ok", () async {
    final gate = Completer<void>();
    final runner = SubAgentRunner(
      generator: ({required prompt, required systemPrompt, required conversationId}) async {
        await gate.future;
        return '不该被采纳的结论';
      },
    );
    final future = runner.run(
      SubAgentRunRequest(
        definition: const SubAgentDefinition(
          id: 'reviewer',
          name: 'Reviewer',
          description: 'review',
        ),
        task: '跑一下',
        conversationId: 'c-cancel-single',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final run = SubAgentRunMonitor.instance.active.single;
    expect(SubAgentRunMonitor.instance.requestCancel(run.id), isTrue);
    expect(run.cancelRequested, isTrue);
    gate.complete();
    final outcome = await future;
    expect(outcome.status, SubAgentStatus.cancelled);
    expect(outcome.text, isEmpty, reason: '用户已中止，模型回包不能再当结论用');
    expect(SubAgentRunMonitor.instance.hasActive, isFalse);
  });

  test('跑完的实例进 recent 存档：终局状态与对话历史保留（2026-10-01）', () async {
    SubAgentRunMonitor.instance.clear();
    SubAgentRunner().generator = null; // 不触碰单例注册，仅用 Monitor 面
    SubAgentRunMonitor.instance.begin(
      id: 'r-hist',
      agent: 'researcher',
      label: '',
      task: '看看现状',
    );
    SubAgentRunMonitor.instance.appendTranscript(
      'r-hist',
      SubAgentTranscriptEntry.assistant(text: '我先读文件'),
    );
    SubAgentRunMonitor.instance.appendTranscript(
      'r-hist',
      SubAgentTranscriptEntry.tool(name: 'file', args: const {'action': 'read'}, result: '{"ok":true}'),
    );
    SubAgentRunMonitor.instance.finish('r-hist', status: 'ok', error: null);

    expect(SubAgentRunMonitor.instance.active, isEmpty);
    final archived = SubAgentRunMonitor.instance.runById('r-hist');
    expect(archived, isNotNull, reason: '跑完不丢：队列弹窗要能回看');
    expect(archived!.outcomeStatus, 'ok');
    expect(archived.task, '看看现状');
    expect(archived.transcript, hasLength(2));
    expect(archived.transcript.first.text, '我先读文件');
    expect(archived.transcript.last.toolName, 'file');
  });
}
