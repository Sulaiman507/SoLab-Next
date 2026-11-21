import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/models/task_event.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';

/// 报告 2-8 守护：任务因**目标产物变更**而重建时，同一产物链上的基础分析结论要
/// 随迁，否则 `task_update(analyzed)` 永远被拒（analyze 跑过、结论也在，只是记在
/// 旧 taskId 上）。
///
/// 同时钉住反面：**没有**任何分析证据的任务仍然不许推进——闸门没被放松。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late TaskRuntime runtime;
  late TaskSession session;
  late bool savedBackgroundPrune;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    savedBackgroundPrune = TaskSession.backgroundPruneEnabled;
    TaskSession.backgroundPruneEnabled = false;
    temp = await Directory.systemTemp.createTemp('task_rebind_');
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
    );
    session = TaskSession(runtime);
  });

  tearDown(() async {
    TaskSession.backgroundPruneEnabled = savedBackgroundPrune;
    try {
      if (await temp.exists()) await temp.delete(recursive: true);
    } catch (_) {}
  });

  Future<Task> bind(String name) async {
    final apk = File(p.join(temp.path, name));
    await apk.writeAsBytes(const <int>[1, 2, 3]);
    final task = await session.ensureTask(
      scopeKey: 's',
      goal: '改包',
      apkPath: apk.path,
    );
    expect(task, isNotNull);
    return task!;
  }

  /// 直接把状态种到 [status]：本用例验证的是「重建后能否推进」，主链每一步的
  /// 进入条件由 task_runtime 自己的用例保证。
  Future<Task> seed(Task task, TaskStatus status) async {
    final updated = await runtime.store.updateTask(
      task.id,
      (t) => t.copyWith(status: status),
    );
    return updated!;
  }

  List<TaskEvent> carried(List<TaskEvent> events) => events
      .where(
        (e) =>
            e.type == TaskEventType.toolCalled &&
            e.payload['carried'] == true,
      )
      .toList();

  test('换目标产物后重建：分析事实随迁，analyzed 推进不再被拒', () async {
    final first = await bind('a.apk');
    await seed(first, TaskStatus.prepared);
    await runtime.recordToolCall(
      taskId: first.id,
      tool: 'analyze_apk_workspace',
      arguments: const <String, Object?>{},
      cost: 0,
    );

    // 换成另一个目标（无血缘）：旧任务解绑、新任务建立。
    final second = await bind('b.apk');
    expect(second.id, isNot(first.id), reason: '不同目标应当重建任务');

    final events = await runtime.store.loadEvents(second.id);
    final moved = carried(events);
    expect(moved, hasLength(1), reason: '分析事实必须随迁到新任务');
    expect(moved.single.payload['carriedFrom'], first.id);
    expect(moved.single.payload['tool'], 'analyze_apk_workspace');

    await seed(second, TaskStatus.prepared);
    final advanced = await runtime.advance(
      second.id,
      TaskStatus.analyzed,
      reason: '基础分析已完成（结论随产物链迁移）',
    );
    expect(advanced.status, TaskStatus.analyzed);
  });

  test('反面：没有任何分析证据的任务推进 analyzed 仍被拒（闸门没放松）', () async {
    final task = await bind('c.apk');
    await seed(task, TaskStatus.prepared);
    expect(
      () => runtime.advance(
        task.id,
        TaskStatus.analyzed,
        reason: '没跑过分析',
      ),
      throwsA(isA<AdvanceRejection>()),
    );
  });

  test('旧任务没跑过分析时不随迁（不凭空造证据）', () async {
    await bind('d.apk'); // 旧任务：没跑过 analyze
    final second = await bind('e.apk');
    final events = await runtime.store.loadEvents(second.id);
    expect(carried(events), isEmpty);
  });
}
