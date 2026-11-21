import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_store.dart';

/// 预算账本「并发不丢更新」的回归测试。
///
/// 原实现是裸的 `load → copyWith(spend) → save`：并发工具调用（并行探针、
/// 两套 TaskRuntime）各自读到同一份旧快照再各自写回，后写的把前者的扣减整份
/// 盖掉——预算静默失效。修复后读-改-写收敛在 TaskStore.updateTask 的同一个
/// 队列名额里，且队列是进程内共享的静态链（TaskSession.shared 与
/// RuntimeBridge.instance.runtime 各持一个 TaskStore，实例级队列互相看不见）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  var seq = 0;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('task_budget_cc_');
    seq = 0;
  });

  tearDown(() async {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  test('并发 recordToolCall 不丢预算扣减（同一 Runtime）', () async {
    final store = TaskStore(rootOverride: Directory(p.join(temp.path, 'store')));
    final runtime = TaskRuntime(store: store, idFactory: () => 'i${seq++}');
    final task = await runtime.createTask(
      goal: '预算并发',
      inputApk: p.join(temp.path, 'app.apk'),
    );

    await Future.wait(<Future<String>>[
      for (var i = 0; i < 12; i++)
        runtime.recordToolCall(
          taskId: task.id,
          tool: 'file',
          arguments: const <String, Object?>{},
          cost: 1,
        ),
    ]);

    final after = await runtime.get(task.id);
    expect(after, isNotNull);
    expect(after!.budget.usedToolCalls, 12,
        reason: '并发调用把彼此的 spend 覆盖了');
    expect(after.budget.usedCost, 12);
    final events = await store.loadEvents(task.id);
    expect(
      events.where((e) => e.payload['invocationId'] != null).length,
      12,
      reason: '每个调用都必须留下自己的事件',
    );
  });

  test('两套 TaskStore/TaskRuntime 写同一份 task.json 也不丢更新', () async {
    // TaskSession.shared 与 RuntimeBridge.instance.runtime 各持一个 TaskRuntime。
    final root = Directory(p.join(temp.path, 'shared'));
    final a = TaskRuntime(
      store: TaskStore(rootOverride: root),
      idFactory: () => 'a${seq++}',
    );
    final b = TaskRuntime(
      store: TaskStore(rootOverride: root),
      idFactory: () => 'b${seq++}',
    );
    final task = await a.createTask(
      goal: '双实例',
      inputApk: p.join(temp.path, 'app.apk'),
    );

    await Future.wait(<Future<String>>[
      for (var i = 0; i < 8; i++)
        a.recordToolCall(
          taskId: task.id,
          tool: 'file',
          arguments: const <String, Object?>{},
          cost: 1,
        ),
      for (var i = 0; i < 8; i++)
        b.recordToolCall(
          taskId: task.id,
          tool: 'file',
          arguments: const <String, Object?>{},
          cost: 1,
        ),
    ]);

    final after = await b.get(task.id);
    expect(after, isNotNull);
    expect(after!.budget.usedToolCalls, 16,
        reason: '两套实例的队列若互不可见，扣减会被对方整份覆盖');
    expect(after.budget.usedCost, 16);
  });

  test('updateTask 对不存在的任务返回 null 且不落盘', () async {
    final store = TaskStore(rootOverride: Directory(p.join(temp.path, 'store')));
    final result = await store.updateTask('missing', (t) => t);
    expect(result, isNull);
    expect(await store.load('missing'), isNull);
  });
}
