import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// 待批准条目的种类：`memory` 是模型请求保存的记忆，`profile` 是模型在隔离
/// 工作区里请求改的用户档案字段（用户 2026-11-24 决定：走同一待批准队列；
/// 批准才写全局档案，拒绝则丢弃）。
enum IsolatedPendingKind { memory, profile }

/// 待批准记忆（隔离工作区，用户 2026-11-24）：模型在隔离工作区里请求保存的
/// 记忆先落这里，等用户逐条批准/拒绝；批准后才写入正式记忆（按工作区打标），
/// 拒绝则丢弃。未批准的记忆模型不可见（读过滤只认正式记忆）。
/// 同一队列也承载档案字段写请求（[IsolatedPendingKind.profile]）：批准时
/// 写全局用户档案，拒绝则丢弃。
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
    this.kind = IsolatedPendingKind.memory,
    this.profileKey,
    this.profileValue,
  });

  /// 待批准条目 id（`pending_<毫秒时间戳>_<随机>`）。
  final String id;

  /// 所属隔离工作区 id。
  final String workspaceId;

  /// 请求保存的助手 id（V2 模式）；legacy 模式下为助手 id 同理。
  final String? assistantId;

  /// 记忆类型名（MemoryType.name：identity/workflow/voice/instruction）。
  /// 档案写请求（kind == profile）下无意义，固定为空串。
  final String type;

  /// 记忆正文。档案写请求下为空串，见 [profileKey]/[profileValue]。
  final String content;

  /// 写作用域名（MemoryScope.name：global/assistant）。
  /// 档案写请求下无意义，固定为 'assistant'。
  final String scope;

  final int createdAt;

  /// 是否来自 legacy 记忆模式（create_memory/edit_memory/delete_memory）：
  /// 只记录来源——批准时一律写打标的 V2 记忆库（legacy 库无工作区打标，
  /// 写进去会变成全局可见），不再写 legacy 库。
  final bool legacy;

  /// 条目种类（memory/profile）。
  final IsolatedPendingKind kind;

  /// 档案字段 key（仅 kind == profile 时有值，如 `preferred_name`）。
  final String? profileKey;

  /// 档案字段新值（仅 kind == profile 时有值；空串 = 清除该字段）。
  final String? profileValue;

  /// 是否清除档案字段（仅 kind == profile 时有意义）。
  bool get clearsProfileField =>
      kind == IsolatedPendingKind.profile &&
      (profileValue ?? '').trim().isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'workspaceId': workspaceId,
    'assistantId': assistantId,
    'type': type,
    'content': content,
    'scope': scope,
    'createdAt': createdAt,
    'legacy': legacy,
    'kind': kind.name,
    'profileKey': profileKey,
    'profileValue': profileValue,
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
      // 老条目无 kind 字段——一律按记忆处理。
      kind: (json['kind'] ?? 'memory').toString() == 'profile'
          ? IsolatedPendingKind.profile
          : IsolatedPendingKind.memory,
      profileKey: (json['profileKey'] as String?)?.trim().isEmpty == true
          ? null
          : (json['profileKey'] as String?)?.trim(),
      profileValue: json['profileValue'] as String?,
    );
  }
}

/// 隔离工作区待批准记忆的存取（SharedPreferences，键
/// `isolated_pending_memories_v1`）。
abstract final class IsolatedPendingMemories {
  static const _key = 'isolated_pending_memories_v1';

  /// 每工作区待批准队列上限：整条队列是一条 SharedPreferences JSON，
  /// 不设上限会无限增长；满了先删最旧的一条（见 [_append]）。
  static const _maxPerWorkspace = 50;

  /// 新条目 id（`pending_<毫秒时间戳>_<随机>`）：随机后缀是真随机数，
  /// 同一毫秒内两次入队也不会撞 id（曾用 `now % 100000` 纯推导后缀，
  /// 同毫秒两次入队会生成相同 id，remove 时误删两条）。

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
    final now = DateTime.now().millisecondsSinceEpoch;
    return _append(
      IsolatedPendingMemory(
        id: _newId(now),
        workspaceId: workspaceId,
        assistantId: assistantId,
        type: type,
        content: content,
        scope: scope,
        createdAt: now,
        legacy: legacy,
      ),
    );
  }

  /// 模型在隔离工作区里请求改用户档案字段时入队（用户 2026-11-24 决定）：
  /// 一个字段一条，[value] 为空串表示清除该字段。批准时写全局档案。
  static Future<IsolatedPendingMemory> stageProfile({
    required String workspaceId,
    required String key,
    required String value,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _append(
      IsolatedPendingMemory(
        id: _newId(now),
        workspaceId: workspaceId,
        assistantId: null,
        type: '',
        content: '',
        scope: 'assistant',
        createdAt: now,
        legacy: false,
        kind: IsolatedPendingKind.profile,
        profileKey: key,
        profileValue: value,
      ),
    );
  }

  static Future<IsolatedPendingMemory> _append(
    IsolatedPendingMemory item,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _readAll();
    // 完全相同的待批准条目只留一条：重复入队直接返回已有的，不再追加。
    for (final existing in all) {
      if (_isDuplicate(existing, item)) return existing;
    }
    // 每工作区上限 [_maxPerWorkspace] 条：满了先删本工作区最旧的一条，
    // 再追加新条目（不抛错：调用方均未处理入队失败，抛错会让记忆工具
    // 直接失败；被删的是用户一直未处理的最旧待批准条目）。
    final mine = [
      for (final e in all)
        if (e.workspaceId == item.workspaceId) e,
    ];
    if (mine.length >= _maxPerWorkspace) {
      mine.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      all.remove(mine.first);
    }
    all.add(item);
    await prefs.setString(
      _key,
      jsonEncode([for (final e in all) e.toJson()]),
    );
    return item;
  }

  static String _newId(int now) =>
      'pending_${now}_${Random().nextInt(1 << 32)}';

  static bool _isDuplicate(
    IsolatedPendingMemory a,
    IsolatedPendingMemory b,
  ) =>
      a.workspaceId == b.workspaceId &&
      a.kind == b.kind &&
      a.assistantId == b.assistantId &&
      a.type == b.type &&
      a.content == b.content &&
      a.scope == b.scope &&
      a.profileKey == b.profileKey &&
      a.profileValue == b.profileValue;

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
