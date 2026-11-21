import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

import '../../../support/business_test_harness.dart';

/// 报告 2-15 守护：`calculate` 必须认十六/二进制字面量（逆向场景里偏移、掩码、
/// 长度几乎都是十六进制），位运算则结构化指向 `value_calc`——不再回一个含糊的
/// parse_error 让人反复试。
///
/// 断言分两种：正常结果查字段（形状稳定）；错误包只看**原文**，因为分发咽喉会
/// 把扁平 `{'error': ...}` 归一成结构化错误包，测试不该绑死形状。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BusinessTestHarness harness;

  setUp(() async {
    harness = await BusinessTestHarness.create();
  });

  tearDown(() async {
    await harness.close();
  });

  Future<String> calcRaw(String expression) async {
    const assistant = Assistant(
      id: 'calc-test',
      name: 'calc-test',
      localToolIds: <String>[LocalToolNames.calculate],
    );
    final raw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.calculate,
      <String, dynamic>{'expression': expression},
      assistant,
      analyzerContextKey: 'app',
    );
    expect(raw, isNotNull);
    return raw!;
  }

  Future<Map<String, dynamic>> calc(String expression) async =>
      jsonDecode(await calcRaw(expression)) as Map<String, dynamic>;

  test('十六进制字面量：0x10 + 1 = 17，并回报替换过程', () async {
    final json = await calc('0x10 + 1');
    expect(json['error'], isNull, reason: json.toString());
    expect(json['result'], '17');
    expect(json['originalExpression'], '0x10 + 1');
    final literals = (json['radixLiterals'] as List).cast<Map>();
    expect(literals.single['literal'], '0x10');
    expect(literals.single['decimal'], '16');
  });

  test('二/八进制：0b1010 * 2 = 20，0o17 = 15', () async {
    expect((await calc('0b1010 * 2'))['result'], '20');
    expect((await calc('0o17'))['result'], '15');
  });

  test('掩码常见写法：0xFF & 0x0F 不再报 parse_error，而是指向 value_calc', () async {
    final raw = await calcRaw('0xFF & 0x0F');
    expect(raw, contains('unsupported_operator'));
    expect(raw, contains('value_calc'));
    expect(raw, contains('bitwise'));
    expect(raw, isNot(contains('parse_error')));
  });

  test('移位/取反同样指向 value_calc', () async {
    for (final expression in const <String>['1 << 4', '0x80 >> 2', '~0x0F']) {
      final raw = await calcRaw(expression);
      expect(raw, contains('unsupported_operator'), reason: expression);
      expect(raw, contains('value_calc'), reason: expression);
    }
  });

  test('普通算式行为不变（不回归）', () async {
    final json = await calc('(15 + 3) * 2');
    expect(json['result'], '36');
    expect(json['radixLiterals'], isNull);
    expect(json['originalExpression'], isNull);
  });

  test('缺/空表达式：由参数守卫结构化拒绝（比进处理器更早）', () async {
    // 空白串会在参数守卫处被判成 missing_argument，根本到不了 handler——这是更早、
    // 更清楚的拒绝，别把它当回归。
    expect(await calcRaw('   '), contains('missing_argument'));
    expect(await calcRaw('   '), contains('expression'));
  });
}
