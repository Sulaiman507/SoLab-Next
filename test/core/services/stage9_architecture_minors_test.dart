import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/tool_lane_policy.dart';
import 'package:solab/core/services/logging/context_log_tail_reader.dart';
import 'package:solab/core/services/logging/log_redactor.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// Stage 9 batch 2 architecture minors.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('B9: secret split across chunks is redacted whole', () {
    final redactor = StreamingBodyRedactor(flushThreshold: 64, holdBack: 32);
    final out = StringBuffer();
    out.write(redactor.add('{"apiKey": "sk-live-'));
    out.write(redactor.add('abcdef0123456789"}'));
    out.write(redactor.flush());
    expect(out.toString(), isNot(contains('sk-live-abcdef')));
    expect(out.toString(), contains('***(len='));
  });

  test('B9: camelCase query keys are redacted', () {
    final redacted = LogRedactor.redactUrl(
      'https://example.com/x?accessToken=supersecretvalue&ok=1',
    );
    expect(redacted, isNot(contains('supersecretvalue')));
  });

  test('B10: oversized and corrupt lines are skipped and counted', () async {
    final dir = await Directory.systemTemp.createTemp('stage9_tail_');
    addTearDown(() => dir.delete(recursive: true));
    String line(String id) => jsonEncode({
      'timestamp': '2026-08-13T00:00:00.000Z',
      'conversationId': id,
      'assistantName': 'A',
      'provider': 'p',
      'model': 'm',
      'totalTokens': 1,
      'messages': <Object>[],
    });
    final oversized = 'x' * (ContextLogTailReader.maxLineBytes + 10);
    final file = File('${dir.path}/log.txt');
    await file.writeAsString(
      '${line('1')}\nnot-json\n$oversized\n${line('2')}\n',
    );
    final page = await ContextLogTailReader.readPage(file: file, limit: 10);
    expect(page.snapshots.map((s) => s.conversationId), ['2', '1']);
    expect(page.skippedOversizedLines, 1);
    expect(page.skippedCorruptLines, 1);
    expect(page.hasMore, isFalse);
  });

  test('c-m9: heavy set uses real published tool names', () {
    expect(ToolLanePolicy.heavyMemoryTools, contains('class_outline'));
    expect(ToolLanePolicy.heavyMemoryTools, contains('string_scan'));
    expect(ToolLanePolicy.heavyMemoryTools, contains('apk_analyze_workspace'));
    expect(
      ToolLanePolicy.heavyMemoryTools,
      isNot(contains('dex_class_outline')),
    );
  });

  test('A-m12: explicitly injected backend is scrub-trusted', () {
    // Only the unrequested MissingPlugin fallback is non-durable; an
    // explicitly injected backend is the caller's chosen store.
    final store = ProviderSecretsStore(backend: InMemorySecretsBackend());
    expect(store.isDurable, isTrue);
  });

  group('MCP server', () {
    final server = McpHttpServer.instance;
    late int port;

    setUpAll(() async {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      port = probe.port;
      await probe.close();
      server.configure(port: port, token: 'stage9-token');
      expect(await server.start(), isTrue);
    });

    Future<String> rawGet(String path) async {
      final socket = await Socket.connect('127.0.0.1', port);
      try {
        socket.write(
          'GET $path HTTP/1.0\r\nHost: 127.0.0.1:$port\r\n'
          'Content-Length: 0\r\n\r\n',
        );
        return await utf8.decoder
            .bind(socket)
            .join()
            .timeout(const Duration(seconds: 10));
      } finally {
        socket.destroy();
      }
    }

    test('c-m4: query-token hint is per-request, not shared', () async {
      final withToken = await rawGet('/mcp?token=abc');
      expect(withToken, contains('no longer supported'));
      final without = await rawGet('/mcp');
      expect(without, contains('missing or invalid token'));
      expect(without, isNot(contains('no longer supported')));
    });

    test('c-m1: stop cancels queued tool calls unexecuted', () async {
      final gate = Completer<void>();
      var secondRan = false;
      final first = server.debugEnqueueToolCall<String>(
        'file',
        const {'action': 'write'},
        () async {
          await gate.future;
          return 'first';
        },
        isReadOnly: false,
      );
      final second = server.debugEnqueueToolCall<String>(
        'file',
        const {'action': 'write'},
        () async {
          secondRan = true;
          return 'second';
        },
        isReadOnly: false,
      );
      // Let the first occupy the write lane, second stays queued.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await server.stop();
      gate.complete();
      expect(await first, 'first');
      await expectLater(second, throwsA(isA<StateError>()));
      expect(secondRan, isFalse);
    });
  });
}
