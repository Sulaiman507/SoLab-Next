import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../features/home/services/tool_approval_service.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../api/tool_call_cancellation.dart';
import '../../models/workspace.dart';
import '../../models/workspace_binding.dart';
import '../../models/external_mount.dart';
import '../../models/environment_variable.dart';
import '../../providers/external_mounts_provider.dart';
import '../../providers/workspace_provider.dart';
import '../chat/chat_service.dart';
import 'conversation_files.dart';
import 'environment_output_redactor.dart';
import 'file_link_resolver.dart';
import 'host_file_tools.dart';
import 'output_buffer.dart';
import 'tool_run_registry.dart';
import 'workspace_paths.dart';
import 'workspace_image.dart';
import 'workspace_runtime.dart';
import 'workspace_session_sync.dart';
import 'workspace_tool_context.dart';
import 'workspace_tool_metadata.dart';
import '../../../features/home/services/frida_sandbox_runtime.dart';
import '../../../features/home/services/frida_tool_handler.dart';

export 'workspace_session_sync.dart' show AttachmentInfo, syncAttachments;
export 'workspace_tool_context.dart';
export 'workspace_tool_metadata.dart';

typedef ConversationExtrasUpdater =
    Future<void> Function(
      String conversationId,
      Map<String, dynamic> Function(Map<String, dynamic> extras) update,
    );

/// Per-generation workspace tool definitions, approval, and execution.
class WorkspaceToolsService {
  WorkspaceToolsService({
    ToolRunRegistry? registry,
    WorkspaceRuntimeProvider? runtimeProvider,
    this.updateConversationExtras,
    this.touchLastUsed,
    this.onSkillRead,
    this.onShellCompleted,
    this.isToolEnabled,
    this.loadEnvironment,
  }) : registry = registry ?? ToolRunRegistry(),
       runtimeProvider = runtimeProvider ?? WorkspaceRuntimeProvider();

  static const Set<String> toolNames = {
    'shell',
    'shell_poll',
    'shell_cancel',
    'read_file',
    'view_image',
    'write_file',
    'edit_file',
    'list_dir',
    'glob',
    'grep',
  };

  static const int _previewLimit = WorkspaceToolMetadata.previewMaxChars;
  static const int _changedFilesCap = 50;
  static const String _androidShellHint =
      'Uses the Shell path configured in Environment > PRoot settings; '
      'when unset, prefers /bin/bash if available, otherwise /bin/sh. '
      'This is not an interactive shell; do not assume ~/.bashrc is loaded.';

  static String get _shellInvocation =>
      defaultTargetPlatform == TargetPlatform.android
      ? 'configured shell -lc'
      : 'sh -lc';

  final ToolRunRegistry registry;
  final WorkspaceRuntimeProvider runtimeProvider;
  final ConversationExtrasUpdater? updateConversationExtras;
  final Future<void> Function(String workspaceId)? touchLastUsed;
  final Future<void> Function(String skillId)? onSkillRead;
  final Future<void> Function()? onShellCompleted;
  final bool Function(String workspaceId, String tool)? isToolEnabled;
  final Future<EnvironmentExecutionConfig> Function()? loadEnvironment;

  bool _enabled(WorkspaceToolContext ctx, String name) =>
      isToolEnabled?.call(ctx.workspace.id, name) ??
      ctx.workspace.isToolEnabled(name);

  /// 根口径覆盖（由 main 注入 `ApkWorkspaceBindingService.effectiveWorkRoot`）。
  ///
  /// core 不能反向依赖 features/solab_apk（分层），所以用函数注入——与同目录的
  /// `ApkWorkspaceBindingService.verifiedExperiencePeek` 同一套路。返回 null 表示
  /// 没有覆盖（用工作区根本身）。
  static Future<String?> Function({String? workspaceRoot})?
  effectiveWorkRootResolver;

  static Future<WorkspaceToolContext?> resolve({
    required String? conversationId,
    required WorkspaceProvider workspaceProvider,
    required WorkspaceRuntimeProvider runtimeProvider,
    required ChatService chatService,
    ExternalMountsProvider? externalMounts,
  }) async {
    if (conversationId == null || conversationId.isEmpty) return null;
    try {
      await workspaceProvider.loaded;
    } catch (_) {}
    final conversation = chatService.getConversation(conversationId);
    if (conversation == null) return null;
    final binding = WorkspaceBinding.fromExtras(conversation.extras);
    final Workspace workspace;
    if (binding.isBound) {
      final bound = workspaceProvider.byId(binding.workspaceId!);
      if (bound == null) return null;
      workspace = bound;
    } else {
      // P1「工作区即项目」（用户 2026-10-04 批准）：未绑定会话自动落到「默认
      // 工作区」——它的根就是 APK 工作台那个统一工作目录。以前这里直接
      // `return null`，于是「工作台目录」成了第二套全局根；一套根、一套守卫、
      // 一套设置从这条分支开始。
      final fallbackRoot = await effectiveWorkRootResolver?.call();
      final fallback = await workspaceProvider.defaultWorkspace(
        hostPath: fallbackRoot,
      );
      if (fallback == null) return null;
      workspace = fallback;
    }

    // 默认工作区还没设目录：**不替用户挑一个**（用户 2026-10-04：「没有就让设置啊，
    // 别默认」）。返回 null 让工具报 `work_dir_not_set`，界面提示去
    // 工作台 → 工作区 → 工作目录 选一个；绝不能悄悄落到应用私有目录。
    if (workspace.needsRoot) return null;

    return _buildContext(
      workspace: workspace,
      binding: binding,
      conversationId: conversationId,
      runtimeProvider: runtimeProvider,
      externalMounts: externalMounts,
      workspaceProvider: workspaceProvider,
    );
  }

  /// 无会话调用的稳定会话键（与运行时作用域键 'mcp-host' 同口径）。
  static const String mcpHostConversationId = 'mcp-host';

  /// 进程级解析器：MCP 面 / 后台链路没有 BuildContext，用它们拿同一批 provider
  /// 实例（main 在构建 provider 树时注入；未注入时相关入口按「无工作区」处理）。
  static WorkspaceProvider? Function()? workspaceProviderResolver;
  static WorkspaceRuntimeProvider? Function()? runtimeProviderResolver;
  static ExternalMountsProvider? Function()? externalMountsResolver;
  static WorkspaceToolsService? Function()? sharedInstanceResolver;

  /// The workspace explicitly selected for the MCP surface (audit B-M2),
  /// or null when the selection means "the default workspace": no
  /// selection stored, the default id itself, or a stale id whose
  /// workspace was deleted (fall back to the default; the MCP page
  /// surfaces the stale selection instead of hiding it). A selected
  /// workspace that still exists is returned as-is even when its root
  /// cannot be resolved — callers then fail closed rather than silently
  /// widening to the non-isolated default.
  static Workspace? selectedMcpWorkspace(
    WorkspaceProvider workspaceProvider,
    String? workspaceId,
  ) {
    final id = workspaceId?.trim() ?? '';
    if (id.isEmpty || id == Workspace.defaultId) return null;
    return workspaceProvider.byId(id);
  }

  /// 无会话场景（MCP 面 / 计划任务）解析工作区上下文：默认落到**默认工作区**，
  /// [workspaceId] 给出 MCP 页选定的工作区时落到它（审计 B-M2 服务端选择器）。
  ///
  /// 用户 2026-10-06：「MCP 模式连沙盒环境都找不着」——MCP 面过去既不发工作区
  /// 工具族、也没有可注入的上下文（绑定挂在会话上），沙盒在 MCP 上等于不存在。
  /// 现在无会话调用直接落到「设置里配置的默认工作区」：它按配置视为已绑定，
  /// 是否真的挂沙盒仍由工作区 envMode + 运行时状态决定（环境不可用就是不挂，
  /// 由工具回报，不假装可用）。选定隔离工作区时 [resolveSandboxed] 恒挂沙盒
  /// （A2），工作区族的 containment 随之真正生效；未选定（null）与历史行为
  /// 逐字一致。
  static Future<WorkspaceToolContext?> resolveDefault({
    required WorkspaceProvider workspaceProvider,
    required WorkspaceRuntimeProvider runtimeProvider,
    ExternalMountsProvider? externalMounts,
    String? workspaceId,
  }) async {
    try {
      await workspaceProvider.loaded;
    } catch (_) {}
    final selected = selectedMcpWorkspace(workspaceProvider, workspaceId);
    final Workspace? workspace;
    if (selected != null) {
      workspace = selected;
    } else {
      final fallbackRoot = await effectiveWorkRootResolver?.call();
      workspace = await workspaceProvider.defaultWorkspace(
        hostPath: fallbackRoot,
      );
    }
    if (workspace == null || workspace.needsRoot) return null;
    return _buildContext(
      workspace: workspace,
      binding: WorkspaceBinding(
        workspaceId: workspace.id,
        cwd: workspace.defaultCwd,
      ),
      conversationId: mcpHostConversationId,
      runtimeProvider: runtimeProvider,
      externalMounts: externalMounts,
      workspaceProvider: workspaceProvider,
    );
  }

  /// [resolveDefault] 的解析器版本：MCP 面调用入口（无 context）。
  static Future<WorkspaceToolContext?> resolveDefaultFromResolvers({
    String? workspaceId,
  }) async {
    final workspaceProvider = workspaceProviderResolver?.call();
    final runtimeProvider = runtimeProviderResolver?.call();
    if (workspaceProvider == null || runtimeProvider == null) return null;
    return resolveDefault(
      workspaceProvider: workspaceProvider,
      runtimeProvider: runtimeProvider,
      externalMounts: externalMountsResolver?.call(),
      workspaceId: workspaceId,
    );
  }

  /// 轻量解析：MCP 面工作区的项目身份（与 [resolveConversationProject]
  /// 同一口径——记忆打标/过滤、门禁根判定只需要「项目身份」，不起运行时）。
  ///
  /// 未选定工作区（[workspaceId] 为 null/默认 id/已删的陈旧 id）时解析默认
  /// 工作区，口径与历史逐字一致：id 恒为 null（默认工作区不参与记忆隔离，
  /// 记忆按全局处理），isolated 恒为 false（模型层强制）。与 [resolve] /
  /// [resolveDefault] 的区别：默认工作区没设根（needsRoot）时不返回 null，
  /// 只返回 `(id: null, root: null, isolated: false)`——绝不能把根悄悄落到
  /// 应用私有目录（hostRootFor 对无根 managed 工作区会给出私有目录，那是
  /// resolve 家族拒绝的口径）。
  ///
  /// 选定非默认工作区时（审计 B-M2 服务端选择器）：id/root/isolated 都是它
  /// 本人的——记忆按该项目打标，隔离门禁真正收紧。选定的工作区还在但根解析
  /// 失败时保留 id 与 isolated、root 为 null：门禁 fail-closed，绝不静默
  /// 放宽回非隔离的默认工作区。
  /// 不抛异常（后台/MCP 调用不该因为工作区解析失败而整轮失败）。
  static Future<({String? id, String? root, bool isolated})>
  resolveDefaultProject({
    required WorkspaceProvider workspaceProvider,
    String? workspaceId,
  }) async {
    try {
      await workspaceProvider.loaded;
    } catch (_) {}
    final selected = selectedMcpWorkspace(workspaceProvider, workspaceId);
    final Workspace? workspace;
    if (selected != null) {
      workspace = selected;
    } else {
      final fallbackRoot = await effectiveWorkRootResolver?.call();
      workspace = await workspaceProvider.defaultWorkspace(
        hostPath: fallbackRoot,
      );
    }
    if (workspace == null || workspace.needsRoot) {
      return (id: null, root: null, isolated: false);
    }
    String? root;
    try {
      // 根口径与 [_buildContext] 同源：hostRootFor 再过一次
      // effectiveWorkRootResolver 覆盖，保证门禁/workDir 与工作区族上下文
      // 用的是同一个根。
      final workspaceRoot = await workspaceProvider.hostRootFor(workspace);
      final resolved = await effectiveWorkRootResolver?.call(
        workspaceRoot: workspaceRoot,
      );
      root = (resolved == null || resolved.trim().isEmpty)
          ? workspaceRoot
          : resolved.trim();
    } catch (e) {
      debugPrint('resolveDefaultProject: host root unavailable: $e');
    }
    return (
      id: workspace.isDefault ? null : workspace.id,
      root: root,
      isolated: workspace.isolated,
    );
  }

  /// [resolveDefaultProject] 的解析器版本：MCP 面调用入口（无 context）。
  /// 解析器未注入时按「无工作区」处理（调用方仍进显式无项目 zone）。
  static Future<({String? id, String? root, bool isolated})>
  resolveDefaultProjectFromResolvers({String? workspaceId}) async {
    final workspaceProvider = workspaceProviderResolver?.call();
    if (workspaceProvider == null) {
      return (id: null, root: null, isolated: false);
    }
    return resolveDefaultProject(
      workspaceProvider: workspaceProvider,
      workspaceId: workspaceId,
    );
  }

  /// 沙盒判定（审计 A2）：隔离工作区恒挂沙盒——envMode 再怎么切 direct 也
  /// 不能丢 containment：工作区文件工具的唯一 containment 就是
  /// `paths.sandboxed`（`sandboxed && zone == outside` 才拒绝），direct
  /// 下 sandboxed=false 等于隔离开关悄悄失效。其余情况沿用旧口径：
  /// 未绑定/direct → 不挂；有运行时按状态，无运行时按平台；status() 抛错
  /// 时不能退回 native（native 模式不做 zone 门禁，降级等于放开越权面）。
  static bool resolveSandboxed({
    required Workspace workspace,
    required WorkspaceBinding binding,
    required bool hasRuntime,
    required RuntimeStatus? status,
  }) {
    if (workspace.isolated) return true;
    if (!binding.isBound || workspace.envMode == WorkspaceEnvMode.direct) {
      return false;
    }
    return hasRuntime
        ? (status?.sandboxed ?? (Platform.isAndroid || Platform.isIOS))
        : (Platform.isAndroid || Platform.isIOS);
  }

  static Future<WorkspaceToolContext?> _buildContext({
    required Workspace workspace,
    required WorkspaceBinding binding,
    required String conversationId,
    required WorkspaceRuntimeProvider runtimeProvider,
    required WorkspaceProvider workspaceProvider,
    ExternalMountsProvider? externalMounts,
  }) async {
    late final String hostRoot;
    try {
      final workspaceRoot = await workspaceProvider.hostRootFor(workspace);
      // 根口径唯一化（用户 2026-10-04）：file 族走 ApkWorkspaceBindingService.workDir()，
      // shell 走这里的沙盒 /workspace 挂载。工作台目录优先时两者必须都是它，否则
      // 会出现「shell 写在 A、file 读不到」。无工作台目录时回落到工作区根。
      final resolved = await effectiveWorkRootResolver?.call(
        workspaceRoot: workspaceRoot,
      );
      hostRoot = (resolved == null || resolved.trim().isEmpty)
          ? workspaceRoot
          : resolved.trim();
    } catch (e) {
      debugPrint('Workspace host root unavailable: $e');
      return null;
    }

    final runtime = runtimeProvider.runtime;
    RuntimeStatus? status;
    if (runtime != null) {
      try {
        status = await runtime.status();
      } catch (e) {
        debugPrint('Workspace runtime status failed: $e');
      }
    }
    // 环境模式是**工作区的属性**（P1）：direct = 直连 Android 文件系统（不挂沙盒，
    // 就是用户说的「APK 工作台目录」那套）；sandbox = 挂 Linux 环境。
    //
    // 用户 2026-10-06：**未绑定会话 = 没有挂载虚拟环境**（本地直连）。正常路径上
    // 助手默认工作区已在启动期自动回填，所以「未绑定」只会在用户显式选择「无」
    // 时出现——那种情况下不替他挂沙盒；挂载与否仍由工作区 envMode + 运行时状态决定。
    final sandboxed = resolveSandboxed(
      workspace: workspace,
      binding: binding,
      hasRuntime: runtime != null,
      status: status,
    );

    final sessionDir = await AppDirectories.sessionDir(conversationId);
    final skillsDir = await AppDirectories.getSkillsDirectory();
    // E-M02: 外部挂载两种模式都要带——direct 下文件族走宿主词表，但 shell/
    // 终端仍在 PRoot 里，挂载表（runtimeMounts）缺了 /mounts 就整体不可见。
    final mounts = await externalMounts?.resolveMounts() ?? const <Mount>[];
    final paths = sandboxed
        ? WorkspacePaths.sandboxed(
            workspaceHostRoot: hostRoot,
            sessionHostDir: sessionDir.path,
            skillsHostDir: skillsDir.path,
            externalMounts: mounts,
            loadExternalMounts: externalMounts?.resolveMounts,
          )
        : WorkspacePaths.native(
            workspaceHostRoot: hostRoot,
            sessionHostDir: sessionDir.path,
            skillsHostDir: skillsDir.path,
            externalMounts: mounts,
            loadExternalMounts: externalMounts?.resolveMounts,
          );

    return WorkspaceToolContext(
      workspace: workspace,
      binding: binding,
      paths: paths,
      sessionDir: sessionDir,
      outputsDir: Directory(p.join(sessionDir.path, 'outputs')),
      conversationId: conversationId,
      runtimeStatus: status,
      runtimeRegistered: runtime != null,
      // E-m18: surface failed mounts to tool errors.
      failedMounts: {
        if (externalMounts != null)
          for (final entry in externalMounts.entries)
            if (externalMounts.errorFor(entry.id) != null)
              entry.guestPath: externalMounts.errorFor(entry.id)!,
      },
    );
  }

  /// 轻量解析：这条**会话**绑定的工作区（项目）id + 宿主根目录 + 是否隔离。
  ///
  /// 与 [resolve] 的区别：不起运行时、不建 session 目录、不做路径规划——记忆
  /// 打标/过滤、用量快照 hash 只需要「项目身份」，与 [ProjectScope] 是同一口径。
  ///
  /// 未绑定会话/工作区已删时返回 `(id: null, root: null, isolated: false)`
  /// （按全局处理）；不抛异常（后台任务不该因为工作区解析失败而整轮失败）。
  static Future<({String? id, String? root, bool isolated})>
  resolveConversationProject({
    required String? conversationId,
    required WorkspaceProvider workspaceProvider,
    required ChatService chatService,
  }) async {
    if (conversationId == null || conversationId.isEmpty) {
      return (id: null, root: null, isolated: false);
    }
    try {
      await workspaceProvider.loaded;
    } catch (_) {}
    final conversation = chatService.getConversation(conversationId);
    if (conversation == null) return (id: null, root: null, isolated: false);
    final binding = WorkspaceBinding.fromExtras(conversation.extras);
    if (!binding.isBound) return (id: null, root: null, isolated: false);
    final workspace = workspaceProvider.byId(binding.workspaceId!);
    if (workspace == null) return (id: null, root: null, isolated: false);
    String? root;
    try {
      root = await workspaceProvider.hostRootFor(workspace);
    } catch (e) {
      debugPrint('resolveConversationProject: host root unavailable: $e');
    }
    return (id: workspace.id, root: root, isolated: workspace.isolated);
  }

  /// 同步解析：这条**会话**绑定的工作区 id + 是否隔离（UI 侧默认筛选/过滤用）。
  ///
  /// 与 [resolveConversationProject] 同一口径（会话 extras 绑定 → 工作区表），
  /// 但不算宿主根（不需要 IO），所以是同步的。UI 线程没有工具 zone，
  /// 进程级活动项目在那里只是「上一次生成」的残留、隔离标记恒为 false——
  /// 管理页/助手页要拿「用户现在坐着的工作区」必须走这里（当前会话绑定），
  /// 不能读进程级兜底。
  ///
  /// 未绑定会话 / 工作区已删 / 任一 provider 缺失时返回
  /// `(id: null, isolated: false)`（按全局处理）；不抛异常。
  static ({String? id, bool isolated}) resolveConversationProjectSync({
    required String? conversationId,
    required WorkspaceProvider? workspaceProvider,
    required ChatService? chatService,
  }) {
    if (conversationId == null || conversationId.isEmpty) {
      return (id: null, isolated: false);
    }
    final conversation = chatService?.getConversation(conversationId);
    if (conversation == null) return (id: null, isolated: false);
    final binding = WorkspaceBinding.fromExtras(conversation.extras);
    if (!binding.isBound) return (id: null, isolated: false);
    final workspace = workspaceProvider?.byId(binding.workspaceId!);
    if (workspace == null) return (id: null, isolated: false);
    return (id: workspace.id, isolated: workspace.isolated);
  }

  List<Map<String, dynamic>> buildToolDefinitions(WorkspaceToolContext ctx) {
    // Frida 运行期驱动：把「在沙盒里跑一条命令」接到 frida 工具上（宿主侧注入
    // 不需要它）。环境没装时命令会以 exitCode!=0 返回，frida 那边会转成
    // environment_not_ready + 安装指引，不会假装成功。
    // E-M06: register under this conversation's scope only. A skills-only
    // context has placeholder roots and must not claim the conversation's
    // frida driver either.
    if (!ctx.skillsOnly) {
      FridaToolRuntime.register(
        ctx.conversationId,
        FridaSandboxRuntime(
          exec: (command, {int timeoutMs = 60000}) =>
              _execInSandbox(ctx, command, timeoutMs),
        ),
      );
    }
    if (ctx.skillsOnly) {
      return [
        _fn(
          'read_file',
          [
            'Read a skill file as numbered lines. Use offset/limit to page through long files.',
            'Paths are limited to /skills/...',
          ],
          {
            'path': {
              'type': 'string',
              'description': 'Skill file path under /skills/...',
            },
            'offset': {
              'type': 'integer',
              'description': '1-based line number to start from.',
            },
            'limit': {
              'type': 'integer',
              'description': 'Maximum number of lines to return.',
            },
          },
          ['path'],
        ),
      ];
    }
    return definitions(
      vocab: _pathVocab(ctx.paths),
      outputHint: ctx.paths.sandboxed
          ? '${WorkspacePaths.guestChat}/outputs/<id>.txt'
          : '${ctx.paths.sessionHostDir}/outputs/<id>.txt',
    ).where((definition) {
      final name = (definition['function'] as Map)['name'] as String;
      if (!_enabled(ctx, name)) return false;
      // E-M09 (أ): poll/cancel are meaningless without shell; offer
      // them only alongside it. Execution still allows poll/cancel
      // after shell is toggled off, so a running job can always be
      // retrieved or killed.
      if ((name == 'shell_poll' || name == 'shell_cancel') &&
          !_enabled(ctx, 'shell')) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Shared schemas for execution and the ungated description editor.
  static List<Map<String, dynamic>> definitions({
    List<String> vocab = const ['/workspace', '/chat', '/skills', '/tmp'],
    String outputHint = '/chat/outputs/<id>.txt',
  }) {
    return [
      _fn(
        'shell',
        [
          'Fresh non-interactive $_shellInvocation per call; no cwd/env persists. Chain with &&.',
          if (defaultTargetPlatform == TargetPlatform.android)
            _androidShellHint,
          'Use non-interactive flags (e.g. -y). Output is capped; long output is saved',
          'to $outputHint. Network is available on mobile sandboxes.',
          'For long commands (decompile, build, install) pass background: true: the call',
          'returns immediately with run_id, then shell_poll(run_id) reports progress and',
          'the final result, and shell_cancel(run_id) stops it. A foreground call only',
          'returns when the command exits; no partial output is visible mid-call.',
        ],
        {
          'command': {
            'type': 'string',
            'description': 'Shell command to run with $_shellInvocation.',
          },
          'cwd': {
            'type': 'string',
            'description':
                'Working directory in model path vocabulary (${vocab.join(', ')}).',
          },
          'timeout_seconds': {
            'type': 'integer',
            'description':
                'Command timeout in seconds (default 900, range 1-3600). '
                'Choose a longer timeout for package installs, downloads, builds, '
                'or other long-running commands. Values outside this range are clamped.',
            'default': 900,
            'minimum': 1,
            'maximum': 3600,
          },
          'background': {
            'type': 'boolean',
            'description':
                'Run in the background and return run_id immediately; '
                'poll with shell_poll. Use for commands expected to run '
                'for minutes. The command still dies at timeout_seconds, '
                'when the user presses stop, or on shell_cancel.',
          },
        },
        ['command'],
      ),
      _fn(
        'shell_poll',
        [
          'Check a background shell run started with shell(background: true).',
          'While running: status, elapsed_ms, and the latest output tail.',
          'When finished: the full shell result (exit_code, output, changed_files).',
          'Poll at intervals instead of starting the same command again.',
        ],
        {
          'run_id': {
            'type': 'string',
            'description': 'run_id returned by shell(background: true).',
          },
        },
        ['run_id'],
      ),
      _fn(
        'shell_cancel',
        [
          'Stop a background shell run started with shell(background: true).',
          'Returns once cancellation is requested; shell_poll confirms exit.',
        ],
        {
          'run_id': {
            'type': 'string',
            'description': 'run_id returned by shell(background: true).',
          },
        },
        ['run_id'],
      ),
      _fn(
        'read_file',
        [
          'Read a file as numbered lines. Use offset/limit to page through long files.',
          'Paths: ${vocab.join(', ')}.',
        ],
        {
          'path': {'type': 'string', 'description': 'File path to read.'},
          'offset': {
            'type': 'integer',
            'description': '1-based line number to start from.',
          },
          'limit': {
            'type': 'integer',
            'description': 'Maximum number of lines to return.',
          },
        },
        ['path'],
      ),
      _fn(
        'view_image',
        [
          'View a local image file when visual inspection is needed. Use this for images already on disk.',
          'Paths: ${vocab.join(', ')}. Supports PNG, JPEG, GIF, WebP, and BMP; animated images use the first frame.',
          'Returns image content to inspect. Large images are resized to at most 2048 pixels on the longest edge.',
        ],
        {
          'path': {
            'type': 'string',
            'description': 'Local filesystem path to an image file.',
          },
        },
        ['path'],
      ),
      _fn(
        'write_file',
        [
          'Create or overwrite a file with the given content.',
          'Writable zones: workspace, chat, tmp. Skills are read-only.',
        ],
        {
          'path': {'type': 'string', 'description': 'File path to write.'},
          'content': {'type': 'string', 'description': 'Full file contents.'},
        },
        ['path', 'content'],
      ),
      _fn(
        'edit_file',
        [
          'Replace old_string with new_string. Matching is whitespace-tolerant',
          '(exact, then line-trimmed, then block-anchor). old_string must match a',
          'unique location unless replace_all is true. Read the file before editing.',
        ],
        {
          'path': {'type': 'string', 'description': 'File path to edit.'},
          'old_string': {
            'type': 'string',
            'description': 'Exact or whitespace-tolerant text to find.',
          },
          'new_string': {'type': 'string', 'description': 'Replacement text.'},
          'replace_all': {
            'type': 'boolean',
            'description':
                'Replace every match instead of requiring a unique one.',
          },
        },
        ['path', 'old_string', 'new_string'],
      ),
      _fn(
        'list_dir',
        [
          'List directory entries. Directories are suffixed with /; files include size.',
          'Default path is the current workspace cwd.',
        ],
        {
          'path': {'type': 'string', 'description': 'Directory to list.'},
          'depth': {
            'type': 'integer',
            'description': 'How many directory levels to walk (default 1).',
          },
        },
        const [],
      ),
      _fn(
        'glob',
        [
          'Find files whose relative paths match a glob pattern (e.g. **/*.dart).',
        ],
        {
          'pattern': {
            'type': 'string',
            'description': 'Glob pattern to match.',
          },
          'path': {
            'type': 'string',
            'description': 'Directory to search (default: workspace root).',
          },
        },
        ['pattern'],
      ),
      _fn(
        'grep',
        [
          'Search file contents with a regex (falls back to a literal if invalid).',
        ],
        {
          'pattern': {
            'type': 'string',
            'description': 'Regex or literal to find.',
          },
          'path': {
            'type': 'string',
            'description':
                'File or directory to search (default: workspace root).',
          },
          'ignore_case': {
            'type': 'boolean',
            'description': 'Case-insensitive search.',
          },
          'limit': {
            'type': 'integer',
            'description': 'Maximum matches to return (default 100).',
          },
        },
        ['pattern'],
      ),
    ];
  }

  static String buildPromptFragment(
    WorkspaceToolContext ctx, {
    List<AttachmentInfo> attachments = const [],
    Iterable<String> environmentVariableNames = const [],
  }) {
    if (ctx.skillsOnly) return '';
    final paths = ctx.paths;
    final workspace = paths.sandboxed
        ? WorkspacePaths.guestWorkspace
        : paths.workspaceHostRoot;
    final chat = paths.sandboxed
        ? WorkspacePaths.guestChat
        : paths.sessionHostDir;
    final skills = paths.sandboxed
        ? WorkspacePaths.guestSkills
        : paths.skillsHostDir;
    final tmp = paths.sandboxed ? WorkspacePaths.guestTmp : paths.tmpHostRoot;
    final outputsHint = paths.sandboxed
        ? '${WorkspacePaths.guestChat}/outputs/<id>.txt'
        : '${paths.sessionHostDir}/outputs/<id>.txt';
    final attachDir = paths.sandboxed
        ? '${WorkspacePaths.guestChat}/attachments/'
        : '${paths.sessionHostDir}/attachments/';

    final buf = StringBuffer()
      ..writeln('<workspace>')
      ..writeln('Path zones:')
      ..writeln('- $workspace — project files (writable)')
      ..writeln('- $chat — this chat\'s attachments/ and outputs/ (writable)')
      ..writeln('- $skills — installed skills (read-only)');
    if (paths.sandboxed) {
      final source = defaultTargetPlatform == TargetPlatform.iOS
          ? "from iOS Files (e.g. an Obsidian vault, Downloads, another app's iCloud container)"
          : 'from Environment settings (on-device folders)';
      final readOnly = paths.externalMounts
          .where((mount) => mount.readOnly)
          .map((mount) => mount.guest)
          .join(', ');
      buf.writeln(
        '- ${ExternalMount.root}/<name>/ — user-mounted external folders '
        '$source, shared across workspaces. '
        'Names and availability vary: list ${ExternalMount.root}/ first for external/user files. '
        'File tools reject writes to read-only mounts; respect this in Shell too.'
        '${readOnly.isEmpty ? '' : ' Read-only: $readOnly.'}',
      );
    } else if (paths.externalMounts.isNotEmpty) {
      // E-M02: direct 下外部挂载只在 shell（PRoot guest 词表）里叫
      // /mounts/<name>；文件工具仍走宿主路径。把两套名字都告诉模型，
      // 否则挂载进了 shell 也没人知道。
      for (final mount in paths.externalMounts) {
        buf.writeln(
          '- ${mount.guest} — user-mounted external folder'
          '${mount.readOnly ? ' (read-only)' : ''}; shell guest path, '
          'file tools use the host path ${mount.host}',
        );
      }
    }
    buf
      ..writeln('- $tmp — scratch (writable, ephemeral)')
      ..writeln('cwd: ${ctx.cwd}')
      ..writeln(
        // shell_poll/shell_cancel ride along with shell; listing them
        // here only spends prompt budget (fragment length is capped).
        'Enabled tools: ${toolNames.where((name) => name != 'shell_poll' && name != 'shell_cancel').where(ctx.workspace.isToolEnabled).join(', ')}',
      )
      ..writeln();
    if (ctx.workspace.isToolEnabled('shell')) {
      buf.writeln(
        'shell is one-shot: a fresh non-interactive $_shellInvocation each call. '
        'No cd or env persists. Chain with &&. Use non-interactive flags (-y). '
        'Output is capped; long output is saved to $outputsHint.',
      );
      if (environmentVariableNames.isNotEmpty) {
        buf.writeln(
          'User-configured environment variables are already injected: '
          '${environmentVariableNames.join(', ')}. '
          r'Use $NAME references; do not print or attempt to discover their values.',
        );
      }
    }
    if (ctx.workspace.isToolEnabled('read_file') &&
        ctx.workspace.isToolEnabled('edit_file')) {
      if (ctx.workspace.isToolEnabled('write_file')) {
        buf.writeln(
          'Prefer read_file, edit_file, and write_file over cat/sed.',
        );
      }
      buf.writeln('Always read_file before editing.');
    }
    buf
      ..writeln()
      ..writeln(
        'Cite files as [name](kelivo://workspace/rel/path), outputs as '
        'kelivo://chat/outputs/x.txt, images as ![alt](kelivo://workspace/plot.png). '
        'Percent-encode each path segment (spaces, non-ASCII); raw UTF-8 is also accepted.',
      )
      ..writeln()
      ..writeln(_engineLine(ctx));
    if (attachments.isNotEmpty) {
      buf.writeln();
      buf.writeln('Attachments under $attachDir');
      for (final item in attachments) {
        buf.writeln('- ${item.name} (${item.size} bytes)');
      }
    }
    buf.write('</workspace>');
    return buf.toString();
  }

  Future<Object?> handle(
    WorkspaceToolContext ctx,
    String name,
    Map<String, dynamic> args, {
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
  }) async {
    final environment =
        await loadEnvironment?.call() ?? EnvironmentExecutionConfig();
    final redactor = EnvironmentOutputRedactor(environment);
    final result = await _handle(
      ctx,
      name,
      args,
      toolCallId: toolCallId,
      approvalService: approvalService,
      conversationId: conversationId,
      environment: environment.variables,
      redactor: redactor,
    );
    return redactor.redact(ClientToolResult.fromHandler(result));
  }

  Future<Object?> _handle(
    WorkspaceToolContext ctx,
    String name,
    Map<String, dynamic> args, {
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
    required Map<String, String> environment,
    required EnvironmentOutputRedactor redactor,
  }) async {
    if (ctx.skillsOnly && name != 'read_file') {
      return _errorResult(
        tool: name,
        error: 'skills_only',
        message: 'Only read_file is available without a workspace',
      );
    }
    if (!ctx.skillsOnly && !_enabled(ctx, name)) {
      return _errorResult(
        tool: name,
        error: 'tool_disabled',
        message: 'This tool is disabled for the workspace',
      );
    }
    try {
      ToolCallCancellation.current?.throwIfCancelled();
      await ctx.paths.refreshExternalMounts();
      ToolCallCancellation.current?.throwIfCancelled();
      switch (name) {
        case 'shell':
          return await _handleShell(
            ctx,
            args,
            toolCallId: toolCallId,
            approvalService: approvalService,
            conversationId: conversationId,
            environment: environment,
            redactor: redactor,
          );
        case 'shell_poll':
          return await _handleShellPoll(
            ctx,
            args,
            conversationId: conversationId,
          );
        case 'shell_cancel':
          return await _handleShellCancel(
            ctx,
            args,
            conversationId: conversationId,
          );
        case 'read_file':
          return await _handleReadFile(ctx, args);
        case 'view_image':
          return await _handleViewImage(ctx, args);
        case 'write_file':
          return await _handleWriteFile(
            ctx,
            args,
            toolCallId: toolCallId,
            approvalService: approvalService,
            conversationId: conversationId,
          );
        case 'edit_file':
          return await _handleEditFile(
            ctx,
            args,
            toolCallId: toolCallId,
            approvalService: approvalService,
            conversationId: conversationId,
          );
        case 'list_dir':
          return await _handleListDir(ctx, args);
        case 'glob':
          return await _handleGlob(ctx, args);
        case 'grep':
          return await _handleGrep(ctx, args);
        default:
          return _errorResult(
            tool: name,
            error: 'unknown_tool',
            message: 'Unknown workspace tool: $name',
          );
      }
    } catch (e) {
      return _errorResult(
        tool: name,
        error: 'tool_failed',
        message: e.toString(),
      );
    }
  }

  static String? linkFor(
    ResolvedPath resolved, {
    required WorkspacePaths paths,
  }) {
    switch (resolved.zone) {
      case WorkspaceZone.workspace:
        final rel = WorkspacePaths.relativeToHostRoot(
          paths.workspaceHostRoot,
          resolved.hostPath,
        );
        if (rel == null) return null;
        return 'kelivo://workspace/${KelivoLink.encodePath(rel)}';
      case WorkspaceZone.chat:
        final rel = WorkspacePaths.relativeToHostRoot(
          paths.sessionHostDir,
          resolved.hostPath,
        );
        if (rel == null) return null;
        if (rel == 'attachments' ||
            rel == 'outputs' ||
            rel.startsWith('attachments/') ||
            rel.startsWith('outputs/')) {
          return 'kelivo://chat/${KelivoLink.encodePath(rel)}';
        }
        return 'kelivo://session/${KelivoLink.encodePath(rel)}';
      case WorkspaceZone.skills:
        final rel = WorkspacePaths.relativeToHostRoot(
          paths.skillsHostDir,
          resolved.hostPath,
        );
        if (rel == null) return null;
        return 'kelivo://skills/${KelivoLink.encodePath(rel)}';
      case WorkspaceZone.tmp:
        final rel = WorkspacePaths.relativeToHostRoot(
          paths.tmpHostRoot,
          resolved.hostPath,
        );
        return rel == null
            ? null
            : 'kelivo://tmp/${KelivoLink.encodePath(rel)}';
      case WorkspaceZone.external:
        for (final mount in paths.externalMounts) {
          final rel = WorkspacePaths.relativeToHostRoot(
            mount.host,
            resolved.hostPath,
          );
          if (rel != null && mount.externalId != null) {
            return 'kelivo://mounts/${Uri.encodeComponent(mount.externalId!)}${rel.isEmpty ? '' : '/${KelivoLink.encodePath(rel)}'}';
          }
        }
        return null;
      case WorkspaceZone.outside:
        return null;
    }
  }

  static WorkspaceToolFile _fileFor(
    WorkspaceToolContext ctx,
    ResolvedPath resolved, {
    WorkspaceFileRole role = WorkspaceFileRole.referenced,
    bool isDirectory = false,
  }) => WorkspaceToolFile(
    path: resolved.modelPath,
    link: linkFor(resolved, paths: ctx.paths),
    isDirectory: isDirectory,
    role: role,
    temporary: resolved.zone == WorkspaceZone.tmp,
  );

  static Future<List<WorkspaceToolFile>> _referencedFiles(
    WorkspaceToolContext ctx,
    Iterable<String> paths,
  ) async {
    final files = <WorkspaceToolFile>[];
    final seen = <String>{};
    for (final path in paths.toSet()) {
      try {
        final resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
        final file = _fileFor(
          ctx,
          resolved,
          isDirectory: await FileSystemEntity.isDirectory(resolved.hostPath),
        );
        if (seen.add(file.identity)) files.add(file);
      } on PathResolutionException {
        files.add(WorkspaceToolFile(path: path));
      } on FileSystemException {
        files.add(WorkspaceToolFile(path: path));
      }
    }
    return files;
  }

  Future<Object?> _handleShell(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args, {
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
    required Map<String, String> environment,
    required EnvironmentOutputRedactor redactor,
  }) async {
    const tool = 'shell';
    final cancellation = ToolCallCancellation.current;
    cancellation?.throwIfCancelled();
    final command = _stringArg(args, 'command');
    if (command.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'command is required',
      );
    }

    final runtime = runtimeProvider.runtime;
    RuntimeStatus? status = ctx.runtimeStatus;
    if (runtime != null && status == null) {
      try {
        status = await runtime.status();
      } catch (_) {}
    }
    if (runtime == null || status == null || !status.ready) {
      return _errorResult(
        tool: tool,
        error: 'environment_not_ready',
        message: status?.reason ?? 'Sandbox environment is not ready',
        instruction:
            'tell the user to install/enable the sandbox environment in Settings → Workspace',
        meta: const WorkspaceToolMetadata(
          tool: tool,
          status: 'error',
          code: 'environment_not_ready',
        ),
      );
    }

    final sandboxed = status.sandboxed;
    // E-M01: cwd 词表跟的是**运行时**，不是工作区模式。运行时在 PRoot 里
    // （sandboxed）时必须用 guest 视图解析：direct 模式下 ctx.paths 是宿主
    // 词表，把宿主 cwd（/storage/...）直接交给 PRoot，`-w` 指向 guest 树里
    // 不存在的目录，命令从 `/` 起步 = 看不见工作目录；反过来 guest 的
    // /workspace/... 在宿主词表里又会被判区外。runtimeView() 在 sandboxed
    // 时返回自身。运行时是宿主进程（桌面）时则用 ctx.paths 本身——宿主
    // 进程只认宿主路径，guest 路径在那里不存在。
    final runtimePaths = sandboxed ? ctx.paths.runtimeView() : ctx.paths;
    final needsApproval =
        (ctx.workspace.shellNeedsApproval || !sandboxed) &&
        !ctx.binding.allowAll;
    final denied = await _maybeApprove(
      approvalService,
      needed: needsApproval,
      toolCallId: toolCallId,
      toolName: tool,
      args: args,
      conversationId: conversationId ?? ctx.conversationId,
      // 报错要指名是**哪个工作区**的开关拦的（用户 2026-10-06：改了别的
      // 工作区的开关，MCP 面仍被拒，看着像"开关没效果"）。
      workspaceName: ctx.workspace.name,
    );
    if (denied != null) return denied;

    // 报告 2-2：超时钳位过去是静默的——传 0 被抬到 1s，返回体还不说是钳过的。
    final requestedTimeout = _intArg(args, 'timeout_seconds');
    final timeoutSeconds = (requestedTimeout ?? 900).clamp(1, 3600);
    final timeoutClamped =
        requestedTimeout != null && requestedTimeout != timeoutSeconds;

    // 报告 2-1：cwd 传区外/不存在的路径过去**静默回落**到 /workspace，调用方以为
    // 切过去了。现在显式判定：区外 → invalid_cwd（列出可见分区）；分区内但不存在
    // → cwd_not_found。两者都带 requested/resolved，绝不无声换目录。
    final requestedCwd = _stringArg(args, 'cwd');
    // E-M04: 默认 cwd 的原始值在 binding/workspace 里（ctx.cwd 已被
    // normalizeCwd 静默回落过一次，从那里看不出回落）。从原始值算运行时
    // cwd 并记住是否回落，成功载荷里披露 cwd_fallback + cwd_requested。
    final rawDefaultCwd = ctx.binding.cwd.isNotEmpty
        ? ctx.binding.cwd
        : ctx.workspace.defaultCwd;
    final defaultCwdInfo = sandboxed
        ? ctx.paths.runtimeCwdInfo(rawDefaultCwd)
        : ctx.paths.normalizeCwdInfo(rawDefaultCwd);
    final runtimeDefaultCwd = defaultCwdInfo.cwd;
    final String cwd;
    if (requestedCwd.trim().isEmpty) {
      cwd = runtimeDefaultCwd;
    } else {
      // E-M03: resolve 对区外路径抛 PathResolutionException——过去它在
      // try 之外，异常一路冒泡到 catch-all 变成无分区清单的 tool_failed，
      // invalid_cwd 分支实际不可达。现在解析失败与区外同走 invalid_cwd。
      ResolvedPath? resolvedCwd;
      if (sandboxed && !ctx.paths.sandboxed) {
        // E-M01: direct + PRoot 时模型词表是宿主路径（prompt 里写的就是
        // 宿主根），但 shell 只认 guest。两种词表都收：先按宿主词表解析，
        // 落在可见根内就翻成 guest；不在（或解析抛错）再按 guest 词表试
        // （/workspace/...、/mounts/...）。两边都落空才是 invalid_cwd。
        try {
          final hostResolved = ctx.paths.resolve(requestedCwd, cwd: ctx.cwd);
          if (hostResolved.zone != WorkspaceZone.outside) {
            resolvedCwd = ResolvedPath(
              hostPath: hostResolved.hostPath,
              modelPath: ctx.paths.runtimeCwd(hostResolved.hostPath),
              zone: hostResolved.zone,
            );
          }
        } on PathResolutionException {
          // 宿主词表解析不了，继续试 guest 词表。
        }
      }
      if (resolvedCwd == null) {
        try {
          resolvedCwd = runtimePaths.resolve(
            requestedCwd,
            cwd: runtimeDefaultCwd,
          );
        } on PathResolutionException {
          return _invalidCwdResult(
            command: command,
            requestedCwd: requestedCwd,
            runtimePaths: runtimePaths,
            failedMounts: ctx.failedMounts,
          );
        }
      }
      if (resolvedCwd.zone == WorkspaceZone.outside) {
        return _invalidCwdResult(
          command: command,
          requestedCwd: requestedCwd,
          runtimePaths: runtimePaths,
          failedMounts: ctx.failedMounts,
        );
      }
      cwd = resolvedCwd.modelPath;
      try {
        final hostCwd = await WorkspacePaths.resolveHostPath(
          resolvedCwd.hostPath,
        );
        final type = await FileSystemEntity.type(hostCwd);
        if (type == FileSystemEntityType.notFound) {
          return _errorResult(
            tool: tool,
            error: 'cwd_not_found',
            message:
                'cwd directory does not exist: $requestedCwd (resolved to $cwd)',
            instruction:
                'Confirm the directory with list_dir first, or omit cwd to use the default working directory.',
            meta: WorkspaceToolMetadata(
              tool: tool,
              status: 'error',
              code: 'cwd_not_found',
              command: command,
            ),
          );
        }
        if (type != FileSystemEntityType.directory) {
          return _errorResult(
            tool: tool,
            error: 'cwd_not_a_directory',
            message: 'cwd is not a directory: $requestedCwd (resolved to $cwd)',
            instruction: 'Pass a directory path; use read_file to read a file.',
            meta: WorkspaceToolMetadata(
              tool: tool,
              status: 'error',
              code: 'cwd_not_a_directory',
              command: command,
            ),
          );
        }
      } on PathResolutionException {
        // 解析失败按区外处理，避免把异常当成功。
        return _invalidCwdResult(
          command: command,
          requestedCwd: requestedCwd,
          runtimePaths: runtimePaths,
          failedMounts: ctx.failedMounts,
        );
      }
    }
    final env = <String, String>{
      if (!sandboxed) ...Platform.environment,
      'NO_COLOR': '1',
      'CI': 'true',
      'PAGER': 'cat',
      'TERM': 'dumb',
      'LANG': 'C.UTF-8',
      'HOME': sandboxed ? '/root' : (Platform.environment['HOME'] ?? ''),
      ...environment,
    };

    // E-M09 (أ) background + poll: the tool-call contract returns exactly
    // once per call, so a long command either blocks the call (foreground)
    // or returns run_id immediately and is observed through shell_poll.
    // Semantics, deliberately:
    // - lifetime: process-lifetime only. The job dies at timeout_seconds
    //   (native-enforced, plus the E-M08 watchdog), on shell_cancel, or
    //   when the user presses stop in the generation that started it or
    //   any generation that polled it (see _attachStopButton). If the app
    //   process dies the job record is gone and shell_poll answers
    //   unknown_run; whether the native child survived is a device
    //   question this layer cannot promise either way.
    // - changed_files: snapshot before start, diffed at completion, so it
    //   includes anything changed in the workspace during the whole run
    //   window, not only files this command touched.
    // - caps: at most _maxBackgroundPerConversation running per
    //   conversation and _maxBackgroundTotal overall; finished records
    //   are retained for polling up to _maxRetainedBackgroundJobs.
    final background = _boolArg(args, 'background');
    final runtimeRunId = const Uuid().v4();
    final jobConversationId = conversationId ?? ctx.conversationId;
    if (background) {
      final limit = _backgroundLimitError(jobConversationId);
      if (limit != null) return limit;
    }
    final execution = _executeShell(
      ctx,
      command: command,
      cwd: cwd,
      requestedCwd: requestedCwd,
      rawDefaultCwd: rawDefaultCwd,
      defaultCwdInfo: defaultCwdInfo,
      timeoutSeconds: timeoutSeconds,
      requestedTimeout: requestedTimeout,
      timeoutClamped: timeoutClamped,
      env: env,
      toolCallId: toolCallId,
      conversationId: conversationId,
      runtimeRunId: runtimeRunId,
      runtime: runtime,
      // A background run must not die just because the starting
      // generation ends; the stop button reaches it through the job's
      // attached cancellations instead of the request flag.
      cancellation: background ? null : cancellation,
    );
    if (!background) return execution;
    final job = _BackgroundShellJob(
      runId: runtimeRunId,
      conversationId: jobConversationId,
      workspaceId: ctx.workspace.id,
      toolCallId: toolCallId,
      command: command,
      cwd: cwd,
      timeoutSeconds: timeoutSeconds,
      registry: registry,
      runtime: runtime,
      redactor: redactor,
    );
    _backgroundJobs[runtimeRunId] = job;
    _attachStopButton(job);
    unawaited(
      execution.then(
        (result) {
          // Redact with the start-time environment before storing: the
          // poll that retrieves this may run after the secret left the
          // configuration, and handle() would no longer mask it.
          job.result = redactor.redact(ClientToolResult.fromHandler(result));
          job.done = true;
          _evictFinishedBackgroundJobs();
        },
        onError: (Object error) {
          job.error = error;
          job.done = true;
          _evictFinishedBackgroundJobs();
        },
      ),
    );
    return ClientToolResult(
      jsonEncode(<String, Object?>{
        'ok': true,
        'run_id': runtimeRunId,
        'status': 'running',
        'still_running': true,
        'background': true,
        'command': command,
        'cwd': cwd,
        'timeout_seconds': timeoutSeconds,
        'note':
            'Command is running in the background. Call shell_poll with '
            'this run_id to see progress and the final result; '
            'shell_cancel stops it.',
      }),
      metadata: WorkspaceToolMetadata(
        tool: tool,
        status: 'running',
        command: command,
      ).toJson(),
    );
  }

  /// Foreground/background-shared shell execution: run, buffer, tee,
  /// offload, changed_files, final payload. See _handleShell for the
  /// background lifetime/stop/changed_files semantics.
  Future<Object?> _executeShell(
    WorkspaceToolContext ctx, {
    required String command,
    required String cwd,
    required String requestedCwd,
    required String rawDefaultCwd,
    required ({String cwd, bool fellBack}) defaultCwdInfo,
    required int timeoutSeconds,
    required int? requestedTimeout,
    required bool timeoutClamped,
    required Map<String, String> env,
    required String toolCallId,
    required String? conversationId,
    required String runtimeRunId,
    required WorkspaceRuntime runtime,
    required ToolCallCancellation? cancellation,
  }) async {
    const tool = 'shell';
    // 报告 2-3：落盘件必须是**全量**。这里边跑边把**归一化后**的文本 tee 到两个
    // 临时文件（stdout/stderr 各一，进度条帧替换语义与内联一致），
    // 需要落盘时按顺序拼成完整文件。
    // 放在系统临时目录：会话目录会被文件快照扫描，临时件不该出现在 changed_files。
    //
    // m5（2026-11-24 审计）：tee 文件此前"不设字节上限"，命令刷屏会在
    // 900s 超时内把磁盘写满。每个流最多保留 ToolOutputOffloader.maxFileBytes
    // （落盘件上限，超出的字节落盘时本来就会被丢掉），与 BoundedStreamBuffer
    // 的 head+tail 截断同款思路；截断要记下来（teeTruncated）交给
    // maybeOffload 标注，否则落盘件会谎称"全量"。
    final teeDir = await Directory.systemTemp.createTemp('solab-shell-tee-');
    final stdoutPart = File(p.join(teeDir.path, 'stdout.part'));
    final stderrPart = File(p.join(teeDir.path, 'stderr.part'));
    IOSink? stdoutSink = stdoutPart.openWrite();
    IOSink? stderrSink = stderrPart.openWrite();
    var stdoutTeeBytes = 0;
    var stderrTeeBytes = 0;
    var teeTruncated = false;
    int teeAdd(IOSink? sink, String text, int already) {
      if (sink == null) return already;
      final bytes = utf8.encode(text);
      final remaining = ToolOutputOffloader.maxFileBytes - already;
      if (remaining <= 0) {
        teeTruncated = true;
        return already;
      }
      if (bytes.length <= remaining) {
        sink.add(bytes);
        return already + bytes.length;
      }
      // 与 offloader 的截断同款语义：按字节切（可能切断一个多字节字符，
      // 读出时按 U+FFFD 处理，与落盘件上限处的既有行为一致）。
      sink.add(bytes.sublist(0, remaining));
      teeTruncated = true;
      return already + remaining;
    }

    final run = registry.start(
      toolCallId,
      tool,
      command: command,
      conversationId: conversationId ?? ctx.conversationId,
      // tee 归一化文本（每流上限 maxFileBytes，见上），供落盘用。
      onStdoutText: (text) =>
          stdoutTeeBytes = teeAdd(stdoutSink, text, stdoutTeeBytes),
      onStderrText: (text) =>
          stderrTeeBytes = teeAdd(stderrSink, text, stderrTeeBytes),
      runtimeRunId: runtimeRunId,
    );
    final before = await FileSnapshot.snapshot([
      Directory(ctx.paths.workspaceHostRoot),
      ctx.sessionDir,
    ]);

    CommandExited? exited;
    Object? executionError;
    var executing = false;
    try {
      cancellation?.throwIfCancelled();
      executing = true;
      unawaited(
        cancellation?.cancelled.then((_) async {
          if (executing) await runtime.cancel(runtimeRunId);
        }),
      );
      await for (final event in runtime.run(
        CommandRequest(
          runId: runtimeRunId,
          isCancelled: cancellation?.isCancelled,
          command: command,
          cwd: cwd,
          timeout: Duration(seconds: timeoutSeconds),
          env: env,
          mounts: ctx.paths.runtimeMounts,
        ),
      )) {
        switch (event) {
          case CommandStarted():
            break;
          case CommandOutput(:final kind, :final bytes):
            // tee 由 ShellOutputBuffer.onText 驱动（归一化后），这里只做缓冲。
            if (kind == OutputStreamKind.stdout) {
              run.appendStdout(bytes);
            } else {
              run.appendStderr(bytes);
            }
          case CommandExited():
            exited = event;
        }
      }
    } catch (e) {
      executionError = e;
    } finally {
      executing = false;
      // A failed or cancelled command may still have installed/updated files.
      // Refresh observers without turning a refresh failure into a tool error.
      try {
        await onShellCompleted?.call();
      } catch (error) {
        debugPrint('Workspace post-command refresh failed: $error');
      }
    }

    // E-m22: cancellation before exec registration surfaces as a
    // command_cancelled stream error; that is cancelled, not failed.
    final preStartCancelled =
        exited == null &&
        (cancellation?.isCancelled() == true ||
            executionError.toString().contains('command_cancelled'));
    final runStatus = preStartCancelled
        ? ToolRunStatus.cancelled
        : executionError != null || exited == null
        ? ToolRunStatus.failed
        : exited.cancelled
        ? ToolRunStatus.cancelled
        : exited.timedOut
        ? ToolRunStatus.timedOut
        : exited.exitCode == 0
        ? ToolRunStatus.succeeded
        : ToolRunStatus.failed;
    run.complete(status: runStatus, exitCode: exited?.exitCode);
    // run.complete() 会把 buffer 收尾（close → 残行也 tee 出来），所以 tee 必须在
    // 它之后关闭：否则最后一行不完整（报告 2-3 的「全量」就成了空话）。
    try {
      await stdoutSink.flush();
      await stdoutSink.close();
      await stderrSink.flush();
      await stderrSink.close();
    } catch (_) {
      // 落盘补写失败不影响命令结果；下面按无 tee 文件降级。
    }
    stdoutSink = null;
    stderrSink = null;
    final stdout = run.stdoutSoFar;
    final stderr = run.stderrSoFar;

    final after = await FileSnapshot.snapshot([
      Directory(ctx.paths.workspaceHostRoot),
      ctx.sessionDir,
    ]);
    final changedHost = FileSnapshot.changedSince(before, after);
    final files = <WorkspaceToolFile>[];
    for (final hostPath in changedHost.take(_changedFilesCap)) {
      final modelPath = ctx.paths.toModelPath(hostPath);
      try {
        final resolved = await ctx.paths.resolveReal(modelPath, cwd: cwd);
        if (!await FileSystemEntity.isFile(resolved.hostPath)) continue;
        files.add(
          _fileFor(
            ctx,
            resolved,
            role: before.containsKey(hostPath)
                ? WorkspaceFileRole.modified
                : WorkspaceFileRole.created,
          ),
        );
      } on PathResolutionException {
        files.add(
          WorkspaceToolFile(path: modelPath, role: WorkspaceFileRole.modified),
        );
      } on FileSystemException {
        // A file removed again before collection is not a remaining output.
      }
    }
    final filesTruncated =
        changedHost.length > _changedFilesCap ||
        before.length >= FileSnapshot.defaultMaxEntries ||
        after.length >= FileSnapshot.defaultMaxEntries;

    if (preStartCancelled) {
      try {
        await teeDir.delete(recursive: true);
      } catch (_) {}
      return _errorResult(
        tool: tool,
        error: 'cancelled',
        message: 'Command was cancelled before it started.',
        meta: WorkspaceToolMetadata(
          tool: tool,
          status: 'cancelled',
          code: 'cancelled',
          command: command,
          cancelled: true,
          stdoutPreview: stdout,
          stderrPreview: stderr,
          files: files,
          filesTruncated: filesTruncated,
        ),
      );
    }
    if (executionError != null || exited == null) {
      // E-C1：失败路径不走 maybeOffload，tee 目录在这里清理，避免泄漏。
      try {
        await teeDir.delete(recursive: true);
      } catch (_) {}
      return _errorResult(
        tool: tool,
        error: 'shell_failed',
        message:
            executionError?.toString() ?? 'Command ended without an exit event',
        meta: WorkspaceToolMetadata(
          tool: tool,
          status: 'error',
          code: 'shell_failed',
          command: command,
          stdoutPreview: stdout,
          stderrPreview: stderr,
          files: files,
          filesTruncated: filesTruncated,
        ),
      );
    }

    final offload = await ToolOutputOffloader.maybeOffload(
      toolCallId: toolCallId,
      stdout: stdout,
      stderr: stderr,
      outputsDir: ctx.outputsDir,
      stdoutPartFile: stdoutPart,
      stderrPartFile: stderrPart,
      teeTruncated: teeTruncated,
    );
    // E-C1：tee 目录必须在 maybeOffload 读完 part 文件之后再删——
    // 提前删会让 part 文件不存在，maybeOffload 回退到有界缓冲的 head+tail，
    // 落盘件却仍谎称 output_file_truncated: false。
    // （maybeOffload 的 finally 已删 part 文件；这里只清掉目录本身。）
    try {
      await teeDir.delete(recursive: true);
    } catch (_) {}
    final payload = _shellPayload(offload.modelText);
    payload['exit_code'] = exited.exitCode;
    // 入参被改写就如实回显（报告 2-1/2-2 的口径）。
    if (requestedCwd.trim().isNotEmpty) {
      payload['cwd_requested'] = requestedCwd;
    } else if (defaultCwdInfo.fellBack) {
      // E-M04: 默认 cwd 落在可见根之外、被换回工作区根——执行口径不变，
      // 但必须披露，调用方不能以为命令跑在它以为的目录里。
      payload['cwd_requested'] = rawDefaultCwd;
      payload['cwd_fallback'] = true;
      payload['cwd_fallback_note'] =
          'The configured default cwd is not inside a visible partition, '
          'so the command ran in $cwd instead.';
    }
    payload['cwd'] = cwd;
    payload['timeout_seconds'] = timeoutSeconds;
    if (timeoutClamped) {
      payload['timeout_seconds_requested'] = requestedTimeout;
      payload['timeout_clamped'] = true;
      payload['timeout_note'] =
          'timeout_seconds was clamped to [$timeoutSeconds] (allowed range 1..3600).';
    }
    if (offload.offloadHostPath != null) {
      payload['output_file_bytes'] = offload.fileBytes;
      payload['output_file_truncated'] = offload.fileTruncated;
      payload['output_file_note'] = offload.fileTruncated
          ? 'The spilled file holds the first ${ToolOutputOffloader.maxFileBytes} bytes of the full output, with the omitted amount noted inside the file.'
          : 'The spilled file holds the full output (stdout and stderr concatenated in order).';
    }
    payload['duration_ms'] = exited.duration.inMilliseconds;
    payload['timed_out'] = exited.timedOut;
    payload['cancelled'] = exited.cancelled;
    payload['interrupted'] = exited.interrupted;
    if (run.stdoutTruncated || run.stderrTruncated) {
      payload['truncated'] = true;
    }
    if (files.isNotEmpty) {
      payload['changed_files'] = [for (final file in files) file.path];
    }
    if (filesTruncated) payload['changed_files_truncated'] = true;
    if (offload.offloadHostPath != null) {
      final outputFile = ctx.paths.toModelPath(offload.offloadHostPath!);
      payload['output_file'] = outputFile;
      payload['truncated'] = true;
      final resolved = await ctx.paths.resolveReal(outputFile, cwd: cwd);
      files.add(_fileFor(ctx, resolved, role: WorkspaceFileRole.log));
    }

    final metaStatus = exited.timedOut
        ? 'timeout'
        : exited.cancelled
        ? 'cancelled'
        : 'ok';
    final meta = WorkspaceToolMetadata(
      tool: tool,
      status: metaStatus,
      command: command,
      exitCode: exited.exitCode,
      durationMs: exited.duration.inMilliseconds,
      timedOut: exited.timedOut,
      cancelled: exited.cancelled,
      interrupted: exited.interrupted,
      stdoutPreview: utf16SafeCut(stdout, _previewLimit, keepTail: true),
      stderrPreview: utf16SafeCut(stderr, _previewLimit, keepTail: true),
      files: files,
      filesTruncated: filesTruncated,
      truncated: payload['truncated'] == true,
    );
    await _markToolsUsed(
      ctx,
      conversationId: conversationId,
      status: metaStatus,
    );
    return ClientToolResult(jsonEncode(payload), metadata: meta.toJson());
  }

  // E-M09 (أ): background job store. Static because WorkspaceToolsService
  // is reconstructed per tool call (ToolHandlerService._workspaceTools);
  // the record must survive across instances for shell_poll to find it.
  // This is not the E-M06 silent-capture pattern: every job is keyed by
  // its uuid run_id and poll/cancel verify conversation + workspace
  // scope, answering unknown_run on any mismatch so one conversation can
  // neither observe nor kill another's run.
  static final Map<String, _BackgroundShellJob> _backgroundJobs = {};
  static const int _maxBackgroundPerConversation = 4;
  static const int _maxBackgroundTotal = 16;
  static const int _maxRetainedBackgroundJobs = 32;
  static const int _pollTailMaxChars = 6000;

  ClientToolResult? _backgroundLimitError(String? conversationId) {
    final running = _backgroundJobs.values.where((job) => !job.done);
    final mine = running
        .where((job) => job.conversationId == conversationId)
        .length;
    if (mine < _maxBackgroundPerConversation &&
        running.length < _maxBackgroundTotal) {
      return null;
    }
    return _errorResult(
      tool: 'shell',
      error: 'background_limit',
      message:
          'Too many background shell runs are already running '
          '($mine in this conversation, ${running.length} total; limits '
          '$_maxBackgroundPerConversation per conversation, '
          '$_maxBackgroundTotal total).',
      instruction:
          'shell_poll or shell_cancel an existing run_id first, or run '
          'this command in the foreground.',
    );
  }

  static void _evictFinishedBackgroundJobs() {
    final finished = _backgroundJobs.values.where((job) => job.done).toList();
    while (finished.length > _maxRetainedBackgroundJobs) {
      _backgroundJobs.remove(finished.removeAt(0).runId);
    }
  }

  /// Stop-button semantics: pressing stop in the generation that started
  /// a background run, or in any generation that later polls/cancels it,
  /// kills the run. A generation that never touched the run does not —
  /// there is no conversation-close hook to hang cleanup on, so the
  /// remaining kill paths are shell_cancel and timeout_seconds.
  void _attachStopButton(_BackgroundShellJob job) {
    final cancellation = ToolCallCancellation.current;
    if (cancellation == null || !job.attachedCancellations.add(cancellation)) {
      return;
    }
    unawaited(
      cancellation.cancelled.then((_) async {
        if (job.done) return;
        try {
          await job.runtime.cancel(job.runId);
        } catch (_) {
          // Best-effort: native may already be gone; the E-M08 watchdog
          // still bounds the run at timeout + grace.
        }
      }),
    );
  }

  _BackgroundShellJob? _lookupBackgroundJob(
    WorkspaceToolContext ctx,
    String runId,
    String? conversationId,
  ) {
    final job = _backgroundJobs[runId];
    if (job == null) return null;
    if (job.conversationId != (conversationId ?? ctx.conversationId)) {
      return null;
    }
    if (job.workspaceId != ctx.workspace.id) return null;
    return job;
  }

  ClientToolResult _unknownRunResult(String tool, String runId) {
    return _errorResult(
      tool: tool,
      error: 'unknown_run',
      message:
          'No background shell run with run_id $runId in this '
          'conversation. It may have finished and been evicted, belong '
          'to another conversation, or the app restarted since it '
          'started (background runs are process-lifetime only).',
      instruction:
          'Do not assume the command completed; check its effects '
          '(files/processes) or run it again.',
    );
  }

  Future<Object?> _handleShellPoll(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args, {
    String? conversationId,
  }) async {
    const tool = 'shell_poll';
    final runId = _stringArg(args, 'run_id');
    if (runId.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'run_id is required',
      );
    }
    final job = _lookupBackgroundJob(ctx, runId, conversationId);
    if (job == null) return _unknownRunResult(tool, runId);
    _attachStopButton(job);
    final elapsedMs = DateTime.now().difference(job.startedAt).inMilliseconds;
    if (!job.done) {
      final run = job.registry.of(
        job.toolCallId,
        conversationId: job.conversationId,
      );
      final tail = run == null
          ? ''
          : utf16SafeCut(
              run.tailLines.join('\n'),
              _pollTailMaxChars,
              keepTail: true,
            );
      final payload = <String, Object?>{
        'ok': true,
        'run_id': runId,
        'status': 'running',
        'still_running': true,
        'command': job.command,
        'cwd': job.cwd,
        'elapsed_ms': elapsedMs,
        'timeout_seconds': job.timeoutSeconds,
        'total_output_bytes': run?.totalBytes ?? 0,
        if (run?.lastOutputAt != null)
          'last_output_age_ms': DateTime.now()
              .difference(run!.lastOutputAt!)
              .inMilliseconds,
        'output_tail': tail,
        'note':
            'Still running. Poll again later; do not start the same '
            'command again. shell_cancel stops it.',
      };
      // Mask with the start-time redactor; handle() re-redacts with the
      // poll-time environment on top.
      return job.redactor.redact(
        ClientToolResult(
          jsonEncode(payload),
          metadata: WorkspaceToolMetadata(
            tool: tool,
            status: 'running',
            command: job.command,
            stdoutPreview: utf16SafeCut(tail, _previewLimit, keepTail: true),
          ).toJson(),
        ),
      );
    }
    if (job.error != null) {
      return _errorResult(
        tool: tool,
        error: 'shell_failed',
        message: 'Background shell run failed: ${job.error}',
        meta: WorkspaceToolMetadata(
          tool: tool,
          status: 'error',
          code: 'shell_failed',
          command: job.command,
        ),
      );
    }
    final result = job.result!;
    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(result.content);
      payload = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{'output': result.content};
    } on FormatException {
      payload = <String, dynamic>{'output': result.content};
    }
    payload['run_id'] = runId;
    payload['still_running'] = false;
    payload['elapsed_ms'] = elapsedMs;
    payload.putIfAbsent('status', () => 'finished');
    final meta = result.metadata == null
        ? WorkspaceToolMetadata(tool: tool, status: 'ok', command: job.command)
        : WorkspaceToolMetadata.fromJson(result.metadata!);
    return ClientToolResult(
      jsonEncode(payload),
      metadata: WorkspaceToolMetadata(
        tool: tool,
        status: meta.status,
        code: meta.code,
        files: meta.files,
        filesTruncated: meta.filesTruncated,
        command: meta.command ?? job.command,
        exitCode: meta.exitCode,
        durationMs: meta.durationMs,
        timedOut: meta.timedOut,
        cancelled: meta.cancelled,
        interrupted: meta.interrupted,
        stdoutPreview: meta.stdoutPreview,
        stderrPreview: meta.stderrPreview,
        truncated: meta.truncated,
      ).toJson(),
    );
  }

  Future<Object?> _handleShellCancel(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args, {
    String? conversationId,
  }) async {
    const tool = 'shell_cancel';
    final runId = _stringArg(args, 'run_id');
    if (runId.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'run_id is required',
      );
    }
    final job = _lookupBackgroundJob(ctx, runId, conversationId);
    if (job == null) return _unknownRunResult(tool, runId);
    _attachStopButton(job);
    var cancelRequested = false;
    if (!job.done) {
      try {
        await job.runtime.cancel(job.runId);
        cancelRequested = true;
      } catch (error) {
        return _errorResult(
          tool: tool,
          error: 'shell_cancel_failed',
          message: 'Cancelling background run $runId failed: $error',
          instruction:
              'The run is still bounded by its timeout; shell_poll to '
              'check whether it exited anyway.',
        );
      }
    }
    return ClientToolResult(
      jsonEncode(<String, Object?>{
        'ok': true,
        'run_id': runId,
        'cancel_requested': cancelRequested,
        'still_running': !job.done,
        'command': job.command,
        'note': job.done
            ? 'Run had already finished; shell_poll returns its result.'
            : 'Cancellation requested; shell_poll to confirm exit.',
      }),
      metadata: WorkspaceToolMetadata(
        tool: tool,
        status: job.done ? 'ok' : 'running',
        command: job.command,
      ).toJson(),
    );
  }

  Future<Object?> _handleViewImage(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args,
  ) async {
    const tool = 'view_image';
    final path = args['path'];
    if (path is! String || path.trim().isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'path must be a non-empty string',
      );
    }
    try {
      final resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
      ToolCallCancellation.current?.throwIfCancelled();
      if ((ctx.paths.sandboxed || ctx.outsideZoneReadDenied) &&
          resolved.zone == WorkspaceZone.outside) {
        throw const PathResolutionException(
          'Path is outside the workspace zones and this caller may not '
          'read there. Keep the file inside the workspace, or enable '
          '"Allow reading outside the workspace" in Settings -> MCP '
          'Server.',
        );
      }
      final image = await WorkspaceImage.read(resolved.hostPath);
      ToolCallCancellation.current?.throwIfCancelled();
      final imagesDir = await AppDirectories.getImagesDirectory();
      await imagesDir.create(recursive: true);
      final extension = image.mime == 'image/png' ? 'png' : 'jpg';
      final snapshot = File(
        p.join(imagesDir.path, 'view_image_${const Uuid().v4()}.$extension'),
      );
      await snapshot.writeAsBytes(image.bytes);
      final uri = SandboxPathResolver.canonicalize(snapshot.path);
      await _markToolsUsed(
        ctx,
        conversationId: ctx.conversationId,
        status: 'ok',
      );
      return ClientToolResult(
        'Image (${image.width} x ${image.height}).\n![](${encodeMarkdownImageDestination(uri)})',
        metadata: {
          ...WorkspaceToolMetadata(
            tool: tool,
            status: 'ok',
            path: resolved.modelPath,
            files: [_fileFor(ctx, resolved)],
          ).toJson(),
          kMcpResultMetadataKey: mcpResultMetadata([uri]),
        },
      );
    } on HostFileException catch (e) {
      return _errorResult(
        tool: tool,
        error: 'view_image_failed',
        message: e.message,
      );
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }
  }

  Future<Object?> _handleReadFile(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args,
  ) async {
    const tool = 'read_file';
    final path = _stringArg(args, 'path');
    if (path.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'path is required',
      );
    }
    try {
      final resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
      if (ctx.skillsOnly && resolved.zone != WorkspaceZone.skills) {
        return _errorResult(
          tool: tool,
          error: 'path_outside_skills',
          message: 'read_file is limited to /skills in skills-only mode',
        );
      }
      if ((ctx.paths.sandboxed || ctx.outsideZoneReadDenied) &&
          resolved.zone == WorkspaceZone.outside) {
        return _deniedResult(
          tool: tool,
          error: 'path_outside',
          message:
              'Reads outside the workspace zones are not allowed for '
              'this caller. Keep the file inside the workspace, or '
              'enable "Allow reading outside the workspace" in '
              'Settings -> MCP Server.',
          path: resolved.modelPath,
        );
      }
      final result =
          await HostFileTools(
            ctx.paths,
            denyOutsideZone: ctx.outsideZoneReadDenied,
          ).readFile(
            path,
            offset: _intArg(args, 'offset'),
            limit: _intArg(args, 'limit'),
            cwd: ctx.cwd,
          );
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        path: resolved.modelPath,
        files: [_fileFor(ctx, resolved)],
      );
      if (result.imageBytes != null) {
        final uri = resolved.hostPath;
        await _maybeNoteSkillRead(ctx, resolved);
        await _markToolsUsed(
          ctx,
          conversationId: ctx.conversationId,
          status: 'ok',
        );
        return ClientToolResult(
          '![](${encodeMarkdownImageDestination(uri)})',
          metadata: <String, dynamic>{
            ...meta.toJson(),
            kMcpResultMetadataKey: mcpResultMetadata([uri]),
          },
        );
      }
      if (result.binary) {
        await _maybeNoteSkillRead(ctx, resolved);
        await _markToolsUsed(
          ctx,
          conversationId: ctx.conversationId,
          status: 'ok',
        );
        return ClientToolResult(
          jsonEncode(<String, Object?>{
            'binary': true,
            'hex_preview': result.hexPreview ?? '',
          }),
          metadata: meta.toJson(),
        );
      }
      final text = result.text ?? '';
      final content = result.nextOffset == null
          ? text
          : '$text(more lines: use offset=${result.nextOffset})';
      await _maybeNoteSkillRead(ctx, resolved);
      await _markToolsUsed(
        ctx,
        conversationId: ctx.conversationId,
        status: 'ok',
      );
      return ClientToolResult(content, metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _errorResult(tool: tool, error: 'read_failed', message: e.message);
    } on PathResolutionException catch (e) {
      if (ctx.skillsOnly) {
        return _errorResult(
          tool: tool,
          error: 'path_outside_skills',
          message: e.message,
        );
      }
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }
  }

  Future<Object?> _handleWriteFile(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args, {
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
  }) async {
    const tool = 'write_file';
    final path = _stringArg(args, 'path');
    if (path.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'path is required',
      );
    }
    final content = args.containsKey('content')
        ? args['content']?.toString() ?? ''
        : null;
    if (content == null) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'content is required',
      );
    }
    late final ResolvedPath resolved;
    try {
      resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }

    final denied = await _approveWrite(
      ctx,
      resolved,
      tool: tool,
      args: args,
      toolCallId: toolCallId,
      approvalService: approvalService,
      conversationId: conversationId,
    );
    if (denied != null) return denied;

    try {
      final result = await HostFileTools(
        ctx.paths,
        checkCancelled: ToolCallCancellation.current?.throwIfCancelled,
      ).writeFile(path, content, cwd: ctx.cwd);
      final link = linkFor(resolved, paths: ctx.paths);
      final body = <String, Object?>{
        'ok': true,
        'path': resolved.modelPath,
        'bytes': result.bytes,
        'created': result.created,
        'link': ?link,
      };
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        path: resolved.modelPath,
        files: [
          _fileFor(
            ctx,
            resolved,
            role: result.created
                ? WorkspaceFileRole.created
                : WorkspaceFileRole.modified,
          ),
        ],
        created: result.created,
        bytes: result.bytes,
      );
      await _markToolsUsed(ctx, conversationId: conversationId, status: 'ok');
      return ClientToolResult(jsonEncode(body), metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _hostFileFailure(
        tool: tool,
        error: 'write_failed',
        message: e.message,
      );
    }
  }

  Future<Object?> _handleEditFile(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args, {
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
  }) async {
    const tool = 'edit_file';
    final path = _stringArg(args, 'path');
    if (path.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'path is required',
      );
    }
    if (!args.containsKey('old_string') || !args.containsKey('new_string')) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'old_string and new_string are required',
      );
    }
    late final ResolvedPath resolved;
    try {
      resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }

    final denied = await _approveWrite(
      ctx,
      resolved,
      tool: tool,
      args: args,
      toolCallId: toolCallId,
      approvalService: approvalService,
      conversationId: conversationId,
    );
    if (denied != null) return denied;

    try {
      final result =
          await HostFileTools(
            ctx.paths,
            checkCancelled: ToolCallCancellation.current?.throwIfCancelled,
          ).editFile(
            path,
            args['old_string']?.toString() ?? '',
            args['new_string']?.toString() ?? '',
            replaceAll: _boolArg(args, 'replace_all'),
            cwd: ctx.cwd,
          );
      final link = linkFor(resolved, paths: ctx.paths);
      final body = <String, Object?>{
        'ok': true,
        'path': resolved.modelPath,
        'replacements': result.replacements,
        'strategy': result.strategy,
        'added': result.diff.added,
        'removed': result.diff.removed,
        'link': ?link,
      };
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        path: resolved.modelPath,
        files: [
          _fileFor(
            ctx,
            resolved,
            role: result.changed
                ? WorkspaceFileRole.modified
                : WorkspaceFileRole.referenced,
          ),
        ],
        diff: result.diff.text,
        added: result.diff.added,
        removed: result.diff.removed,
        diffTruncated: result.diff.truncated,
        strategy: result.strategy,
      );
      await _markToolsUsed(ctx, conversationId: conversationId, status: 'ok');
      return ClientToolResult(jsonEncode(body), metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _hostFileFailure(
        tool: tool,
        error: 'edit_failed',
        message: e.message,
      );
    }
  }

  Future<Object?> _handleListDir(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args,
  ) async {
    const tool = 'list_dir';
    final path = _stringArg(args, 'path', fallback: ctx.cwd);
    try {
      final result = await HostFileTools(
        ctx.paths,
        denyOutsideZone: ctx.outsideZoneReadDenied,
      ).listDir(path, depth: _intArg(args, 'depth') ?? 1, cwd: ctx.cwd);
      final lines = <String>[
        for (final entry in result.entries)
          entry.isDirectory ? '${entry.path}/' : '${entry.path}  ${entry.size}',
      ];
      if (result.truncated) lines.add('... truncated');
      ResolvedPath? resolved;
      try {
        resolved = await ctx.paths.resolveReal(path, cwd: ctx.cwd);
      } catch (_) {}
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        path: resolved?.modelPath,
        files: await _referencedFiles(ctx, [
          if (resolved != null) resolved.modelPath,
          for (final entry in result.entries) entry.path,
        ]),
        filesTruncated: result.truncated,
        count: result.entries.length,
        truncated: result.truncated,
      );
      await _markToolsUsed(
        ctx,
        conversationId: ctx.conversationId,
        status: 'ok',
      );
      return ClientToolResult(lines.join('\n'), metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _errorResult(tool: tool, error: 'list_failed', message: e.message);
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }
  }

  Future<Object?> _handleGlob(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args,
  ) async {
    const tool = 'glob';
    final pattern = _stringArg(args, 'pattern');
    if (pattern.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'pattern is required',
      );
    }
    try {
      final result = await HostFileTools(
        ctx.paths,
        denyOutsideZone: ctx.outsideZoneReadDenied,
      ).glob(pattern, path: _optionalString(args, 'path'), cwd: ctx.cwd);
      final lines = List<String>.from(result.paths);
      if (result.truncated) lines.add('... truncated');
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        files: await _referencedFiles(ctx, result.paths),
        filesTruncated: result.truncated,
        count: result.paths.length,
        truncated: result.truncated,
      );
      await _markToolsUsed(
        ctx,
        conversationId: ctx.conversationId,
        status: 'ok',
      );
      return ClientToolResult(lines.join('\n'), metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _errorResult(tool: tool, error: 'glob_failed', message: e.message);
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }
  }

  Future<Object?> _handleGrep(
    WorkspaceToolContext ctx,
    Map<String, dynamic> args,
  ) async {
    const tool = 'grep';
    final pattern = _stringArg(args, 'pattern');
    if (pattern.isEmpty) {
      return _errorResult(
        tool: tool,
        error: 'invalid_arguments',
        message: 'pattern is required',
      );
    }
    try {
      final result =
          await HostFileTools(
            ctx.paths,
            denyOutsideZone: ctx.outsideZoneReadDenied,
          ).grep(
            pattern,
            path: _optionalString(args, 'path'),
            cwd: ctx.cwd,
            ignoreCase: _boolArg(args, 'ignore_case'),
            limit: _intArg(args, 'limit') ?? HostFileTools.defaultGrepLimit,
          );
      final lines = [for (final match in result.matches) match.display];
      if (result.truncated) lines.add('... truncated');
      final meta = WorkspaceToolMetadata(
        tool: tool,
        status: 'ok',
        files: await _referencedFiles(
          ctx,
          result.matches.map((match) => match.path),
        ),
        filesTruncated: result.truncated,
        count: result.matches.length,
        truncated: result.truncated,
      );
      await _markToolsUsed(
        ctx,
        conversationId: ctx.conversationId,
        status: 'ok',
      );
      return ClientToolResult(lines.join('\n'), metadata: meta.toJson());
    } on HostFileException catch (e) {
      return _errorResult(tool: tool, error: 'grep_failed', message: e.message);
    } on PathResolutionException catch (e) {
      return _errorResult(tool: tool, error: 'path_error', message: e.message);
    }
  }

  Future<Object?> _approveWrite(
    WorkspaceToolContext ctx,
    ResolvedPath resolved, {
    required String tool,
    required Map<String, dynamic> args,
    required String toolCallId,
    ToolApprovalService? approvalService,
    String? conversationId,
  }) async {
    // E-M07: skills first — isReadOnlyPath now also covers the skills zone,
    // and its specific error must not be masked as mount_readonly.
    if (resolved.zone == WorkspaceZone.skills) {
      return _deniedResult(
        tool: tool,
        error: 'skills_readonly',
        message: 'The skills zone is read-only',
        path: resolved.modelPath,
      );
    }
    if (ctx.paths.isReadOnlyPath(resolved.hostPath)) {
      return _deniedResult(
        tool: tool,
        error: 'mount_readonly',
        message: 'This external mount is read-only',
        path: resolved.modelPath,
      );
    }
    if (resolved.zone == WorkspaceZone.outside) {
      if (ctx.paths.sandboxed) {
        return _deniedResult(
          tool: tool,
          error: 'path_outside',
          message: 'Writes outside the workspace are not allowed',
          path: resolved.modelPath,
        );
      }
      return _maybeApprove(
        approvalService,
        needed: true,
        toolCallId: toolCallId,
        toolName: tool,
        args: args,
        conversationId: conversationId ?? ctx.conversationId,
        path: resolved.modelPath,
        workspaceName: ctx.workspace.name,
      );
    }
    return null;
  }

  Future<Object?> _maybeApprove(
    ToolApprovalService? approvalService, {
    required bool needed,
    required String toolCallId,
    required String toolName,
    required Map<String, dynamic> args,
    String? conversationId,
    String? path,
    String? workspaceName,
  }) async {
    ToolCallCancellation.current?.throwIfCancelled();
    if (!needed) return null;
    final name = (workspaceName ?? '').trim();
    final where = name.isEmpty ? 'this workspace' : 'workspace "$name"';
    if (approvalService == null) {
      // MCP 面没有批准通道。过去这里回 approval_denied + "User denied the
      // tool call"，把「没人可问」说成「你拒绝了」——真机实测调用方据此误判
      // （2026-10-05）。独立错误码 + 指名到具体工作区的指引。
      return _deniedResult(
        tool: toolName,
        error: 'approval_unavailable',
        message:
            '$where has "Ask before running terminal commands" enabled, but the current caller (MCP)'
            'has no approval channel, so no confirmation dialog can be shown. Turn off that switch in Settings → Workspace → $where and'
            'retry, or run this tool from the in-app chat instead.',
        path: path,
      );
    }
    final id = toolCallId.trim().isEmpty
        ? '${toolName}_${DateTime.now().microsecondsSinceEpoch}'
        : toolCallId;
    final result = await approvalService.requestApproval(
      toolCallId: id,
      toolName: toolName,
      arguments: args,
      conversationId: conversationId,
    );
    if (result.approved) return null;
    return _deniedResult(
      tool: toolName,
      error: 'approval_denied',
      message: result.denyReason ?? 'User denied the tool call',
      path: path,
    );
  }

  Future<void> _markToolsUsed(
    WorkspaceToolContext ctx, {
    String? conversationId,
    required String status,
  }) async {
    if (ctx.skillsOnly) return;
    if (status != 'ok') return;
    if (ctx.binding.toolsUsed) return;
    final id = conversationId ?? ctx.conversationId;
    if (id == null || id.isEmpty) return;
    try {
      await updateConversationExtras?.call(id, (extras) {
        final current = WorkspaceBinding.fromExtras(extras);
        if (current.workspaceId != ctx.binding.workspaceId) return extras;
        return WorkspaceBinding(
          workspaceId: current.workspaceId,
          cwd: current.cwd,
          toolsUsed: true,
          allowAll: current.allowAll,
        ).applyTo(extras);
      });
      await touchLastUsed?.call(ctx.workspace.id);
    } catch (e) {
      debugPrint('Failed to mark workspace tools used: $e');
    }
  }

  /// E-M03: `invalid_cwd` 的唯一构造口——区外判定与解析抛错共用，
  /// 保证两条路径都带可见分区清单，而不是一条结构化、一条 tool_failed。
  static ClientToolResult _invalidCwdResult({
    required String command,
    required String requestedCwd,
    required WorkspacePaths runtimePaths,
    Map<String, String> failedMounts = const {},
  }) {
    final guest = runtimePaths.sandboxed;
    // E-m18: name the failed mount when the cwd is under one.
    for (final entry in failedMounts.entries) {
      if (requestedCwd == entry.key ||
          requestedCwd.startsWith('${entry.key}/')) {
        return _errorResult(
          tool: 'shell',
          error: 'external_mount_unavailable',
          message:
              'External mount ${entry.key} is unavailable: ${entry.value}. '
              'Fix or remove it in Environment settings > External mounts.',
          instruction:
              'Do not retry under ${entry.key} until the mount is fixed; '
              'use /workspace or another available partition.',
          meta: WorkspaceToolMetadata(
            tool: 'shell',
            status: 'error',
            code: 'external_mount_unavailable',
            command: command,
          ),
        );
      }
    }
    return _errorResult(
      tool: 'shell',
      error: 'invalid_cwd',
      message: guest
          ? 'cwd is not inside a sandbox-visible partition: $requestedCwd. '
                'Available partitions: /workspace (workspace), /chat '
                '(conversation directory), /tmp, /skills, '
                '/mounts/<external mount>.'
          : 'cwd is not inside a workspace-visible directory: $requestedCwd. '
                'Available directories: ${runtimePaths.workspaceHostRoot} '
                '(workspace), ${runtimePaths.sessionHostDir} (conversation '
                'directory), ${runtimePaths.tmpHostRoot}, '
                '${runtimePaths.skillsHostDir}, and any external mount.',
      instruction: guest
          ? 'Pass a path inside a partition, or omit cwd to use the default '
                'working directory; do not pass system paths from the '
                'rootfs (/etc, /usr).'
          : 'Pass a path inside one of those directories, or omit cwd to '
                'use the default working directory.',
      meta: WorkspaceToolMetadata(
        tool: 'shell',
        status: 'error',
        code: 'invalid_cwd',
        command: command,
      ),
    );
  }

  static ClientToolResult _errorResult({
    required String tool,
    required String error,
    required String message,
    String? instruction,
    WorkspaceToolMetadata? meta,
  }) {
    return ClientToolResult(
      jsonEncode(<String, Object?>{
        'type': 'tool_error',
        // F-39（2026-10-04）：E 形补 ok/code/recoverable——过去只有
        // type+error 字符串，只读 `ok` 或只读 `code` 的失败判定拿不到信号。
        'ok': false,
        'code': error,
        'recoverable': false,
        'error': error,
        'displayCode': error,
        'message': message,
        'tool': tool,
        'instruction': ?instruction,
      }),
      metadata:
          (meta ??
                  WorkspaceToolMetadata(
                    tool: tool,
                    status: 'error',
                    code: error,
                  ))
              .toJson(),
    );
  }

  static ClientToolResult _deniedResult({
    required String tool,
    required String error,
    required String message,
    String? path,
  }) {
    return ClientToolResult(
      jsonEncode(<String, Object?>{
        'type': 'tool_error',
        'ok': false,
        'code': error,
        'recoverable': false,
        'error': error,
        'displayCode': error,
        'message': message,
        'tool': tool,
      }),
      metadata: WorkspaceToolMetadata(
        tool: tool,
        status: 'denied',
        code: error,
        path: path,
      ).toJson(),
    );
  }

  static ClientToolResult _hostFileFailure({
    required String tool,
    required String error,
    required String message,
  }) {
    return ClientToolResult(
      jsonEncode(<String, Object?>{
        'error': error,
        'displayCode': error,
        'message': message,
      }),
      metadata: WorkspaceToolMetadata(
        tool: tool,
        status: 'error',
        code: error,
      ).toJson(),
    );
  }

  static Map<String, dynamic> _fn(
    String name,
    List<String> description,
    Map<String, dynamic> properties,
    List<String> required,
  ) {
    return <String, dynamic>{
      'type': 'function',
      'function': <String, dynamic>{
        'name': name,
        if (name == 'view_image') 'strict': false,
        'description': description.join(' '),
        'parameters': <String, dynamic>{
          'type': 'object',
          'properties': properties,
          if (name == 'view_image') 'additionalProperties': false,
          if (required.isNotEmpty) 'required': required,
        },
      },
    };
  }

  static List<String> _pathVocab(WorkspacePaths paths) {
    if (paths.sandboxed) {
      return [
        WorkspacePaths.guestWorkspace,
        WorkspacePaths.guestChat,
        WorkspacePaths.guestSkills,
        WorkspacePaths.guestTmp,
        ExternalMount.root,
      ];
    }
    return [
      paths.workspaceHostRoot,
      paths.sessionHostDir,
      paths.skillsHostDir,
      paths.tmpHostRoot,
    ];
  }

  static String _engineLine(WorkspaceToolContext ctx) {
    final status = ctx.runtimeStatus;
    if (!ctx.runtimeRegistered || status == null || !status.ready) {
      return 'Sandbox environment not installed — `shell` will fail until the user installs it';
    }
    switch (status.engine) {
      case 'proot':
        return 'Engine: Linux (PRoot); check /etc/os-release for distro';
      case 'ish':
        return 'Engine: Alpine (iSH)';
      case 'process':
      case 'fake':
        return 'Engine: native shell';
      default:
        return 'Engine: ${status.engine}';
    }
  }

  static Map<String, dynamic> _shellPayload(String modelText) {
    final jsonLine = modelText.split('\n').first;
    try {
      final decoded = jsonDecode(jsonLine);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{'stdout': modelText, 'stderr': ''};
  }

  Future<void> _maybeNoteSkillRead(
    WorkspaceToolContext ctx,
    ResolvedPath resolved,
  ) async {
    if (onSkillRead == null) return;
    if (resolved.zone != WorkspaceZone.skills) return;
    final base = p.basename(resolved.hostPath.replaceAll('\\', '/'));
    final modelBase = p.posix.basename(
      resolved.modelPath.replaceAll('\\', '/'),
    );
    // Windows path canonicalization lowercases SKILL.md along with its parents.
    if (base.toLowerCase() != 'skill.md' &&
        modelBase.toLowerCase() != 'skill.md') {
      return;
    }
    final skillId = _skillIdUnderSkillsRoot(ctx, resolved);
    if (skillId == null || skillId.isEmpty) return;
    try {
      await onSkillRead!(skillId);
    } catch (e) {
      debugPrint('onSkillRead failed: $e');
    }
  }

  static String? _skillIdUnderSkillsRoot(
    WorkspaceToolContext ctx,
    ResolvedPath resolved,
  ) {
    final model = resolved.modelPath.replaceAll('\\', '/');
    const prefix = '${WorkspacePaths.guestSkills}/';
    if (model.startsWith(prefix)) {
      final rel = model.substring(prefix.length);
      if (rel.isEmpty) return null;
      return rel.split('/').first;
    }
    final rel = WorkspacePaths.relativeToHostRoot(
      ctx.paths.skillsHostDir,
      resolved.hostPath,
    );
    if (rel != null && rel.isNotEmpty) {
      return rel.replaceAll('\\', '/').split('/').first;
    }
    try {
      final root = p.canonicalize(
        Directory(ctx.paths.skillsHostDir).resolveSymbolicLinksSync(),
      );
      final host = p.canonicalize(
        File(resolved.hostPath).resolveSymbolicLinksSync(),
      );
      if (p.isWithin(root, host)) {
        return p
            .relative(host, from: root)
            .replaceAll('\\', '/')
            .split('/')
            .first;
      }
    } catch (_) {}
    return null;
  }

  static String _stringArg(
    Map<String, dynamic> args,
    String key, {
    String fallback = '',
  }) {
    final value = args[key];
    if (value == null) return fallback;
    return value.toString();
  }

  static String? _optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    final text = value.toString();
    return text.isEmpty ? null : text;
  }

  static int? _intArg(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static bool _boolArg(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }

  /// 在沙盒里跑一条命令并把输出收齐（Frida 运行期驱动的执行口）。
  ///
  /// 与 `shell` 工具复用同一个 runtime.run(...)：同一个环境、同一套 mounts，
  /// 不新开旁路。命令字符串由调用方（FridaSandboxRuntime）拼装，路径全是常量。
  Future<FridaExecResult> _execInSandbox(
    WorkspaceToolContext ctx,
    String command,
    int timeoutMs,
  ) async {
    final runtime = runtimeProvider.runtime;
    if (runtime == null) {
      return const FridaExecResult(
        exitCode: 127,
        stderr: 'sandbox runtime is not registered',
      );
    }
    // E-m13: bounded buffers (was unbounded StringBuffers), the
    // configured environment (was empty), and stop-button
    // cancellation wired to runtime.cancel. Final-result redaction
    // already happens in handle() for the frida tool result.
    const cap = 256 * 1024;
    final stdout = StringBuffer();
    final stderr = StringBuffer();
    var stdoutTruncated = false;
    var stderrTruncated = false;
    void appendCapped(StringBuffer buffer, String text, bool isStdout) {
      if (buffer.length >= cap) {
        if (isStdout) {
          stdoutTruncated = true;
        } else {
          stderrTruncated = true;
        }
        return;
      }
      final room = cap - buffer.length;
      if (text.length > room) {
        buffer.write(text.substring(0, room));
        if (isStdout) {
          stdoutTruncated = true;
        } else {
          stderrTruncated = true;
        }
      } else {
        buffer.write(text);
      }
    }

    var exitCode = -1;
    final runId = 'frida-${DateTime.now().microsecondsSinceEpoch}';
    final cancellation = ToolCallCancellation.current;
    var executing = true;
    unawaited(
      cancellation?.cancelled.then((_) async {
        if (executing) await runtime.cancel(runId);
      }),
    );
    try {
      final environment =
          await loadEnvironment?.call() ?? EnvironmentExecutionConfig();
      await for (final event in runtime.run(
        CommandRequest(
          runId: runId,
          isCancelled: cancellation?.isCancelled,
          command: command,
          // 与 shell 同一口径：运行时只认 guest 词表。
          cwd: ctx.paths.runtimeCwd(ctx.cwd),
          timeout: Duration(milliseconds: timeoutMs),
          env: environment.variables,
          mounts: ctx.paths.runtimeMounts,
        ),
      )) {
        switch (event) {
          case CommandOutput(:final kind, :final bytes):
            final text = utf8.decode(bytes, allowMalformed: true);
            if (kind == OutputStreamKind.stdout) {
              appendCapped(stdout, text, true);
            } else {
              appendCapped(stderr, text, false);
            }
          case CommandExited():
            exitCode = event.exitCode;
          default:
            break;
        }
      }
    } catch (error) {
      appendCapped(stderr, error.toString(), false);
    } finally {
      executing = false;
    }
    return FridaExecResult(
      exitCode: exitCode,
      stdout:
          stdout.toString() +
          (stdoutTruncated ? '\n[stdout truncated at 256 KiB]' : ''),
      stderr:
          stderr.toString() +
          (stderrTruncated ? '\n[stderr truncated at 256 KiB]' : ''),
    );
  }
}

/// One background shell run (E-M09 (أ)). See _handleShell for lifetime,
/// stop-button, and changed_files semantics.
class _BackgroundShellJob {
  _BackgroundShellJob({
    required this.runId,
    required this.conversationId,
    required this.workspaceId,
    required this.toolCallId,
    required this.command,
    required this.cwd,
    required this.timeoutSeconds,
    required this.registry,
    required this.runtime,
    required this.redactor,
  }) : startedAt = DateTime.now();

  final String runId;
  final String? conversationId;
  final String workspaceId;
  final String toolCallId;
  final String command;
  final String cwd;
  final int timeoutSeconds;
  final ToolRunRegistry registry;
  final WorkspaceRuntime runtime;
  final EnvironmentOutputRedactor redactor;
  final DateTime startedAt;
  final Set<ToolCallCancellation> attachedCancellations = {};

  bool done = false;
  ClientToolResult? result;
  Object? error;
}
