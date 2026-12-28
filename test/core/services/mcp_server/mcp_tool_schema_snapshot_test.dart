import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

import '../../../support/schema_golden_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('MCP compact schemas match the approved snapshot', () async {
    // MJ-4: bounded retries/timeouts instead of probe-bind + unbounded
    // socket connect/read that could hang the whole CI shard.
    final port = await startMcpServerOnFreePort();
    try {
      final response = await callMcpToolsList(port);
      final actual = schemaGoldenHash(response);
      final expected = File(
        'test/core/services/mcp_server/__goldens/mcp_tool_schemas.sha256',
      ).readAsStringSync().trim();
      expect(actual, expected, reason: 'MCP 压缩 schema 变更必须显式更新黄金快照');
    } finally {
      await McpHttpServer.instance.stop();
    }
  });
}
