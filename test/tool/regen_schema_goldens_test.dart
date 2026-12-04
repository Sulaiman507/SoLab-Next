import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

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
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const agentGolden = 'test/features/home/services/__goldens/tool_schemas.sha256';
  const mcpGolden = 'test/core/services/mcp_server/__goldens/mcp_tool_schemas.sha256';
  final write = Platform.environment['REGEN_SCHEMA_GOLDENS'] == '1';

  void report(String label, String path, String hash) {
    final file = File(path);
    final old = file.existsSync() ? file.readAsStringSync().trim() : '(缺失)';
    // ignore: avoid_print
    print('$label\n  旧 $old\n  新 $hash\n  ${old == hash ? '无变化' : (write ? '已写入' : '未写入（设 REGEN_SCHEMA_GOLDENS=1 才写）')}');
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
    report('AGENT_FACE', agentGolden,
        sha256.convert(utf8.encode(_normalizeTimezoneHint(jsonEncode(_canonical(definitions))))).toString());
  });

  test('mcp tools/list snapshot', () async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    final server = McpHttpServer.instance;
    server.configure(port: port, token: '');
    expect(await server.start(), isTrue);
    try {
      final body = jsonEncode(<String, dynamic>{
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/list',
        'params': const <String, dynamic>{},
      });
      final socket = await Socket.connect('127.0.0.1', port);
      socket.write(
        'POST /mcp HTTP/1.0\r\nHost: 127.0.0.1:$port\r\n'
        'Content-Type: application/json\r\n'
        'Content-Length: ${utf8.encode(body).length}\r\n\r\n$body',
      );
      final raw = await utf8.decoder.bind(socket).join();
      socket.destroy();
      final response =
          jsonDecode(raw.substring(raw.indexOf('\r\n\r\n') + 4))
              as Map<String, dynamic>;
      report('MCP_FACE', mcpGolden,
          sha256.convert(utf8.encode(_normalizeTimezoneHint(jsonEncode(_canonical(response))))).toString());
    } finally {
      await server.stop();
    }
  });
}

dynamic _canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, dynamic>{
      for (final key in keys) key: _canonical(value[key]),
    };
  }
  if (value is Iterable) return value.map(_canonical).toList(growable: false);
  return value;
}

// 与两个快照守卫完全相同的归一化：schema 描述里嵌了本机实时区时提示
// （_deviceTimezoneHint），不同机器/时区算出的哈希必然不同；先把提示归一化为
// 固定占位再算哈希。没有这一步，本工具会印出错误的值（2026-12-04：曾印出
// 80753845… / 793de924…，而守卫与 CI 的正确值是 187debbd… / aa0fb742…）。
String _normalizeTimezoneHint(String json) => json.replaceAll(
  RegExp(r"The device timezone is '[^']*' \(UTC offset [+-]\d{2}:\d{2}\)"),
  "The device timezone is '<TZ>' (UTC offset <OFF>)",
);
