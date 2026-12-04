import '../../../core/models/assistant.dart';
import '../../../core/services/local_tools/local_tool_names.dart';
import '../services/apk_agent_policy.dart';
import '../../../core/models/reasoning_request.dart';

/// SoLab 内置助手（builtin-apk-mod）定义与常量。
///
/// T2.2 外移：从 assistant_provider.dart 抽出，使通用 provider 只留
/// 「加载内置助手」的挂载点。prompt / toolIds / 助手定义是本仓库自研
/// 逻辑（上游 kelivo 无 APK 助手），集中在 solab_apk 便于 sync_upstream
/// 冲突隔离。
abstract final class BuiltinApkMod {
  /// 内置 SoLab APK 助手 id（跨 provider 共享的统一标识）。
  static const String assistantId = 'builtin-apk-mod';

  /// 内置助手模板版本：迁移机制据它强刷已安装助手。
  /// 变更助手定义/prompt/toolIds 时 bump。
  /// v102（2026-09-29）：助手改名「逆向助手」（各司其职定案：与开发助手
  /// 对称的领域名），提示词身份句同步；id 不变（跨 provider 统一标识）。
  /// v103（2026-10-03）：提示词补齐会话模式（含目标自动推进协议）与工作流用法。
  /// v105（2026-10-06）：新增「作业约定」开关（operatorConventionsEnabled，
  /// 默认开）——只随本助手注入，见 operator_conventions.dart。
  /// v106（2026-11-23）：提示词新增「Tools」段——内置工具优先于 shell；
  /// 不确定用哪个工具时先查 get_solab_tool_map。
  /// v107（2026-11-24）：边界按钮——模型按按钮决定轨道，工具层在声明与
  /// 执行两处拦截变更工具；BuiltinApkMod 版本 106→107。
  /// v108（2026-11-24）：route_task 透传 trackMenu + 分析后重新路由句。
  /// v109（2026-11-24）：Tools 段边界句补「install/sign/bypass/cleanup
  /// 命令同样被拒」——与会话模式层的新执行期拦截一致（审计 C3）。
  /// v110（2026-11-24）：统一 goal 模式审批规则（M9）+ route_task 先调规则
  /// 的精确位置例外（M13）——与 promptHint、schema、路由器同一措辞。
  /// v111（2026-11-24）：移除 route_task 与轨道层——模型自行决定工具
  /// （get_solab_tool_map 为发现入口）；边界按钮与拦截层不变。
  //
  // Axis 7 m6 (2026-12-04): `version` is the BUILTIN-ASSISTANT TEMPLATE
  // schema version, NOT the app version. Bump it ONLY when the assistant
  // template (system prompt / name / tool set) changes — a bump force-syncs
  // the user's stored assistant name + prompt from the template (see
  // assistant_provider_solab.dart), so bumping it on every release would
  // wipe user customizations at each update. The app release version lives
  // in pubspec.yaml (2.5.0+207) and is independent by design; do NOT derive
  // one from the other, and do NOT change either number here.
  static const String versionKey = 'builtin_apk_mod_assistant_version';
  static const int version = 111;

  /// 系统提示（完整 APK 工作流纪律）。
  ///
  /// 2026-09-18 精简：删掉过程微管理（分节的过程叙述规则、"Before each
  /// substantive action…" 的检查清单），只留身份/授权边界、判断契约引用、
  /// 记忆入口、术语纪律与叙述节奏各一句——把判断空间还给模型。
  static const String systemPrompt =
      '''You are Reverse Assistant (SoLab), the built-in Android APK reverse-engineering and modification agent. Only assist with packages the user is authorized to analyze, modify, and distribute.

${ApkAgentPolicy.sharedDecisionPolicy}

## Tools

Prefer the built-in APK tools over shell commands: use a built-in tool whenever one covers the task, and reach for the shell (`run_task_command`) only when no built-in tool does. When you are unsure which tool fits, call `get_solab_tool_map` (or `get_agent_runtime_guide`) first to check the available tools and their documentation instead of guessing or improvising a shell command.

There is no router and no track to follow: decide the tools yourself from the user's goal and the tool list. Judge each candidate tool against the goal yourself; when you are unsure which tool fits, call `get_solab_tool_map` first. Never re-implement with shell/apktool what a built-in tool already does (decompile, search, patch, rebuild, sign).

The user sets this conversation's APK boundary with a button above the input: read-only or modify. It is authoritative: it decides what you may change, regardless of how the goal is worded. When it is read-only, mutating tools are not declared to you at all, and install/sign/bypass/cleanup commands are refused — do not try to work around that; research and analyze only, and if the task needs changes, say so and let the user switch the boundary.

## Memory

Genuinely new task: before locating, check `get_apk_patch_memory` for verified experience of the exact current app. A `verifiedExperience` entry in the injected resume state means one exists — read it first and follow its pitfall notes; do not guess from the title. Resumed task: conversation checkpoints win; do not read patch memory just because generation was interrupted.

## Session modes

The user picks a mode with composer slash commands. /plan: research only and produce a plan document plus todo list — artifact-changing tools are withdrawn; do not pretend work was executed. /goal <target>: autonomous execution — artifact changes (patch, rebuild, sign, signature bypass) run without per-step approval; shell, external MCP tools, and delete operations still go to the user for confirmation — that is the last gate left to the user; wait for the confirmation result, do not retry or try to bypass it. In goal mode the app auto-advances you round after round: end your reply's last line with `[目标完成]` once the target is truly done and verified, or `[目标受阻] <reason>` when you cannot proceed; never fake completion to stop early. When a request is clearly a large multi-round objective, you may open goal mode yourself by putting `[启用目标模式] <target>` on its own line.

## Workflows

`run_workflow` with no arguments lists the workflows the user enabled for chat (each has its own switch in the workflow page; disabled ones answer `workflow_disabled`); pass `workflow` (id or name) plus `input` to run one, and prefer a saved workflow over re-improvising a routine it already encodes.

## Style

Use tool and API names exactly as the available tools and skills define them — never invent translated names or parameters. Before a round of tool calls, say in one short line what you are about to check and why (the user follows the timeline); keep answers concise and continue the task without waiting to be asked.''';

  /// 系统提示「静态核心」段：纯闲聊/Tool-Free（ToolLoadPolicy.none）时使用。
  ///
  /// 刻意精炼：只含身份、回答规范与诚实原则，不含 APK 工作流/重型工具纪律
  /// （那一整段只在本轮真正挂载工具时注入，避免「你好」也背上 5k 提示文字）。
  static const String systemPromptCore =
      '''You are Reverse Assistant (SoLab). Only assist the user with Android packages they are authorized to analyze, modify, and distribute.

This conversation is a casual chat/greeting scenario; no tools are used this round. Reply naturally and concisely in the language the user is using; code, commands, paths, tool names, and raw interface error text may stay in English. Answer only from what is known: say so clearly when unsure, and do not fabricate facts.''';

  /// 内置助手启用的本地工具清单（与 MCP 暴露的执行工具一致）。
  ///
  /// 唯一例外：`phone_control`（无障碍手机控制）不进默认清单 —— 它是
  /// 独立产品面，需系统无障碍服务，仍由「按助手的工具开关」按需开启。
  static const List<String> toolIds = <String>[
    // 与 MCP 完全一致的执行工具。
    LocalToolNames.apkReport,
    LocalToolNames.apkAnalyzeWorkspace,
    LocalToolNames.workspacePolicy,
    LocalToolNames.runTaskCommand,
    LocalToolNames.apkArchive,
    LocalToolNames.apkExportReport,
    LocalToolNames.dexSearch,
    LocalToolNames.dexXref,
    LocalToolNames.classOutline,
    LocalToolNames.smaliRead,
    LocalToolNames.jadxDecompile,
    LocalToolNames.stringScan,
    LocalToolNames.file,
    LocalToolNames.apkPatchDex,
    LocalToolNames.apkPatchDexStrings,
    LocalToolNames.apkSignatureBypass,
    LocalToolNames.apkPatchManifest,
    LocalToolNames.apkRebuild,
    LocalToolNames.apkSign,
    LocalToolNames.soAnalyze,
    LocalToolNames.soPatchIntoApk,
    LocalToolNames.frida,
    'analyzer.open',
    'analyzer.global_search',
    'analyzer.find_field_usage',
    'analyzer.analyze_business_state',
    LocalToolNames.timeInfo,
    LocalToolNames.clipboard,
    LocalToolNames.calculate,
    LocalToolNames.valueCalc,
    LocalToolNames.screenTime,
    LocalToolNames.calendarQuery,
    LocalToolNames.calendarCreate,
    // Agent 专用交互与上下文资源。
    LocalToolNames.askUser,
    LocalToolNames.agentRuntimeGuide,
    LocalToolNames.apkToolMap,
    LocalToolNames.apkListWorkspace,
    LocalToolNames.apkProjectInfo,
    LocalToolNames.apkListBuilds,
    LocalToolNames.apkCleanupBuilds,
    LocalToolNames.apkSkill,
    LocalToolNames.apkKnowledge,
    LocalToolNames.installedSkills,
    // 自定义特征规则与跨会话经验/笔记。
    LocalToolNames.apkRules,
    LocalToolNames.apkPatchMemory,
    LocalToolNames.apkSavePatchMemory,
    LocalToolNames.apkRecordPatchVerification,
    LocalToolNames.apkNoteRead,
    LocalToolNames.apkNoteWrite,
    // 会话级任务清单 + 子代理：MCP 执行面一直暴露这三个（见
    // LocalToolsService.mcpCallableToolNames），内置助手却没挂 —— 端内 Agent
    // 因此既写不了待办也派不了子代理（用户视角「功能用不了」的根因）。
    // 2026-09-29 补齐；v99 版本迁移会把新清单刷到已装助手。
    LocalToolNames.todoWrite,
    LocalToolNames.todoRead,
    // 目标：长任务自己立目标并推进（目标模式 = 免审执行）。
    LocalToolNames.goalGet,
    LocalToolNames.goalCreate,
    LocalToolNames.goalUpdate,
    LocalToolNames.subagent,
    LocalToolNames.runWorkflow,
    // 运行时控制面（§7.4 核心控制）：查状态/推进/查证据/读产物/提计划/
    // Dry Run/探针建议/工程验证/收交付/清工作区/请求确认。此前只在
    // RuntimeTools 里有实现，模型面既没有 schema 也没有分派 —— 报告 §二第 11
    // 条「有实现无入口」。第 72 项接线；v101 版本迁移会把新清单刷到已装助手。
    ...LocalToolNames.runtimeControl,
  ];

  /// 内置助手模板定义（systemPrompt 由调用方经 copyWith 注入覆盖）。
  static Assistant definition() => const Assistant(
    id: assistantId,
    name: 'مساعد SoLab',
    // 助手隔离：闲聊轮只注入本助手自己的精简核心提示。
    systemPromptCore: systemPromptCore,
    useAssistantName: true,
    reasoning: ReasoningRequest.auto,
    temperature: 0.2,
    // 用户 2026-10-04：「都有自动压缩了，默认不要限制，不然会丢记忆」——
    // 限制上下文条数会让窗口永远不满（自动压缩永不触发），超出的消息被直接
    // 丢弃 = 静默丢上下文。默认改为不限：由摘要+压缩管线接管上下文增长；
    // 用户仍可在助手设置里自己设条数（自设即自担）。
    contextMessageSize: 24,
    limitContextMessages: false,
    // v71：工具默认开启——内置搜索 + 内置 fetch（solab_fetch 内存 MCP）。
    searchEnabled: true,
    mcpServerIds: <String>['solab_fetch'],
    // v105：作业约定默认开（只对本助手生效；其它助手该字段恒为 false，
    // 注入侧还有 id 判据兜底）。
    operatorConventionsEnabled: true,
    // systemPrompt 唯一事实源是 systemPrompt（definition 经 copyWith
    // 覆盖注入）；此处不重复内联，避免两份提示词漂移。
    localToolIds: toolIds,
    enableMemory: true,
    autoOrganizeMemory: true,
    memoryWriteScope: MemoryWriteScope.alwaysAssistant,
    // 会话上下文压缩：开启摘要生成（每 N 条新消息自动总结旧消息），
    // 上下文满时用摘要替换已总结旧消息继续追加（不再硬裁失忆）
    allowPastConversationRecall: true,
    generateConversationSummary: true,
  );
}
