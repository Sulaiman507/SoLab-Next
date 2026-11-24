import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/models/task_event.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';

/// 任务状态闭环（§13）：异常态进出、终态锁死、事件依据。
///
/// 本轮审计发现：waitingConfirmation / failedTerminal 两个状态在全仓测试里
/// 命中 0（无任何用例覆盖），异常态往返与终态锁死只有实现、没有回归网。
/// 本文件把 §13.2/§13.3/§13.4 的规则逐条钉成断言：
///
/// * 主链路只允许走一格，禁止跳跃；
/// * 终态（delivered / failedTerminal）不再推进；
/// * 非终态可进异常态，异常态可回主链路（pause/resume、等待确认后继续）；
/// * 没有事件依据时，analyzed 不放行（模型不能伪造进度）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late TaskRuntime runtime;
  var seq = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // 关掉后台 GC：未绑定记录回收会 fire-and-forget，与断言的事件条数无关，
    // 但会引入时序噪声（与 runtime_lifecycle_regression_test 同一处理）。
    TaskSession.backgroundPruneEnabled = false;
    temp = await Directory.systemTemp.createTemp('task_state_closure_');
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
    );
    seq = 0;
  });

  tearDown(() async {
    TaskSession.backgroundPruneEnabled = true;
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  Future<Task> newTask() async {
    final apk = p.join(temp.path, 'input_${seq++}.apk');
    await File(apk).writeAsBytes(const [1, 2, 3, 4]);
    return runtime.createTask(goal: '状态闭环用例', inputApk: apk);
  }

  /// analyzed 的进入条件：本任务必须有一条 tool.called 且 tool 以 analyze 开头。
  Future<void> appendAnalyzeEvent(String taskId) async {
    final task = await runtime.get(taskId);
    await runtime.store.appendEvent(
      TaskEvent(
        id: 'evt_test_${seq++}',
        taskId: taskId,
        type: TaskEventType.toolCalled,
        phase: task?.phase.id ?? '',
        payload: const {'tool': 'analyze_apk'},
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  group('§13.4 推进规则（纯函数）', () {
    test('主链路只允许走一格，禁止跳跃', () {
      final linear = TaskStatus.linear;
      for (var i = 0; i < linear.length; i++) {
        for (var j = 0; j < linear.length; j++) {
          expect(
            linear[i].canAdvanceTo(linear[j]),
            j == i + 1,
            reason: '${linear[i].label} -> ${linear[j].label}',
          );
        }
      }
    });

    test('终态不再推进到任何状态', () {
      for (final terminal in const [
        TaskStatus.delivered,
        TaskStatus.failedTerminal,
      ]) {
        expect(terminal.isTerminal, isTrue, reason: terminal.label);
        for (final next in TaskStatus.values) {
          expect(
            terminal.canAdvanceTo(next),
            isFalse,
            reason: '${terminal.label} -> ${next.label}',
          );
        }
      }
    });

    test('非终态可进异常态，异常态可回主链路', () {
      for (final from in const [
        TaskStatus.prepared,
        TaskStatus.planned,
        TaskStatus.modified,
      ]) {
        for (final abnormal in const [
          TaskStatus.paused,
          TaskStatus.waitingConfirmation,
          TaskStatus.failedRecoverable,
          TaskStatus.failedTerminal,
        ]) {
          expect(
            from.canAdvanceTo(abnormal),
            isTrue,
            reason: '${from.label} -> ${abnormal.label}',
          );
        }
      }
      for (final abnormal in const [
        TaskStatus.paused,
        TaskStatus.waitingConfirmation,
        TaskStatus.failedRecoverable,
      ]) {
        for (final back in const [
          TaskStatus.prepared,
          TaskStatus.analyzed,
          TaskStatus.delivered,
        ]) {
          expect(
            abnormal.canAdvanceTo(back),
            isTrue,
            reason: '${abnormal.label} -> ${back.label}',
          );
        }
      }
      expect(TaskStatus.prepared.canAdvanceTo(TaskStatus.prepared), isFalse);
    });
  });

  group('§13.4 事件依据：模型不能伪造进度', () {
    test('没有 analyze 事件时，prepared → analyzed 被拒绝', () async {
      final task = await newTask();
      expect(task.status, TaskStatus.prepared);

      await expectLater(
        runtime.advance(task.id, TaskStatus.analyzed, reason: '假装分析完了'),
        throwsA(
          isA<AdvanceRejection>().having(
            (e) => e.reason,
            'reason',
            // 2026-11-24：拒绝文案在中文扫荡后改为英文；审计 C6 又追加了
            // 判据明细，旧中文断言恒不匹配，改按英文前缀断言。
            startsWith('No basic analysis has run yet'),
          ),
        ),
      );
      final after = await runtime.get(task.id);
      expect(after!.status, TaskStatus.prepared, reason: '被拒绝后状态不得改变');
      final statusEvents = (await runtime.store.loadEvents(
        task.id,
      )).where((e) => e.type == TaskEventType.statusChanged).length;
      expect(statusEvents, 1, reason: '只应有 createTask 走到 prepared 的一条状态事件');
    });

    test('补齐 analyze 事件后放行，并落 from/to 事件', () async {
      final task = await newTask();
      await appendAnalyzeEvent(task.id);

      final advanced = await runtime.advance(
        task.id,
        TaskStatus.analyzed,
        reason: '基础分析完成',
      );
      expect(advanced.status, TaskStatus.analyzed);
      expect(advanced.phase, TaskPhase.analyze);

      final statusEvents = (await runtime.store.loadEvents(
        task.id,
      )).where((e) => e.type == TaskEventType.statusChanged).toList();
      expect(statusEvents.length, 2);
      expect(statusEvents.last.payload['from'], TaskStatus.prepared.label);
      expect(statusEvents.last.payload['to'], TaskStatus.analyzed.label);
      expect(statusEvents.last.payload['reason'], '基础分析完成');
    });
  });

  group('§13.3 异常态往返', () {
    test('等待用户确认：可进入、可带着事件依据回到主链路', () async {
      final task = await newTask();
      final waiting = await runtime.awaitConfirmation(task.id, reason: '卸载重装');
      expect(waiting.status, TaskStatus.waitingConfirmation);
      expect(waiting.phase, TaskPhase.prepare, reason: '异常态沿用进入前的阶段');

      await appendAnalyzeEvent(task.id);
      final resumed = await runtime.advance(
        task.id,
        TaskStatus.analyzed,
        reason: '用户已确认',
      );
      expect(resumed.status, TaskStatus.analyzed);
      expect(resumed.phase, TaskPhase.analyze);
    });

    test('失败可恢复：resume 回到进入前的最后一个主链路状态', () async {
      final task = await newTask();
      await appendAnalyzeEvent(task.id);
      await runtime.advance(task.id, TaskStatus.analyzed, reason: '基础分析完成');

      final failed = await runtime.recordFailure(
        taskId: task.id,
        pattern: 'tool_failed',
        lesson: '签名工具失败一次',
        recoverable: true,
      );
      expect(failed.status, TaskStatus.failedRecoverable);

      final resumed = await runtime.resume(task.id);
      expect(resumed.status, TaskStatus.analyzed, reason: '§13.3 可恢复到最近主链路状态');
    });

    test('暂停/恢复：pause 后 resume 回到原档位', () async {
      final task = await newTask();
      await appendAnalyzeEvent(task.id);
      await runtime.advance(task.id, TaskStatus.analyzed, reason: '基础分析完成');

      final paused = await runtime.pause(task.id, reason: '用户暂停');
      expect(paused.status, TaskStatus.paused);
      expect(paused.phase, TaskPhase.analyze, reason: '暂停不改变阶段');

      final resumed = await runtime.resume(task.id);
      expect(resumed.status, TaskStatus.analyzed);
    });

    test('失败不可恢复：终态锁死，advance/resume/pause 全部拒绝', () async {
      final task = await newTask();
      final failed = await runtime.recordFailure(
        taskId: task.id,
        pattern: 'apk_corrupt',
        lesson: '输入包结构损坏，无法继续',
        recoverable: false,
      );
      expect(failed.status, TaskStatus.failedTerminal);
      expect(failed.status.isTerminal, isTrue);

      await appendAnalyzeEvent(task.id);
      final ops = <Future<Task> Function()>[
        () => runtime.advance(task.id, TaskStatus.analyzed, reason: '硬闯'),
        () => runtime.advance(task.id, TaskStatus.prepared, reason: '回退'),
        () => runtime.pause(task.id),
        () => runtime.resume(task.id),
      ];
      for (final op in ops) {
        await expectLater(op(), throwsA(isA<AdvanceRejection>()));
      }
      final after = await runtime.get(task.id);
      expect(after!.status, TaskStatus.failedTerminal, reason: '终态不可被绕过');
    });

    test('已交付：终态同样锁死，且 resume 不适用于无需恢复的状态', () async {
      final task = await newTask();
      // 主链路禁止跳跃，所以「已交付」只能直接落盘来造（等价于历史任务）。
      await runtime.store.save(task.copyWith(status: TaskStatus.delivered));
      final delivered = await runtime.get(task.id);
      expect(delivered!.status.isTerminal, isTrue);

      await expectLater(
        runtime.advance(task.id, TaskStatus.verified, reason: '回退一格'),
        throwsA(isA<AdvanceRejection>()),
      );
      await expectLater(
        runtime.pause(task.id),
        throwsA(isA<AdvanceRejection>()),
      );
      await expectLater(
        runtime.resume(task.id),
        throwsA(
          // 2026-11-24：文案在中文扫荡后改为英文，旧中文断言恒不匹配。
          isA<AdvanceRejection>().having(
            (e) => e.reason,
            'reason',
            'Current state needs no resume',
          ),
        ),
      );
    });
  });
}
