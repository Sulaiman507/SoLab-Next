import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/widgets/mode_token_text_controller.dart';

/// 输入框里的模式胶囊（用户 2026-09-28 实测反馈）：
/// - 退格键要把**整枚**胶囊拿掉，不能退化成 `/pla` 这种裸文本（"又出现可编辑状态"）；
/// - 两枚胶囊都跟随主题色（此前 goal 用了硬编码橙色）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('模式胶囊控制器', () {
    test('退格切进胶囊：整枚移除，正文留在原地', () {
      final controller = ModeTokenTextEditingController(text: '/plan 写一份计划');
      expect(controller.pendingMode, SessionMode.plan);

      // 光标在胶囊末尾按退格：模拟 Flutter 传下来的"删掉一个字符"的新值。
      controller.value = const TextEditingValue(
        text: '/pla 写一份计划',
        selection: TextSelection.collapsed(offset: 3),
      );

      expect(controller.text, '写一份计划', reason: '整枚胶囊应被移除：${controller.text}');
      expect(controller.selection.baseOffset, 0);
      expect(controller.pendingMode, isNull);
      controller.dispose();
    });

    test('退格删正文：胶囊保留，只删正文那个字符', () {
      final controller = ModeTokenTextEditingController(text: '/goal 修登录');
      controller.value = const TextEditingValue(
        text: '/goal 修登',
        selection: TextSelection.collapsed(offset: 7),
      );
      expect(controller.text, '/goal 修登');
      expect(controller.pendingMode, SessionMode.goal);
      controller.dispose();
    });

    // The separator space is part of the capsule (product decision 2026-10-03):
    // deleting it deletes into the capsule, so the whole token is removed and
    // only the body remains.
    test('删掉命令后的空格：空格已并入胶囊，整枚移除，正文保留', () {
      final controller = ModeTokenTextEditingController(text: '/plan abc');
      controller.value = const TextEditingValue(
        text: '/planabc',
        selection: TextSelection.collapsed(offset: 5),
      );
      expect(controller.text, 'abc');
      controller.dispose();
    });

    test('粘贴/整段替换：按原样写入，不被接管', () {
      final controller = ModeTokenTextEditingController(text: '/plan 旧正文');
      controller.value = const TextEditingValue(
        text: '全新的一段话',
        selection: TextSelection.collapsed(offset: 6),
      );
      expect(controller.text, '全新的一段话');
      controller.dispose();
    });

    testWidgets('两枚胶囊都用主题色（不再有硬编码橙色）', (tester) async {
      late TextSpan planSpan;
      late TextSpan goalSpan;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4)),
          ),
          home: Builder(
            builder: (context) {
              final planController = ModeTokenTextEditingController(text: '/plan x');
              final goalController = ModeTokenTextEditingController(text: '/goal x');
              planSpan = planController.buildTextSpan(
                context: context,
                style: const TextStyle(),
                withComposing: false,
              );
              goalSpan = goalController.buildTextSpan(
                context: context,
                style: const TextStyle(),
                withComposing: false,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final primary = Theme.of(tester.element(find.byType(SizedBox))).colorScheme.primary;
      for (final span in <TextSpan>[planSpan, goalSpan]) {
        final pill = (span.children!.first as WidgetSpan).child as Container;
        final decoration = pill.decoration! as BoxDecoration;
        expect(
          decoration.border!.top.color,
          primary.withValues(alpha: 0.45),
          reason: '胶囊描边必须跟随主题色',
        );
      }
      // 橙色残留（Colors.orange.shade700 = 0xFFF57C00）不得再出现。
      final goalPill = (goalSpan.children!.first as WidgetSpan).child as Container;
      final goalDecoration = goalPill.decoration! as BoxDecoration;
      expect(goalDecoration.border!.top.color, isNot(const Color(0xFFF57C00)));
    });
  });
}
