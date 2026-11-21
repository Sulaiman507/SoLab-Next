import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/assistant/utils/assistant_edit_tab_layout.dart';

/// 第 70 项守卫测试：助手编辑页必须提供「世界书」「指令注入」两个**按助手**
/// 作用域的配置入口。这两项的存储与运行时早已按 assistantId 分桶，缺的是
/// 用户可发现的入口，所以用源码守卫锁住注册点与作用域参数。
void main() {
  group('assistant per-config tabs', () {
    test('world book and instruction tabs join the default layout', () {
      expect(defaultAssistantEditTabIds, contains('worldBook'));
      expect(defaultAssistantEditTabIds, contains('instruction'));
      expect(
        defaultAssistantEditTabIds.indexOf('worldBook'),
        greaterThan(defaultAssistantEditTabIds.indexOf('prompts')),
      );
      expect(
        defaultAssistantEditTabIds.indexOf('instruction'),
        greaterThan(defaultAssistantEditTabIds.indexOf('worldBook')),
      );
    });

    test('assistant edit page mounts the two assistant-scoped tabs', () {
      final source = File(
        'lib/features/assistant/pages/assistant_settings_edit_page.dart',
      ).readAsStringSync();
      expect(source, contains('id: assistantEditTabWorldBook'));
      expect(source, contains('id: assistantEditTabInstruction'));
      expect(
        source,
        contains('AssistantSettingsEditWorldBookTab(assistantId: assistantId)'),
      );
      expect(
        source,
        contains(
          'AssistantSettingsEditInstructionTab(assistantId: assistantId)',
        ),
      );
    });

    test(
      'tab bodies toggle the assistant bucket, never the current assistant',
      () {
        final source = File(
          'lib/features/assistant/pages/assistant_prompt_context_tabs.dart',
        ).readAsStringSync();
        expect(source, contains('toggleActiveBookId('));
        expect(source, contains('toggleActiveId('));
        expect(source, contains('assistantId: assistantId'));
        expect(source, isNot(contains('currentAssistant')));
      },
    );
  });
}
