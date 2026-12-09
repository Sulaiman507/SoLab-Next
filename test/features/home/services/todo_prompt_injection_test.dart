import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/home/services/todo_prompt_injection.dart';
import 'package:solab/features/home/services/todo_store.dart';

/// 待办清单注入：清单不进上下文，模型就不知道有这能力（用户 2026-10-02）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const conversation = 'c-todo';

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('清单为空也要注入一句能力提示（让模型知道可以登记）', () async {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
      {'role': 'user', 'content': 'hi'},
    ];
    final length = await TodoPromptInjection.inject(
      messages,
      conversationId: conversation,
    );

    expect(length, greaterThan(0));
    final system = messages.first['content'] as String;
    expect(system, startsWith('SYS'));
    expect(system, contains('<task_list>'));
    expect(system, contains('todo_write'));
  });

  test('有清单时按状态逐条注入，并带上维护规则', () async {
    final store = TodoStore();
    await store.write(conversation, const <TodoItem>[
      TodoItem(text: '定位广告 SDK', status: TodoStatus.inProgress),
      TodoItem(text: '写补丁', status: TodoStatus.pending),
      TodoItem(text: '签名验证', status: TodoStatus.done),
    ]);

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
    ];
    await TodoPromptInjection.inject(
      messages,
      conversationId: conversation,
      store: store,
    );

    final system = messages.first['content'] as String;
    expect(system, contains('- [In progress] 定位广告 SDK'));
    expect(system, contains('- [Not started] 写补丁'));
    expect(system, contains('- [Done] 签名验证'));
    expect(system, contains('whole-list replacement'));
  });

  test('没有会话 id 时不注入；没有 system 消息时自建一条', () async {
    final messages = <Map<String, dynamic>>[
      {'role': 'user', 'content': 'hi'},
    ];
    expect(
      await TodoPromptInjection.inject(messages, conversationId: '  '),
      0,
    );
    expect(messages.length, 1);

    await TodoPromptInjection.inject(
      messages,
      conversationId: conversation,
    );
    expect(messages.first['role'], 'system');
    expect(messages.first['content'], contains('<task_list>'));
    expect(messages[1]['content'], 'hi');
  });

  test('清单按会话隔离', () async {
    final store = TodoStore();
    await store.write('c-a', const <TodoItem>[
      TodoItem(text: 'A 的任务', status: TodoStatus.pending),
    ]);

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'SYS'},
    ];
    await TodoPromptInjection.inject(
      messages,
      conversationId: 'c-b',
      store: store,
    );
    expect(messages.first['content'], isNot(contains('A 的任务')));
    expect(messages.first['content'], contains('The task list for the current session is empty'));
  });
}
