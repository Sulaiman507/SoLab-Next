import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/chat/runtime_tools.dart';
import 'package:solab/features/home/services/agent_capability_policy.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/session_mode.dart';

import '../../../support/business_test_harness.dart';

/// 第 72 项（运行时控制面接线）：把 `RuntimeTools` 从「有实现无入口」接到模型面。
///
/// 取证（2026-09-29）：`lib/features/chat/runtime_tools.dart` 的 defs/handle 在
/// 生产链路零调用者，agent 面 schema 与分派表都没有这些名字，模型永远看不到、
/// 也调不到它们（报告 §二第 11 条）。
///
/// 本文件走的是真实通道，不断言策略对象：
///   1) 工具面：`LocalToolsService.buildToolDefinitions` 真的发布它们，且描述与
///      `RuntimeTools.defs` 逐字一致（单一来源，不是手抄第二份）；
///   2) 执行期：`tryHandleToolCall` 的分派真的到达 `RuntimeTools.handle`
///      （无任务时返回 NO_TASK 信封，这是「到达」的判别标记）；
///   3) 模式闸：`workspace_cleanup` 是变更类，计划模式必须拒；
///   4) 策略段：只有真挂载的控制工具才会被点名（判据 19/25/65）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    createBusinessTestPreferences();
    SessionModeRuntime.reset();
  });
  tearDown(SessionModeRuntime.reset);

  final full = Assistant(
    id: 'runtime-face',
    name: 'runtime',
    localToolIds: [...LocalToolNames.runtimeControl, LocalToolNames.routeTask],
  );

  List<Map<String, dynamic>> definitionsOf(Assistant assistant) =>
      LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      );

  Set<String> publishedNames(Assistant assistant) => definitionsOf(
    assistant,
  ).map((entry) => ((entry['function'] as Map)['name'] as String)).toSet();

  test('工具面：11 个控制工具都发布，未挂载的助手一个都看不到', () {
    final names = publishedNames(full);
    expect(names, containsAll(LocalToolNames.runtimeControl));
    expect(names, contains(LocalToolNames.routeTask));

    final off = publishedNames(const Assistant(id: 'plain', name: 'plain'));
    expect(off, isNot(contains(LocalToolNames.taskStatus)));
    expect(off, isNot(contains(LocalToolNames.workspaceCleanup)));

    // 第 72 项删掉的坏 def（只有声明没有实现）不得再出现。
    expect(names, isNot(contains('explore_routes')));
    expect(
      RuntimeTools.defs.map((d) => d.name),
      isNot(contains('explore_routes')),
    );
  });

  test('工具面：schema 与 RuntimeTools.defs 单一来源，route_task 不重复发布', () {
    final definitions = definitionsOf(full);
    final byName = <String, Map>{
      for (final entry in definitions)
        ((entry['function'] as Map)['name'] as String):
            entry['function'] as Map,
    };
    for (final def in RuntimeTools.defs) {
      expect(byName, contains(def.name), reason: def.name);
      // route_task 走既有专用 handler/spec 发布（描述以注册表为准，比运行时
      // def 更完整），其余 11 个由 RuntimeTools.defs 单一来源生成。
      if (def.name == LocalToolNames.routeTask) continue;
      expect(
        byName[def.name]!['description'],
        def.description,
        reason: def.name,
      );
      expect(
        (byName[def.name]!['parameters'] as Map).keys.toSet(),
        (def.parameters as Map).keys.toSet(),
        reason: def.name,
      );
    }
    expect(
      definitions
          .where(
            (entry) =>
                ((entry['function'] as Map)['name']) ==
                LocalToolNames.routeTask,
          )
          .length,
      1,
    );
  });

  test('执行期：分派真的到达 RuntimeTools（无任务时 NO_TASK 信封）', () async {
    final text = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.taskStatus,
      const <String, dynamic>{},
      full,
      conversationId: 'conv-runtime-face',
    );
    expect(text, isNotNull);
    final payload = jsonDecode(text!) as Map<String, dynamic>;
    expect(payload['ok'], isFalse);
    expect(payload['tool'], LocalToolNames.taskStatus);
    final errors = payload['errors'] as List?;
    expect(errors, isNotNull);
    expect((errors!.first as Map)['code'], 'NO_TASK');
    // 2026-11-24：NO_TASK 文案在中文扫荡后改为英文（审计 M14 又扩写了
    // 责任归属），旧中文断言恒不匹配。
    expect(payload['summary'].toString(), contains('has no task yet'));
  });

  test('模式闸：计划模式拒 workspace_cleanup，普通模式放行到运行时', () async {
    const conversation = 'conv-runtime-plan';
    Future<Map<String, dynamic>> call() async {
      final text = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.workspaceCleanup,
        const <String, dynamic>{},
        full,
        conversationId: conversation,
      );
      return jsonDecode(text!) as Map<String, dynamic>;
    }

    SessionModeRuntime.apply(
      conversation,
      const SessionModePolicy(mode: SessionMode.plan, goal: '只调研不改动'),
    );
    final denied = await call();
    expect(denied['ok'], isFalse);
    expect(denied['error'], 'plan_mode_readonly');
    expect(
      denied['message'].toString(),
      contains(LocalToolNames.workspaceCleanup),
    );

    SessionModeRuntime.apply(
      conversation,
      const SessionModePolicy(mode: SessionMode.build),
    );
    final allowed = await call();
    // 模式闸放行后落到运行时：仍然是「没有任务」而不是模式拒绝。
    expect(allowed['ok'], isFalse);
    expect(allowed['error'], isNot('plan_mode_readonly'));
  });

  test('开关面：11 个控制工具都在注册表里（助手设置自动生成开关行）', () {
    for (final name in LocalToolNames.runtimeControl) {
      expect(kLocalToolUiMetadata.keys, contains(name), reason: name);
    }
    expect(
      LocalToolNames.all.toSet(),
      containsAll(LocalToolNames.runtimeControl),
    );
    expect(
      RuntimeTools.defs
          .map((def) => def.name)
          .toSet()
          .difference(LocalToolNames.all.toSet()),
      isEmpty,
    );
  });

  test('策略段：只在真挂载时注入，且只点名挂上的工具', () {
    final all = AgentCapabilityPolicy.hintFor(full);
    expect(all, contains('## Task runtime'));
    expect(all, contains('`task_status`'));
    expect(all, contains('`verify_apk`'));
    expect(all, contains('`workspace_cleanup`'));

    const partial = Assistant(
      id: 'runtime-partial',
      name: 'partial',
      localToolIds: [LocalToolNames.taskStatus],
    );
    final only = AgentCapabilityPolicy.hintFor(partial);
    expect(only, contains('## Task runtime'));
    expect(only, contains('`task_status`'));
    expect(only, isNot(contains('`patch_plan`')));
    expect(only, isNot(contains('`verify_apk`')));
    expect(only, isNot(contains('`workspace_cleanup`')));
    expect(only, isNot(contains('`route_task`')));

    final none = AgentCapabilityPolicy.hintFor(
      const Assistant(id: 'runtime-none', name: 'none'),
    );
    expect(none, isNot(contains('## Task runtime')));
    expect(AgentCapabilityPolicy.hintFor(null), '');
  });
}
