import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/network/dio_http_client.dart';
import 'package:solab/core/services/network/provider_http_client.dart';

/// Minimal adapter that hands the client a caller-driven body stream.
/// Mirrors the fake-adapter pattern in dio_http_client_backpressure_test.dart.
/// Used here because a local HttpServer coalesces small chunked writes
/// until the response closes in this environment, so it cannot produce a
/// genuinely trickling stream; a StreamController delivers per chunk.
class _DrivenAdapter implements HttpClientAdapter {
  _DrivenAdapter(this.stream);

  final Stream<Uint8List> stream;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody(stream, 200);
  }

  @override
  void close({bool force = false}) {}
}

ProviderConfig _config() => ProviderConfig(
  id: 'test',
  enabled: true,
  name: 'test',
  apiKey: 'test-key',
  baseUrl: 'https://example.invalid',
);

void main() {
  test('default provider timeout is a bounded 120s stall timeout', () {
    expect(kProviderHttpTimeout, const Duration(seconds: 120));
  });

  test('a stalled model stream errors with receiveTimeout', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.text;
      response.write('data: {"choices":[]}\n\n');
      await response.flush();
      // Never write again and never close: a dead upstream stream.
    });

    final client = providerHttpClient(
      _config(),
      timeout: const Duration(milliseconds: 400),
    );
    addTearDown(client.close);
    final streamed = await client.send(
      http.Request(
        'GET',
        Uri.parse('http://127.0.0.1:${server.port}/v1/chat/completions'),
      ),
    );
    expect(streamed.statusCode, 200);
    await expectLater(
      streamed.stream.toList().timeout(const Duration(seconds: 10)),
      throwsA(
        isA<DioException>().having(
          (error) => error.type,
          'type',
          DioExceptionType.receiveTimeout,
        ),
      ),
    );
  });

  // The stall-vs-total property lives in DioHttpClient.send (the
  // Stream.timeout there), so this test drives it directly with a
  // caller-controlled body stream; the other tests in this file prove
  // providerHttpClient wires the timeout through.
  test('continuous chunks keep a long stream alive past the timeout', () async {
    final source = StreamController<Uint8List>();
    addTearDown(source.close);
    final client = DioHttpClient(
      timeout: const Duration(milliseconds: 600),
      adapter: _DrivenAdapter(source.stream),
      logRequests: false,
    );
    addTearDown(client.close);
    final streamed = await client.send(
      http.Request('GET', Uri.parse('https://test.invalid/stream')),
    );
    // Ten chunks 100ms apart: ~900ms of total streaming against a 600ms
    // timeout. No single gap exceeds the timeout, so the stream must
    // complete — the timeout measures inactivity, not total time.
    final feeding = () async {
      for (var i = 0; i < 10; i++) {
        source.add(Uint8List.fromList(utf8.encode('data: chunk$i\n\n')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await source.close();
    }();
    final body = await streamed.stream
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 10));
    await feeding;
    expect(body, contains('chunk9'));
  });

  test('a server that never sends headers fails with a timeout error', () async {
    final sockets = <Socket>[];
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      for (final socket in sockets) {
        socket.destroy();
      }
      await server.close();
    });
    // Accept the connection but never reply: time-to-first-byte stall.
    server.listen(sockets.add);

    final client = providerHttpClient(
      _config(),
      timeout: const Duration(milliseconds: 400),
    );
    addTearDown(client.close);
    await expectLater(
      client
          .send(
            http.Request('GET', Uri.parse('http://127.0.0.1:${server.port}/')),
          )
          .timeout(const Duration(seconds: 10)),
      throwsA(
        isA<http.ClientException>().having(
          (error) => error.message,
          'message',
          contains('receiveTimeout'),
        ),
      ),
    );
  });
}
