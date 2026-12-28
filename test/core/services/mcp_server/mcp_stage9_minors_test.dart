import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

/// Stage 9 batch 1 MCP minors: B-N2 (SSE Origin), B-N4 (client cap /
/// OPTIONS exempt), B-N5 (empty Host), B-N6 (no raw error detail).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final server = McpHttpServer.instance;
  late int port;

  setUpAll(() async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = probe.port;
    await probe.close();
    server.configure(port: port, token: '');
    expect(await server.start(), isTrue);
  });

  tearDownAll(server.stop);

  // Raw socket HTTP (TestWidgetsFlutterBinding fakes HttpClient to 400).
  Future<(int, String)> raw(
    String method,
    String path, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final socket = await Socket.connect('127.0.0.1', port);
    try {
      final payload = body ?? '';
      socket.write(
        '$method $path HTTP/1.0\r\n'
        'Host: 127.0.0.1:$port\r\n'
        '${headers.entries.map((e) => '${e.key}: ${e.value}\r\n').join()}'
        'Content-Length: ${utf8.encode(payload).length}\r\n'
        '\r\n'
        '$payload',
      );
      final text = await utf8.decoder
          .bind(socket)
          .join()
          .timeout(const Duration(seconds: 10));
      final status = int.parse(text.split(' ')[1]);
      final sep = text.indexOf('\r\n\r\n');
      return (status, sep >= 0 ? text.substring(sep + 4) : text);
    } finally {
      socket.destroy();
    }
  }

  test('B-N2: cross-origin GET /sse is rejected, no session created', () async {
    final before = server.sseSessionCount;
    final (status, body) = await raw(
      'GET',
      '/sse',
      headers: {'Origin': 'https://evil.example'},
    );
    expect(status, HttpStatus.forbidden);
    expect(body, contains('origin_not_allowed'));
    expect(server.sseSessionCount, before);
  });

  test('B-N2: cross-origin Referer-only GET /sse is rejected', () async {
    final (status, _) = await raw(
      'GET',
      '/sse',
      headers: {'Referer': 'https://evil.example/page'},
    );
    expect(status, HttpStatus.forbidden);
  });

  test('B-N5: empty Host is rejected (raw HTTP/1.0 request)', () async {
    final socket = await Socket.connect('127.0.0.1', port);
    socket.write('GET /health HTTP/1.0\r\n\r\n');
    final response = await socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 5));
    await socket.close();
    expect(response, contains('403'));
    expect(response, contains('host_not_allowed'));
  });

  test('B-N5: normal Host still passes', () async {
    final (status, body) = await raw('GET', '/health');
    expect(status, HttpStatus.ok);
    expect(body, contains('"ok":true'));
  });

  test('B-N4: OPTIONS preflights do not consume the rate budget', () async {
    // Far more preflights than would be sensible; all must answer 204
    // and a following real request must not be rate_limited by them.
    for (var i = 0; i < 20; i++) {
      final (status, _) = await raw('OPTIONS', '/mcp');
      expect(status, HttpStatus.noContent);
    }
    final (status, _) = await raw('GET', '/health');
    expect(status, HttpStatus.ok);
  });

  test('B-N6: internal_error detail is auth-gated and redacted (static)', () {
    final source = File(
      'lib/core/services/mcp_server/mcp_http_server.dart',
    ).readAsStringSync();
    expect(source, contains('LogRedactor.redactText(error.toString())'));
    expect(source, isNot(contains("'detail': error.toString()")));
  });

  test('B-N4: tracked client sessions are capped', () async {
    for (var i = 0; i < McpHttpServer.maxTrackedClientSessions + 10; i++) {
      await raw(
        'POST',
        '/mcp',
        headers: {
          'Content-Type': 'application/json',
          'Mcp-Session-Id': 'stage9-cap-$i',
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': i,
          'method': 'tools/list',
          'params': <String, dynamic>{},
        }),
      );
    }
    expect(
      server.activeClientCount,
      lessThanOrEqualTo(
        McpHttpServer.maxTrackedClientSessions + server.sseSessionCount,
      ),
    );
  });
}
