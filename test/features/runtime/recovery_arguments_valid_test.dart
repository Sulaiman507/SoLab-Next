import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/mcp_server/tool_argument_guard.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/runtime/recovery.dart';

/// 第 64 项：恢复建议里「可直接重发」的参数必须真的能过参数守卫。
///
/// 病根：`RecoveryEngine._targetLookupArguments` 只给了 `keywords`/`limit`，
/// 而 `dex_search` 的发布契约里 `path` 是必填（`local_tool_schemas.dart:1661`
/// `'required': ['path']`）。参数守卫在**两面共用咽喉**处分发前校验
/// （`local_tools_service.dart:549` → `:461`），所以模型照抄这份参数会直接
/// 吃到 `missing_argument` —— 「照抄可重发」的承诺是假的，还多烧一轮预算。
void main() {
  Assistant assistant() => Assistant(
    id: 'recovery-arguments-face',
    name: 'Recovery Arguments Face',
    localToolIds: const <String>[
      'dex_search',
      'dex_xref',
      'class_outline',
      'file',
    ],
  );

  Map<String, dynamic> dexSearchSchema() {
    final defs = LocalToolsService.buildToolDefinitions(
      assistant: assistant(),
      supportsTools: true,
    );
    for (final def in defs) {
      final fn = def['function'];
      if (fn is Map && fn['name'] == 'dex_search') {
        return (fn['parameters'] as Map).cast<String, dynamic>();
      }
    }
    fail('dex_search schema not built');
  }

  Map<String, Map<String, dynamic>> targetMissingArguments(
    Map<String, dynamic> args,
  ) => RecoveryEngine.plan(
    FailurePattern.targetMissing,
    tool: 'dex_xref',
    args: args,
  ).arguments;

  test('建议参数带原调用的 path：守卫必须放行（照抄可重发）', () {
    final args = targetMissingArguments(<String, dynamic>{
      'path': '/storage/emulated/0/Ai/app.apk',
      'className': 'Lcom/foo/Bar;',
    });
    final suggestion = args['dex_search'];
    expect(suggestion, isNotNull, reason: 'targetMissing 必须给出可照抄的参数');
    expect(suggestion!['path'], '/storage/emulated/0/Ai/app.apk');
    expect(suggestion['keywords'], <String>['com/foo/Bar']);
    final fault = ToolArgumentGuard.check(
      dexSearchSchema(),
      suggestion.map((k, v) => MapEntry(k, v)),
    );
    expect(
      fault,
      isNull,
      reason: '建议参数过不了守卫：${fault == null ? '' : '${fault.code}/${fault.parameter}'}',
    );
  });

  test('写工具用 apkPath 别名时也要带上路径', () {
    final args = targetMissingArguments(<String, dynamic>{
      'apkPath': '/storage/emulated/0/Ai/other.apk',
      'className': 'Lcom/foo/Baz;',
    });
    expect(args['dex_search']?['path'], '/storage/emulated/0/Ai/other.apk');
    expect(
      ToolArgumentGuard.check(
        dexSearchSchema(),
        (args['dex_search']!).map((k, v) => MapEntry(k, v)),
      ),
      isNull,
    );
  });

  test('拿不到路径时不发半成品参数（若发了就必须能过守卫）', () {
    final args = targetMissingArguments(<String, dynamic>{
      'className': 'Lcom/foo/Bar;',
    });
    final suggestion = args['dex_search'];
    if (suggestion == null) return; // 宁缺毋滥：不发必然被守卫打死的参数
    expect(
      ToolArgumentGuard.check(
        dexSearchSchema(),
        suggestion.map((k, v) => MapEntry(k, v)),
      ),
      isNull,
      reason: '发了参数就必须是可直接重发的；否则只给动作名',
    );
  });

  test('真实咽喉：照抄建议参数不得回落成 missing_argument', () async {
    final suggestion = targetMissingArguments(<String, dynamic>{
      'path': '/storage/emulated/0/Ai/app.apk',
      'className': 'Lcom/foo/Bar;',
    })['dex_search'];
    expect(suggestion, isNotNull);
    String? code;
    try {
      final output = await LocalToolsService.tryHandleToolCall(
        'dex_search',
        suggestion!.map((k, v) => MapEntry(k, v)),
        assistant(),
      );
      if (output != null) {
        code = ((jsonDecode(output) as Map)['error'] as Map?)?['code'] as String?;
      }
    } catch (_) {
      code = null; // 已进入业务层（单测无平台通道 = 守卫放行）
    }
    expect(code, isNot('missing_argument'));
  });
}
