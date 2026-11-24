import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/runtime_bridge.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/runtime/tool_bridge.dart';

/// 运行时并线契约回归（2026-09-12）。
///
/// 第一版并入把工具结果重新包了一层信封（payload 塞进 data），打断了所有
/// 读顶层字段的下游链路；这里把契约钉死：**成功结果必须是原扁平形态**，
/// 运行时信息只能作为附加键并入，业务字段一个都不能少。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late TaskRuntime runtime;
  var seq = 0;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('runtime_bridge_');
    final source = File(p.join(temp.path, 'app.apk'));
    await source.writeAsBytes(const [1, 2, 3, 4]);
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
      idFactory: () => 'id${seq++}',
    );
  });

  tearDown(() async {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  Future<String> makeTask() async {
    final task = await runtime.createTask(
      goal: '测试契约',
      inputApk: p.join(temp.path, 'app.apk'),
    );
    return task.id;
  }

  test('成功结果保持扁平形态：业务字段回到顶层，不被塞进 data', () async {
    final taskId = await makeTask();
    final bridge = ToolBridge(runtime);

    final envelope = await bridge.invoke(
      taskId: taskId,
      tool: 'dex_search',
      args: const {'keyword': 'vip'},
      run: () async => jsonEncode(<String, dynamic>{
        'ok': true,
        'outputPath': '/ws/out.apk',
        'nextInputPath': '/ws/out.apk',
        'hitCount': 3,
        'message': '命中 3 条',
      }),
    );

    expect(envelope.ok, isTrue);
    // normalize 把业务字段收进 data；桥在返回前必须把它们摊平回顶层。
    expect(envelope.data['outputPath'], '/ws/out.apk');
    expect(envelope.data['nextInputPath'], '/ws/out.apk');
    expect(envelope.data['hitCount'], 3);
    expect(envelope.data.containsKey('data'), isFalse);
  });

  test('非 JSON 文本结果原样保留，不加信封', () async {
    final taskId = await makeTask();
    final bridge = ToolBridge(runtime);

    final envelope = await bridge.invoke(
      taskId: taskId,
      tool: 'file',
      args: const {'action': 'list'},
      run: () async => 'plain text listing',
    );

    expect(envelope.ok, isTrue);
    expect(envelope.data['text'], 'plain text listing');
  });

  test('工具抛异常时信封 ok=false 且带错误信息', () async {
    final taskId = await makeTask();
    final bridge = ToolBridge(runtime);

    final envelope = await bridge.invoke(
      taskId: taskId,
      tool: 'dex_search',
      args: const {},
      run: () async => throw StateError('boom'),
    );

    expect(envelope.ok, isFalse);
    expect(envelope.errors.first.code, 'TOOL_EXCEPTION');
    expect(envelope.errors.first.message, contains('boom'));
  });

  test('装机授权在桥上是参数级的：install=true 且未授权即拒绝', () async {
    final taskId = await makeTask();
    final bridge = ToolBridge(runtime);

    // 旧实现把 allowInstall 挂在幽灵名 install_apk 上，于是真实装机入口
    // run_task_command(command=VERIFY_ARTIFACT, install=true) 能绕过安装授权。
    final denied = await bridge.invoke(
      taskId: taskId,
      tool: 'run_task_command',
      args: const {'command': 'VERIFY_ARTIFACT', 'install': true},
      run: () async => jsonEncode(<String, dynamic>{'ok': true}),
    );
    expect(denied.ok, isFalse);
    expect(denied.errors.first.code, 'PERMISSION_DENIED');
    // 2026-11-24：拒绝文案在中文扫荡后改为英文，旧中文 '安装' 恒不匹配。
    expect(denied.errors.first.message, contains('install'));

    // 同一条命令不带 install：只是验证链，不装到设备，授权不该拦。
    final notInstalling = await bridge.invoke(
      taskId: taskId,
      tool: 'run_task_command',
      args: const {'command': 'VERIFY_ARTIFACT'},
      run: () async => jsonEncode(<String, dynamic>{'ok': true}),
    );
    expect(notInstalling.ok, isTrue,
        reason: notInstalling.errors.map((e) => e.message).join('; '));
  });

  test('显式授权安装后，同一条装机调用放行', () async {
    final taskId = await makeTask();
    final task = (await runtime.get(taskId))!;
    await runtime.store.save(
      task.copyWith(
        contract: task.contract.copyWith(
          constraints: task.contract.constraints.copyWith(allowInstall: true),
        ),
      ),
    );
    final bridge = ToolBridge(runtime);
    final envelope = await bridge.invoke(
      taskId: taskId,
      tool: 'run_task_command',
      args: const {'command': 'VERIFY_ARTIFACT', 'install': true},
      run: () async => jsonEncode(<String, dynamic>{'ok': true}),
    );
    expect(envelope.ok, isTrue,
        reason: envelope.errors.map((e) => e.message).join('; '));
  });

  test('状态推进映射只认 kelivo 真实工具名（旧的 solab-app 名已废）', () {
    // solab-app 命名 → 永不命中，是死代码；锁定改为工作台真实名。
    expect(TaskSession.advanceTargetFor('analyze_apk_workspace'),
        isNotNull);
    expect(TaskSession.advanceTargetFor('apk_sign'), isNotNull);
    expect(TaskSession.advanceTargetFor('apk_rebuild'), isNotNull);
    expect(TaskSession.advanceTargetFor('patch_apk_dex_strings'),
        isNotNull);
    // `analyze_apk` 是运行时侧沿用的别名，有意保留。
    expect(TaskSession.advanceTargetFor('analyze_apk'), isNotNull);
    // 真正失效的旧命名不得再命中（工作台没有这两个工具）。
    expect(TaskSession.advanceTargetFor('sign_apk'), isNull);
    expect(TaskSession.advanceTargetFor('install_apk'), isNull);
    expect(TaskSession.advanceTargetFor('unknown_tool'), isNull);
  });

  test('改包类工具被识别，非改包类不被识别', () {
    expect(TaskSession.isModifyTool('patch_apk_dex_methods'), isTrue);
    expect(TaskSession.isModifyTool('patch_apk_dex_strings'), isTrue);
    expect(TaskSession.isModifyTool('signature_bypass'), isTrue);
    expect(TaskSession.isModifyTool('dex_search'), isFalse);
    expect(TaskSession.isModifyTool('apk_sign'), isFalse);
  });

  test('任务预算耗尽自动重置预算段：同任务继续，不再复制工作区 APK', () async {
    // 互斥双模回归（2026-09-13）：MCP host 固定 'mcp-host' 单作用域，
    // TaskBudget 按（作用域，APK）持久复用，耗尽即永久 BUDGET_EXHAUSTED。
    // 体积治理修正（2026-09-14）：初版「解绑重建新任务」会连带
    // workspace.prepare() 复制一份全量 APK（app_flutter 6.75GB 事故的
    // 放大器），改为在原任务上重置预算段——任务 id 不变、零字节开销。
    SharedPreferences.setMockInitialValues({});
    final bridge = RuntimeBridge(
      runtimeOverride: TaskRuntime(
        store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store2'))),
        idFactory: () => 'id${seq++}',
      ),
    );
    final apkPath = p.join(temp.path, 'app.apk');
    final exhaustedTask = (await bridge.session.ensureTask(
      scopeKey: 'scope-x',
      goal: '测试轮换',
      apkPath: apkPath,
    ))!;
    await bridge.runtime.store.save(
      exhaustedTask.copyWith(
        budget: const TaskBudget(maxToolCalls: 2, usedToolCalls: 2),
      ),
    );
    // prepare() 复制进工作区的 input 副本（体积大头，重置不应产生第二份）。
    final inputCopy = File(
      p.join(
        (await bridge.runtime.workspace.workspaceDir(exhaustedTask.id)).path,
        'input',
        p.basename(apkPath),
      ),
    );
    expect(await inputCopy.exists(), isTrue);

    final output = await bridge.wrapOrRun(
      tool: 'dex_search',
      args: const {'keyword': 'vip'},
      scopeKey: 'scope-x',
      apkPath: apkPath,
      run: () async => jsonEncode(<String, dynamic>{'ok': true, 'hit': 1}),
    );

    // 工具照常执行并保持扁平形态。
    expect(output, isNotNull);
    final decoded = jsonDecode(output!) as Map<String, dynamic>;
    expect(decoded['ok'], isTrue);
    expect(decoded['hit'], 1);
    // 预算已重置：同一任务继续（id 不变），使用量归零、上限保留。
    final current = (await bridge.session.taskFor('scope-x'))!;
    expect(current.id, exhaustedTask.id);
    expect(current.budget.exhausted, isFalse);
    expect(current.budget.usedToolCalls, lessThan(2));
    expect(current.budget.maxToolCalls, 2);
    expect(current.contract.inputApk, apkPath);
  });

  test('无主工作区回收：绑定者保留，未绑定的按策略删除', () async {
    SharedPreferences.setMockInitialValues({});
    final bridge = RuntimeBridge(
      runtimeOverride: TaskRuntime(
        store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store3'))),
        idFactory: () => 'id${seq++}',
      ),
    );
    final apkPath = p.join(temp.path, 'app.apk');
    // 全部走 runtime.createTask（不触发 session 的异步回收，断言可确定）。
    final bound = await bridge.runtime.createTask(goal: '保留', inputApk: apkPath);
    final orphan = await bridge.runtime.createTask(goal: '孤儿', inputApk: apkPath);
    final boundCopy = File(
      p.join(
        (await bridge.runtime.workspace.workspaceDir(bound.id)).path,
        'input',
        p.basename(apkPath),
      ),
    );
    expect(await boundCopy.exists(), isTrue, reason: 'prepare 应复制 input 副本');

    // keepNewestUnbound: 0 = 未绑定全删（模拟长时间积累后的回收）。
    final report = await bridge.runtime.workspace.pruneOrphanWorkspaces(
      boundTaskIds: {bound.id},
      now: DateTime.now().millisecondsSinceEpoch,
      keepNewestUnbound: 0,
    );
    expect(report.deleted, contains(orphan.id));
    expect(report.freedBytes, greaterThan(0));
    // 绑定任务工作区保留（含 input 副本）；无主目录删除。
    expect(await boundCopy.exists(), isTrue);
    expect(
      await Directory(
        (await bridge.runtime.workspace.workspaceDir(orphan.id)).path,
      ).exists(),
      isFalse,
    );
    // 默认策略下「最新且未超龄的无主工作区」保留一个（诊断可选）。
    final orphan2 = await bridge.runtime
        .createTask(goal: '孤儿2', inputApk: apkPath);
    final report2 = await bridge.runtime.workspace.pruneOrphanWorkspaces(
      boundTaskIds: {bound.id},
      now: DateTime.now().millisecondsSinceEpoch,
    );
    expect(report2.kept, contains(orphan2.id));
    expect(report2.deleted, isEmpty);
    // 绑定但长期未动（历史会话的绑定会永久驻留 SP，"绑定"≠活跃）：
    // 超过 boundMaxAge 也要回收，否则 6.75GB 只会换个名字继续涨。
    final report3 = await bridge.runtime.workspace.pruneOrphanWorkspaces(
      boundTaskIds: {bound.id},
      now: DateTime.now().millisecondsSinceEpoch,
      boundMaxAge: Duration.zero,
      keepNewestUnbound: 0,
    );
    expect(report3.deleted, contains(bound.id));
  });

  test('出口必须把被信封收走的字符串 summary 放回（D5 结论句曾因此消失）', () {
    // 真机实测：analyzer_analyze_business_state 的结论句
    //（"未评估…这不是字段不存在的证据"）在 MCP 面完全看不到，
    // 因为 normalize 把字符串 summary 收进信封当"标题"、出口却没放回去。
    const raw = '{"ok":true,"summary":"vip 状态字段：**未评估**（主数据源失败）",'
        '"stop_reason":"index_unavailable"}';
    final env = ToolBridge.normalize(raw, tool: 'analyzer_analyze_business_state');
    final out = jsonDecode(RuntimeBridge.flattenPayloadForTest(env, raw))
        as Map<String, Object?>;
    expect(out['summary'], contains('未评估'));
    expect(out['stop_reason'], 'index_unavailable');
  });

  test('出口不得凭空新增 summary 字段', () {
    const raw = '{"ok":true,"hitCount":3}';
    final env = ToolBridge.normalize(raw, tool: 'dex_search');
    final out = jsonDecode(RuntimeBridge.flattenPayloadForTest(env, raw))
        as Map<String, Object?>;
    expect(out.containsKey('summary'), isFalse);
    expect(out['hitCount'], 3);
  });
}
