import '../../database/chat_database_repository.dart';
import '../workspace/project_scope.dart';
import 'memory_block_builder.dart';
import 'memory_prompts.dart';
import 'memory_relevance.dart';
import 'memory_repository.dart';

typedef MemorySnapshotState = ({String prefix, String hash, bool isEmpty});

/// The same effective profile and memory blocks for requests and usage caches.
Future<MemorySnapshotState> readMemorySnapshot({
  required ChatDatabaseRepository repository,
  required String assistantId,
  required MemoryPromptLang lang,
  required int maxItems,

  /// 当前项目（工作区）id：项目结论只在同项目可见。null = 不按项目过滤
  /// （未绑定工作区的旧路径保持原行为）。
  String? projectId,

  /// [projectId] 为空时是否回落到进程级活动项目（[ProjectScope.currentId]）。
  ///
  /// 请求期注入/用量 hash 必须显式传 `false`：项目身份由调用方按**这条会话**
  /// 解析好，不能取环境态——否则用户切工作区后重算的 hash 与请求期不同，
  /// 精确锚定会失效。
  bool useAmbientProject = true,

  /// 当前用户消息：用来按相关性选记忆（空 = 纯时间序，保持旧行为）。
  String? query,

  /// 当前工作区是不是隔离工作区（用户 2026-11-24）：为 true 时只注入打标为
  /// 本工作区的记忆（零记忆起步）。调用方必须显式传入本轮会话绑定的工作区
  /// 标记——快照在生成准备期计算，不在工具分发的 zone 里，读不到 zone。
  bool? isolated,
}) async {
  // 项目过滤按**显式/环境态**解析出的项目在 SQL 侧做（B6）：别的项目的行
  // 不出 SQLite，安全上限只截当前项目可见集里最旧未更新的条目。
  final effectiveProject = useAmbientProject
      ? (projectId ?? ProjectScope.currentId)
      : projectId;
  final data = await repository.readMemorySnapshotData(
    assistantId: assistantId,
    projectVisibility: (projectId: effectiveProject, isolated: isolated),
  );
  final fields = data.profile;
  // 项目隔离（用户 2026-10-03）：只注入「全局/用户级 + 当前项目结论」。
  // 项目 A 的补丁/失败经验在项目 B 里不可见；偏好类记忆不打标，照旧全局共享。
  // 隔离工作区（用户 2026-11-24）：只注入本工作区的记忆，未打标的旧条目
  // 与其它工作区的条目一律不注入（零记忆起步）。
  final visible = MemoryRepository.visibleInProject(
    data.memories,
    effectiveProject,
    isolated: isolated,
  );
  // SQL 侧按同一可见口径计数：安全上限截断返回集时 summary 总数仍真实。
  final totals = data.totalsByType;
  final profileBlock = MemoryBlockBuilder.buildProfileBlock(
    fields: fields,
    lang: lang,
  );
  final memoryBlock = MemoryBlockBuilder.buildMemoryBlock(
    visible: visible,
    totalByType: totals,
    lang: lang,
    maxItems: maxItems,
    relevance: MemoryRelevance.scoreAll(visible, query),
  );
  return (
    prefix: MemoryBlockBuilder.buildFullSnapshotPrefix(
      profileBlock,
      memoryBlock,
      lang,
    ),
    hash: MemoryBlockBuilder.hashBlocks(profileBlock, memoryBlock),
    isEmpty:
        visible.isEmpty && fields.every((field) => field.value.trim().isEmpty),
  );
}
