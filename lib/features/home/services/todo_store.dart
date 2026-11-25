import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

/// Todo 工具的状态。
enum TodoStatus {
  pending('pending', 'Not started'),
  inProgress('in_progress', 'In progress'),
  done('done', 'Done');

  const TodoStatus(this.wireName, this.title);

  final String wireName;
  final String title;

  static TodoStatus fromWire(String? value) => TodoStatus.values.firstWhere(
        (status) => status.wireName == value || status.name == value,
        orElse: () => TodoStatus.pending,
      );
}

class TodoItem {
  const TodoItem({required this.text, required this.status});

  final String text;
  final TodoStatus status;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        'status': status.wireName,
      };

  static TodoItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['text']?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    return TodoItem(text: text, status: TodoStatus.fromWire(raw['status']?.toString()));
  }
}

/// 会话级任务清单（todo_write / todo_read 两个工具的落点）。
///
/// 存 prefs（按作用域键索引）而不是 Conversation 生成模型——加字段要跑
/// build_runner 还牵连迁移，收益不值当。
///
/// 作用域键（2026-11-25 审计 M7：子代理清单与主代理隔离）：
/// - 主代理：裸 `conversationId`——与旧数据**完全同键**，已存清单天然属于
///   主代理，零迁移；
/// - 子代理单次派发：`conversationId::subagent:<runId>`（runId 由
///   SubAgentRunner 生成，见 [SubAgentTodoScope]）。同会话并发的两个子代理
///   runId 不同，键就不同，互相也写不坏；嵌套子代理再换一层 runId。
/// 读/写只认整条作用域键：同一作用域内仍是整表替换 + 后写覆盖；跨作用域
/// 互不干扰。UI 面板与注入只读主代理键，子代理清单不进界面。
class TodoStore {
  TodoStore({SharedPreferences? preferences}) : _injected = preferences;

  static const String prefsKey = 'session_todos_v1';

  /// 作用域键里的子代理段分隔符。会话 id 本身不会含它，旧键不可能撞上新键。
  static const String subAgentSeparator = '::subagent:';

  /// 主代理的作用域键：就是会话 id 本身（与 M7 之前完全一致）。
  static String mainScope(String conversationId) => conversationId.trim();

  /// 某次子代理派发的作用域键：会话 id + 该次派发的 runId。
  static String subAgentScope(String conversationId, String runId) =>
      '${conversationId.trim()}$subAgentSeparator${runId.trim()}';

  /// 该键是不是某次子代理派发的清单（而非主代理清单）。
  static bool isSubAgentScope(String scopeKey) =>
      scopeKey.contains(subAgentSeparator);

  /// 清单变更广播（值 = 变更次数）。
  ///
  /// 会话级任务清单要有 UI：面板挂在输入 dock 上，`todo_write` 落地后必须立刻
  /// 重读，否则用户会看到「建了待办但界面没反应」（用户 2026-10-03 实测）。
  /// 存的是 prefs，本身没有通知通道，这里补一个自增计数。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final SharedPreferences? _injected;
  SharedPreferences? _prefs;

  Future<SharedPreferences> _open() async =>
      _injected ?? (_prefs ??= await SharedPreferences.getInstance());

  Future<List<TodoItem>> read(String scopeKey) async {
    if (scopeKey.isEmpty) return const <TodoItem>[];
    final prefs = await _open();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return const <TodoItem>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <TodoItem>[];
      final list = decoded[scopeKey];
      if (list is! List) return const <TodoItem>[];
      return list
          .map(TodoItem.fromJson)
          .whereType<TodoItem>()
          .toList(growable: false);
    } catch (_) {
      return const <TodoItem>[];
    }
  }

  Future<List<TodoItem>> write(String scopeKey, List<TodoItem> items) async {
    if (scopeKey.isEmpty) return items;
    final prefs = await _open();
    Map<String, dynamic> map;
    try {
      final decoded = jsonDecode(prefs.getString(prefsKey) ?? '{}');
      map = decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
    } catch (_) {
      map = <String, dynamic>{};
    }
    if (items.isEmpty) {
      map.remove(scopeKey);
    } else {
      map[scopeKey] = items.map((item) => item.toJson()).toList(growable: false);
    }
    await prefs.setString(prefsKey, jsonEncode(map));
    revision.value++;
    return items;
  }

  /// 删掉某作用域的整份清单（子代理跑完清草稿用）。
  ///
  /// 键不存在时直接返回，不写 prefs 也不动 revision——单发生成口那路
  /// 子代理根本没进过清单作用域，跑完清理不能因此刷一次界面。
  ///
  /// 删前先 `reload`：这把键可能是另一只 [TodoStore] 句柄写的（handler
  /// 的常驻 store 与这里新建的实例各有自己的缓存），不 reload 会把
  /// “本实例缓存里没有”误判成“键不存在”而漏删。
  Future<void> clear(String scopeKey) async {
    if (scopeKey.isEmpty) return;
    final prefs = await _open();
    try {
      await prefs.reload();
    } catch (_) {
      // reload 失败就按缓存判断，不让清理炸掉调用方。
    }
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !decoded.containsKey(scopeKey)) return;
    } catch (_) {
      return;
    }
    await write(scopeKey, const <TodoItem>[]);
  }
}

/// 把清单渲染成给模型/用户看的一段纯文本。
String renderTodoList(List<TodoItem> items) {
  if (items.isEmpty) return '(No tasks yet)';
  final buffer = StringBuffer();
  for (final item in items) {
    final mark = switch (item.status) {
      TodoStatus.done => '[x]',
      TodoStatus.inProgress => '[~]',
      TodoStatus.pending => '[ ]',
    };
    buffer.writeln('$mark ${item.text}');
  }
  return buffer.toString().trimRight();
}
