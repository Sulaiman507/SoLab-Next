import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

/// A4（2026-09-19 审核）：参数预校验过去只在 MCP 面接（mcp_http_server），
/// Agent 面（应用内直分发）没接——DEF-02 那类 `as num?` 未捕获异常在端内
/// 链路仍可复现，两面两套口径。这里锁住「两面同一份 schema + 同一守卫」。
void main() {
  Assistant assistant() => Assistant(
    id: 'guard-agent-face',
    name: 'Guard Agent Face',
    localToolIds: const <String>['file', 'value_calc', 'dex_search'],
  );

  test('Agent 面类型错 → 结构化错误而非工具异常', () async {
    final output = await LocalToolsService.tryHandleToolCall(
      'file',
      <String, dynamic>{'action': 'list', 'limit': 'not_a_number'},
      assistant(),
    );
    expect(output, isNotNull);
    final envelope = jsonDecode(output!) as Map<String, dynamic>;
    expect(envelope['ok'], isFalse);
    final error = envelope['error'] as Map<String, dynamic>;
    expect(error['code'], 'invalid_argument_type');
    expect(error['parameter'], 'limit');
    expect(error['expected'], 'integer');
    expect(error['recoverable'], isTrue);
    expect(error['retrySameArguments'], isFalse);
    expect((envelope['nextActions'] as List).isNotEmpty, isTrue);
  });

  test('Agent 面枚举越界 → 带 allowedValues', () async {
    final output = await LocalToolsService.tryHandleToolCall(
      'file',
      <String, dynamic>{'action': '__bogus__'},
      assistant(),
    );
    final envelope = jsonDecode(output!) as Map<String, dynamic>;
    final error = envelope['error'] as Map<String, dynamic>;
    expect(error['code'], 'invalid_argument_value');
    expect(error['allowedValues'], contains('list'));
  });

  test('Agent 面参数别名：apkPath 传给声明 path 的工具不再算缺参', () async {
    // 只锁守卫行为：单测环境没有平台通道，业务层会抛 MissingPluginException
    // ——那恰好说明守卫已放行（没被 missing_argument 打死）。真机链路由
    // tools/retest/verify_contracts.py 覆盖。
    String? code;
    try {
      final output = await LocalToolsService.tryHandleToolCall(
        'dex_search',
        <String, dynamic>{
          'apkPath': '/storage/emulated/0/Ai/x.apk',
          'keywords': <String>['a'],
        },
        assistant(),
      );
      if (output != null) {
        code = ((jsonDecode(output) as Map)['error'] as Map?)?['code'] as String?;
      }
    } catch (_) {
      code = null; // 已进入业务层 = 守卫放行
    }
    expect(code, isNot('missing_argument'));
  });
}
