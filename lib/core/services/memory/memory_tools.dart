import 'dart:convert';

import '../../database/chat_database_repository.dart';
import '../../models/assistant.dart';
import '../../models/memory_entry.dart';
import '../../models/workspace_binding.dart';
import 'memory_audit.dart';
import 'memory_quality.dart';
import 'memory_search_utils.dart';
import '../../models/user_profile_field.dart';
import '../chat/chat_service.dart';
import 'memory_block_builder.dart';
import 'memory_prompts.dart';
import 'memory_repository.dart';
import 'memory_smart_add.dart';
import 'memory_tokenizer.dart';
import 'memory_trace.dart';
import '../workspace/isolated_pending_memories.dart';
import '../workspace/project_scope.dart';
import '../local_tools/tool_paging.dart';

/// Memory system V1 tool declarations + dispatch (§10).
///
/// Tool descriptions are model contracts (D-18 / §16.2): bilingual constants
/// here, never ARB/l10n. Chosen by [MemoryPromptLang].
abstract final class MemoryTools {
  MemoryTools._();

  static const String memoryRead = 'memory_read';
  static const String memoryUpdate = 'memory_update';
  static const String memorySearchProfile = 'memory_search_profile';
  static const String memoryEdit = 'memory_edit';
  static const String memoryDelete = 'memory_delete';
  static const String updateUserProfile = 'update_user_profile';
  static const String chatSearch = 'chat_search';

  static const Set<String> enableMemoryToolNames = {
    memoryRead,
    memoryUpdate,
    memorySearchProfile,
    memoryEdit,
    memoryDelete,
    updateUserProfile,
  };

  /// Tools that persist something beyond the current conversation.
  static const Set<String> writeToolNames = {
    memoryUpdate,
    memoryEdit,
    memoryDelete,
    updateUserProfile,
  };

  static const Set<String> allToolNames = {
    ...enableMemoryToolNames,
    chatSearch,
  };

  static const List<String> _legacyToolNames = [
    'create_memory',
    'edit_memory',
    'delete_memory',
  ];

  /// Names of the removed legacy tools (§10.11). Exposed for tests.
  static List<String> get legacyToolNames =>
      List<String>.unmodifiable(_legacyToolNames);

  // —— Definitions ——

  /// Build tool definitions gated by [enableMemory] / [allowPastConversationRecall]
  /// (§10.1). [writeScope] controls whether `scope` appears on `memory_update`
  /// (§10.2 / §4.3).

  /// 目录模式用的 v2 记忆工具定义（上游 1.2.6 的 `built_in_tool_catalog` 用）。
  ///
  /// 本 fork 的定义入口是 [buildDefinitions]（带 enableMemory / writeScope 等
  /// 上下文），这里给目录场景一个「全开」的稳定版本：写作用域用
  /// toolDefaultGlobal、读写都开。
  static List<Map<String, dynamic>> catalogDefinitions(MemoryPromptLang lang) =>
      buildDefinitions(
        lang: lang,
        writeScope: MemoryWriteScope.toolDefaultGlobal,
        enableMemory: true,
        allowPastConversationRecall: true,
      );

  static List<Map<String, dynamic>> legacyDefinitions(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return [
      {
        'type': 'function',
        'function': {
          'name': 'create_memory',
          'description': zh ? 'Add a new memory record.' : 'Create a memory record.',
          'parameters': {
            'type': 'object',
            'properties': {
              'content': {
                'type': 'string',
                'description': zh
                    ? 'The content of the memory record.'
                    : 'The content of the memory record.',
              },
            },
            'required': ['content'],
          },
        },
      },
      {
        'type': 'function',
        'function': {
          'name': 'edit_memory',
          'description': zh
              ? 'Update an existing memory record.'
              : 'Update an existing memory record.',
          'parameters': {
            'type': 'object',
            'properties': {
              'id': {
                'type': 'integer',
                'description': zh
                    ? 'The id of the memory record.'
                    : 'The id of the memory record.',
              },
              'content': {
                'type': 'string',
                'description': zh
                    ? 'The content of the memory record.'
                    : 'The content of the memory record.',
              },
            },
            'required': ['id', 'content'],
          },
        },
      },
      {
        'type': 'function',
        'function': {
          'name': 'delete_memory',
          'description': zh ? 'Delete a memory record.' : 'Delete a memory record.',
          'parameters': {
            'type': 'object',
            'properties': {
              'id': {
                'type': 'integer',
                'description': zh
                    ? 'The id of the memory record.'
                    : 'The id of the memory record.',
              },
            },
            'required': ['id'],
          },
        },
      },
    ];
  }

  static List<Map<String, dynamic>> buildDefinitions({
    required MemoryPromptLang lang,
    required MemoryWriteScope writeScope,
    required bool enableMemory,
    required bool allowPastConversationRecall,

    /// False in temporary conversations, where reads stay available but a
    /// write would outlive the conversation the user asked to be throwaway.
    bool allowMemoryWrites = true,
  }) {
    final out = <Map<String, dynamic>>[];
    if (enableMemory) {
      out.add(_defMemoryRead(lang));
      out.add(_defMemorySearchProfile(lang));
      if (allowMemoryWrites) {
        out.add(_defMemoryUpdate(lang, writeScope));
        out.add(_defMemoryEdit(lang));
        out.add(_defMemoryDelete(lang));
        out.add(_defUpdateUserProfile(lang));
      }
    }
    if (allowPastConversationRecall) {
      out.add(_defChatSearch(lang));
    }
    return out;
  }

  // —— Dispatch ——

  /// Handle a memory / chat_search tool call.
  ///
  /// Returns `null` when the tool is not applicable for this assistant's
  /// gates (so the caller can fall through to other handlers).
  static Future<String?> handle({
    required String name,
    required Map<String, dynamic> args,
    required Assistant assistant,
    required MemoryRepository repository,
    required ChatDatabaseRepository chatRepository,
    ChatService? chatService,
    String? conversationId,
    Future<void> Function()? onMutated,

    /// When provided, `memory_update` goes through real Smart Add (§12.6).
    MemorySmartAdd? smartAdd,
    MemoryPromptLang? promptLang,
    Future<String> Function(String prompt)? memoryLlmCall,
    String? smartAddPromptZh,
    String? smartAddPromptEn,

    /// When provided, the call is recorded as a one-step trace.
    MemoryTraceRecorder? traceRecorder,
    String? conversationTitle,

    /// 当前工作区是不是隔离工作区（用户 2026-11-24）：为 true 时读过滤只留
    /// 本工作区的记忆，写（memory_update）改为入待批准队列、edit/delete 只
    /// 允许改本工作区的条目。调用方（工具分发）显式传入本轮会话绑定的工作区
    /// 标记——记忆工具在工具分发的 zone 外执行，读不到 zone。
    bool? isolated,

    /// AXIS 1 U2 (2026-12-04)：本轮会话解析出的工作区 id，由工具分发显式
    /// 传入。记忆工具在工具分发的 zone 外执行，绝不能再读进程级兜底
    /// [ProjectScope.currentId]——并发的两轮生成会让它指向别的会话的工作区
    /// （读串区 + edit/delete 越权）。null = 默认/未绑定工作区，即全局作用域
    /// （与 `runInWorkspaceRoot` 的默认工作区→null 口径一致）。隔离工作区下
    /// 为 null 时一律 fail-closed（`isolated_workspace_unresolved`）。
    String? workspaceId,
  }) async {
    // Temporary chats are discarded on exit. Reads stay available, but a
    // recorded trace (title, args, result) would outlive the conversation.
    final temporary =
        chatService?.isTemporaryConversation(conversationId) ?? false;
    final activeRecorder = temporary ? null : traceRecorder;
    final trimmedWorkspaceId = workspaceId?.trim() ?? '';
    final effectiveWorkspaceId =
        trimmedWorkspaceId.isEmpty ? null : trimmedWorkspaceId;

    if (name == chatSearch) {
      if (!assistant.allowPastConversationRecall) return null;
      final (handle, step) = _beginToolTrace(
        activeRecorder,
        kind: MemoryTraceStepKind.chatSearch,
        name: name,
        args: args,
        assistant: assistant,
        conversationId: conversationId,
        conversationTitle: conversationTitle,
      );
      try {
        // 隔离工作区（用户 2026-11-24）：chat_search 只搜本工作区的会话——
        // 会话与工作区的绑定在 extras 里（WorkspaceBinding），未绑定/别的
        // 工作区的会话一律不在集合里；工作区 id 解析不出时拒绝搜索
        // （fail-closed，与 memory_update 的隔离分支同一口径）。
        Set<String>? isolatedConversationIds;
        if (isolated == true && chatService != null) {
          if (effectiveWorkspaceId == null) {
            final result = toolError(
              error: 'isolated_workspace_unresolved',
              message:
                  'This workspace is isolated but its id could not be resolved; past conversations were not searched.',
              tool: name,
              instruction:
                  'Do not retry. Tell the user past conversations could not be searched because the workspace could not be resolved.',
            );
            _finishToolTrace(handle, step, result: result);
            return result;
          }
          isolatedConversationIds = {
            for (final c in chatService.getAllConversations())
              if (WorkspaceBinding.fromExtras(c.extras).workspaceId ==
                  effectiveWorkspaceId)
                c.id,
          };
        }
        final result = await _handleChatSearch(
          args: args,
          chatService: chatService,
          conversationId: conversationId,
          assistantId: assistant.id,
          isolated: isolated,
          conversationIds: isolatedConversationIds,
        );
        _finishToolTrace(handle, step, result: result);
        return result;
      } catch (e) {
        final result = toolError(
          error: 'memory_execution_error',
          message: e.toString(),
          tool: name,
          instruction:
              'The memory tool failed. Retry only after correcting the parameters, or inform the user about the issue.',
        );
        _finishToolTrace(handle, step, result: result, error: e.toString());
        return result;
      }
    }

    if (!assistant.enableMemory) return null;
    if (!enableMemoryToolNames.contains(name)) return null;

    // A temporary conversation is discarded when the user leaves it. Reads stay
    // available, but a write would outlive the conversation the user asked to
    // be throwaway.
    if (writeToolNames.contains(name) &&
        (chatService?.isTemporaryConversation(conversationId) ?? false)) {
      return toolError(
        error: 'temporary_conversation',
        message: 'Memory cannot be written from a temporary conversation.',
        tool: name,
        instruction:
            'Do not retry. Tell the user that memory is disabled in temporary '
            'chats, and continue without saving.',
      );
    }

    final (handle, step) = _beginToolTrace(
      activeRecorder,
      kind: MemoryTraceStepKind.memoryTool,
      name: name,
      args: args,
      assistant: assistant,
      conversationId: conversationId,
      conversationTitle: conversationTitle,
    );
    try {
      String? result;
      switch (name) {
        case memoryRead:
          result = await _handleMemoryRead(
            args: args,
            assistant: assistant,
            chatRepository: chatRepository,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
        case memoryUpdate:
          result = await _handleMemoryUpdate(
            args: args,
            assistant: assistant,
            repository: repository,
            chatRepository: chatRepository,
            smartAdd: smartAdd,
            promptLang: promptLang,
            memoryLlmCall: memoryLlmCall,
            smartAddPromptZh: smartAddPromptZh,
            smartAddPromptEn: smartAddPromptEn,
            traceStep: step,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
          await onMutated?.call();
        case memorySearchProfile:
          result = await _handleMemorySearchProfile(
            args: args,
            assistant: assistant,
            chatRepository: chatRepository,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
        case memoryEdit:
          result = await _handleMemoryEdit(
            args: args,
            assistant: assistant,
            repository: repository,
            chatRepository: chatRepository,
            traceStep: step,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
          await onMutated?.call();
        case memoryDelete:
          result = await _handleMemoryDelete(
            args: args,
            assistant: assistant,
            repository: repository,
            chatRepository: chatRepository,
            traceStep: step,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
          await onMutated?.call();
        case updateUserProfile:
          result = await _handleUpdateUserProfile(
            args: args,
            repository: repository,
            chatRepository: chatRepository,
            traceStep: step,
            isolated: isolated,
            workspaceId: effectiveWorkspaceId,
          );
          await onMutated?.call();
        default:
          result = null;
      }
      if (result == null) {
        handle?.commit(error: 'unsupported_tool');
        return null;
      }
      _finishToolTrace(handle, step, result: result);
      return result;
    } catch (e) {
      final result = toolError(
        error: 'memory_execution_error',
        message: e.toString(),
        tool: name,
        instruction:
            'The memory tool failed. Retry only after correcting the parameters, or inform the user about the issue.',
      );
      _finishToolTrace(handle, step, result: result, error: e.toString());
      return result;
    }
  }

  static (MemoryTraceHandle?, MemoryTraceStep?) _beginToolTrace(
    MemoryTraceRecorder? recorder, {
    required MemoryTraceStepKind kind,
    required String name,
    required Map<String, dynamic> args,
    required Assistant assistant,
    String? conversationId,
    String? conversationTitle,
  }) {
    if (recorder == null) return (null, null);
    try {
      final handle = recorder.begin(
        trigger: MemoryTraceTrigger.toolCall,
        scope: memoryTraceScopeOf(assistant.memoryWriteScope),
        conversationId: conversationId,
        conversationTitle: conversationTitle,
        assistantId: assistant.id,
        assistantName: assistant.name,
      );
      final step = handle?.beginStep(kind, label: name);
      step?.appendPrompt(_prettyJson(args));
      return (handle, step);
    } catch (_) {
      return (null, null);
    }
  }

  static void _finishToolTrace(
    MemoryTraceHandle? handle,
    MemoryTraceStep? step, {
    required String result,
    String? error,
  }) {
    if (handle == null) return;
    step?.appendResponse(result);
    step?.finish(
      error == null
          ? MemoryTraceStepStatus.success
          : MemoryTraceStepStatus.failed,
      error: error,
    );
    handle.commit(error: error);
  }

  static String _prettyJson(Object? value) {
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return value?.toString() ?? '';
    }
  }

  static String toolError({
    required String error,
    required String message,
    required String tool,
    String? instruction,
  }) {
    return jsonEncode({
      'type': 'tool_error',
      'error': error,
      'displayCode': error,
      'message': message,
      'tool': tool,
      'instruction': ?instruction,
    });
  }

  /// AXIS 1 U2：隔离工作区下未解析出工作区 id 时的 fail-closed 错误。
  /// 绝不回落到进程级 [ProjectScope.currentId]——它可能是别的会话残留的
  /// 旧 id，读/改都会串区。
  static String _isolatedWorkspaceUnresolved({
    required String tool,
    required String refused,
  }) {
    return toolError(
      error: 'isolated_workspace_unresolved',
      message:
          'This workspace is isolated but its id could not be resolved; $refused.',
      tool: tool,
      instruction:
          'Do not retry. Tell the user the request could not be completed because the workspace could not be resolved.',
    );
  }

  /// Resolve write [MemoryScope] from assistant policy + optional tool arg.
  static MemoryScope resolveWriteScope(
    MemoryWriteScope policy,
    String? scopeArg,
  ) {
    switch (policy) {
      case MemoryWriteScope.alwaysGlobal:
        return MemoryScope.global;
      case MemoryWriteScope.alwaysAssistant:
        return MemoryScope.assistant;
      case MemoryWriteScope.toolDefaultGlobal:
        if (scopeArg == 'assistant') return MemoryScope.assistant;
        return MemoryScope.global;
      case MemoryWriteScope.toolDefaultAssistant:
        if (scopeArg == 'global') return MemoryScope.global;
        return MemoryScope.assistant;
    }
  }

  /// Whitespace-split, lowercase, then [MemoryTokenizer.escapeLike] (§5.9).
  static List<String> searchTokens(String query) =>
      MemorySearchUtils.tokenize(query, escapeLike: true);

  // —— Handlers ——

  static Future<String> _handleMemoryRead({
    required Map<String, dynamic> args,
    required Assistant assistant,
    required ChatDatabaseRepository chatRepository,
    bool? isolated,
    String? workspaceId,
  }) async {
    // AXIS 1 U2：隔离工作区下未解析出 id 时拒绝读（fail-closed），绝不按
    // 进程级兜底过滤——那会是别的会话的工作区。
    if (isolated == true && (workspaceId == null || workspaceId.isEmpty)) {
      return _isolatedWorkspaceUnresolved(
        tool: memoryRead,
        refused: 'the memories were not listed',
      );
    }
    final type = _parseMemoryType(args['type']);
    if (args.containsKey('type') && args['type'] != null && type == null) {
      return toolError(
        error: 'invalid_memory_type',
        message: 'type must be one of: identity, workflow, voice, instruction.',
        tool: memoryRead,
      );
    }
    final includeArchived = _asBool(args['include_archived']) ?? false;
    final limit = (_asInt(args['limit']) ?? 50).clamp(1, 100);
    // 分页契约与上游 1.2.7 一致（offset/has_more/next_offset），
    // 便于后续拉取时这块不再重写。
    final offset = int.tryParse((args['offset'] ?? 0).toString());
    if (offset == null || offset < 0) {
      return toolError(
        error: 'invalid_memory_offset',
        message: 'offset must be a non-negative integer.',
        tool: memoryRead,
      );
    }

    // 项目隔离（用户 2026-10-03）：读回也按项目过滤——项目 A 的结论不该在项目 B
    // 的记忆列表里出现（全局/用户级偏好不受影响）。
    // 隔离工作区（用户 2026-11-24）：只留本工作区的条目（零记忆起步）。
    // AXIS 1 U2：先关掉仓库层按进程级兜底的预过滤（`applyProjectScope`），
    // 再按显式传入的 workspaceId 过滤——否则旧 id 已在取数时把本工作区的
    // 条目滤掉、把别的区条目放进来，显式过滤再也救不回来。
    final all = MemoryRepository.visibleInProject(
      await chatRepository.queryVisibleMemories(
        assistantId: assistant.id,
        type: type,
        includeArchived: includeArchived,
        applyProjectScope: false,
      ),
      workspaceId,
      isolated: isolated,
    );
    final start = offset.clamp(0, all.length);
    final end = start + limit.clamp(0, all.length - start);
    final returned = all.sublist(start, end);
    final hasMore = end < all.length;
    return jsonEncode({
      'total': all.length,
      'returned': returned.length,
      'offset': offset,
      'limit': limit,
      'has_more': hasMore,
      'next_offset': hasMore ? end : null,
      // 报告 2-23：显式声明单位（条），并给机器可读的 page 块；snake_case 老字段
      // 保留不动，老调用方零感知。
      'page': ToolPaging.block(
        unit: ToolPaging.unitItems,
        offset: offset,
        limit: limit,
        returned: returned.length,
        total: all.length,
      ),
      'entries': [
        for (final e in returned) _entrySummary(e, includeStatus: true),
      ],
    });
  }

  static Future<String> _handleMemoryUpdate({
    required Map<String, dynamic> args,
    required Assistant assistant,
    required MemoryRepository repository,
    required ChatDatabaseRepository chatRepository,
    MemorySmartAdd? smartAdd,
    MemoryPromptLang? promptLang,
    Future<String> Function(String prompt)? memoryLlmCall,
    String? smartAddPromptZh,
    String? smartAddPromptEn,
    MemoryTraceStep? traceStep,
    bool? isolated,
    String? workspaceId,
  }) async {
    final type = _parseMemoryType(args['type']);
    if (type == null) {
      return toolError(
        error: 'invalid_memory_type',
        message:
            'type is required and must be one of: identity, workflow, voice, instruction.',
        tool: memoryUpdate,
      );
    }
    final content = (args['content'] ?? '').toString();
    // SoLabAgent（builtin-apk-mod）的 app 经验直接存入本 agent 记忆
    // （2026-09-14）：此前按内容嗅探拦截并要求走「预存→用户确认→record」
    // 专用流程，但模型实际从不遵守该流程，只会反复拿
    // apk_project_memory_is_scoped 报错。写作用域仍由 assistant 策略决定
    // （内置策略 alwaysAssistant），app 经验只进本 agent，别的 agent 不可见。
    final qualityError = MemoryQuality.validate(content);
    if (qualityError != null) {
      return toolError(
        error: 'invalid_memory_content',
        message: qualityError,
        tool: memoryUpdate,
      );
    }
    // 安全审计（2026-10-02）：记忆会被注入回上下文，所以它是一条指令注入通道，
    // 也是凭据落点。质量闸门管「值不值得记」，这里管「能不能安全地记」。
    final audit = MemoryAudit.inspect(content);
    if (audit.blocked) {
      return toolError(
        error: 'memory_audit_blocked',
        message: audit.refusalMessage,
        tool: memoryUpdate,
      );
    }

    final scopeArg = args['scope']?.toString();
    var scope = resolveWriteScope(assistant.memoryWriteScope, scopeArg);
    // SoLabAgent 的记忆（含 app 经验）强制本 agent 作用域：即使助手设置被
    // 改成 global 也不外泄给其他 agent（2026-09-14 用户要求「不通用」）。
    if (assistant.id == 'builtin-apk-mod') scope = MemoryScope.assistant;
    final assistantId = scope == MemoryScope.assistant ? assistant.id : null;

    // 隔离工作区（用户 2026-11-24）：模型请求保存的记忆不直接落库，先进入
    // 待批准队列，等用户逐条批准后才成为正式记忆。工作区 id 用调用方显式传入
    // 的解析结果（AXIS 1 U2）——进程级活动项目可能是别的会话残留的旧 id；
    // 解析不出时拒绝写入（fail-closed）。
    if (isolated == true) {
      if (workspaceId == null || workspaceId.isEmpty) {
        return toolError(
          error: 'isolated_workspace_unresolved',
          message:
              'This workspace is isolated but its id could not be resolved; the memory was not saved.',
          tool: memoryUpdate,
          instruction:
              'Do not retry. Tell the user the memory could not be saved because the workspace could not be resolved.',
        );
      }
      final pending = await IsolatedPendingMemories.stage(
        workspaceId: workspaceId,
        assistantId: assistantId,
        type: type.name,
        content: content,
        scope: scope.name,
        legacy: false,
      );
      return jsonEncode({
        'action': 'PENDING_APPROVAL',
        'pendingId': pending.id,
        'content': content,
        'instruction':
            'This memory was NOT saved yet. It is waiting for the user to approve it in this isolated workspace\'s pending list. Tell the user what you asked to save and that they can approve or reject it there. Do not claim it was saved.',
      });
    }

    // Real Smart Add when wired (§12.6); else exact-duplicate → SKIP / NEW.
    final adder =
        smartAdd ??
        MemorySmartAdd(repository: repository, chatRepository: chatRepository);
    // AXIS 1 U2：Smart Add 内部的去重检索与落库打标（`withProjectTag`）都
    // 读 zone/进程级项目——把整次写入包进本轮解析出的工作区 zone（`force`
    // 保证未绑定时也屏蔽残留的旧 id），去重与打标才与读过滤同一口径。
    final result = await ProjectScope.run(
      workspaceId,
      null,
      () => adder.addOne(
        item: SmartAddItem(
          type: type,
          content: content,
          scope: scope,
          assistantId: assistantId,
        ),
        visibilityAssistantId: assistant.id,
        source: MemorySource.tool,
        lang: promptLang ?? MemoryPromptLang.en,
        llmCall: memoryLlmCall,
        overrideZh: smartAddPromptZh,
        overrideEn: smartAddPromptEn,
        traceStep: traceStep,
      ),
      force: true,
      isolated: isolated ?? false,
    );
    traceStep?.setParsedJson(result.toToolJson());
    return jsonEncode(result.toToolJson());
  }

  static Future<String> _handleMemorySearchProfile({
    required Map<String, dynamic> args,
    required Assistant assistant,
    required ChatDatabaseRepository chatRepository,
    bool? isolated,
    String? workspaceId,
  }) async {
    // AXIS 1 U2：隔离工作区下未解析出 id 时拒绝检索（fail-closed）。
    if (isolated == true && (workspaceId == null || workspaceId.isEmpty)) {
      return _isolatedWorkspaceUnresolved(
        tool: memorySearchProfile,
        refused: 'the memories were not searched',
      );
    }
    final query = (args['query'] ?? '').toString();
    if (query.trim().isEmpty) {
      return toolError(
        error: 'invalid_query',
        message: 'query must not be empty.',
        tool: memorySearchProfile,
      );
    }
    final type = _parseMemoryType(args['type']);
    if (args.containsKey('type') && args['type'] != null && type == null) {
      return toolError(
        error: 'invalid_memory_type',
        message: 'type must be one of: identity, workflow, voice, instruction.',
        tool: memorySearchProfile,
      );
    }
    final limit = (_asInt(args['limit']) ?? 10).clamp(1, 20);
    final tokens = searchTokens(query);
    if (tokens.isEmpty) {
      return jsonEncode({
        'query': query,
        'matched': <Map<String, dynamic>>[],
        'related': <Map<String, dynamic>>[],
      });
    }

    // 项目隔离：检索同样只看「全局 + 当前项目」。
    // 隔离工作区（用户 2026-11-24）：只留本工作区的条目（零记忆起步）。
    // AXIS 1 U2：先关掉仓库层按进程级兜底的预过滤，再按显式传入的
    // workspaceId 过滤（同 `_handleMemoryRead`）。
    final matched = MemoryRepository.visibleInProject(
      await chatRepository.searchMemories(
        assistantId: assistant.id,
        tokens: tokens,
        type: type,
        matchAll: true,
        limit: limit,
        applyProjectScope: false,
      ),
      workspaceId,
      isolated: isolated,
    );

    final matchedIds = {for (final e in matched) e.id};
    // relatedId → first via matched id (matched order).
    final viaByRelated = <String, String>{};
    for (final m in matched) {
      for (final rid in m.relatedIds) {
        if (matchedIds.contains(rid)) continue;
        viaByRelated.putIfAbsent(rid, () => m.id);
      }
    }

    final relatedEntries = await chatRepository.memoriesByIds(
      viaByRelated.keys.toList(growable: false),
    );
    final relatedFiltered = relatedEntries
        .where(
          (e) =>
              e.status == MemoryStatus.active &&
              _isVisible(e, assistant.id) &&
              // 关联条目也要过项目可见性：否则能从关联边绕出别的项目的结论。
              // 隔离工作区（用户 2026-11-24）：只留本工作区的条目。
              e.visibleInProject(workspaceId, isolated: isolated) &&
              !matchedIds.contains(e.id),
        )
        .toList();
    relatedFiltered.sort((a, b) {
      final byUpdated = b.updatedAt.compareTo(a.updatedAt);
      if (byUpdated != 0) return byUpdated;
      return a.id.compareTo(b.id);
    });
    final relatedCapped = relatedFiltered.length <= 10
        ? relatedFiltered
        : relatedFiltered.sublist(0, 10);

    return jsonEncode({
      'query': query,
      'matched': [
        for (final e in matched) _entrySummary(e, includeStatus: false),
      ],
      'related': [
        for (final e in relatedCapped)
          {
            'id': e.id,
            'viaId': viaByRelated[e.id],
            'type': MemoryEntry.typeToString(e.type),
            'content': e.content,
            'updatedAt': MemoryBlockBuilder.fmtDate(e.updatedAt),
          },
      ],
    });
  }

  static Future<String> _handleMemoryEdit({
    required Map<String, dynamic> args,
    required Assistant assistant,
    required MemoryRepository repository,
    required ChatDatabaseRepository chatRepository,
    MemoryTraceStep? traceStep,
    bool? isolated,
    String? workspaceId,
  }) async {
    // AXIS 1 U2：隔离工作区下未解析出 id 时拒绝改（fail-closed）。
    if (isolated == true && (workspaceId == null || workspaceId.isEmpty)) {
      return _isolatedWorkspaceUnresolved(
        tool: memoryEdit,
        refused: 'the memory was not edited',
      );
    }
    final id = (args['id'] ?? '').toString().trim();
    final content = (args['content'] ?? '').toString();
    if (id.isEmpty) {
      return toolError(
        error: 'invalid_memory_id',
        message: 'id is required (e.g. mem_a1b2c3d4).',
        tool: memoryEdit,
      );
    }
    if (content.trim().isEmpty) {
      return toolError(
        error: 'invalid_memory_content',
        message: 'Memory content must not be empty.',
        tool: memoryEdit,
      );
    }

    final found = await chatRepository.memoriesByIds([id]);
    final entry = found.isEmpty ? null : found.first;
    if (entry == null ||
        entry.status != MemoryStatus.active ||
        !_isVisible(entry, assistant.id) ||
        // 隔离工作区（用户 2026-11-24）：只能改本工作区的记忆；其它工作区/
        // 未打标的条目即使猜到 id 也改不了（按不存在处理，不泄露存在性）。
        // AXIS 1 U2：授权口径用显式传入的 workspaceId——进程级兜底可能是
        // 别的会话残留的旧 id，会让 A 改掉 B 的记忆。
        !entry.visibleInProject(workspaceId, isolated: isolated)) {
      return toolError(
        error: 'memory_not_found',
        message: 'No active visible memory was found for id $id.',
        tool: memoryEdit,
        instruction:
            'Use memory_read or memory_search_profile to obtain a valid id, or call memory_update to write a new entry instead of editing a missing one.',
      );
    }

    final updated = await repository.updateContent(id, content);
    if (updated == null) {
      return toolError(
        error: 'memory_not_found',
        message: 'No active visible memory was found for id $id.',
        tool: memoryEdit,
        instruction:
            'Use memory_read or memory_search_profile to obtain a valid id, or call memory_update to write a new entry instead of editing a missing one.',
      );
    }
    traceStep?.addMutation(
      MemoryTraceMutation(
        kind: MemoryTraceMutationKind.memoryEdited,
        targetId: updated.id,
        label: MemoryEntry.typeToString(updated.type),
        before: entry.content,
        after: updated.content,
      ),
    );
    return jsonEncode({
      'action': 'EDIT',
      'id': updated.id,
      'content': updated.content,
    });
  }

  static Future<String> _handleMemoryDelete({
    required Map<String, dynamic> args,
    required Assistant assistant,
    required MemoryRepository repository,
    required ChatDatabaseRepository chatRepository,
    MemoryTraceStep? traceStep,
    bool? isolated,
    String? workspaceId,
  }) async {
    // AXIS 1 U2：隔离工作区下未解析出 id 时拒绝删（fail-closed）。
    if (isolated == true && (workspaceId == null || workspaceId.isEmpty)) {
      return _isolatedWorkspaceUnresolved(
        tool: memoryDelete,
        refused: 'the memory was not archived',
      );
    }
    final id = (args['id'] ?? '').toString().trim();
    if (id.isEmpty) {
      return toolError(
        error: 'invalid_memory_id',
        message: 'id is required (e.g. mem_a1b2c3d4).',
        tool: memoryDelete,
      );
    }

    final found = await chatRepository.memoriesByIds([id]);
    final entry = found.isEmpty ? null : found.first;
    if (entry == null ||
        !_isVisible(entry, assistant.id) ||
        // 隔离工作区（用户 2026-11-24）：只能删本工作区的记忆（同 edit）。
        // AXIS 1 U2：授权口径用显式传入的 workspaceId（同 edit）。
        !entry.visibleInProject(workspaceId, isolated: isolated)) {
      return toolError(
        error: 'memory_not_found',
        message: 'No visible memory was found for id $id.',
        tool: memoryDelete,
        instruction:
            'Use memory_read or memory_search_profile to obtain a valid id, or skip archiving a missing memory.',
      );
    }

    final ok = await repository.archive(id);
    if (!ok) {
      return toolError(
        error: 'memory_not_found',
        message: 'No visible memory was found for id $id.',
        tool: memoryDelete,
        instruction:
            'Use memory_read or memory_search_profile to obtain a valid id, or skip archiving a missing memory.',
      );
    }
    traceStep?.addMutation(
      MemoryTraceMutation(
        kind: MemoryTraceMutationKind.memoryArchived,
        targetId: id,
        label: MemoryEntry.typeToString(entry.type),
        before: entry.content,
      ),
    );
    return jsonEncode({'action': 'ARCHIVE', 'id': id});
  }

  static Future<String> _handleUpdateUserProfile({
    required Map<String, dynamic> args,
    required MemoryRepository repository,
    required ChatDatabaseRepository chatRepository,
    MemoryTraceStep? traceStep,
    bool? isolated,
    String? workspaceId,
  }) async {
    final rawFields = args['fields'];
    if (rawFields is! List) {
      return toolError(
        error: 'invalid_profile_fields',
        message: 'fields must be an array of {key, value} objects.',
        tool: updateUserProfile,
      );
    }

    final updated = <String>[];
    final cleared = <String>[];
    final rejected = <Map<String, String>>[];

    // 隔离工作区（用户 2026-11-24 决定：走待批准队列）：用户档案是全局的，
    // 模型在隔离工作区里改它不能直接落库——先入队，等用户逐条批准后才写
    // 全局档案，拒绝则丢弃。工作区 id 用调用方显式传入的解析结果
    // （AXIS 1 U2）；解析不出时拒绝写入（fail-closed，与 memory_update
    // 的隔离分支同一口径）。无效 key 照旧直接拒绝，不入队。
    if (isolated == true) {
      if (workspaceId == null || workspaceId.isEmpty) {
        return toolError(
          error: 'isolated_workspace_unresolved',
          message:
              'This workspace is isolated but its id could not be resolved; the profile was not changed.',
          tool: updateUserProfile,
          instruction:
              'Do not retry. Tell the user the profile could not be changed because the workspace could not be resolved.',
        );
      }
      final queued = <String>[];
      final pendingIds = <String>[];
      for (final item in rawFields) {
        if (item is! Map) {
          rejected.add({'key': '', 'reason': 'invalid_item'});
          continue;
        }
        final map = item.cast<String, dynamic>();
        final key = (map['key'] ?? '').toString();
        final value = (map['value'] ?? '').toString();
        if (!UserProfileField.isValidKey(key)) {
          rejected.add({'key': key, 'reason': 'unknown_key'});
          continue;
        }
        final pending = await IsolatedPendingMemories.stageProfile(
          workspaceId: workspaceId,
          key: key,
          value: value,
        );
        pendingIds.add(pending.id);
        if (value.trim().isEmpty) {
          cleared.add(key);
        } else {
          updated.add(key);
        }
        queued.add(key);
      }
      return jsonEncode({
        'action': 'PENDING_APPROVAL',
        'pendingIds': pendingIds,
        'queued': queued,
        'updated': updated,
        'cleared': cleared,
        'rejected': rejected,
        'instruction':
            'These profile changes were NOT applied yet. They are waiting for the user to approve them in this isolated workspace\'s pending list. Tell the user what you asked to change and that they can approve or reject it there. Do not claim the profile was changed.',
      });
    }

    // Only read prior values when a trace needs before/after.
    final priorValues = <String, String>{};
    if (traceStep != null) {
      try {
        for (final field in await chatRepository.readProfileFields()) {
          priorValues[field.key] = field.value;
        }
      } catch (_) {}
    }

    for (final item in rawFields) {
      if (item is! Map) {
        rejected.add({'key': '', 'reason': 'invalid_item'});
        continue;
      }
      final map = item.cast<String, dynamic>();
      final key = (map['key'] ?? '').toString();
      final value = (map['value'] ?? '').toString();
      if (!UserProfileField.isValidKey(key)) {
        rejected.add({'key': key, 'reason': 'unknown_key'});
        continue;
      }
      if (value.trim().isEmpty) {
        await repository.removeProfileField(key);
        cleared.add(key);
        traceStep?.addMutation(
          MemoryTraceMutation(
            kind: MemoryTraceMutationKind.profileFieldCleared,
            targetId: key,
            before: priorValues[key],
          ),
        );
      } else {
        await repository.putProfileField(key, value, MemorySource.tool);
        updated.add(key);
        traceStep?.addMutation(
          MemoryTraceMutation(
            kind: MemoryTraceMutationKind.profileFieldWritten,
            targetId: key,
            before: priorValues[key],
            after: value,
          ),
        );
      }
    }

    return jsonEncode({
      'action': 'PROFILE_UPDATE',
      'updated': updated,
      'cleared': cleared,
      'rejected': rejected,
    });
  }

  static Future<String> _handleChatSearch({
    required Map<String, dynamic> args,
    required ChatService? chatService,
    required String? conversationId,
    required String assistantId,
    // 隔离工作区（用户 2026-11-24）：为 true 时只搜 [conversationIds] 里的
    // 会话（调用方按本工作区绑定算出的集合）；未传集合 = 拒绝搜索
    // （fail-closed：不能只凭 assistantId 搜全库）。
    bool? isolated,
    Set<String>? conversationIds,
  }) async {
    final query = (args['query'] ?? '').toString();
    if (query.trim().isEmpty) {
      return toolError(
        error: 'invalid_query',
        message: 'query must not be empty.',
        tool: chatSearch,
      );
    }
    if (chatService == null) {
      return toolError(
        error: 'chat_search_unavailable',
        message: 'Chat search service is unavailable.',
        tool: chatSearch,
      );
    }
    final limit = (_asInt(args['limit']) ?? 10).clamp(1, 20);
    final filterConversationId = args['conversation_id']?.toString().trim();
    final tokens = MemorySearchUtils.tokenize(query);
    if (tokens.isEmpty) {
      return jsonEncode({'query': query, 'results': <Map<String, dynamic>>[]});
    }

    final scoped =
        filterConversationId != null && filterConversationId.isNotEmpty;
    if (isolated == true) {
      if (conversationIds == null) {
        return toolError(
          error: 'isolated_workspace_unresolved',
          message:
              'This workspace is isolated but its conversations could not be resolved; past conversations were not searched.',
          tool: chatSearch,
          instruction:
              'Do not retry. Tell the user past conversations could not be searched because the workspace could not be resolved.',
        );
      }
      // 显式 conversation_id 在本工作区集合外时拒绝——不泄露该会话是否存在，
      // 也不让模型用猜到的 id 读别的 workspace 的会话。
      if (scoped && !conversationIds.contains(filterConversationId)) {
        return toolError(
          error: 'isolated_conversation_not_in_workspace',
          message:
              'The requested conversation is not in this isolated workspace.',
          tool: chatSearch,
          instruction:
              'Do not retry with another conversation id. Search within this workspace instead, or tell the user the conversation is not available here.',
        );
      }
    }
    final matches = await chatService.searchConversationMatches(
      tokens: tokens,
      limit: limit * 8,
      conversationId: scoped ? filterConversationId : null,
      excludeConversationId: scoped ? null : conversationId,
      assistantId: assistantId,
      conversationIds: isolated == true ? conversationIds : null,
    );

    final results = <Map<String, dynamic>>[];
    for (final m in matches) {
      final role = m.messageRole;
      if (role != 'user' && role != 'assistant') continue;
      final content = (m.messageContent ?? '').trim();
      if (content.isEmpty) continue;

      final conv = chatService.getConversation(m.conversationId);
      final summary = conv?.summary?.trim();
      results.add({
        'conversationId': m.conversationId,
        'title': m.conversationTitle,
        if (summary != null && summary.isNotEmpty) 'summary': summary,
        'role': role,
        'date': MemoryBlockBuilder.fmtDate(m.updatedAt),
        'snippet': _snippet(content, tokens),
      });
      if (results.length >= limit) break;
    }

    return jsonEncode({'query': query, 'results': results});
  }

  // —— Schema builders ——

  static Map<String, dynamic> _defMemoryRead(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': memoryRead,
        'description': zh
            ? 'Read the user\'s general long-term memory. type is optional: identity, workflow, voice, instruction. Omit type to return all types. Use limit and offset for pagination; total in the result is the filtered total count, and when has_more is true, keep the filter unchanged and pass next_offset as the next offset; on the last page next_offset is null.'
            : 'Read generic long-term memory. Optional type: identity, workflow, voice, instruction. Omit type to return all types. Paginate with limit and offset. total counts all entries matching the filters; when has_more is true keep the same filters and pass next_offset as offset; next_offset is null on the last page.',
        'parameters': {
          'type': 'object',
          'properties': {
            'type': {
              'type': 'string',
              'enum': ['identity', 'workflow', 'voice', 'instruction'],
              'description': zh
                  ? 'Only return memories of this type. Omit to return all types.'
                  : 'Return only memories of this type. Omit to return all types.',
            },
            'include_archived': {
              'type': 'boolean',
              'description': zh
                  ? 'Whether to include archived memories. Default false.'
                  : 'Whether to include archived memories. Default false.',
            },
            'limit': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 100,
              'description': zh
                  ? 'Maximum number of records to return, default 50.'
                  : 'Maximum number of entries to return. Default 50.',
            },
            'offset': {
              'type': 'integer',
              'minimum': 0,
              'description': zh
                  ? 'Number of filtered results to skip, default 0. Continue reading from the previous page\'s next_offset.'
                  : 'Number of matching entries to skip. Default 0. Use next_offset from the previous page to continue.',
            },
          },
          'required': <String>[],
        },
      },
    };
  }

  static Map<String, dynamic> _defMemoryUpdate(
    MemoryPromptLang lang,
    MemoryWriteScope writeScope,
  ) {
    final zh = lang == MemoryPromptLang.zh;
    final properties = <String, dynamic>{
      'type': {
        'type': 'string',
        'enum': ['identity', 'workflow', 'voice', 'instruction'],
        'description': zh
            ? 'identity: identity information; workflow: how the user works, tool preferences, or project state that can continue across sessions; voice: expression style; instruction: the user\'s explicit requirements for you.'
            : 'identity: identity facts; workflow: ways of working, tool preferences, or project state that can continue across sessions; voice: expression style; instruction: explicit requests to you.',
      },
      'content': {
        'type': 'string',
        'description': zh
            ? 'A complete, self-contained third-person statement. For example: "The user prefers direct, actionable explanations in Chinese." When saving project state, always write the full "project/constraints; verified results or artifacts; next steps" — never just a tool name, a count, or "done".'
            : 'One complete, self-contained third-person statement. For project state, include project/constraint, verified outcome or artifact, and next action; never save only a tool name, count, or “done”.',
      },
    };
    if (writeScope == MemoryWriteScope.toolDefaultGlobal ||
        writeScope == MemoryWriteScope.toolDefaultAssistant) {
      properties['scope'] = {
        'type': 'string',
        'enum': ['global', 'assistant'],
        'description': zh
            ? 'global: visible to all assistants; assistant: visible only to the current assistant. When omitted, the user\'s configured default applies.'
            : 'global is visible to all assistants; assistant is visible only to the current assistant. When omitted, uses the user\'s configured default.',
      };
    }
    return {
      'type': 'function',
      'function': {
        'name': memoryUpdate,
        'description': zh
            ? 'Write or merge the user\'s long-term memory. Keep only one memory of the same type per app, program, or project; new conclusions must be merged into the existing entry. workflow may store the final state of a project the user explicitly asked to continue across sessions; it must include actionable evidence and next steps — never save temporary troubleshooting logs.'
            : 'Write or merge long-term user memory. Keep only one entry of the same type per app, software product, or project, merging new conclusions into it. Workflow may store final project state the user expects to continue across sessions; include usable evidence and the next action, not a temporary investigation log.',
        'parameters': {
          'type': 'object',
          'properties': properties,
          'required': ['type', 'content'],
        },
      },
    };
  }

  static Map<String, dynamic> _defMemorySearchProfile(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': memorySearchProfile,
        'description': zh
            ? 'Search the user\'s long-term memory. Memory contents are not injected into the conversation by default (only the type + count index is injected); use this when you need a specific piece of information or want to recall by topic. Matches by keywords; multiple keywords are combined with AND.'
            : 'Search the user\'s long-term memory. Memory content is NOT injected into the conversation (only a type+count index is); use this to look up a specific fact or recall by topic. Keyword match; multiple keywords are ANDed.',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': zh
                  ? 'Keywords, separated by spaces. Chinese can be written as a continuous phrase.'
                  : 'Keywords separated by spaces. Continuous Chinese phrases can be used as-is.',
            },
            'type': {
              'type': 'string',
              'enum': ['identity', 'workflow', 'voice', 'instruction'],
              'description': zh
                  ? 'Search only within this type. Omit to search all types.'
                  : 'Search only within this type. Omit to search all types.',
            },
            'limit': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 20,
              'description': zh
                  ? 'Maximum number of records to return, default 10.'
                  : 'Maximum number of entries to return. Default 10.',
            },
          },
          'required': ['query'],
        },
      },
    };
  }

  static Map<String, dynamic> _defMemoryEdit(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': memoryEdit,
        'description': zh
            ? 'Modify the content of an existing memory. First get the entry id (like mem_xxxxxxxx) via memory_read or memory_search_profile. Use only when the memory content is genuinely outdated or wrong; to add new information, use memory_update.'
            : 'Edit the content of an existing memory. First obtain the entry id (e.g. mem_xxxxxxxx) via memory_read or memory_search_profile. Use only when content is outdated or wrong; for new information use memory_update.',
        'parameters': {
          'type': 'object',
          'properties': {
            'id': {
              'type': 'string',
              'description': zh
                  ? 'Entry id, like mem_a1b2c3d4.'
                  : 'Entry id, e.g. mem_a1b2c3d4.',
            },
            'content': {
              'type': 'string',
              'description': zh
                  ? 'The complete modified content; it fully replaces the original content.'
                  : 'The full replacement content.',
            },
          },
          'required': ['id', 'content'],
        },
      },
    };
  }

  static Map<String, dynamic> _defMemoryDelete(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': memoryDelete,
        'description': zh
            ? 'Archive a memory (soft delete). After archiving it no longer appears in memory summaries or search results, but the user can still see and restore it in Settings. First get the entry id via memory_read or memory_search_profile. Use only when the user explicitly says a memory no longer holds.'
            : 'Archive a memory (soft delete). Archived entries disappear from the memory summary and search results, but the user can still see and restore them in settings. First obtain the entry id via memory_read or memory_search_profile. Use only when the user clearly says a memory no longer holds.',
        'parameters': {
          'type': 'object',
          'properties': {
            'id': {
              'type': 'string',
              'description': zh
                  ? 'Entry id, like mem_a1b2c3d4.'
                  : 'Entry id, e.g. mem_a1b2c3d4.',
            },
          },
          'required': ['id'],
        },
      },
    };
  }

  static Map<String, dynamic> _defUpdateUserProfile(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': updateUserProfile,
        'description': zh
            ? 'Update user profile fields. These are the most stable identity details. Do not write anything you are unsure about.'
            : 'Update user profile fields. These are the most stable identity facts. Do not write when uncertain.',
        'parameters': {
          'type': 'object',
          'properties': {
            'fields': {
              'type': 'array',
              'description': zh ? 'The list of fields to update.' : 'List of fields to update.',
              'items': {
                'type': 'object',
                'properties': {
                  'key': {
                    'type': 'string',
                    'description': zh
                        ? 'Available fields: preferred_name (how the user wants you to address them), gender, pronouns, preferred_language, timezone, occupation, location. Other stable fields use custom.<name>, where the name may only contain letters, digits, underscores, or hyphens.'
                        : 'Allowed keys: preferred_name (how the user wants to be addressed), gender, pronouns, preferred_language, timezone, occupation, location. Other stable fields use custom.<name> where name is letters, digits, underscore, or hyphen only.',
                  },
                  'value': {
                    'type': 'string',
                    'description': zh
                        ? 'The field value. Pass an empty string to clear the field.'
                        : 'Field value. An empty string clears the field.',
                  },
                },
                'required': ['key', 'value'],
              },
            },
          },
          'required': ['fields'],
        },
      },
    };
  }

  static Map<String, dynamic> _defChatSearch(MemoryPromptLang lang) {
    final zh = lang == MemoryPromptLang.zh;
    return {
      'type': 'function',
      'function': {
        'name': chatSearch,
        'description': zh
            ? 'Search message content in past conversations by keyword (only this assistant\'s conversations, plus old conversations with no assistant). Prefer this tool when you need to recall what was discussed before, or when the user mentions "last time", "what we said before", or "we discussed". The current conversation is not searched by default because its content is already in context.'
            : 'Search message content in this assistant\'s past conversations (and unowned older chats) by keywords. Prefer this when recalling prior discussion, or when the user mentions "last time", "earlier", or "we discussed". By default the current conversation is excluded because it is already in context.',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': zh
                  ? 'Keywords, separated by spaces.'
                  : 'Keywords separated by spaces.',
            },
            'limit': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 20,
              'description': zh
                  ? 'Maximum number of records to return, default 10.'
                  : 'Maximum number of results. Default 10.',
            },
            'conversation_id': {
              'type': 'string',
              'description': zh
                  ? 'Search only within the specified conversation. Omit to search all conversations visible to the current assistant except the current one.'
                  : 'Search only within this conversation. Omit to search this assistant\'s visible conversations except the current one.',
            },
          },
          'required': ['query'],
        },
      },
    };
  }

  // —— Helpers ——

  static Map<String, dynamic> _entrySummary(
    MemoryEntry e, {
    required bool includeStatus,
  }) {
    return {
      'id': e.id,
      'type': MemoryEntry.typeToString(e.type),
      'scope': MemoryEntry.scopeToString(e.scope),
      if (includeStatus) 'status': MemoryEntry.statusToString(e.status),
      'content': e.content,
      'updatedAt': MemoryBlockBuilder.fmtDate(e.updatedAt),
    };
  }

  static bool _isVisible(MemoryEntry entry, String assistantId) =>
      entry.isVisibleFor(assistantId);

  static MemoryType? _parseMemoryType(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString();
    try {
      return MemoryEntry.typeFromString(s);
    } catch (_) {
      return null;
    }
  }

  static bool? _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) {
      final lower = value.toLowerCase();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return null;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String _snippet(String content, List<String> tokens) {
    final lower = content.toLowerCase();
    var idx = -1;
    var hitLen = 0;
    for (final t in tokens) {
      final i = lower.indexOf(t);
      if (i >= 0) {
        idx = i;
        hitLen = t.length;
        break;
      }
    }
    const radius = 40;
    if (idx < 0) {
      final cut = content.length <= 80 ? content : content.substring(0, 80);
      return '……$cut……';
    }
    final start = (idx - radius).clamp(0, content.length);
    final end = (idx + hitLen + radius).clamp(0, content.length);
    var snip = content.substring(start, end);
    if (start > 0) snip = '……$snip';
    if (end < content.length) snip = '$snip……';
    return snip;
  }
}
