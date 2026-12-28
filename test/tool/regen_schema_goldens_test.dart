import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

import '../support/schema_golden_helpers.dart';

/// 工具 schema 黄金快照的**一键重生成**（2026-09-21 立此工具）。
///
/// 背景：schema 文本一改，两个快照守卫（`tool_schema_snapshot_test` /
/// `mcp_tool_schema_snapshot_test`）必红，这是设计使然——变更是显式的。但过去
/// 每次都要现写一个临时测试打印新哈希（本会话就写了三遍），纯属手工税。
///
/// 用法（改完 schema、跑红守卫之后）：
/// ```
/// REGEN_SCHEMA_GOLDENS=1 flutter test test/tool/regen_schema_goldens_test.dart
/// ```
/// 不加环境变量时本文件**只打印当前哈希、不写盘**（默认跳过），所以它不会在
/// 常规 `flutter test` 里偷偷改快照。它会打印新旧值供 diff 核对，然后请把这次
/// 变更的理由写进台账（照 §14.16.3/§14.19 的先例）。
/// MN-4: resolve the package root by walking up from the CWD (and the
/// script location) to the directory holding pubspec.yaml + test/, so
/// running from a subdirectory writes the real goldens instead of
/// silently doing nothing relative to the wrong directory. Fails loudly
/// when no package root is found.
String findPackageRoot([String? start]) {
  final starts = start != null
      ? <String>[start]
      : <String>[
          Directory.current.path,
          File(Platform.script.toFilePath()).parent.path,
        ];
  for (final s in starts) {
    var dir = Directory(s).absolute;
    while (true) {
      if (File('${dir.path}/pubspec.yaml').existsSync() &&
          Directory('${dir.path}/test').existsSync()) {
        return dir.path;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
  }
  throw StateError(
    'regen_schema_goldens: could not find package root (pubspec.yaml + test/) '
    'from CWD ${Directory.current.path}; run from inside the repo.',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final root = findPackageRoot();
  final agentGolden =
      '$root/test/features/home/services/__goldens/tool_schemas.sha256';
  final mcpGolden =
      '$root/test/core/services/mcp_server/__goldens/mcp_tool_schemas.sha256';
  final write = Platform.environment['REGEN_SCHEMA_GOLDENS'] == '1';

  void report(String label, String path, String hash) {
    final file = File(path);
    final old = file.existsSync() ? file.readAsStringSync().trim() : '(缺失)';
    // ignore: avoid_print
    print(
      '$label\n  旧 $old\n  新 $hash\n  ${old == hash ? '无变化' : (write ? '已写入' : '未写入（设 REGEN_SCHEMA_GOLDENS=1 才写）')}',
    );
    if (write && old != hash) file.writeAsStringSync('$hash\n');
  }

  test('agent-face schema snapshot', () {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: Assistant(
        id: 'schema-snapshot',
        name: 'Schema snapshot',
        localToolIds: kLocalToolUiMetadata.keys.toList(growable: false),
      ),
      supportsTools: true,
    );
    report('AGENT_FACE', agentGolden, schemaGoldenHash(definitions));
  });

  test('mcp tools/list snapshot', () async {
    // MJ-4: bounded retries/timeouts (shared helper) instead of probe-bind
    // + unbounded socket connect/read.
    final port = await startMcpServerOnFreePort();
    try {
      final response = await callMcpToolsList(port);
      report('MCP_FACE', mcpGolden, schemaGoldenHash(response));
    } finally {
      await McpHttpServer.instance.stop();
    }
  });
}
