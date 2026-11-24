import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 待批准记忆（隔离工作区，用户 2026-11-24）：模型在隔离工作区里请求保存的
/// 记忆先落这里，等用户逐条批准/拒绝；批准后才写入正式记忆（按工作区打标），
/// 拒绝则丢弃。未批准的记忆模型不可见（读过滤只认正式记忆）。
class IsolatedPendingMemory {
  const IsolatedPendingMemory({
    required this.id,
    required this.workspaceId,
    required this.assistantId,
    required this.type,
    required this.content,
    required this.scope,
    required this.createdAt,
    required this.legacy,
  });

  /// 待批准条目 id（`pending_<毫秒时间戳>_<随机>`）。
  final String id;

  /// 所属隔离工作区 id。
  final String workspaceId;

  /// 请求保存的助手 id（V2 模式）；legacy 模式下为助手 id 同理。
  final String? assistantId;

  /// 记忆类型名（MemoryType.name：identity/workflow/voice/instruction）。
  final String type;

  /// 记忆正文。
  final String content;

  /// 写作用域名（MemoryScope.name：global/assistant）。
  final String scope;

  final int createdAt;

  /// 是否来自 legacy 记忆模式（create_memory/edit_memory/delete_memory）：
  /// 批准时写 legacy 记忆库，否则写 V2 记忆库。
  final bool legacy;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'workspaceId': workspaceId,
    'assistantId': assistantId,
    'type': type,
    'content': content,
    'scope': scope,
    'createdAt': createdAt,
    'legacy': legacy,
  };

  factory IsolatedPendingMemory.fromJson(Map<String, dynamic> json) {
    return IsolatedPendingMemory(
      id: (json['id'] ?? '').toString(),
      workspaceId: (json['workspaceId'] ?? '').toString(),
      assistantId: (json['assistantId'] as String?)?.trim().isEmpty == true
          ? null
          : (json['assistantId'] as String?)?.trim(),
      type: (json['type'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      scope: (json['scope'] ?? 'assistant').toString(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      legacy: json['legacy'] == true,
    );
  }
}

/// 隔离工作区待批准记忆的存取（SharedPreferences，键
/// `isolated_pending_memories_v1`）。
abstract final class IsolatedPendingMemories {
  static const _key = 'isolated_pending_memories_v1';

  static Future<List<IsolatedPendingMemory>> list(String workspaceId) async {
    final all = await _readAll();
    final items = [
      for (final item in all)
        if (item.workspaceId == workspaceId) item,
    ];
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  static Future<int> count(String workspaceId) async {
    final items = await list(workspaceId);
    return items.length;
  }

  /// 模型请求保存记忆时入队（隔离工作区内唯一写入口）。返回入队的条目。
  static Future<IsolatedPendingMemory> stage({
    required String workspaceId,
    required String? assistantId,
    required String type,
    required String content,
    required String scope,
    required bool legacy,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _readAll();
    final now = DateTime.now().millisecondsSinceEpoch;
    final item = IsolatedPendingMemory(
      id:
          'pending_${now}_${(now % 100000).toString().padLeft(5, '0')}',
      workspaceId: workspaceId,
      assistantId: assistantId,
      type: type,
      content: content,
      scope: scope,
      createdAt: now,
      legacy: legacy,
    );
    all.add(item);
    await prefs.setString(
      _key,
      jsonEncode([for (final e in all) e.toJson()]),
    );
    return item;
  }

  /// 拒绝/删除一条待批准记忆。返回是否删掉。
  static Future<bool> remove(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _readAll();
    final before = all.length;
    all.removeWhere((e) => e.id == id);
    if (all.length == before) return false;
    await prefs.setString(
      _key,
      jsonEncode([for (final e in all) e.toJson()]),
    );
    return true;
  }

  /// 删除某工作区的全部待批准记忆（隔离工作区清理用）。返回删除条数。
  static Future<int> removeForWorkspace(String workspaceId) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _readAll();
    final before = all.length;
    all.removeWhere((e) => e.workspaceId == workspaceId);
    final removed = before - all.length;
    if (removed > 0) {
      await prefs.setString(
        _key,
        jsonEncode([for (final e in all) e.toJson()]),
      );
    }
    return removed;
  }

  static Future<List<IsolatedPendingMemory>> _readAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return <IsolatedPendingMemory>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <IsolatedPendingMemory>[];
      return [
        for (final e in decoded)
          if (e is Map)
            IsolatedPendingMemory.fromJson(
              Map<String, dynamic>.from(e),
            ),
      ];
    } catch (_) {
      return <IsolatedPendingMemory>[];
    }
  }
}
