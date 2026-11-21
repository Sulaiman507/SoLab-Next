import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/instruction_injection.dart';
import 'package:solab/features/home/services/instruction_injection_placement.dart';

/// 指令注入位置：模型 JSON 兼容 + 四种落点各就各位。
void main() {
  InstructionInjection item(
    String id,
    InstructionInjectionPosition position, {
    String? prompt,
  }) => InstructionInjection(
    id: id,
    title: id,
    prompt: prompt ?? 'PROMPT-$id',
    position: position,
  );

  test('position 参与 JSON 往返，缺失/未知时回落到 afterSystem', () {
    const original = InstructionInjection(
      id: 'a',
      title: 'A',
      prompt: 'p',
      group: 'g',
      position: InstructionInjectionPosition.beforeLatestUser,
    );
    final restored = InstructionInjection.fromJson(original.toJson());
    expect(restored.position, InstructionInjectionPosition.beforeLatestUser);
    expect(restored.copyWith(title: 'B').position,
        InstructionInjectionPosition.beforeLatestUser);

    // 旧数据（没有 position 字段）保持既有行为。
    expect(
      InstructionInjection.fromJson({
        'id': 'old',
        'title': 'old',
        'prompt': 'p',
      }).position,
      InstructionInjectionPosition.afterSystem,
    );
    expect(
      InstructionInjection.fromJson({
        'id': 'x',
        'position': 'not-a-position',
      }).position,
      InstructionInjectionPosition.afterSystem,
    );
  });

  test('系统提示词后（默认）追加到已有 system 文本末尾', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'hi'},
    ];
    final counts = InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.afterSystem),
    ]);
    expect(counts[InstructionInjectionPosition.afterSystem], 1);
    expect(messages.first['content'], 'SYS\n\nPROMPT-a');
    expect(messages.length, 2, reason: '不应新增消息');
  });

  test('系统提示词前拼到 system 文本最前面', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'hi'},
    ];
    InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.beforeSystem),
    ]);
    expect(messages.first['content'], 'PROMPT-a\n\nSYS');
  });

  test('对话开头插到 system 之后的第一条（不新增 system）', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'u1'},
      {'role': 'assistant', 'content': 'a1'},
      {'role': 'user', 'content': 'u2'},
    ];
    InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.conversationStart),
    ]);
    expect(messages.length, 5);
    expect(messages[0]['role'], 'system');
    expect(messages[1]['role'], 'user');
    expect(messages[1]['content'], 'PROMPT-a');
    expect(messages[2]['content'], 'u1');
  });

  test('最新消息前插到最后一条 user 之前', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'u1'},
      {'role': 'assistant', 'content': 'a1'},
      {'role': 'user', 'content': 'u2'},
    ];
    InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.beforeLatestUser),
    ]);
    expect(messages.length, 5);
    expect(messages[3]['content'], 'PROMPT-a');
    expect(messages[4]['content'], 'u2');
  });

  test('多个位置混用：各就各位且同位置按顺序合并', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'u1'},
    ];
    final counts = InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.beforeSystem),
      item('b', InstructionInjectionPosition.afterSystem),
      item('c', InstructionInjectionPosition.conversationStart),
      item('d', InstructionInjectionPosition.beforeLatestUser),
      item('e', InstructionInjectionPosition.beforeLatestUser),
    ]);

    expect(messages.first['content'], 'PROMPT-a\n\nSYS\n\nPROMPT-b');
    expect(
      counts[InstructionInjectionPosition.beforeLatestUser],
      1,
      reason: '同一位置的多个条目合并成一条消息',
    );
    // 顺序：system、对话开头、最新消息前（合并 c/d/e 各占其位）。
    expect(messages[1]['content'], 'PROMPT-c');
    expect(messages[2]['content'], 'PROMPT-d\n\nPROMPT-e');
    expect(messages[3]['content'], 'u1');
  });

  test('没有 system 消息时，系统类注入自己创建一条 system', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'user', 'content': 'u1'},
    ];
    InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.beforeSystem),
      item('b', InstructionInjectionPosition.afterSystem),
    ]);
    expect(messages.first['role'], 'system');
    expect(messages.first['content'], 'PROMPT-a\n\nPROMPT-b');
    expect(messages[1]['content'], 'u1');
  });

  test('空正文的条目不落位、也不产生空消息', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
    ];
    final counts = InstructionInjectionPlacement.apply(messages, [
      item('a', InstructionInjectionPosition.conversationStart, prompt: '   '),
    ]);
    expect(counts[InstructionInjectionPosition.conversationStart], 0);
    expect(messages.length, 1);
  });
}
