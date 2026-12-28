import 'package:flutter/foundation.dart';

import '../database/chat_database_repository.dart';
import '../models/memory_entry.dart';
import '../models/user_profile_field.dart';
import '../services/memory/memory_repository.dart';

/// UI-facing ChangeNotifier for memory system V1 (§13.7).
///
/// Intentionally not named [MemoryProvider] — that class remains the legacy
/// read-only store for §14.5. Mixing the two via `context.read` would silently
/// wire the wrong system.
class MemoryProviderV2 extends ChangeNotifier {
  MemoryProviderV2({required this.repository, required this.chatRepository});

  final MemoryRepository repository;
  final ChatDatabaseRepository chatRepository;

  List<MemoryEntry> _entries = const <MemoryEntry>[];
  List<UserProfileField> _profileFields = const <UserProfileField>[];
  int _orphanCount = 0;
  String? _focusAssistantId;
  bool _loadAll = false;
  bool _initialized = false;
  Future<void>? _initializationFuture;
  (String?, bool)? _initializationScope;
  Object? _lastRefreshError;

  /// A-m4: last refresh failure, if any. Entries keep last-good data.
  Object? get lastRefreshError => _lastRefreshError;

  /// Full cached entry list from the last [refresh] / [refreshAll].
  List<MemoryEntry> get entries => List<MemoryEntry>.unmodifiable(_entries);

  List<UserProfileField> get profileFields =>
      List<UserProfileField>.unmodifiable(_profileFields);

  int get orphanCount => _orphanCount;

  /// Active memories visible for [assistantId] (global ∪ assistant).
  ///
  /// Project scoping is applied on top of the cached entries with
  /// [MemoryEntry.visibleInProject]: after [refreshAll] the cache holds
  /// every workspace, and this keeps other projects' entries out of an
  /// assistant-scoped view (m5). Callers that know the current workspace
  /// (UI pages resolve it from the current conversation's binding) must
  /// pass [projectId]/[isolated] explicitly — outside a tool-call zone the
  /// process-level fallback is stale and the isolated flag is never set.
  /// When omitted in an isolated workspace, visibility fails closed
  /// (A7): the stale process-level project is never trusted. APK-type entries stay visible across
  /// non-isolated workspaces by design; only project-tagged general
  /// memories are hidden across projects, and any type is hidden while an
  /// isolated workspace is active.
  List<MemoryEntry> visibleFor(
    String? assistantId, {
    String? projectId,
    bool? isolated,
  }) {
    return _entries
        .where(
          (entry) =>
              entry.status == MemoryStatus.active &&
              _isVisible(entry, assistantId) &&
              entry.visibleInProject(projectId, isolated: isolated),
        )
        .toList(growable: false);
  }

  /// Archived memories visible for [assistantId] (global ∪ assistant).
  ///
  /// Same project scoping as [visibleFor] (see there).
  List<MemoryEntry> archivedFor(
    String? assistantId, {
    String? projectId,
    bool? isolated,
  }) {
    return _entries
        .where(
          (entry) =>
              entry.status == MemoryStatus.archived &&
              _isVisible(entry, assistantId) &&
              entry.visibleInProject(projectId, isolated: isolated),
        )
        .toList(growable: false);
  }

  Future<void> initialize({String? assistantId, bool loadAll = false}) {
    if (_initialized &&
        assistantId == _focusAssistantId &&
        loadAll == _loadAll) {
      return Future<void>.value();
    }
    final inFlight = _initializationFuture;
    if (inFlight != null) {
      if (_initializationScope == (assistantId, loadAll)) return inFlight;
      // A-m4: a different scope requested mid-flight must not silently
      // observe the first scope; wait, then initialize for this scope.
      return inFlight.then(
        (_) => initialize(assistantId: assistantId, loadAll: loadAll),
      );
    }
    _initializationScope = (assistantId, loadAll);
    return _initializationFuture = _initialize(
      assistantId: assistantId,
      loadAll: loadAll,
    );
  }

  Future<void> _initialize({String? assistantId, bool loadAll = false}) async {
    try {
      await refresh(assistantId: assistantId, loadAll: loadAll);
      _initialized = true;
    } finally {
      _initializationFuture = null;
      _initializationScope = null;
    }
  }

  /// Reloads caches from the typed-column read path (§13.1 / §13.3).
  ///
  /// Pass [assistantId] to include that assistant's scoped entries alongside
  /// globals. `null` loads globals only unless [loadAll] is true.
  /// [loadAll] 为 true 时走 `queryAllMemories`：不过项目过滤（by design，
  /// 见 [refreshAll]）；为 false 时走 `queryVisibleMemories`，按当前
  /// 工作区过滤。
  Future<void> refresh({String? assistantId, bool loadAll = false}) async {
    _focusAssistantId = assistantId;
    _loadAll = loadAll;
    try {
      final entries = loadAll
          ? await chatRepository.queryAllMemories(includeArchived: true)
          : await chatRepository.queryVisibleMemories(
              assistantId: assistantId,
              includeArchived: true,
            );
      final profile = await chatRepository.readProfileFields();
      final orphans = await chatRepository.countOrphanAssistantMemories();
      _entries = entries;
      _profileFields = profile;
      _orphanCount = orphans;
      _lastRefreshError = null;
      notifyListeners();
    } catch (e) {
      // A-m4: keep last-good data; a transient DB error must not visibly
      // empty the memory list. Surface via lastRefreshError.
      debugPrint('MemoryProviderV2.refresh failed: $e');
      _lastRefreshError = e;
      notifyListeners();
    }
  }

  /// Convenience for the global management UI (§14.4).
  ///
  /// 仅供全局管理页（memory_entries_page）用：加载全部助手、全部工作区的
  /// 记忆，不做项目过滤——管理页自己按用户选中的工作区在本地过滤
  /// （`visibleInProject`）。助手维度的页面一律用带 [assistantId] 的
  /// [refresh]，不要调这里，否则跨项目条目会漏进当前助手视图。
  Future<void> refreshAll() => refresh(loadAll: true);

  /// Re-read without changing which entries the UI is currently showing.
  ///
  /// Background work has no business narrowing the visible set: it knows which
  /// assistant it ran for, but the user may be looking at every assistant, and
  /// passing that id to [refresh] would make the other entries vanish until the
  /// page is reopened.
  Future<void> reloadCurrentScope() =>
      refresh(assistantId: _focusAssistantId, loadAll: _loadAll);

  /// Search via §5.9 token AND. When [acrossAll] is true, searches every
  /// assistant; otherwise respects [assistantId] visibility.
  Future<List<MemoryEntry>> search({
    required List<String> tokens,
    String? assistantId,
    bool acrossAll = false,
    MemoryType? type,
    bool includeArchived = false,
    int limit = 200,
  }) {
    if (acrossAll) {
      return chatRepository.searchAllMemories(
        tokens: tokens,
        type: type,
        includeArchived: includeArchived,
        limit: limit,
      );
    }
    return chatRepository.searchMemories(
      assistantId: assistantId,
      tokens: tokens,
      type: type,
      matchAll: true,
      limit: limit,
    );
  }

  Future<MemoryEntry> create({
    required MemoryScope scope,
    String? assistantId,
    required MemoryType type,
    required String content,
    required MemorySource source,
    List<String> relatedIds = const [],

    /// 显式项目（工作区）标记：null = 按当前环境态项目打标（旧行为）。
    /// UI 手动新建时传用户正在看的工作区，避免写到「上一次生成」的工作区。
    String? projectId,
  }) async {
    final entry = await repository.create(
      scope: scope,
      assistantId: assistantId,
      type: type,
      content: content,
      source: source,
      relatedIds: relatedIds,
      extraJson: projectId == null
          ? null
          : <String, dynamic>{'projectId': projectId},
    );
    await _refreshAfterWrite();
    return entry;
  }

  Future<MemoryEntry?> updateContent(String id, String content) async {
    final entry = await repository.updateContent(id, content);
    await _refreshAfterWrite();
    return entry;
  }

  Future<MemoryEntry?> updateType(String id, MemoryType type) async {
    final entry = await repository.updateType(id, type);
    await _refreshAfterWrite();
    return entry;
  }

  Future<MemoryEntry?> updateScope(
    String id, {
    required MemoryScope scope,
    String? assistantId,
  }) async {
    final entry = await repository.updateScope(
      id,
      scope: scope,
      assistantId: assistantId,
    );
    await _refreshAfterWrite();
    return entry;
  }

  Future<bool> archive(String id) async {
    final ok = await repository.archive(id);
    await _refreshAfterWrite();
    return ok;
  }

  Future<bool> restore(String id) async {
    final ok = await repository.restore(id);
    await _refreshAfterWrite();
    return ok;
  }

  Future<bool> hardDelete(String id) async {
    final ok = await repository.hardDelete(id);
    await _refreshAfterWrite();
    return ok;
  }

  Future<int> hardDeleteMany(List<String> ids) async {
    final count = await repository.hardDeleteMany(ids);
    await _refreshAfterWrite();
    return count;
  }

  Future<void> linkBidirectional(String a, String b) async {
    await repository.linkBidirectional(a, b);
    await _refreshAfterWrite();
  }

  Future<int> deleteOrphanAssistantMemories() async {
    final count = await repository.deleteOrphanAssistantMemories();
    await _refreshAfterWrite();
    return count;
  }

  /// 孤儿项目记忆（工作区已删除）：[liveProjectIds] = 现存工作区 id 全集。
  ///
  /// 需要调用方给「现存工作区」而不是反过来查 provider：记忆层不依赖工作区层
  /// （core/services/memory 不该反向依赖 workspace provider）。
  List<MemoryEntry> orphanProjectEntries(Set<String> liveProjectIds) =>
      MemoryRepository.orphanProjectEntries(_entries, liveProjectIds);

  Future<int> deleteOrphanProjectMemories(Set<String> liveProjectIds) async {
    final count = await repository.deleteOrphanProjectMemories(liveProjectIds);
    await _refreshAfterWrite();
    return count;
  }

  /// 删除某个工作区的全部项目记忆（删工作区时用户选择「一并删除」）。
  Future<int> deleteProjectMemories(String projectId) async {
    final all = await repository.readAll();
    final ids = <String>{
      for (final entry in all)
        if (entry.projectId == projectId) entry.id,
    };
    final count = await repository.hardDeleteIds(ids);
    await _refreshAfterWrite();
    return count;
  }

  /// 交接：把某个工作区的记忆转为全局（[toProjectId] 为空）或迁移到别的工作区。
  Future<int> releaseProjectMemories(
    String projectId, {
    String? toProjectId,
  }) async {
    final count = await repository.releaseProjectMemories(
      projectId,
      toProjectId: toProjectId,
    );
    await _refreshAfterWrite();
    return count;
  }

  Future<void> putProfileField(
    String key,
    String value,
    MemorySource source,
  ) async {
    await repository.putProfileField(key, value, source);
    await _refreshAfterWrite();
  }

  Future<bool> removeProfileField(String key) async {
    final ok = await repository.removeProfileField(key);
    await _refreshAfterWrite();
    return ok;
  }

  Future<void> _refreshAfterWrite() => reloadCurrentScope();

  static bool _isVisible(MemoryEntry entry, String? assistantId) =>
      entry.isVisibleFor(assistantId);
}
