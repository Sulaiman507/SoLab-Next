import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

// Audit MCP C2: sensitive device/calendar/install tools were callable over
// LAN MCP with no approval because _fullToolAssistant grants every exposed
// tool and the in-app approval dispatcher is not on the MCP path. They must
// be denied by default at the _callTool throat (still listed), opt-in per
// category, and phone_control must never run over MCP.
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

  tearDown(() {
    McpHttpServer.sensitiveCategoryAllowedResolver = null;
  });

  Future<Map<String, dynamic>> callTool(
    String name, [
    Map<String, dynamic> arguments = const <String, dynamic>{},
  ]) => _call(port, 'tools/call', <String, dynamic>{
    'name': name,
    'arguments': arguments,
  });

  String codeOf(Map<String, dynamic> response) {
    final body = jsonDecode(_toolText(response)) as Map<String, dynamic>;
    final raw = body['code'] ?? (body['error'] as Map?)?['code'];
    return raw?.toString() ?? '';
  }

  group('category mapping (single source in LocalToolNames)', () {
    test('device tools map to the device category', () {
      for (final name in <String>[
        LocalToolNames.clipboard,
        LocalToolNames.currentLocation,
        LocalToolNames.screenTime,
        LocalToolNames.healthSummary,
      ]) {
        expect(
          LocalToolNames.mcpSensitiveCategoryFor(name, const {}),
          McpSensitiveCategory.device,
          reason: name,
        );
      }
    });

    test('calendar/reminder writes map to the calendar category', () {
      for (final name in LocalToolNames.requiresUserApproval) {
        expect(
          LocalToolNames.mcpSensitiveCategoryFor(name, const {}),
          McpSensitiveCategory.calendar,
          reason: name,
        );
      }
    });

    test('phone_control is never allowed on MCP', () {
      expect(
        LocalToolNames.mcpSensitiveCategoryFor(
          LocalToolNames.phoneControl,
          const {},
        ),
        McpSensitiveCategory.never,
      );
    });

    test('run_task_command is gated only when install is true', () {
      expect(
        LocalToolNames.mcpSensitiveCategoryFor(
          LocalToolNames.runTaskCommand,
          const {'command': 'VERIFY_ARTIFACT', 'install': true},
        ),
        McpSensitiveCategory.apkInstall,
      );
      expect(
        LocalToolNames.mcpSensitiveCategoryFor(
          LocalToolNames.runTaskCommand,
          const {'command': 'VERIFY_ARTIFACT', 'install': false},
        ),
        isNull,
      );
      expect(
        LocalToolNames.mcpSensitiveCategoryFor(
          LocalToolNames.runTaskCommand,
          const {'command': 'VERIFY_ARTIFACT'},
        ),
        isNull,
      );
      // The handler only installs on the boolean true; a string must not
      // be treated as an install request (nor sneak one through).
      expect(
        LocalToolNames.mcpSensitiveCategoryFor(
          LocalToolNames.runTaskCommand,
          const {'command': 'VERIFY_ARTIFACT', 'install': 'true'},
        ),
        isNull,
      );
    });

    test('ordinary APK/compute tools are not sensitive', () {
      for (final name in <String>[
        LocalToolNames.calculate,
        LocalToolNames.dexSearch,
        LocalToolNames.apkArchive,
        LocalToolNames.file,
      ]) {
        expect(
          LocalToolNames.mcpSensitiveCategoryFor(name, const {}),
          isNull,
          reason: name,
        );
      }
    });
  });

  test('sensitive tools stay listed but are denied by default', () async {
    final list = await _call(port, 'tools/list', const <String, dynamic>{});
    final tools =
        (list['result'] as Map<String, dynamic>)['tools'] as List<dynamic>;
    final names = tools
        .map((tool) => (tool as Map<String, dynamic>)['name'] as String)
        .toSet();
    expect(names, contains(LocalToolNames.clipboard));
    expect(names, contains(LocalToolNames.calendarCreate));
    expect(names, contains(LocalToolNames.runTaskCommand));
    expect(McpHttpServer.exposedToolIds, contains(LocalToolNames.phoneControl));

    // No resolver injected: fail-closed.
    for (final name in <String>[
      LocalToolNames.clipboard,
      LocalToolNames.currentLocation,
      LocalToolNames.screenTime,
      LocalToolNames.healthSummary,
      LocalToolNames.calendarCreate,
      LocalToolNames.remindersCreate,
      LocalToolNames.remindersComplete,
    ]) {
      final denied = await callTool(name);
      expect(denied['result']?['isError'], isTrue, reason: name);
      expect(codeOf(denied), 'mcp_sensitive_tool_disabled', reason: name);
      expect(_toolText(denied), contains('Settings'), reason: name);
    }

    final phone = await callTool(LocalToolNames.phoneControl);
    expect(phone['result']?['isError'], isTrue);
    expect(codeOf(phone), 'mcp_phone_control_forbidden');
  });

  test('opt-in is per category and never unlocks phone_control', () async {
    McpHttpServer.sensitiveCategoryAllowedResolver = (category) =>
        category == McpSensitiveCategory.device;

    final clipboard = await callTool(LocalToolNames.clipboard, const {
      'action': 'read',
    });
    expect(codeOf(clipboard), isNot('mcp_sensitive_tool_disabled'));

    final calendar = await callTool(LocalToolNames.calendarCreate);
    expect(codeOf(calendar), 'mcp_sensitive_tool_disabled');

    // Even a resolver that allows everything cannot unlock phone_control.
    McpHttpServer.sensitiveCategoryAllowedResolver = (_) => true;
    final phone = await callTool(LocalToolNames.phoneControl);
    expect(codeOf(phone), 'mcp_phone_control_forbidden');
    final calendarAllowed = await callTool(LocalToolNames.calendarCreate);
    expect(codeOf(calendarAllowed), isNot('mcp_sensitive_tool_disabled'));
  });

  test('run_task_command install=true needs the install opt-in', () async {
    final denied = await callTool(LocalToolNames.runTaskCommand, const {
      'command': 'VERIFY_ARTIFACT',
      'apkPath': '/nonexistent/gate-probe.apk',
      'install': true,
    });
    expect(codeOf(denied), 'mcp_sensitive_tool_disabled');

    // Without install the same command is ordinary APK workflow.
    final plain = await callTool(LocalToolNames.runTaskCommand, const {
      'command': 'VERIFY_ARTIFACT',
      'apkPath': '/nonexistent/gate-probe.apk',
    });
    expect(codeOf(plain), isNot('mcp_sensitive_tool_disabled'));

    McpHttpServer.sensitiveCategoryAllowedResolver = (category) =>
        category == McpSensitiveCategory.apkInstall;
    final allowed = await callTool(LocalToolNames.runTaskCommand, const {
      'command': 'VERIFY_ARTIFACT',
      'apkPath': '/nonexistent/gate-probe.apk',
      'install': true,
    });
    expect(codeOf(allowed), isNot('mcp_sensitive_tool_disabled'));
  });

  test('tool_batch cannot smuggle a sensitive tool past the gate', () async {
    final batch = await callTool(LocalToolNames.toolBatch, const {
      'calls': [
        {'tool': 'clipboard_tool', 'args': <String, dynamic>{}},
        {'tool': 'phone_control', 'args': <String, dynamic>{}},
      ],
    });
    final text = _toolText(batch);
    expect(text, contains('mcp_sensitive_tool_disabled'));
    expect(text, contains('mcp_phone_control_forbidden'));
  });

  test('ordinary tools are unaffected', () async {
    final calc = await callTool(LocalToolNames.calculate, const {
      'expression': '1+1',
    });
    expect(codeOf(calc), isNot('mcp_sensitive_tool_disabled'));
    expect(_toolText(calc), contains('2'));
  });
}

Future<Map<String, dynamic>> _call(
  int port,
  String method,
  Map<String, dynamic> params,
) async {
  final body = jsonEncode(<String, dynamic>{
    'jsonrpc': '2.0',
    'id': 1,
    'method': method,
    'params': params,
  });
  final socket = await Socket.connect('127.0.0.1', port);
  try {
    socket.write(
      'POST /mcp HTTP/1.0\r\n'
      'Host: 127.0.0.1:$port\r\n'
      'Content-Type: application/json\r\n'
      'Content-Length: ${utf8.encode(body).length}\r\n'
      '\r\n'
      '$body',
    );
    final raw = await utf8.decoder.bind(socket).join();
    final separator = raw.indexOf('\r\n\r\n');
    final payload = raw.substring(separator + 4);
    if (payload.trim().isEmpty) return <String, dynamic>{};
    return jsonDecode(payload) as Map<String, dynamic>;
  } finally {
    socket.destroy();
  }
}

String _toolText(Map<String, dynamic> response) {
  final result = response['result'] as Map<String, dynamic>;
  final content = result['content'] as List<dynamic>;
  return (content.single as Map<String, dynamic>)['text'] as String;
}
