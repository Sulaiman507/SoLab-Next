import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_tools.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';

/// 内置助手工具面的契约守卫（2026-09-29）。
///
/// 背景：内置 SoLab 助手的 toolIds 自称「与 MCP 暴露的执行工具一致」，但
/// todo_write / todo_read / subagent 这三个 MCP 执行面早已暴露的工具一直
/// 没有挂上去 —— 端内 Agent 因此既写不了待办也派不了子代理（用户视角
/// 「功能用不了」的根因）。本测试把「名字可解析、不重复、该有的要有、
/// 该按需开启的不要默认开」锁住，防止工具面再次漂移。
void main() {
  test('toolIds 没有重复项', () {
    final ids = BuiltinApkMod.toolIds;
    expect(ids.toSet().length, ids.length, reason: '工具清单里有重复项');
  });

  test('toolIds 每个名字都是真实工具名（能解析）', () {
    final known = <String>{...LocalToolNames.all, ...AnalyzerToolNames.all};
    final unresolved = BuiltinApkMod.toolIds
        .where((id) => !known.contains(id))
        .toList(growable: false);
    expect(
      unresolved,
      isEmpty,
      reason: '清单里有拼错或漂移的工具名（既不在 LocalToolNames.all '
          '也不在 AnalyzerToolNames.all）',
    );
  });

  test('会话级任务清单与子代理已启用（补齐 MCP 暴露面）', () {
    expect(BuiltinApkMod.toolIds, contains(LocalToolNames.todoWrite));
    expect(BuiltinApkMod.toolIds, contains(LocalToolNames.todoRead));
    expect(BuiltinApkMod.toolIds, contains(LocalToolNames.subagent));
  });

  test('无障碍手机控制必须由用户显式授权（默认清单刻意不含）', () {
    // phone_control 是隐私敏感的无障碍读屏工具：开启路径只有一条 ——
    // local_tool_toggle.dart:46-62 的 setLocalToolEnabled 会先打开
    // PhoneControlSettingsPage 让用户确认，返回 true 才写进 localToolIds。
    // 模板清单一旦默认带上它，就等于绕过这次授权（无障碍服务已开的设备
    // 会直接拿到读屏工具），所以这里是刻意的排除，不是漏挂。
    // 对偶红线见 agent_mcp_runtime_parity_test.dart：MCP 面 = agent 面
    // ∪ {phone_control}。
    expect(BuiltinApkMod.toolIds, isNot(contains(LocalToolNames.phoneControl)));
  });

  test('内置助手定义与模板工具清单一致', () {
    final definition = BuiltinApkMod.definition();
    expect(definition.id, BuiltinApkMod.assistantId);
    expect(definition.localToolIds, BuiltinApkMod.toolIds);
  });
}
