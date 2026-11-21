import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/todo_store.dart';
import 'package:solab/features/home/services/todo_tool_handler.dart';

/// todo_write / todo_read 的专门测试（此前只有间接覆盖）。
///
/// 清单是会话级状态：整表替换、跨会话隔离、清空、坏参数报错四条口径
/// 都必须锁住 —— 端内 Agent 靠它做长任务的外部记忆，读回错了会直接
/// 影响多轮决策。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TodoToolHandler handler;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    handler = TodoToolHandler();
  });

  Future<Map<String, dynamic>> call(
    String tool,
    Map<String, dynamic> args, {
    String? conversationId,
  }) async {
    final raw = await handler.handle(
      tool,
      args,
      conversationId: conversationId,
    );
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  test('todo_write 整表替换后 todo_read 能原样读回', () async {
    final written = await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '读规格', 'status': 'done'},
        <String, String>{'text': '补功能', 'status': 'in_progress'},
        <String, String>{'text': '真机验证', 'status': 'pending'},
      ],
    }, conversationId: 'todo-roundtrip');

    expect(written['ok'], isTrue);
    expect(written['counts'], <String, int>{
      'total': 3,
      'pending': 1,
      'inProgress': 1,
      'done': 1,
    });
    expect(written['rendered'], '[x] 读规格\n[~] 补功能\n[ ] 真机验证');

    final read = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: 'todo-roundtrip',
    );
    expect(read['ok'], isTrue);
    expect(read['counts'], written['counts']);
    expect(read['rendered'], written['rendered']);
    final items = (read['todos'] as List).cast<Map>();
    expect(items.length, 3);
    expect(items.first['text'], '读规格');
    expect(items.first['status'], 'done');
  });

  test('todo_write 是整表替换：不带旧条目就等于删掉', () async {
    const scope = 'todo-replace';
    await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '旧条目一', 'status': 'pending'},
        <String, String>{'text': '旧条目二', 'status': 'pending'},
      ],
    }, conversationId: scope);

    await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '只剩这一条', 'status': 'done'},
      ],
    }, conversationId: scope);

    final read = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: scope,
    );
    expect((read['todos'] as List).length, 1);
    expect((read['todos'] as List).first['text'], '只剩这一条');
  });

  test('会话之间互不串台，清空只影响本会话', () async {
    await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '会话 A 的任务', 'status': 'pending'},
      ],
    }, conversationId: 'todo-iso-a');
    await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '会话 B 的任务', 'status': 'done'},
      ],
    }, conversationId: 'todo-iso-b');

    final readA = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: 'todo-iso-a',
    );
    final readB = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: 'todo-iso-b',
    );
    expect((readA['todos'] as List).first['text'], '会话 A 的任务');
    expect((readB['todos'] as List).first['text'], '会话 B 的任务');

    // 写空表 = 清空本会话；另一个会话不受影响。
    final cleared = await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Object>[],
    }, conversationId: 'todo-iso-a');
    expect(cleared['ok'], isTrue);
    expect(cleared['counts'], <String, int>{
      'total': 0,
      'pending': 0,
      'inProgress': 0,
      'done': 0,
    });
    expect(cleared['rendered'], '（当前没有任务）');

    final readA2 = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: 'todo-iso-a',
    );
    expect(readA2['todos'], isEmpty);
    final readB2 = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: 'todo-iso-b',
    );
    expect((readB2['todos'] as List).length, 1);
  });

  test('没有会话上下文时报 conversation_required', () async {
    final result = await call(
      LocalToolNames.todoRead,
      const <String, dynamic>{},
      conversationId: '   ',
    );
    expect(result['ok'], isFalse);
    expect(result['error'], 'conversation_required');
  });

  test('todos 不是数组时报 invalid_arguments', () async {
    final result = await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': 'not-a-list',
    }, conversationId: 'todo-bad-args');
    expect(result['ok'], isFalse);
    expect(result['error'], 'invalid_arguments');
  });

  test('todos 全是无效条目时报 invalid_arguments（不静默清空）', () async {
    final result = await call(LocalToolNames.todoWrite, <String, dynamic>{
      'todos': <Map<String, String>>[
        <String, String>{'text': '   ', 'status': 'pending'},
        <String, String>{'status': 'done'},
      ],
    }, conversationId: 'todo-bad-args');
    expect(result['ok'], isFalse);
    expect(result['error'], 'invalid_arguments');
  });

  test('未知 todo 工具报 unknown_tool', () async {
    final result = await call(
      'todo_nope',
      const <String, dynamic>{},
      conversationId: 'todo-unknown',
    );
    expect(result['ok'], isFalse);
    expect(result['error'], 'unknown_tool');
  });

  test('TodoItem.fromJson 丢空文本、未知状态归一到 pending', () {
    expect(TodoItem.fromJson('不是 map'), isNull);
    expect(TodoItem.fromJson(<String, Object?>{'text': '  '}), isNull);
    final item = TodoItem.fromJson(<String, Object?>{
      'text': '写测试',
      'status': 'something-else',
    });
    expect(item, isNotNull);
    expect(item!.text, '写测试');
    expect(item.status, TodoStatus.pending);
  });
}
