import 'dart:convert';

import '../../database/business_data.dart';
import '../../models/memory_entry.dart';
import '../../models/user_profile_field.dart';
import '../json_blob_store.dart';
import '../workspace/project_scope.dart';

class MemoryCreateDraft {
  const MemoryCreateDraft({
    required this.scope,
    this.assistantId,
    required this.type,
    required this.content,
    required this.source,
    this.relatedIds = const <String>[],
    this.migrationId,
    this.extraJson,
  });

  final MemoryScope scope;
  final String? assistantId;
  final MemoryType type;
  final String content;
  final MemorySource source;
  final List<String> relatedIds;
  final String? migrationId;
  final Map<String, dynamic>? extraJson;
}

class MemoryCreateManyResult {
  const MemoryCreateManyResult({required this.created, required this.skipped});

  final int created;
  final int skipped;
}

/// Write-path entry point for memory system V1 (§13.4).
///
/// Single-entry mutations are row-level upsert/delete through
/// [BusinessPreferences] (B5): payload and derived typed columns stay in
/// the same SQLite transaction without re-reading or re-writing the whole
/// table. Bulk operations that genuinely need a scan (dedupe, orphan and
/// project release) still read all entries to decide, but write back only
/// the rows they changed. Every mutation — row or bulk, from any
/// repository instance over the same preferences — serializes on the
/// per-key exclusive queue in [BusinessPreferences.runExclusiveForKey].
class MemoryRepository extends JsonBlobStore<MemoryEntry> {
  MemoryRepository(super.preferences);

  final Map<MemoryType, List<MemoryEntry>> _byTypeCache =
      <MemoryType, List<MemoryEntry>>{};

  static final String _memoriesKey = BusinessEntityKind.memoryEntry.sourceKey;
  static final String _profileKey =
      BusinessEntityKind.userProfileField.sourceKey;
  static final String _assistantsKey = BusinessEntityKind.assistant.sourceKey;

  @override
  String get storageKey => _memoriesKey;

  @override
  MemoryEntry decodeItem(Map<String, dynamic> json) =>
      MemoryEntry.fromPayload(json);

  @override
  Map<String, dynamic> encodeItem(MemoryEntry item) => item.toPayload();

  Future<List<MemoryEntry>> readByType(MemoryType type) async {
    final cached = _byTypeCache[type];
    if (cached != null) return List<MemoryEntry>.of(cached);
    final rows = await preferences.readMemoryEntriesByType(
      MemoryEntry.typeToString(type),
    );
    final entries = rows
        .map(
          (row) => decodeItem(jsonDecode(row.payload) as Map<String, dynamic>),
        )
        .toList(growable: false);
    _byTypeCache[type] = entries;
    return List<MemoryEntry>.of(entries);
  }

  Future<MemoryEntry?> readOne(String id) async {
    final row = await preferences.readMemoryEntryById(id);
    if (row == null) return null;
    return decodeItem(jsonDecode(row.payload) as Map<String, dynamic>);
  }

  /// Row-level upsert. Serialized on the same exclusive queue as bulk
  /// writes, so a standalone call can no longer land inside another
  /// writer's read-modify-write window and be overwritten by it.
  Future<void> upsertOne(MemoryEntry entry) {
    return runExclusive(() async {
      _byTypeCache.clear();
      await preferences.upsertMemoryEntry(
        BusinessEntityValue(
          id: entry.id,
          sortOrder: 0,
          payload: jsonEncode(encodeItem(entry)),
        ),
      );
    });
  }

  Future<void> deleteOne(String id) {
    return runExclusive(() async {
      _byTypeCache.clear();
      await preferences.deleteMemoryEntry(id);
    });
  }

  /// Full-table replace, kept for genuine bulk rewrites (prune/distill
  /// services). Serialized like every other mutation; nested calls from
  /// inside [runExclusive] are reentrant.
  @override
  Future<void> writeAll(List<MemoryEntry> items) {
    return runExclusive(() async {
      _byTypeCache.clear();
      await super.writeAll(items);
    });
  }

  /// Applies tracked row changes from a bulk scan: only [upserts] and
  /// [deletes] touch SQLite, untouched rows are not rewritten.
  Future<void> _applyRowChanges({
    List<MemoryEntry> upserts = const [],
    List<String> deletes = const [],
  }) async {
    for (final entry in upserts) {
      await upsertOne(entry);
    }
    for (final id in deletes) {
      await deleteOne(id);
    }
  }

  /// Entries whose relatedIds reference [id], via the payload-mention
  /// candidate query instead of decoding the whole table.
  Future<List<MemoryEntry>> _referrersOf(String id) async {
    final rows = await preferences.readMemoryEntriesReferencing(id);
    return [
      for (final row in rows)
        if (row.id != id)
          decodeItem(jsonDecode(row.payload) as Map<String, dynamic>),
    ].where((entry) => entry.relatedIds.contains(id)).toList();
  }

  List<MemoryEntry> _strippedReferrers(
    List<MemoryEntry> referrers,
    Set<String> targetIds,
  ) => [
    for (final entry in referrers)
      if (entry.relatedIds.any(targetIds.contains))
        entry.copyWith(
          relatedIds: entry.relatedIds
              .where((id) => !targetIds.contains(id))
              .toList(growable: false),
        ),
  ];

  /// 参与项目隔离的记忆类型（唯一事实源在 [MemoryEntry.projectScopedTypes]）。
  ///
  /// 2026-10-03 口径：**一般记忆按工作区隔离**（身份/工作流/语气/指令），
  /// **逆向经验（apkPatch/apkNote/apkFailure）跨工作区保留**——它是经验，
  /// 不该因为换了个工作区就看不见。未绑定工作区时写入不打标 = 全局共享。
  static const Set<MemoryType> projectScopedTypes =
      MemoryEntry.projectScopedTypes;

  /// 给一般记忆补上当前项目标记（逆向经验/已有标记/当前无项目时原样返回）。
  ///
  /// 隔离工作区（用户 2026-11-24）：逆向经验（apkPatch/apkNote/apkFailure）
  /// 也按工作区打标 `workspaceId`，供隔离工作区读过滤用；非隔离工作区读时
  /// 忽略该戳（经验跨工作区保留，2026-10-03 口径不变）。已有戳保留。
  static Map<String, dynamic>? withProjectTag({
    required MemoryType type,
    Map<String, dynamic>? extraJson,
  }) {
    if (projectScopedTypes.contains(type)) {
      final existing = extraJson?['projectId']?.toString().trim() ?? '';
      if (existing.isNotEmpty) return extraJson;
      final projectId = ProjectScope.currentId;
      if (projectId == null) return extraJson;
      return <String, dynamic>{
        ...(extraJson ?? const <String, dynamic>{}),
        'projectId': projectId,
      };
    }
    if (!MemoryEntry.apkTypes.contains(type)) return extraJson;
    final existingWs = extraJson?['workspaceId']?.toString().trim() ?? '';
    if (existingWs.isNotEmpty) return extraJson;
    final wsId = ProjectScope.currentId;
    if (wsId == null) return extraJson;
    return <String, dynamic>{
      ...(extraJson ?? const <String, dynamic>{}),
      'workspaceId': wsId,
    };
  }

  /// 在 [projectId] 项目里可见的记忆：全局 + 本项目的一般记忆（经验全可见）。
  ///
  /// 隔离工作区（用户 2026-11-24）：[isolated] 为 true 时只留打标为本工作区的
  /// 条目（零记忆起步）。未显式传入时读 zone；zone 外的调用方必须显式传入。
  static List<MemoryEntry> visibleInProject(
    List<MemoryEntry> entries,
    String? projectId, {
    bool? isolated,
  }) => <MemoryEntry>[
    for (final entry in entries)
      if (entry.visibleInProject(projectId, isolated: isolated)) entry,
  ];

  Future<MemoryEntry> create({
    required MemoryScope scope,
    String? assistantId,
    required MemoryType type,
    required String content,
    required MemorySource source,
    List<String> relatedIds = const [],
    Map<String, dynamic>? extraJson,
  }) {
    return runExclusive(() async {
      _validateScope(scope, assistantId);
      var id = MemoryEntry.newId();
      for (var attempt = 0; attempt < 16; attempt++) {
        if (await readOne(id) == null) break;
        id = MemoryEntry.newId();
        if (attempt == 15) throw StateError('memory_id_collision');
      }
      final now = DateTime.now().toUtc();
      final entry = MemoryEntry(
        id: id,
        scope: scope,
        assistantId: assistantId,
        type: type,
        status: MemoryStatus.active,
        content: content,
        source: source,
        relatedIds: List<String>.of(relatedIds),
        // 一般记忆按当前工作区打标（经验类/无工作区不打标 = 全局共享）。
        extraJson: withProjectTag(type: type, extraJson: extraJson),
        createdAt: now,
        updatedAt: now,
      );
      await upsertOne(entry);
      return entry;
    });
  }

  /// Creates a deduplicated batch in one read-modify-write transaction.
  ///
  /// Exact scope/content duplicates are skipped. When a skipped draft carries
  /// a [MemoryCreateDraft.migrationId], the receipt is attached to the existing
  /// entry so future migration attempts can skip model conversion as well.
  Future<MemoryCreateManyResult> createMany(List<MemoryCreateDraft> drafts) {
    if (drafts.isEmpty) {
      return Future.value(const MemoryCreateManyResult(created: 0, skipped: 0));
    }
    return runExclusive(() async {
      for (final draft in drafts) {
        _validateScope(draft.scope, draft.assistantId);
        if (draft.migrationId != null && draft.migrationId!.trim().isEmpty) {
          throw ArgumentError.value(
            draft.migrationId,
            'migrationId',
            'Must not be empty',
          );
        }
      }

      final all = await readAll();
      final takenIds = {for (final entry in all) entry.id};
      final knownMigrationIds = <String>{
        for (final entry in all) ...entry.migrationIds,
      };
      final contentIndexes = <String, int>{};
      for (var i = 0; i < all.length; i++) {
        contentIndexes.putIfAbsent(
          _contentKey(all[i].scope, all[i].assistantId, all[i].content),
          () => i,
        );
      }

      final now = DateTime.now().toUtc();
      var created = 0;
      var skipped = 0;
      final changedRows = <String, MemoryEntry>{};
      for (final draft in drafts) {
        final migrationId = draft.migrationId;
        if (migrationId != null && knownMigrationIds.contains(migrationId)) {
          skipped++;
          continue;
        }

        final contentKey = _contentKey(
          draft.scope,
          draft.assistantId,
          draft.content,
        );
        final existingIndex = contentIndexes[contentKey];
        if (existingIndex != null) {
          skipped++;
          if (migrationId != null) {
            final existing = all[existingIndex];
            all[existingIndex] = existing.copyWith(
              migrationIds: [...existing.migrationIds, migrationId],
            );
            knownMigrationIds.add(migrationId);
            changedRows[all[existingIndex].id] = all[existingIndex];
          }
          continue;
        }

        final id = _newUniqueId(takenIds);
        takenIds.add(id);
        final entry = MemoryEntry(
          id: id,
          scope: draft.scope,
          assistantId: draft.assistantId,
          type: draft.type,
          status: MemoryStatus.active,
          content: draft.content,
          source: draft.source,
          relatedIds: List<String>.of(draft.relatedIds),
          migrationIds: migrationId == null
              ? const <String>[]
              : <String>[migrationId],
          // 与 [create] 同一口径：一般记忆按当前工作区打标。
          extraJson: withProjectTag(
            type: draft.type,
            extraJson: draft.extraJson,
          ),
          createdAt: now,
          updatedAt: now,
        );
        all.add(entry);
        contentIndexes[contentKey] = all.length - 1;
        if (migrationId != null) knownMigrationIds.add(migrationId);
        changedRows[entry.id] = entry;
        created++;
      }

      await _applyRowChanges(upserts: changedRows.values.toList());
      return MemoryCreateManyResult(created: created, skipped: skipped);
    });
  }

  Future<MemoryEntry?> updateContent(String id, String content) {
    return runExclusive(() async {
      final existing = await readOne(id);
      if (existing == null) return null;
      final updated = existing.copyWith(
        content: content,
        updatedAt: DateTime.now().toUtc(),
      );
      await upsertOne(updated);
      return updated;
    });
  }

  Future<MemoryEntry?> updateType(String id, MemoryType type) {
    return runExclusive(() async {
      final existing = await readOne(id);
      if (existing == null) return null;
      final updated = existing.copyWith(
        type: type,
        updatedAt: DateTime.now().toUtc(),
      );
      await upsertOne(updated);
      return updated;
    });
  }

  /// Move an entry between global and an assistant scope (§14.2 scope badge).
  Future<MemoryEntry?> updateScope(
    String id, {
    required MemoryScope scope,
    String? assistantId,
  }) {
    return runExclusive(() async {
      if (scope == MemoryScope.global && assistantId != null) {
        throw ArgumentError.value(
          assistantId,
          'assistantId',
          'Must be null when scope is global',
        );
      }
      if (scope == MemoryScope.assistant &&
          (assistantId == null || assistantId.isEmpty)) {
        throw ArgumentError.value(
          assistantId,
          'assistantId',
          'Required when scope is assistant',
        );
      }
      final existing = await readOne(id);
      if (existing == null) return null;
      final updated = existing.copyWith(
        scope: scope,
        assistantId: assistantId,
        clearAssistantId: scope == MemoryScope.global,
        updatedAt: DateTime.now().toUtc(),
      );
      await upsertOne(updated);
      return updated;
    });
  }

  /// Soft-delete (model `memory_delete` / CONFLICT). Also strips reverse
  /// `relatedIds` references from every other entry in the same write (D-25).
  Future<bool> archive(String id) {
    return runExclusive(() async {
      final existing = await readOne(id);
      if (existing == null) return false;
      final stripped = _strippedReferrers(await _referrersOf(id), {id});
      if (existing.status == MemoryStatus.archived) {
        await _applyRowChanges(upserts: stripped);
        return true;
      }
      await _applyRowChanges(
        upserts: [
          existing.copyWith(
            status: MemoryStatus.archived,
            updatedAt: DateTime.now().toUtc(),
          ),
          ...stripped,
        ],
      );
      return true;
    });
  }

  Future<bool> restore(String id) {
    return runExclusive(() async {
      final existing = await readOne(id);
      if (existing == null) return false;
      if (existing.status == MemoryStatus.active) return true;
      await upsertOne(
        existing.copyWith(
          status: MemoryStatus.active,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      return true;
    });
  }

  /// Hard-delete (UI only). Also strips reverse `relatedIds` in the same
  /// write (D-25).
  Future<bool> hardDelete(String id) {
    return runExclusive(() async {
      if (await readOne(id) == null) return false;
      final stripped = _strippedReferrers(await _referrersOf(id), {id});
      await _applyRowChanges(upserts: stripped, deletes: [id]);
      return true;
    });
  }

  Future<int> hardDeleteMany(List<String> ids) => hardDeleteIds(ids.toSet());

  /// Idempotent bidirectional `relatedIds` link (D-25).
  ///
  /// Deliberately leaves `updatedAt` alone: `relatedIds` never reaches the
  /// injected block (§7.2), so bumping the entry date here would change the
  /// snapshot hash and force a pointless full re-injection.
  Future<void> linkBidirectional(String a, String b) {
    return runExclusive(() async {
      if (a == b) return;
      final entryA = await readOne(a);
      final entryB = await readOne(b);
      if (entryA == null || entryB == null) return;
      await _applyRowChanges(
        upserts: [
          if (!entryA.relatedIds.contains(b))
            entryA.copyWith(relatedIds: [...entryA.relatedIds, b]),
          if (!entryB.relatedIds.contains(a))
            entryB.copyWith(relatedIds: [...entryB.relatedIds, a]),
        ],
      );
    });
  }

  /// 属于**已删除工作区**的项目记忆（工作区 id 不在 [liveProjectIds] 里）。
  ///
  /// 用户 2026-10-04：项目（工作区）删掉之后，打标过的一般记忆既不会被注入、
  /// 工具也读不到（[MemoryEntry.visibleInProject] 对任何上下文都是 false），
  /// 等于**孤儿数据**——需要能查出来、能交接（转全局/迁移）、能清理。
  ///
  /// 一般记忆只看 [MemoryEntry.projectScopedTypes] 的 `projectId` 标记。
  /// 逆向经验（apkPatch/apkNote/apkFailure）另认 `workspaceId` 戳：打标为
  /// 已删工作区的经验在隔离工作区里处处不可见（[MemoryEntry.visibleInIsolatedWorkspace]
  /// 要求戳等于当前工作区），同样算孤儿、可交接可清理；但经验上的 `projectId`
  /// 仍是历史误标，不影响可见性、不算孤儿。
  static List<MemoryEntry> orphanProjectEntries(
    List<MemoryEntry> all,
    Set<String> liveProjectIds,
  ) => <MemoryEntry>[
    for (final entry in all)
      if ((entry.projectId != null &&
              MemoryEntry.projectScopedTypes.contains(entry.type) &&
              !liveProjectIds.contains(entry.projectId)) ||
          (MemoryEntry.apkTypes.contains(entry.type) &&
              entry.workspaceId != null &&
              !liveProjectIds.contains(entry.workspaceId)))
        entry,
  ];

  /// 删除孤儿项目记忆（管理页动作）。返回删除条数。
  Future<int> deleteOrphanProjectMemories(Set<String> liveProjectIds) async {
    final orphans = orphanProjectEntries(
      await readAll(),
      liveProjectIds,
    ).map((e) => e.id).toSet();
    return hardDeleteIds(orphans);
  }

  /// 交接：把 [projectId] 的记忆转为全局（[toProjectId] 为空）或迁移到另一个
  /// 工作区。返回改动条数。
  ///
  /// APK 经验随同一工作区一起交接：`workspaceId` 为该工作区的经验条目同样
  /// 去戳（转全局）或改戳（迁移），否则删工作区后它们仍挂着已死的工作区 id、
  /// 在隔离工作区里处处不可见。
  Future<int> releaseProjectMemories(String projectId, {String? toProjectId}) {
    final from = projectId.trim();
    final to = toProjectId?.trim() ?? '';
    if (from.isEmpty) return Future<int>.value(0);
    return runExclusive(() async {
      final all = await readAll();
      final changedRows = <MemoryEntry>[];
      for (final entry in all) {
        final projectMatch = entry.projectId == from;
        // APK 经验用 workspaceId 打标（一般记忆用 projectId）：同一工作区的
        // 经验随交接一起转全局/迁移。
        final workspaceMatch =
            MemoryEntry.apkTypes.contains(entry.type) &&
            entry.workspaceId == from;
        if (!projectMatch && !workspaceMatch) continue;
        final extra = Map<String, dynamic>.from(
          entry.extraJson ?? const <String, dynamic>{},
        );
        if (projectMatch) {
          if (to.isEmpty) {
            extra.remove('projectId');
          } else {
            extra['projectId'] = to;
          }
        }
        if (workspaceMatch) {
          if (to.isEmpty) {
            extra.remove('workspaceId');
          } else {
            extra['workspaceId'] = to;
          }
        }
        changedRows.add(
          entry.copyWith(
            extraJson: extra,
            clearExtraJson: extra.isEmpty,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }
      await _applyRowChanges(upserts: changedRows);
      return changedRows.length;
    });
  }

  /// 硬删指定 id 集合（带反向 relatedIds 清理）。返回删除条数。
  Future<int> hardDeleteIds(Set<String> ids) {
    return runExclusive(() async {
      if (ids.isEmpty) return 0;
      final rows = await preferences.readMemoryEntriesByIds(ids.toList());
      if (rows.isEmpty) return 0;
      final existingIds = {for (final row in rows) row.id};
      final referrers = <String, MemoryEntry>{};
      for (final id in existingIds) {
        for (final referrer in await _referrersOf(id)) {
          if (!existingIds.contains(referrer.id)) {
            referrers[referrer.id] = referrer;
          }
        }
      }
      await _applyRowChanges(
        upserts: _strippedReferrers(referrers.values.toList(), existingIds),
        deletes: existingIds.toList(),
      );
      return existingIds.length;
    });
  }

  /// Hard-deletes assistant-scoped entries whose assistant no longer exists,
  /// cleaning reverse `relatedIds` in the same write.
  Future<int> deleteOrphanAssistantMemories() {
    return runExclusive(() async {
      final assistantIds = await _readAssistantIds();
      final all = await readAll();
      final orphanIds = <String>{
        for (final entry in all)
          if (entry.scope == MemoryScope.assistant &&
              (entry.assistantId == null ||
                  !assistantIds.contains(entry.assistantId)))
            entry.id,
      };
      if (orphanIds.isEmpty) return 0;
      final survivors = [
        for (final entry in all)
          if (!orphanIds.contains(entry.id)) entry,
      ];
      await _applyRowChanges(
        upserts: _strippedReferrers(survivors, orphanIds),
        deletes: orphanIds.toList(),
      );
      return orphanIds.length;
    });
  }

  Future<void> putProfileField(String key, String value, MemorySource source) {
    return runExclusive(() async {
      if (!UserProfileField.isValidKey(key)) {
        throw ArgumentError.value(key, 'key', 'Invalid profile field key');
      }
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        throw ArgumentError.value(
          value,
          'value',
          'Empty value clears a field; use removeProfileField',
        );
      }
      final fields = await _readProfileFields();
      final index = fields.indexWhere((field) => field.key == key);
      final next = UserProfileField(
        key: key,
        value: trimmed,
        source: source,
        updatedAt: DateTime.now().toUtc(),
      );
      if (index == -1) {
        fields.add(next);
      } else {
        fields[index] = next;
      }
      await _writeProfileFields(fields);
    });
  }

  Future<bool> removeProfileField(String key) {
    return runExclusive(() async {
      final fields = await _readProfileFields();
      final before = fields.length;
      fields.removeWhere((field) => field.key == key);
      if (fields.length == before) return false;
      await _writeProfileFields(fields);
      return true;
    });
  }

  static void _validateScope(MemoryScope scope, String? assistantId) {
    if (scope == MemoryScope.global && assistantId != null) {
      throw ArgumentError.value(
        assistantId,
        'assistantId',
        'Must be null when scope is global',
      );
    }
    if (scope == MemoryScope.assistant &&
        (assistantId == null || assistantId.isEmpty)) {
      throw ArgumentError.value(
        assistantId,
        'assistantId',
        'Required when scope is assistant',
      );
    }
  }

  static String _newUniqueId(Set<String> taken) {
    var id = MemoryEntry.newId();
    // Random ids collide occasionally; retry rather than fail the write.
    for (var attempt = 0; taken.contains(id) && attempt < 16; attempt++) {
      id = MemoryEntry.newId();
    }
    if (taken.contains(id)) throw StateError('memory_id_collision');
    return id;
  }

  static String _contentKey(
    MemoryScope scope,
    String? assistantId,
    String content,
  ) {
    return '${MemoryEntry.scopeToString(scope)}\u0000${assistantId ?? ''}\u0000'
        '${MemoryEntry.normalizeContent(content)}';
  }

  Future<Set<String>> _readAssistantIds() async {
    await preferences.load();
    final raw = preferences.getString(_assistantsKey);
    if (raw == null || raw.isEmpty) return const <String>{};
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return {
        for (final item in decoded)
          if (item is Map && item['id'] is String) item['id'] as String,
      };
    } catch (_) {
      throw StateError('json_blob_store_corrupt:$_assistantsKey');
    }
  }

  Future<List<UserProfileField>> _readProfileFields() async {
    await preferences.load();
    final raw = preferences.getString(_profileKey);
    if (raw == null || raw.isEmpty) return <UserProfileField>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in decoded)
          UserProfileField.fromPayload((item as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      throw StateError('json_blob_store_corrupt:$_profileKey');
    }
  }

  Future<void> _writeProfileFields(List<UserProfileField> fields) {
    return preferences.setString(
      _profileKey,
      jsonEncode(fields.map((field) => field.toPayload()).toList()),
    );
  }
}

/// 记忆质量校验失败（MemoryQuality.validate 拒绝）。
class MemoryQualityException implements Exception {
  MemoryQualityException(this.message);
  final String message;
  @override
  String toString() => 'MemoryQualityException: $message';
}
