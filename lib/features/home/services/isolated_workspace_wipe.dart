import '../../../core/services/memory/memory_repository.dart';
import '../../../core/services/workspace/isolated_pending_memories.dart';
import '../../solab_apk/services/apk_patch_memory_service.dart';
import '../../solab_apk/services/apk_workspace_binding_service.dart';
import 'session_mode.dart';
import 'todo_store.dart';

/// 隔离工作区删除时的全清结果（用户 2026-11-24：工作区整个删掉——目录 +
/// 台账条目 + 补丁记忆 + 任务/目标）。
class IsolatedWorkspaceWipeResult {
  const IsolatedWorkspaceWipeResult({
    required this.builds,
    required this.patchMemories,
    required this.pendingMemories,
    required this.projectMemories,
    required this.todos,
    required this.goals,
  });

  /// 台账条目（builds ledger）。
  final int builds;

  /// APK 经验记忆（apkPatch/apkNote/apkFailure）。
  final int patchMemories;

  /// 待批准的记忆（审批队列）。
  final int pendingMemories;

  /// 一般项目记忆（identity/workflow/voice/instruction，打标本工作区）。
  final int projectMemories;

  /// 清掉待办的会话数。
  final int todos;

  /// 清掉目标的会话数。
  final int goals;
}

/// 隔离工作区全清（用户 2026-11-24）。
///
/// 只删**打标本工作区**的记录；未打标的旧条目属于全局，不动。
/// 目录本身不在此处删——managed 目录由 [WorkspaceProvider.delete] 按原有
/// 规则删（linked 工作区的用户目录永不删）；运行期任务工作区
/// （`<tasks>/workspaces/task_xxx/`）没有会话/工作区归属字段，无法归属到
/// 某个工作区，仍走既有自动剪枝（24 小时未绑定 / 3 天已绑定 / 1GB 上限）。
/// 会话消息本身不删——聊天记录属于用户，不属于工作区；只清会话挂在工作区
/// 名下的待办/目标/模式/边界。
abstract final class IsolatedWorkspaceWipe {
  static Future<IsolatedWorkspaceWipeResult> wipe({
    required String workspaceId,
    MemoryRepository? memoryRepository,
    required List<String> conversationIds,
    TodoStore? todoStore,
    SessionModeStore? sessionModeStore,
  }) async {
    final id = workspaceId.trim();
    if (id.isEmpty) {
      return const IsolatedWorkspaceWipeResult(
        builds: 0,
        patchMemories: 0,
        pendingMemories: 0,
        projectMemories: 0,
        todos: 0,
        goals: 0,
      );
    }
    final builds =
        await ApkWorkspaceBindingService.deleteBuildsForWorkspace(id);
    final pendingMemories =
        await IsolatedPendingMemories.removeForWorkspace(id);
    var patchMemories = 0;
    var projectMemories = 0;
    if (memoryRepository != null) {
      patchMemories =
          await ApkPatchMemoryService.deleteForWorkspace(memoryRepository, id);
      final all = await memoryRepository.readAll();
      final projectTargets = <String>[
        for (final entry in all)
          if (entry.projectId == id) entry.id,
      ];
      projectMemories = projectTargets.isEmpty
          ? 0
          : await memoryRepository.hardDeleteMany(projectTargets);
    }
    final todos = todoStore ?? TodoStore();
    final modes = sessionModeStore ?? SessionModeStore();
    var clearedTodos = 0;
    var clearedGoals = 0;
    for (final conversationId in conversationIds) {
      if (conversationId.isEmpty) continue;
      if ((await todos.read(conversationId)).isNotEmpty) {
        await todos.write(conversationId, const <TodoItem>[]);
        clearedTodos++;
      }
      if ((await modes.goalOf(conversationId)).isNotEmpty) {
        clearedGoals++;
      }
      await modes.clearConversation(conversationId);
      // 只清 prefs 不够：进程内策略/边界/免审批登记活在
      // SessionModeRuntime 的静态表里，reset 才清它们，否则删掉的
      // 工作区会话的模式在进程内继续生效。
      SessionModeRuntime.reset(conversationId);
    }
    return IsolatedWorkspaceWipeResult(
      builds: builds,
      patchMemories: patchMemories,
      pendingMemories: pendingMemories,
      projectMemories: projectMemories,
      todos: clearedTodos,
      goals: clearedGoals,
    );
  }
}
