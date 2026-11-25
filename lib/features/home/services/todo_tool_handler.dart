import 'dart:convert';

import '../../../core/services/local_tools/local_tool_names.dart';
import 'todo_store.dart';

/// Todo 工具（模型侧任务清单）。
///
/// - `todo_write`：**整表替换**（不是增量），条目形如 `{text, status}`；
/// - `todo_read`：读回当前作用域的清单。
///
/// 清单按**作用域键**隔离（2026-11-25 审计 M7）：主代理用裸会话 id；
/// 子代理单次派发用 `会话 id::subagent:<runId>`（见 [TodoStore.subAgentScope]，
/// runId 由 SubAgentRunner 经 [SubAgentTodoScope] 带进 Zone）。同一作用域内
/// 仍是整表替换 + 后写覆盖；跨作用域互不干扰——子代理再也写不坏主代理的清单，
/// 也读不到它（父清单只能由主代理在派发 `task`/`context` 里交代）。
/// 成功回执带 `scope: main | subagent`，模型能分清自己拿的是哪份清单。
class TodoToolHandler {
  TodoToolHandler({TodoStore? store}) : _store = store ?? TodoStore();

  final TodoStore _store;

  Future<String> handle(
    String toolName,
    Map<String, dynamic> args, {
    required String? scopeKey,
  }) async {
    final scope = scopeKey?.trim() ?? '';
    if (scope.isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'conversation_required',
        'message':
            'The task list is per-session; there is no session context right now',
      });
    }
    final scopeName = TodoStore.isSubAgentScope(scope) ? 'subagent' : 'main';
    switch (toolName) {
      case LocalToolNames.todoRead:
        final items = await _store.read(scope);
        return jsonEncode(<String, dynamic>{
          'ok': true,
          'scope': scopeName,
          'todos': items.map((item) => item.toJson()).toList(growable: false),
          'counts': _counts(items),
          'rendered': renderTodoList(items),
        });
      case LocalToolNames.todoWrite:
        final raw = args['todos'];
        if (raw is! List) {
          return jsonEncode(<String, dynamic>{
            'ok': false,
            'error': 'invalid_arguments',
            'message':
                'todos must be an array, with items shaped {"text": "...", "status": "pending|in_progress|done"}',
          });
        }
        // 逐条严格校验（用户实测报告 2-9：非法 status 被静默改写成 pending、
        // 缺 text 的条目被静默丢弃，连写两轮都没修）。契约是「无损转换才静默，
        // 其余返回结构化错误」：缺 status 默认 pending 属无损；status 非法、
        // text 缺失/超长都是**有损**，必须整批拒绝并回报下标，让调用方修。
        const maxItems = 100;
        const maxTextLength = 500;
        if (raw.length > maxItems) {
          return jsonEncode(<String, dynamic>{
            'ok': false,
            'error': 'invalid_arguments',
            'message': 'Too many todos: ${raw.length} > $maxItems',
            'maxItems': maxItems,
          });
        }
        final items = <TodoItem>[];
        final problems = <Map<String, dynamic>>[];
        for (var i = 0; i < raw.length; i++) {
          final entry = raw[i];
          if (entry is! Map) {
            problems.add(<String, dynamic>{
              'index': i,
              'reason': 'not_an_object',
            });
            continue;
          }
          final text = entry['text']?.toString().trim() ?? '';
          if (text.isEmpty) {
            problems.add(<String, dynamic>{
              'index': i,
              'reason': 'missing_text',
            });
            continue;
          }
          if (text.length > maxTextLength) {
            problems.add(<String, dynamic>{
              'index': i,
              'reason': 'text_too_long',
              'length': text.length,
              'maxTextLength': maxTextLength,
            });
            continue;
          }
          var status = TodoStatus.pending;
          final rawStatus = entry['status'];
          if (rawStatus != null && rawStatus.toString().trim().isNotEmpty) {
            final wire = rawStatus.toString().trim();
            final matched = TodoStatus.values
                .where((s) => s.wireName == wire || s.name == wire)
                .firstOrNull;
            if (matched == null) {
              problems.add(<String, dynamic>{
                'index': i,
                'reason': 'invalid_status',
                'value': rawStatus,
                'allowed': TodoStatus.values
                    .map((s) => s.wireName)
                    .toList(growable: false),
              });
              continue;
            }
            status = matched;
          }
          items.add(TodoItem(text: text, status: status));
        }
        if (problems.isNotEmpty) {
          return jsonEncode(<String, dynamic>{
            'ok': false,
            'error': 'invalid_arguments',
            'message':
                'There are ${problems.length} invalid entries; **the whole batch was not written** (to avoid silently dropping data): '
                'each entry must have non-empty text (≤$maxTextLength chars) and a valid status; '
                'a missing status counts as pending.',
            'problems': problems,
            'acceptedCount': items.length,
            'rejectedCount': problems.length,
          });
        }
        await _store.write(scope, items);
        return jsonEncode(<String, dynamic>{
          'ok': true,
          'scope': scopeName,
          'todos': items.map((item) => item.toJson()).toList(growable: false),
          'counts': _counts(items),
          'rendered': renderTodoList(items),
          'note':
              'Whole list replaced; the next update should include all entries (including completed ones)',
        });
      default:
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'unknown_tool',
          'message': 'Unsupported todo tool: $toolName',
        });
    }
  }

  static Map<String, int> _counts(List<TodoItem> items) => <String, int>{
    'total': items.length,
    'pending': items.where((item) => item.status == TodoStatus.pending).length,
    'inProgress': items
        .where((item) => item.status == TodoStatus.inProgress)
        .length,
    'done': items.where((item) => item.status == TodoStatus.done).length,
  };
}
