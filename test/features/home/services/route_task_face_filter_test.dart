import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_tools.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';

/// 第 60 项（2026-09-29 审核）：route_task 的"当前面真实可调用"过滤此前只作用于
/// recommendedTools；同 payload 里的 evidenceRoutes[].tools 是原样照抄的轨道声明。
/// 开发助手（toolIds = route_task/workspace_policy/file/todo_*/subagent/
/// agent_runtime_guide）因此会拿到 class_outline / dex_xref / smali_read /
/// analyzer_find_field_usage 等它根本调不动的工具，与同一 payload 里
/// modeCapabilities.note「只推荐当前模式真实可调用的工具」自相矛盾。
void main() {
  final knownToolNames = <String>{
    ...LocalToolNames.all,
    ...AnalyzerToolNames.all,
    ...AnalyzerToolNames.all
        .map(AnalyzerToolNames.publishedName), // 内部名 + 发布名都算"确定是工具"。
  };

  Future<Map<String, dynamic>> routeFor(Assistant assistant) async {
    final raw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.routeTask,
      <String, dynamic>{'goal': '分析这个 APK 的签名校验并定位会员判断，先看字符串锚点'},
      assistant,
      conversationId: 'route-face-filter',
    );
    expect(raw, isNotNull);
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  List<String> evidenceTools(Map<String, dynamic> payload) => <String>[
    for (final route in (payload['evidenceRoutes'] as List? ?? const <dynamic>[]))
      if (route is Map)
        for (final tool in (route['tools'] as List? ?? const <dynamic>[]))
          tool.toString(),
  ];

  bool callable(String entry, Set<String> available) {
    final base = entry.split('(').first.trim();
    if (available.contains(base)) return true;
    final internal = AnalyzerToolNames.internalName(base);
    return internal != base && available.contains(internal);
  }

  test('开发助手面：route_task 不得推荐它调不动的工具（第 60 项）', () async {
    final assistant = BuiltinDevAssistant.definition();
    final payload = await routeFor(assistant);

    // 诚实的那一半：recommendedTools 已按当前面过滤。
    expect(payload['recommendedTools'], isEmpty);

    final tools = evidenceTools(payload);
    expect(tools, isNotEmpty, reason: '轨道声明本身必须还在（不是把 evidenceRoutes 清空）');
    final available = assistant.localToolIds.toSet();
    final leaked = <String>[
      for (final entry in tools)
        if (knownToolNames.contains(entry.split('(').first.trim()) &&
            !callable(entry, available))
          entry,
    ];
    expect(
      leaked,
      isEmpty,
      reason: '这些工具当前助手面调不动，列出来就是假推荐：$leaked',
    );
    expect(tools, isNot(contains('analyzer_find_field_usage')));
    expect(tools, isNot(contains('class_outline')));
  });

  test('SoLab 助手面：能调的 analyzer / APK 工具必须保留（防过度过滤）', () async {
    final assistant = BuiltinApkMod.definition();
    final payload = await routeFor(assistant);
    final tools = evidenceTools(payload);
    expect(tools, contains('analyzer_find_field_usage'));
    expect(tools, contains('dex_xref'));
    expect(tools, contains('smali_read'));
    expect(payload['recommendedTools'], isNotEmpty);
  });
}
