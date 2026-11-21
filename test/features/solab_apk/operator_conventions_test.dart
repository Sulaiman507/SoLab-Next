import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';
import 'package:solab/features/solab_apk/assistant/operator_conventions.dart';

Assistant _assistant({
  required String id,
  required bool conventions,
}) => Assistant(
  id: id,
  name: 'probe',
  operatorConventionsEnabled: conventions,
);

void main() {
  group('作业约定注入判据（只有内置逆向助手 + 开关）', () {
    test('内置逆向助手 + 开关开 = 注入', () {
      final block = OperatorConventions.blockFor(
        _assistant(id: BuiltinApkMod.assistantId, conventions: true),
      );
      expect(block, isNotNull);
      expect(block, contains('Operator conventions'));
      // 关键边界句必须在：越界时工具层硬闸优先。
      expect(block, contains('the boundary wins'));
    });

    test('内置逆向助手 + 开关关 = 不注入', () {
      expect(
        OperatorConventions.blockFor(
          _assistant(id: BuiltinApkMod.assistantId, conventions: false),
        ),
        isNull,
      );
    });

    test('别的助手即便误置开关也不注入（不串提示词）', () {
      expect(
        OperatorConventions.blockFor(
          _assistant(id: 'user-assistant-1', conventions: true),
        ),
        isNull,
      );
      expect(OperatorConventions.blockFor(null), isNull);
    });

    test('内置助手模板默认打开该开关（v105）', () {
      expect(BuiltinApkMod.definition().operatorConventionsEnabled, isTrue);
      expect(BuiltinApkMod.version, greaterThanOrEqualTo(105));
    });
  });
}
