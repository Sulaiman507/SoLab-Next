import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/runtime/failure_memory.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';
import 'package:solab/features/runtime/runtime_bridge.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';

/// 运行时生命周期回归（2026-09-14 真机反馈四条）。
///
/// 真机症状：
/// 1. 删光对话，任务页还有内容 → 任务记录从不删除、页面只看「最近一条」；
/// 2. 预览页从来没见过内容 → 只登记 5 个写工具 + 状态过 DryRunVerified 就封顶；
/// 3. 交付页从来没见过内容 → 只有 apk_sign 写报告，链式签名不写；
/// 4. 诊断内容清不掉/错误看不见 → clear(taskId) 与全局列表语义不一致，
///    失败记忆里根本没存错误正文。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late TaskRuntime runtime;
  late RuntimeBridge bridge;
  late String apk1;
  late String apk2;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // 关掉后台 GC：`ensureTask` 会 fire-and-forget 一个 pruneGarbageOnce()，
    // 它用默认参数（graceMs 1h）扫**同一批**未绑定记录。本文件里
    // 「未绑定历史任务回收」两条用例恰好也在造未绑定记录并断言精确条数，
    // 后台 GC 会在不确定时刻抢先删掉一部分 → removed 时而 2 时而 1。
    // 生产侧保持默认开启，仅测试隔离。
    TaskSession.backgroundPruneEnabled = false;
    temp = await Directory.systemTemp.createTemp('runtime_lifecycle_');
    apk1 = p.join(temp.path, 'one.apk');
    apk2 = p.join(temp.path, 'two.apk');
    await File(apk1).writeAsBytes(const [1, 2, 3, 4]);
    await File(apk2).writeAsBytes(const [5, 6, 7, 8]);
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
    );
    bridge = RuntimeBridge(runtimeOverride: runtime);
  });

  tearDown(() async {
    TaskSession.backgroundPruneEnabled = true;
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  group('isLandedWrite：真实写入面', () {
    test('专用写工具：纯 dryRun 不算落地，applyAfterPreview 算', () {
      expect(
          TaskSession.isLandedWrite('patch_apk_dex_methods',
              const {'dryRun': true}),
          isFalse);
      expect(
          TaskSession.isLandedWrite('patch_apk_dex_methods',
              const {'dryRun': true, 'applyAfterPreview': true}),
          isTrue);
      expect(
          TaskSession.isLandedWrite('signature_bypass', const {}), isTrue);
    });

    test('so_analyze：edit_*/build 算，纯读不算', () {
      for (final action in const [
        'edit_hex',
        'edit_asm',
        'edit_symbol',
        'build',
      ]) {
        expect(
            TaskSession.isLandedWrite('so_analyze', {'action': action}),
            isTrue,
            reason: action);
      }
      for (final action in const ['analyze', 'disasm', 'xref', 'blutter']) {
        expect(
            TaskSession.isLandedWrite('so_analyze', {'action': action}),
            isFalse,
            reason: action);
      }
    });

    test('file：显式 dryRun=false 的写动作算落地；缺省是服务端预演不算', () {
      // write/delete/copy/rename/zip/unzip 服务端缺省 dryRun=true（纯预演）：
      // 缺省调用不算落地（否则预览页造假数据），显式 dryRun=false 才算。
      expect(TaskSession.isLandedWrite('file', {'action': 'write'}), isFalse);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'write', 'dryRun': false}),
          isTrue);
      expect(TaskSession.isLandedWrite('file', {'action': 'delete'}), isFalse);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'delete', 'dryRun': false}),
          isTrue);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'copy', 'dryRun': false}),
          isTrue);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'rename', 'dryRun': false}),
          isTrue);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'zip', 'dryRun': false}),
          isTrue);
      // replace 服务端缺省直接执行：缺省算落地，显式 dryRun=true 是预演。
      expect(TaskSession.isLandedWrite('file', {'action': 'replace'}), isTrue);
      expect(
          TaskSession.isLandedWrite('file',
              {'action': 'replace', 'dryRun': true}),
          isFalse);
      // 读类与目录辅助动作永远不算。
      expect(TaskSession.isLandedWrite('file', {'action': 'read'}), isFalse);
      expect(TaskSession.isLandedWrite('file', {'action': 'grep'}), isFalse);
      expect(TaskSession.isLandedWrite('file', {'action': 'mkdir'}), isFalse);
    });

    test('apk_rebuild 算；run_task_command 只有报出产物才算', () {
      expect(TaskSession.isLandedWrite('apk_rebuild', const {}), isTrue);
      expect(TaskSession.isLandedWrite('run_task_command', const {}),
          isFalse);
      expect(
          TaskSession.isLandedWrite('run_task_command', const {},
              data: const {'outputPath': '/x/out.apk'}),
          isTrue);
    });
  });

  group('预览登记：面补齐 + 不再只记第一条', () {
    test('同一工具不同参数逐条登记，同参数重复不刷屏', () async {
      Future<void> call(String target) async {
        await bridge.wrapOrRun(
          tool: 'patch_apk_dex_methods',
          args: {'apkPath': apk1, 'qualifiedId': target},
          apkPath: apk1,
          scopeKey: 'conv-1',
          run: () async => jsonEncode(<String, dynamic>{
            'ok': true,
            'outputPath': p.join(temp.path, 'out.apk'),
            'message': 'applied',
          }),
        );
      }

      await call('Lcom/a;->x()V');
      var task = (await runtime.store.list()).single;
      expect(await runtime.patchPlans.list(task.id), hasLength(1));

      // 第二次修改（不同参数）必须也登记——旧实现状态过 DryRunVerified 就封顶。
      await call('Lcom/b;->y()V');
      task = (await runtime.store.list()).single;
      expect(await runtime.patchPlans.list(task.id), hasLength(2));

      // 同参数重复调用：幂等，不新增。
      await call('Lcom/b;->y()V');
      task = (await runtime.store.list()).single;
      expect(await runtime.patchPlans.list(task.id), hasLength(2));
    });

    test('so_analyze 的 edit_asm 也会登记（旧实现看不见）', () async {
      await bridge.wrapOrRun(
        tool: 'so_analyze',
        args: {'apkPath': apk1, 'action': 'edit_asm', 'va': '0x1234'},
        apkPath: apk1,
        scopeKey: 'conv-1',
        run: () async => jsonEncode(<String, dynamic>{
          'ok': true,
          'outputPath': p.join(temp.path, 'lib.so'),
          'message': 'patched',
        }),
      );
      final task = (await runtime.store.list()).single;
      final plans = await runtime.patchPlans.list(task.id);
      expect(plans, hasLength(1));
      expect(plans.single.operation, 'so_analyze');
      expect(plans.single.targetMethod, '0x1234');
    });

    test('纯 dryRun 预览不登记（没落地就不该算改动）', () async {
      await bridge.wrapOrRun(
        tool: 'patch_apk_dex_methods',
        args: {'apkPath': apk1, 'qualifiedId': 'Lcom/a;->x()V', 'dryRun': true},
        apkPath: apk1,
        scopeKey: 'conv-1',
        run: () async => jsonEncode(<String, dynamic>{
          'ok': true,
          'preview': true,
          'message': 'preview only',
        }),
      );
      final task = (await runtime.store.list()).single;
      expect(await runtime.patchPlans.list(task.id), isEmpty);
    });
  });

  group('交付报告：链式签名也算交付', () {
    test('so_patch_into_apk(sign=true) 产出 signedPath → 报告落盘', () async {
      final signed = p.join(temp.path, 'out_成品.apk');
      await bridge.wrapOrRun(
        tool: 'so_patch_into_apk',
        args: {'apkPath': apk1, 'sign': true},
        apkPath: apk1,
        scopeKey: 'conv-1',
        run: () async => jsonEncode(<String, dynamic>{
          'ok': true,
          'outputPath': p.join(temp.path, 'out.apk'),
          'signedPath': signed,
          'message': 'signed',
        }),
      );
      final task = (await runtime.store.list()).single;
      final mirror = File(
        p.join((await runtime.store.taskDir(task.id)).path,
            'delivery-report.json'),
      );
      expect(mirror.existsSync(), isTrue,
          reason: '链式签名的成品也要有交付报告（旧实现只有 apk_sign 会写）');
    });

    test('apk_sign 仍然写报告（原路径不回退）', () async {
      await bridge.wrapOrRun(
        tool: 'apk_sign',
        args: {'apkPath': apk1},
        apkPath: apk1,
        scopeKey: 'conv-1',
        run: () async => jsonEncode(<String, dynamic>{
          'ok': true,
          'outputPath': p.join(temp.path, 'signed.apk'),
          'message': 'signed',
        }),
      );
      final task = (await runtime.store.list()).single;
      final mirror = File(
        p.join((await runtime.store.taskDir(task.id)).path,
            'delivery-report.json'),
      );
      expect(mirror.existsSync(), isTrue);
    });
  });

  group('失败记忆：错误正文 + 清空语义', () {
    test('失败记录里带错误码与正文（此前只有分类标签）', () async {
      final task = await runtime.createTask(goal: '失败留痕', inputApk: apk1);
      final toolBridge = bridge.bridge;
      await toolBridge.invoke(
        taskId: task.id,
        tool: 'dex_search',
        args: const {'keyword': 'vip'},
        run: () async => throw StateError('boom 定位失败'),
      );
      final records = await runtime.failures.lookup(
        taskId: task.id,
        now: DateTime.now().millisecondsSinceEpoch,
      );
      expect(records, isNotEmpty);
      expect('${records.first.evidence['errorCode']}', 'TOOL_EXCEPTION');
      expect('${records.first.evidence['error']}', contains('boom'));
    });

    test('clear(taskId) 只清本任务；clearAll 才能清掉全局列表', () async {
      final a = await runtime.createTask(goal: 'A', inputApk: apk1);
      final b = await runtime.createTask(goal: 'B', inputApk: apk2);
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final t in [a, b]) {
        await runtime.failures.recordFailure(
          id: 'f_${t.id}',
          taskId: t.id,
          pattern: 'tool_exception',
          now: now,
          operation: 'dex_search',
          scope: FailureScope.tool,
        );
      }
      // 页面展示的是 lookup（scope=tool 全局可见）：两条都在。
      expect(await runtime.failures.lookup(taskId: a.id, now: now),
          hasLength(2));

      await runtime.failures.clear(taskId: a.id);
      // 旧语义：只删了 A 的，B 的记录照样显示——这就是「点了清空没反应」。
      expect(await runtime.failures.lookup(taskId: a.id, now: now),
          hasLength(1));

      await runtime.failures.clearAll();
      expect(await runtime.failures.lookup(taskId: a.id, now: now), isEmpty);
      expect(await runtime.failures.loadAll(), isEmpty);
    });
  });

  group('任务生命周期', () {
    test('resolveCurrentTask 优先作用域绑定，而不是最近更新', () async {
      final session = bridge.session;
      final mine = await session.ensureTask(
        scopeKey: 'conv-1',
        goal: '我的任务',
        apkPath: apk1,
      );
      // 另一条更新的任务（不同作用域）。
      await session.ensureTask(
        scopeKey: 'mcp-host',
        goal: 'MCP 任务',
        apkPath: apk2,
      );
      final resolved = await session.resolveCurrentTask(scopeKey: 'conv-1');
      expect(resolved?.id, mine!.id);
      // 不带作用域：取最近更新的绑定任务（刚建的 MCP 任务）。
      final fallback = await session.resolveCurrentTask();
      expect(fallback?.id, isNot(mine.id));
    });

    test('deleteTask 删记录 + 解绑（删会话连带删除的实现）', () async {
      final session = bridge.session;
      final task = await session.ensureTask(
        scopeKey: 'conv-2',
        goal: '待删',
        apkPath: apk1,
      );
      final id = task!.id;
      expect(await session.taskFor('conv-2'), isNotNull);

      final ok = await session.deleteTask(id);

      expect(ok, isTrue);
      expect(await runtime.store.load(id), isNull);
      expect(await session.taskFor('conv-2'), isNull);
      expect(await runtime.store.list(), isEmpty);
    });

    test('deleteTask 只删指定任务，别的任务不受影响', () async {
      final session = bridge.session;
      final a = await session.ensureTask(
          scopeKey: 'conv-a', goal: 'A', apkPath: apk1);
      final b = await session.ensureTask(
          scopeKey: 'conv-b', goal: 'B', apkPath: apk2);
      await session.deleteTask(a!.id);
      expect(await runtime.store.load(a.id), isNull);
      expect(await runtime.store.load(b!.id), isNotNull);
      expect(await session.taskFor('conv-b'), isNotNull);
    });

    test('非 APK path 不作为任务目标：file/so 的 path 不触发换任务', () async {
      // 2026-09-14 审核修复的回归：wrapOrRun 把 args['path'] 兜底成任务目标，
      // file read 一个 .md / so_analyze open 一个 .so 会判定「换目标」→
      // 解绑重建任务反复横跳，血缘归并被绕过。
      final session = bridge.session;
      final original = await session.ensureTask(
        scopeKey: 'conv-file',
        goal: 'APK 任务',
        apkPath: apk1,
      );
      await ApkWorkspaceBindingService.setActiveApkPath(apk1);

      final note = p.join(temp.path, 'notes.md');
      await File(note).writeAsString('hello');
      final so = p.join(temp.path, 'libapp.so');
      await File(so).writeAsBytes(const [9, 9]);

      final viaNote = await bridge.ensureTaskForActiveApk(
        scopeKey: 'conv-file',
        goal: 'file read',
        apkPath: note,
      );
      expect(viaNote?.id, original!.id);
      final viaSo = await bridge.ensureTaskForActiveApk(
        scopeKey: 'conv-file',
        goal: 'so open',
        apkPath: so,
      );
      expect(viaSo?.id, original.id);
      // 没有因为非 APK path 多建任务。
      expect(await runtime.store.list(), hasLength(1));
    });
  });

  group('产物血缘（一个 APP 几十份报告的根因）', () {
    test('派生包的根是原包；不同链互不相等', () async {
      final root = p.join(temp.path, 'app.apk');
      final signed = p.join(temp.path, 'app_成品.apk');
      final other = p.join(temp.path, 'other.apk');
      SharedPreferences.setMockInitialValues({
        'apk_mod_build_index_v1': jsonEncode([
          {
            'output': signed,
            'input': root,
            'source': root,
            'rootSource': root,
            'kind': 'build',
            'signed': true,
            'timestamp': 1,
          },
        ]),
      });
      expect(await ApkWorkspaceBindingService.lineageRootOf(signed), root);
      expect(await ApkWorkspaceBindingService.lineageRootOf(root), root);
      expect(await ApkWorkspaceBindingService.sameLifecycle(root, signed),
          isTrue);
      expect(await ApkWorkspaceBindingService.sameLifecycle(root, other),
          isFalse);
    });

    test('同一链上的派生包复用同一条任务（不再每一步新建）', () async {
      final session = bridge.session;
      final first = await session.ensureTask(
        scopeKey: 'life',
        goal: '分析',
        apkPath: apk1,
      );
      // 工具链前移：activeApkPath 变成派生包（这里用 another.apk 模拟）。
      final derived = p.join(temp.path, 'app_v1.apk');
      await File(derived).writeAsBytes(const [9, 9, 9, 9]);
      final reused = await session.ensureTask(
        scopeKey: 'life',
        goal: '分析',
        apkPath: derived,
        sameLifecycle: (a, b) async => true,
      );
      expect(reused?.id, first!.id,
          reason: '同一血缘链上的路径变化不算换目标');
      expect(await runtime.store.list(), hasLength(1));
      // 没有血缘回调（或判定为否）时维持原行为：换包换任务。
      final second = await session.ensureTask(
        scopeKey: 'life',
        goal: '分析',
        apkPath: derived,
      );
      expect(second?.id, isNot(first.id));
    });
  });

  group('未绑定历史任务回收', () {
    test('只回收未绑定且超量的最旧任务，绑定中的永不回收', () async {
      final session = bridge.session;
      final keep = await session.ensureTask(
          scopeKey: 'keep', goal: '在用的', apkPath: apk1);
      final stale1 = await session.ensureTask(
          scopeKey: 's1', goal: '旧的1', apkPath: apk1);
      final stale2 = await session.ensureTask(
          scopeKey: 's2', goal: '旧的2', apkPath: apk2);
      await runtime.store.save(
          stale1!.copyWith(updatedAt: 1000));
      await runtime.store.save(
          stale2!.copyWith(updatedAt: 2000));
      await session.unbind('s1');
      await session.unbind('s2');

      // now 必须是**相对真实时钟**的时刻。此前写死 9*60*60*1000
      // （1970 年的绝对毫秒），而 ensureTask 落库用 DateTime.now()——
      // 于是 `ts - task.updatedAt` 对真实记录是负数，被判为"未来任务"跳过；
      // 只有本用例手写的 1000/2000 会被删。同一 store 有残留记录时
      // removed 就不再是 2，测试因此变成"看运气"（单跑连跑三次、后两次必挂）。
      final now = DateTime.now().millisecondsSinceEpoch + 9 * 60 * 60 * 1000;
      final removed = await session.pruneUnboundTaskRecords(
        now: now,
        keepRecent: 0,
        graceMs: 0,
      );

      // 断言收紧：不再只比总数——把"保留项必须活着 / 未绑定项必须清掉"
      // 逐条验出来，避免残留记录凑数把总数蒙对。
      expect(await runtime.store.load(keep!.id), isNotNull,
          reason: '绑定中的任务不得被回收');
      expect(await runtime.store.load(stale1.id), isNull,
          reason: '未绑定的最旧任务应被回收');
      expect(await runtime.store.load(stale2.id), isNull,
          reason: '未绑定的次旧任务应被回收');
      expect(removed, greaterThanOrEqualTo(2));
    });

    test('保留量内与宽限期内的未绑定任务不删', () async {
      final session = bridge.session;
      final a = await session.ensureTask(
          scopeKey: 'a', goal: 'A', apkPath: apk1);
      final b = await session.ensureTask(
          scopeKey: 'b', goal: 'B', apkPath: apk2);
      await session.unbind('a');
      await session.unbind('b');

      final removed = await session.pruneUnboundTaskRecords(
        keepRecent: 1,
        graceMs: 0,
      );

      expect(removed, 1, reason: '保留最近 1 条未绑定，只删更旧的那条');
      final alive = <String>[];
      for (final id in [a!.id, b!.id]) {
        if (await runtime.store.load(id) != null) alive.add(id);
      }
      expect(alive, hasLength(1));
    });
  });
}
