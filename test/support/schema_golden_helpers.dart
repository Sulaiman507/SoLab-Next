import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

/// Shared helpers for the tool-schema golden snapshots (Stage 8 MJ-4/MJ-5,
/// MN-1). Previously each of the three schema files carried its own copy of
/// the timezone normalization and canonicalization, and the MCP ones opened
/// a real socket with no timeout — a hung connect/read hung the whole shard
/// until the step timeout.

final RegExp _timezoneHintPattern = RegExp(
  r"The device timezone is '[^']*' \(UTC offset [+-]\d{2}:\d{2}\)",
);

/// Schema descriptions embed the local timezone hint
/// (`_deviceTimezoneHint`), so the hash would differ per machine/timezone.
/// Normalize the hint to a fixed placeholder before hashing: real schema
/// changes still change the hash, the timezone no longer does.
///
/// MJ-5: this used to be a bare `replaceAll` — if the hint's wording ever
/// changed, normalization silently stopped matching and the golden hash
/// became machine-dependent again with no signal. Fail loudly instead:
/// both schema faces are known to carry the hint (3 occurrences each), so
/// zero matches means the format drifted and this pattern must be updated.
String normalizeTimezoneHint(String json) {
  final matches = _timezoneHintPattern.allMatches(json).length;
  if (matches == 0) {
    throw StateError(
      'normalizeTimezoneHint: no timezone hint matched. The '
      '_deviceTimezoneHint wording probably changed; update '
      '_timezoneHintPattern in test/support/schema_golden_helpers.dart '
      'instead of letting the golden hash become machine-dependent.',
    );
  }
  return json.replaceAll(
    _timezoneHintPattern,
    "The device timezone is '<TZ>' (UTC offset <OFF>)",
  );
}

/// Recursively sorts map keys so hash input is order-independent.
dynamic canonicalSchemaValue(dynamic value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, dynamic>{
      for (final key in keys) key: canonicalSchemaValue(value[key]),
    };
  }
  if (value is Iterable) {
    return value.map(canonicalSchemaValue).toList(growable: false);
  }
  return value;
}

/// The golden hash of a schema payload: canonical JSON, timezone hint
/// normalized, SHA-256 hex.
String schemaGoldenHash(dynamic payload) => sha256
    .convert(
      utf8.encode(
        normalizeTimezoneHint(jsonEncode(canonicalSchemaValue(payload))),
      ),
    )
    .toString();

/// Starts the MCP HTTP server on a free loopback port and returns the port.
///
/// MJ-4: the probe-bind/close/start sequence races anything else grabbing
/// the port in between; retry with a fresh port a bounded number of times,
/// and bound every wait so a stuck start fails fast instead of hanging.
Future<int> startMcpServerOnFreePort({int attempts = 5}) async {
  final server = McpHttpServer.instance;
  Object? lastError;
  for (var attempt = 0; attempt < attempts; attempt++) {
    try {
      final probe = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      ).timeout(const Duration(seconds: 5));
      final port = probe.port;
      await probe.close();
      server.configure(port: port, token: '');
      final started = await server.start().timeout(const Duration(seconds: 15));
      if (started) return port;
      lastError = StateError('McpHttpServer.start() returned false');
      await server.stop().timeout(const Duration(seconds: 5));
    } catch (error) {
      lastError = error;
      try {
        await server.stop().timeout(const Duration(seconds: 5));
      } catch (_) {
        // Best effort: the next attempt reconfigures the port anyway.
      }
    }
  }
  throw StateError(
    'Could not start MCP server on a free port after $attempts attempts: '
    '$lastError',
  );
}

/// Calls `tools/list` over a raw socket with explicit connect/read timeouts
/// (MJ-4: previously neither had one, so a wedged server hung the shard).
Future<Map<String, dynamic>> callMcpToolsList(int port) async {
  final body = jsonEncode(<String, dynamic>{
    'jsonrpc': '2.0',
    'id': 1,
    'method': 'tools/list',
    'params': const <String, dynamic>{},
  });
  final socket = await Socket.connect(
    '127.0.0.1',
    port,
    timeout: const Duration(seconds: 10),
  );
  try {
    socket.write(
      'POST /mcp HTTP/1.0\r\n'
      'Host: 127.0.0.1:$port\r\n'
      'Content-Type: application/json\r\n'
      'Content-Length: ${utf8.encode(body).length}\r\n'
      '\r\n'
      '$body',
    );
    final raw = await utf8.decoder
        .bind(socket)
        .join()
        .timeout(const Duration(seconds: 30));
    final separator = raw.indexOf('\r\n\r\n');
    if (separator < 0) {
      throw StateError(
        'Malformed MCP response (no header separator): '
        '${raw.length > 200 ? raw.substring(0, 200) : raw}',
      );
    }
    return jsonDecode(raw.substring(separator + 4)) as Map<String, dynamic>;
  } finally {
    socket.destroy();
  }
}
