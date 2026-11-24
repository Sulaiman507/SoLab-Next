import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 第 63 项守卫：发给模型的文案里点名的「调用」（工具名 / 动作名）必须真的存在。
///
/// 已修的两处幻影调用：
/// - `apk_list_builds`：`lib/features/home/services/local_tool_handlers.dart` 的
///   `cleanup_apk_builds` keep/release 提示；真实工具名是 `list_apk_builds`
///   （`LocalToolNames.apkListBuilds`，两面 schema dump 都在）。
/// - `analyze_xrefs`：`android/app/src/main/kotlin/zhou/solab/engine/EngineRuntimeRead.kt`
///   的 `hint` / `unsupportedReason`；真实动作名是 `rz_xrefs`
///   （`local_tool_schemas.dart` 的动作目录里写明「xref is not an action (use rz_xrefs)」，
///   Kotlin 分发在 `SolabChannel.kt` 的 `"rz_xrefs" ->`）。
/// - `route_apk_task`（第 65 项）：`local_tool_handlers.dart` 的
///   `get_apk_knowledge` 入参校验提示；当时真名是路由工具
///   （`local_tool_names.dart` 里的路由工具常量），知识主题数组由
///   路由层产出。2026-11-24（v111）：路由层已整体删除，该提示改为
///   「topics must be an array of knowledge topic strings.」，不再点名
///   任何已删工具；本守卫仍保留 `route_apk_task` 为幻影名，防止它借尸还魂。
///
/// 扫描范围刻意包含 native 侧：模型可见的 hint 有一半是 Kotlin 拼的，
/// 只扫 Dart 会把第 63 项的第二半漏掉。
const List<String> _phantomNames = <String>[
  'apk_list_builds',
  'analyze_xrefs',
  'route_apk_task',
];

Future<List<String>> _scanPhantoms() async {
  final hits = <String>[];
  for (final root in <String>['lib', 'android/app/src/main/kotlin']) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is! File) continue;
      if (!entity.path.endsWith('.dart') && !entity.path.endsWith('.kt')) continue;
      final text = await entity.readAsString();
      for (final phantom in _phantomNames) {
        if (text.contains(phantom)) hits.add('${entity.path} :: $phantom');
      }
    }
  }
  return hits;
}

void main() {
  test('模型面文案不再点名不存在的调用（第 63 项）', () async {
    final hits = await _scanPhantoms();
    expect(
      hits,
      isEmpty,
      reason: '文案里的调用名必须真实存在；命中：$hits',
    );
  });

  test('替换后的真名确实在目录 / 分发里（证明扫描确实在读源码）', () async {
    final schema = await File(
      'lib/features/home/services/local_tool_schemas.dart',
    ).readAsString();
    expect(schema, contains('rz_xrefs'));

    final names = await File(
      'lib/core/services/local_tools/local_tool_names.dart',
    ).readAsString();
    expect(names, contains('list_apk_builds'));
    // 2026-11-24（v111）：路由工具常量已随路由层删除，不再断言它存在。
  });

  test('第 65 项：get_apk_knowledge 的提示不再点名已删的路由工具', () async {
    final handlers = await File(
      'lib/features/home/services/local_tool_handlers.dart',
    ).readAsString();
    expect(handlers, contains('topics must be an array of knowledge topic strings.'));
  });
}
