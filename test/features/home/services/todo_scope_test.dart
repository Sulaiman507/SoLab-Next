import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

/// 会话级工具（任务清单）的作用域：用户实测 `todo_read`/`todo_write` 全返回
/// `conversation_required`。这里锁住三条链路的口径。
///
/// 断言用**工具面回读**（`todo_write` → `todo_read`）而不是直接读 prefs：handler
/// 持有自己的 store 实例，直接读会踩 SharedPreferences 测试缓存，反而测偏。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 最小可用的助手：只要它声明了任务清单工具，作用域解析就是被测对象。
  Assistant assistantWithTodoTools() => Assistant(
    id: 'a-todo',
    name: 'Todo Assist',
    localToolIds: const <String>[
      LocalToolNames.todoWrite,
      LocalToolNames.todoRead,
    ],
  );

  Map<String, dynamic> writeArgs() => <String, dynamic>{
    'todos': <Map<String, dynamic>>[
      {'text': '定位入口', 'status': 'in_progress'},
      {'text': '打补丁', 'status': 'pending'},
    ],
  };

  Future<String?> write({String? conversationId}) =>
      LocalToolsService.tryHandleToolCall(
        LocalToolNames.todoWrite,
        writeArgs(),
        assistantWithTodoTools(),
        conversationId: conversationId,
      );

  Future<String?> read({String? conversationId}) =>
      LocalToolsService.tryHandleToolCall(
        LocalToolNames.todoRead,
        <String, dynamic>{},
        assistantWithTodoTools(),
        conversationId: conversationId,
      );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalToolsService.conversationFallbackResolver = null;
  });

  tearDown(() => LocalToolsService.conversationFallbackResolver = null);

  test('显式 conversationId：写入并读回（端内链路现在会传）', () async {
    final written = await write(conversationId: 'c-explicit');
    expect(written, isNotNull);
    expect(written, isNot(contains('conversation_required')));
    expect(written, contains('定位入口'));

    final readBack = await read(conversationId: 'c-explicit');
    expect(readBack, contains('定位入口'));
    expect(readBack, contains('打补丁'));
  });

  test('没有 conversationId 时用进程级兜底解析器（MCP / 子代理链路）', () async {
    LocalToolsService.conversationFallbackResolver = () => 'c-fallback';

    final written = await write();
    expect(
      written,
      isNot(contains('conversation_required')),
      reason: '有兜底解析器就不该再报 conversation_required',
    );
    expect(written, contains('定位入口'));

    final readBack = await read();
    expect(readBack, contains('定位入口'), reason: '兜底作用域能读回同一份清单');
  });

  test('既没有显式 id 也没有兜底 → 仍然结构化报 conversation_required', () async {
    expect(await write(), contains('conversation_required'));
    expect(await read(), contains('conversation_required'));
  });

  test('兜底解析器抛异常不会把工具调用炸掉（仍返回结构化错误）', () async {
    LocalToolsService.conversationFallbackResolver = () =>
        throw StateError('boom');

    expect(await write(), contains('conversation_required'));
  });
}
