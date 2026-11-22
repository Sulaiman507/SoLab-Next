import '../../../l10n/app_localizations.dart';
import 'local_tool_names.dart';

enum LocalToolTier { tier0, tier1, tier2, tier3 }

/// 资源占用类型（2026-09-21 自检 D1/D2 的架构定案）。
///
/// 为什么要有这个字段：lane 原先按"工具白名单"分组，**没声明 readOnly 的一律落进
/// 写 lane**——于是剪贴板挂起会锁死整条写链路、纯计算工具被连坐（D1/D2 的病灶）。
/// 现在按资源维度分类，且**新工具必须在这里声明自己占什么**：不声明就是
/// `unclassified`，会被一致性测试挡住，而不是默默挤进写 lane。
enum ToolResourceClass {
  /// 纯计算/纯本地信息：不占内存、不碰文件、不做设备 IO，不进任何互斥 lane。
  computeOnly,

  /// 设备 IO：走平台通道（剪贴板/TTS/询问用户）。超时只是"通道没回"，
  /// 没有僵尸原生命令占内存，所以只需短硬超时、不需要冷却隔离。
  deviceIo,

  /// 重内存：整包解析/分析类，需与其它重内存工具互斥。
  memoryHeavy,

  /// 文件写锁：写类工具，需与其它写操作串行。
  fileWrite,

  /// 未分类（默认）。落进写 lane —— 声明遗漏会被一致性测试发现。
  unclassified,
}

class LocalToolSpec {
  const LocalToolSpec({
    required this.name,
    required this.title,
    required this.subtitle,
    this.tiers = const <LocalToolTier>{},
    this.tracks = const <String>{},
    this.readOnly = false,
    this.marksCompletion = false,
    this.deviceGated = false,
    this.resourceClass = ToolResourceClass.unclassified,
  });

  final String name;
  final String title;
  final String subtitle;
  final Set<LocalToolTier> tiers;
  final Set<String> tracks;
  final bool readOnly;
  final bool marksCompletion;
  final bool deviceGated;

  /// 资源占用类型：lane 调度据此分流（见 [ToolResourceClass]）。
  final ToolResourceClass resourceClass;
}

abstract final class LocalToolRegistry {
  static const flutterVip = 'flutterVip';
  static const dexNative = 'dexNative';
  static const soAnalysis = 'soAnalysis';
  static const fileOps = 'fileOps';

  static const List<LocalToolSpec> specs = <LocalToolSpec>[
    LocalToolSpec(
      name: LocalToolNames.timeInfo,
      title: 'Time Info',
      subtitle: 'Read the device date, weekday, time, timezone, UTC offset, and timestamp.',
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.clipboard,
      title: 'Clipboard',
      subtitle: 'Read or write plain text from the device clipboard when explicitly needed.',
      resourceClass: ToolResourceClass.deviceIo,
    ),
    LocalToolSpec(
      name: LocalToolNames.textToSpeech,
      title: 'Text to Speech',
      subtitle: 'Let the assistant read text aloud with the configured TTS playback.',
      resourceClass: ToolResourceClass.deviceIo,
    ),
    LocalToolSpec(
      name: LocalToolNames.askUser,
      title: 'Ask User',
      subtitle: 'Let the assistant ask short questions and continue after you answer.',
      tiers: {LocalToolTier.tier0},
      resourceClass: ToolResourceClass.deviceIo,
    ),
    LocalToolSpec(
      name: LocalToolNames.calculate,
      title: 'Calculator',
      subtitle: 'Evaluate mathematical expressions, supports + - * / power sqrt sin cos etc.',
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.valueCalc,
      title: 'Numeric Calculation',
      subtitle: 'Radix/bitwise ops, byte order, encoding/decoding',
      // tier1：改包全过程都要用（补丁值换算、机器码解析、混淆串解码），
      // 但不该进纯聊天轮次。
      tiers: {LocalToolTier.tier1},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.screenTime,
      title: 'Screen Time',
      subtitle: 'Query app screen usage on this device, requires the Usage access permission.',
      deviceGated: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.phoneControl,
      title: 'Phone Control',
      subtitle: 'Accessibility screen reading and tapping (needs system authorization)',
      deviceGated: true,
      resourceClass: ToolResourceClass.deviceIo,
    ),
    LocalToolSpec(
      name: LocalToolNames.calendarQuery,
      title: 'Query Calendar',
      subtitle: 'Read calendar events on this device, requires the calendar permission.',
      deviceGated: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.calendarCreate,
      title: 'Create Event',
      subtitle: 'Create calendar events on this device with your confirmation, requires the calendar permission.',
      deviceGated: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkReport,
      title: 'Read Current APK Report',
      subtitle: 'Read the locally saved analysis result from the workbench on demand',
      tiers: {LocalToolTier.tier1},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkSkill,
      title: 'SoLab Skill',
      subtitle: 'Read the built-in analysis, rule-review, and modification-plan flows',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkKnowledge,
      title: 'APK Knowledge',
      subtitle: 'Read enabled knowledge entries by routing topic',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.installedSkills,
      title: 'Installed Skills',
      subtitle: 'Read the supplementary instruction skills the user installed',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.agentRuntimeGuide,
      title: 'Runtime Capability List',
      subtitle: 'Confirm the injections, memory, world books, and tools enabled this run',
      tiers: {LocalToolTier.tier0},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkProjectInfo,
      title: 'APK Project Info',
      subtitle: 'Check that the report\'s source APK matches the workspace-bound APK',
      tiers: {LocalToolTier.tier0},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkRules,
      title: 'Rule Library',
      subtitle: 'List APK feature rules',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkPatchDex,
      title: 'DEX Modification',
      subtitle: 'Empty/flip methods, timestamps, etc. (needs preview + confirmation)',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkPatchDexStrings,
      title: 'DEX String Replacement',
      subtitle: 'Second-fast const-string text/URL replacement (needs preview + confirmation)',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkSignatureBypass,
      title: 'Signature Check Bypass',
      subtitle: 'Standalone signature-compatibility injection (normal / original-package mode)',
      tiers: {LocalToolTier.tier2},
      // 2026-09-15：四条轨道全给——它是任何改包链的交付前置，按轨道剥掉
      // 会让「分析完再改」的会话在写回时无路可走（真机连续三轮挂不上）。
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      marksCompletion: false,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkPatchManifest,
      title: 'Manifest Modification',
      subtitle: 'Permission cleanup and component adjustments (needs preview + confirmation)',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkToolMap,
      title: 'Tool Map',
      subtitle: 'Capabilities and trigger signals of all local APK tools',
      tiers: {LocalToolTier.tier0},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkPatchMemory,
      title: 'Patch Experience Lookup',
      subtitle: 'Match past experience by vendor + packer + engine fingerprint',
      tiers: {LocalToolTier.tier1},
      // MCP 面也暴露（只读）：真机实测发现外部 Agent 无法按文件指纹
      // 识别「已是验证成品的基线包」，导致从原始包重做。lookupArtifactPath
      // 反查走内容 sha256，MCP 调用方同样需要这个入口。
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkSavePatchMemory,
      title: 'Save Patch Experience',
      subtitle: 'After success, record the minimal change in one sentence',
      tiers: {LocalToolTier.tier3},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkRecordPatchVerification,
      title: 'Record Verification Result',
      subtitle: 'Record whether install verification passed or failed',
      tiers: {LocalToolTier.tier3},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkListBuilds,
      title: 'Artifact List',
      subtitle: 'List generated intermediate packages',
      tiers: {LocalToolTier.tier0},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkCleanupBuilds,
      title: 'Artifact Cleanup',
      subtitle: 'Clear cache and orphaned intermediate artifacts (needs preview + confirmation)',
      // tier0 常驻：与配对的 apkListBuilds 同层——无 tier 工具不进任何
      // 声明列表（冒烟实测连续 3 轮 unknown_function）。
      tiers: {LocalToolTier.tier0},
      readOnly: false,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkNoteRead,
      title: 'Read Patch Notes',
      subtitle: 'Read the current session\'s pending-verification modifications',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkNoteWrite,
      title: 'Write Patch Notes',
      subtitle: 'Record conclusions about modification locations',
      tiers: {LocalToolTier.tier3},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkListWorkspace,
      title: 'Workspace APK List',
      subtitle: 'List APKs in the working directory',
      tiers: {LocalToolTier.tier0},
    ),
    LocalToolSpec(
      name: LocalToolNames.apkAnalyzeWorkspace,
      title: 'Workspace APK Analysis',
      subtitle: 'Automatically analyze and save the current report',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.workspacePolicy,
      title: 'Workspace Policy',
      subtitle: 'Which paths can be touched and which need confirmation',
      // tier1：任何 APK 任务起步都可能需要它（外部 agent 尤其），进纯聊天轮无意义。
      tiers: {LocalToolTier.tier1},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.runTaskCommand,
      title: 'Task Command Runner',
      subtitle: 'Class-B fixed-chain programmatic probes (FIELD_STATE_LOCATE)',
      tiers: {LocalToolTier.tier2},
      tracks: {LocalToolRegistry.dexNative},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkArchive,
      title: 'APK File Browser',
      subtitle: 'Browse pages, preview entries, and read signing certificates',
      tiers: {LocalToolTier.tier1},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkExportReport,
      title: 'Export APK Report',
      subtitle: 'Save the current analysis report to the working directory',
      tiers: {LocalToolTier.tier1},
    ),
    LocalToolSpec(
      name: LocalToolNames.jadxDecompile,
      title: 'Jadx Decompile',
      subtitle: 'DEX to Java source',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkSign,
      title: 'APK Signing',
      subtitle: 'Built-in keys v1/v2/v3',
      tiers: {LocalToolTier.tier2, LocalToolTier.tier3},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.apkRebuild,
      title: 'APK Rebuild',
      subtitle: 'Full APKEditor rebuild',
      tiers: {LocalToolTier.tier2},
      tracks: {dexNative, soAnalysis, fileOps},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.dexSearch,
      title: 'Dex Lookup',
      subtitle: 'DexKit anti-obfuscation lookup',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.stringScan,
      title: 'String Scan',
      subtitle: 'Sensitive information',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.dexXref,
      title: 'DEX Call Graph',
      subtitle: 'Who calls me / who I call',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.classOutline,
      title: 'Class Outline',
      subtitle: 'Browse obfuscated classes',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.smaliRead,
      title: 'Smali Reader',
      subtitle: 'Read smali by method',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.soAnalyze,
      title: 'SO Analysis',
      subtitle: 'Rizin / LIEF / Unidbg engines',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, soAnalysis},
    ),
    LocalToolSpec(
      name: LocalToolNames.soPatchIntoApk,
      title: 'SO Write-Back',
      subtitle: 'Write patch artifacts back into the APK in one step',
      tiers: {LocalToolTier.tier2},
      // 2026-09-15：dexNative/fileOps 轨也要有——只有 dexNative 时
      // 「写回」这一步没有任何工具可用。
      tracks: {flutterVip, soAnalysis, dexNative, fileOps},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.frida,
      title: 'Frida Dynamic Instrumentation',
      subtitle: 'Gadget fetch / injected APK (no root)',
      // 注入是宿主侧能力（不需要 Linux 沙盒）；运行期驱动
      // （open/hook/call/read/backtrace）在沙盒侧，未装沙盒时明确报不可用。
      tiers: {LocalToolTier.tier2},
      tracks: {soAnalysis, dexNative},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.subagent,
      title: 'Subagent',
      subtitle: 'Delegate one standalone task to a subagent (research / review / re-check)',
      // tier0（用户 2026-09-29 真机实测回归）：能力策略段按「助手配置了
      // subagent」就承诺可派发，而 tier1 只有 apk_task 轮才挂载——闲聊轮
      // 策略段与工具面脱节，模型照提示承诺派发却调不到（判据 19/25/63/65:
      // 点名的调用必须真实存在于当前工具面）。升 tier0 常驻，与
      // localToolIds 求交后只有挂了它的助手受影响。
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.runWorkflow,
      title: 'Workflow',
      subtitle: 'Run a saved workflow (AI-generated / HTTP / text orchestration)',
      // tier0 常驻（同 subagent）：策略段点名了它就必须真实存在于工具面。
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      // 工作流本身不改工作区文件（节点能力另受各自限制），按只读登记；
      // 资源占用 unclassified：它可能发起网络与模型调用，交给 lane 保守调度。
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.todoWrite,
      title: 'Task List (Write)',
      subtitle: 'Replace the current session\'s whole task list',
      // tier0：同 subagent——/plan 的产出规格要求 todo_write 登记计划，
      // 闲聊轮不挂载就又是空头支票。
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.goalGet,
      title: 'Read Goal',
      subtitle: 'Read back the current session\'s goal and status',
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.goalCreate,
      title: 'Create Goal',
      subtitle: 'Write a goal and enter goal mode (executes without review)',
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
    ),
    LocalToolSpec(
      name: LocalToolNames.goalUpdate,
      title: 'Advance Goal',
      subtitle: 'Change goal / pause / resume / complete',
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      marksCompletion: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.todoRead,
      title: 'Task List (Read)',
      subtitle: 'Read back the current session\'s task list',
      // tier0：与 todoWrite 同进退（只读配套）。
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
    ),
    LocalToolSpec(
      name: LocalToolNames.file,
      title: 'Files',
      subtitle: 'Working-directory file operations',
      // tier0（用户 2026-09-29 真机实测回归）：/plan 的计划落点承诺「file
      // 写入 plans/ 目录」，tier2（轨道 fileOps）闲聊轮挂不上——承诺与
      // 工具面脱节。写入仍受审批/计划模式拦截约束（kMutatingToolNames
      // 已把 file 摘出变更名单，plan 模式下只读约束由 promptHint 表达）。
      tiers: {LocalToolTier.tier0},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
    ),
    LocalToolSpec(
      name: LocalToolNames.routeTask,
      title: 'Task Router',
      subtitle: 'Tool / skill / memory decisions',
      tiers: {LocalToolTier.tier0},
      readOnly: true,
    ),
    // ---- 运行时控制面（§7.4）：查状态、问用户、读产物、看证据 ----
    LocalToolSpec(
      name: LocalToolNames.taskStatus,
      title: 'Task Status',
      subtitle: 'See phase, remaining budget, evidence, and open conflicts',
      tiers: {LocalToolTier.tier0},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.taskUpdate,
      title: 'Advance Task Status',
      subtitle: 'Request a phase advance (the system decides whether it truly advances, per entry conditions)',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.evidenceQuery,
      title: 'Query Evidence',
      subtitle: 'Look up registered evidence and sources by level',
      tiers: {LocalToolTier.tier0},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.artifactRead,
      title: 'Read Artifact',
      subtitle: 'Read artifact files in the task workspace (large files get a continuation token)',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.patchPlan,
      title: 'Register Modification Plan',
      subtitle: 'Structured plan: goal / actions / basis / preview / risks / rollback',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.dryRunPatch,
      title: 'Pre-Modification Check',
      subtitle: 'Dry-run a registered plan (real modification is blocked if it fails)',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.planProbes,
      title: 'Probe Suggestions',
      subtitle: 'Rank the next probes by the most-missing evidence (with cost)',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.verifyApk,
      title: 'Engineering Verification',
      subtitle: 'Artifact parseable / SHA-256 / signature / installable; mark NOT VERIFIED when not achievable',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      marksCompletion: true,
      resourceClass: ToolResourceClass.memoryHeavy,
    ),
    LocalToolSpec(
      name: LocalToolNames.collectDelivery,
      title: 'Prepare Delivery',
      subtitle: 'List finished products, compute hashes, summarize unverified items',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      marksCompletion: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
    LocalToolSpec(
      name: LocalToolNames.workspaceCleanup,
      title: 'Clean Workspace',
      subtitle: 'Clear intermediate artifacts (keep the original APK and finished products)',
      tiers: {LocalToolTier.tier2},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      marksCompletion: true,
      resourceClass: ToolResourceClass.fileWrite,
    ),
    LocalToolSpec(
      name: LocalToolNames.requestConfirmation,
      title: 'Request User Confirmation',
      subtitle: 'Wait for confirmation on high risk / unclear goal / conflicting evidence',
      tiers: {LocalToolTier.tier1},
      tracks: {flutterVip, dexNative, soAnalysis, fileOps},
      readOnly: true,
      resourceClass: ToolResourceClass.computeOnly,
    ),
  ];

  static final Map<String, ({String title, String subtitle})> uiMetadata =
      Map<String, ({String title, String subtitle})>.unmodifiable({
        for (final spec in specs)
          spec.name: (title: spec.title, subtitle: spec.subtitle),
      });

  /// Localized titles/subtitles for the assistant settings local-tools tab.
  ///
  /// [uiMetadata] keeps the English titles (also used for the MCP tool map);
  /// use this when a locale is available.
  /// TODO(ar-sweep): switch kLocalToolUiMetadata and the settings tab to this.
  static Map<String, ({String title, String subtitle})> localizedUiMetadata(
    AppLocalizations l10n,
  ) {
    ({String title, String subtitle}) entry(String name) {
      switch (name) {
        case LocalToolNames.valueCalc:
          return (
            title: l10n.assistantEditLocalToolValueCalcTitle,
            subtitle: l10n.assistantEditLocalToolValueCalcSubtitle,
          );
        case LocalToolNames.phoneControl:
          return (
            title: l10n.assistantEditLocalToolPhoneControlTitle,
            subtitle: l10n.assistantEditLocalToolPhoneControlSubtitle,
          );
        case LocalToolNames.apkReport:
          return (
            title: l10n.assistantEditLocalToolApkReportTitle,
            subtitle: l10n.assistantEditLocalToolApkReportSubtitle,
          );
        case LocalToolNames.apkSkill:
          return (
            title: l10n.assistantEditLocalToolApkSkillTitle,
            subtitle: l10n.assistantEditLocalToolApkSkillSubtitle,
          );
        case LocalToolNames.apkKnowledge:
          return (
            title: l10n.assistantEditLocalToolApkKnowledgeTitle,
            subtitle: l10n.assistantEditLocalToolApkKnowledgeSubtitle,
          );
        case LocalToolNames.installedSkills:
          return (
            title: l10n.assistantEditLocalToolInstalledSkillsTitle,
            subtitle: l10n.assistantEditLocalToolInstalledSkillsSubtitle,
          );
        case LocalToolNames.agentRuntimeGuide:
          return (
            title: l10n.assistantEditLocalToolAgentRuntimeGuideTitle,
            subtitle: l10n.assistantEditLocalToolAgentRuntimeGuideSubtitle,
          );
        case LocalToolNames.apkProjectInfo:
          return (
            title: l10n.assistantEditLocalToolApkProjectInfoTitle,
            subtitle: l10n.assistantEditLocalToolApkProjectInfoSubtitle,
          );
        case LocalToolNames.apkRules:
          return (
            title: l10n.assistantEditLocalToolApkRulesTitle,
            subtitle: l10n.assistantEditLocalToolApkRulesSubtitle,
          );
        case LocalToolNames.apkPatchDex:
          return (
            title: l10n.assistantEditLocalToolApkPatchDexTitle,
            subtitle: l10n.assistantEditLocalToolApkPatchDexSubtitle,
          );
        case LocalToolNames.apkPatchDexStrings:
          return (
            title: l10n.assistantEditLocalToolApkPatchDexStringsTitle,
            subtitle: l10n.assistantEditLocalToolApkPatchDexStringsSubtitle,
          );
        case LocalToolNames.apkSignatureBypass:
          return (
            title: l10n.assistantEditLocalToolApkSignatureBypassTitle,
            subtitle: l10n.assistantEditLocalToolApkSignatureBypassSubtitle,
          );
        case LocalToolNames.apkPatchManifest:
          return (
            title: l10n.assistantEditLocalToolApkPatchManifestTitle,
            subtitle: l10n.assistantEditLocalToolApkPatchManifestSubtitle,
          );
        case LocalToolNames.apkToolMap:
          return (
            title: l10n.assistantEditLocalToolApkToolMapTitle,
            subtitle: l10n.assistantEditLocalToolApkToolMapSubtitle,
          );
        case LocalToolNames.apkPatchMemory:
          return (
            title: l10n.assistantEditLocalToolApkPatchMemoryTitle,
            subtitle: l10n.assistantEditLocalToolApkPatchMemorySubtitle,
          );
        case LocalToolNames.apkSavePatchMemory:
          return (
            title: l10n.assistantEditLocalToolApkSavePatchMemoryTitle,
            subtitle: l10n.assistantEditLocalToolApkSavePatchMemorySubtitle,
          );
        case LocalToolNames.apkRecordPatchVerification:
          return (
            title: l10n.assistantEditLocalToolApkRecordPatchVerificationTitle,
            subtitle: l10n.assistantEditLocalToolApkRecordPatchVerificationSubtitle,
          );
        case LocalToolNames.apkListBuilds:
          return (
            title: l10n.assistantEditLocalToolApkListBuildsTitle,
            subtitle: l10n.assistantEditLocalToolApkListBuildsSubtitle,
          );
        case LocalToolNames.apkCleanupBuilds:
          return (
            title: l10n.assistantEditLocalToolApkCleanupBuildsTitle,
            subtitle: l10n.assistantEditLocalToolApkCleanupBuildsSubtitle,
          );
        case LocalToolNames.apkNoteRead:
          return (
            title: l10n.assistantEditLocalToolApkNoteReadTitle,
            subtitle: l10n.assistantEditLocalToolApkNoteReadSubtitle,
          );
        case LocalToolNames.apkNoteWrite:
          return (
            title: l10n.assistantEditLocalToolApkNoteWriteTitle,
            subtitle: l10n.assistantEditLocalToolApkNoteWriteSubtitle,
          );
        case LocalToolNames.apkListWorkspace:
          return (
            title: l10n.assistantEditLocalToolApkListWorkspaceTitle,
            subtitle: l10n.assistantEditLocalToolApkListWorkspaceSubtitle,
          );
        case LocalToolNames.apkAnalyzeWorkspace:
          return (
            title: l10n.assistantEditLocalToolApkAnalyzeWorkspaceTitle,
            subtitle: l10n.assistantEditLocalToolApkAnalyzeWorkspaceSubtitle,
          );
        case LocalToolNames.workspacePolicy:
          return (
            title: l10n.assistantEditLocalToolWorkspacePolicyTitle,
            subtitle: l10n.assistantEditLocalToolWorkspacePolicySubtitle,
          );
        case LocalToolNames.runTaskCommand:
          return (
            title: l10n.assistantEditLocalToolRunTaskCommandTitle,
            subtitle: l10n.assistantEditLocalToolRunTaskCommandSubtitle,
          );
        case LocalToolNames.apkArchive:
          return (
            title: l10n.assistantEditLocalToolApkArchiveTitle,
            subtitle: l10n.assistantEditLocalToolApkArchiveSubtitle,
          );
        case LocalToolNames.apkExportReport:
          return (
            title: l10n.assistantEditLocalToolApkExportReportTitle,
            subtitle: l10n.assistantEditLocalToolApkExportReportSubtitle,
          );
        case LocalToolNames.jadxDecompile:
          return (
            title: l10n.assistantEditLocalToolJadxDecompileTitle,
            subtitle: l10n.assistantEditLocalToolJadxDecompileSubtitle,
          );
        case LocalToolNames.apkSign:
          return (
            title: l10n.assistantEditLocalToolApkSignTitle,
            subtitle: l10n.assistantEditLocalToolApkSignSubtitle,
          );
        case LocalToolNames.apkRebuild:
          return (
            title: l10n.assistantEditLocalToolApkRebuildTitle,
            subtitle: l10n.assistantEditLocalToolApkRebuildSubtitle,
          );
        case LocalToolNames.dexSearch:
          return (
            title: l10n.assistantEditLocalToolDexSearchTitle,
            subtitle: l10n.assistantEditLocalToolDexSearchSubtitle,
          );
        case LocalToolNames.stringScan:
          return (
            title: l10n.assistantEditLocalToolStringScanTitle,
            subtitle: l10n.assistantEditLocalToolStringScanSubtitle,
          );
        case LocalToolNames.dexXref:
          return (
            title: l10n.assistantEditLocalToolDexXrefTitle,
            subtitle: l10n.assistantEditLocalToolDexXrefSubtitle,
          );
        case LocalToolNames.classOutline:
          return (
            title: l10n.assistantEditLocalToolClassOutlineTitle,
            subtitle: l10n.assistantEditLocalToolClassOutlineSubtitle,
          );
        case LocalToolNames.smaliRead:
          return (
            title: l10n.assistantEditLocalToolSmaliReadTitle,
            subtitle: l10n.assistantEditLocalToolSmaliReadSubtitle,
          );
        case LocalToolNames.soAnalyze:
          return (
            title: l10n.assistantEditLocalToolSoAnalyzeTitle,
            subtitle: l10n.assistantEditLocalToolSoAnalyzeSubtitle,
          );
        case LocalToolNames.soPatchIntoApk:
          return (
            title: l10n.assistantEditLocalToolSoPatchIntoApkTitle,
            subtitle: l10n.assistantEditLocalToolSoPatchIntoApkSubtitle,
          );
        case LocalToolNames.frida:
          return (
            title: l10n.assistantEditLocalToolFridaTitle,
            subtitle: l10n.assistantEditLocalToolFridaSubtitle,
          );
        case LocalToolNames.subagent:
          return (
            title: l10n.assistantEditLocalToolSubagentTitle,
            subtitle: l10n.assistantEditLocalToolSubagentSubtitle,
          );
        case LocalToolNames.runWorkflow:
          return (
            title: l10n.assistantEditLocalToolRunWorkflowTitle,
            subtitle: l10n.assistantEditLocalToolRunWorkflowSubtitle,
          );
        case LocalToolNames.todoWrite:
          return (
            title: l10n.assistantEditLocalToolTodoWriteTitle,
            subtitle: l10n.assistantEditLocalToolTodoWriteSubtitle,
          );
        case LocalToolNames.goalGet:
          return (
            title: l10n.assistantEditLocalToolGoalGetTitle,
            subtitle: l10n.assistantEditLocalToolGoalGetSubtitle,
          );
        case LocalToolNames.goalCreate:
          return (
            title: l10n.assistantEditLocalToolGoalCreateTitle,
            subtitle: l10n.assistantEditLocalToolGoalCreateSubtitle,
          );
        case LocalToolNames.goalUpdate:
          return (
            title: l10n.assistantEditLocalToolGoalUpdateTitle,
            subtitle: l10n.assistantEditLocalToolGoalUpdateSubtitle,
          );
        case LocalToolNames.todoRead:
          return (
            title: l10n.assistantEditLocalToolTodoReadTitle,
            subtitle: l10n.assistantEditLocalToolTodoReadSubtitle,
          );
        case LocalToolNames.file:
          return (
            title: l10n.assistantEditLocalToolFileTitle,
            subtitle: l10n.assistantEditLocalToolFileSubtitle,
          );
        case LocalToolNames.routeTask:
          return (
            title: l10n.assistantEditLocalToolRouteTaskTitle,
            subtitle: l10n.assistantEditLocalToolRouteTaskSubtitle,
          );
        case LocalToolNames.taskStatus:
          return (
            title: l10n.assistantEditLocalToolTaskStatusTitle,
            subtitle: l10n.assistantEditLocalToolTaskStatusSubtitle,
          );
        case LocalToolNames.taskUpdate:
          return (
            title: l10n.assistantEditLocalToolTaskUpdateTitle,
            subtitle: l10n.assistantEditLocalToolTaskUpdateSubtitle,
          );
        case LocalToolNames.evidenceQuery:
          return (
            title: l10n.assistantEditLocalToolEvidenceQueryTitle,
            subtitle: l10n.assistantEditLocalToolEvidenceQuerySubtitle,
          );
        case LocalToolNames.artifactRead:
          return (
            title: l10n.assistantEditLocalToolArtifactReadTitle,
            subtitle: l10n.assistantEditLocalToolArtifactReadSubtitle,
          );
        case LocalToolNames.patchPlan:
          return (
            title: l10n.assistantEditLocalToolPatchPlanTitle,
            subtitle: l10n.assistantEditLocalToolPatchPlanSubtitle,
          );
        case LocalToolNames.dryRunPatch:
          return (
            title: l10n.assistantEditLocalToolDryRunPatchTitle,
            subtitle: l10n.assistantEditLocalToolDryRunPatchSubtitle,
          );
        case LocalToolNames.planProbes:
          return (
            title: l10n.assistantEditLocalToolPlanProbesTitle,
            subtitle: l10n.assistantEditLocalToolPlanProbesSubtitle,
          );
        case LocalToolNames.verifyApk:
          return (
            title: l10n.assistantEditLocalToolVerifyApkTitle,
            subtitle: l10n.assistantEditLocalToolVerifyApkSubtitle,
          );
        case LocalToolNames.collectDelivery:
          return (
            title: l10n.assistantEditLocalToolCollectDeliveryTitle,
            subtitle: l10n.assistantEditLocalToolCollectDeliverySubtitle,
          );
        case LocalToolNames.workspaceCleanup:
          return (
            title: l10n.assistantEditLocalToolWorkspaceCleanupTitle,
            subtitle: l10n.assistantEditLocalToolWorkspaceCleanupSubtitle,
          );
        case LocalToolNames.requestConfirmation:
          return (
            title: l10n.assistantEditLocalToolRequestConfirmationTitle,
            subtitle: l10n.assistantEditLocalToolRequestConfirmationSubtitle,
          );
        case LocalToolNames.timeInfo:
          return (
            title: l10n.assistantEditLocalToolTimeInfoTitle,
            subtitle: l10n.assistantEditLocalToolTimeInfoSubtitle,
          );
        case LocalToolNames.clipboard:
          return (
            title: l10n.assistantEditLocalToolClipboardTitle,
            subtitle: l10n.assistantEditLocalToolClipboardSubtitle,
          );
        case LocalToolNames.textToSpeech:
          return (
            title: l10n.assistantEditLocalToolTextToSpeechTitle,
            subtitle: l10n.assistantEditLocalToolTextToSpeechSubtitle,
          );
        case LocalToolNames.askUser:
          return (
            title: l10n.assistantEditLocalToolAskUserTitle,
            subtitle: l10n.assistantEditLocalToolAskUserSubtitle,
          );
        case LocalToolNames.calculate:
          return (
            title: l10n.assistantEditLocalToolCalculateTitle,
            subtitle: l10n.assistantEditLocalToolCalculateSubtitle,
          );
        case LocalToolNames.screenTime:
          return (
            title: l10n.assistantEditLocalToolScreenTimeTitle,
            subtitle: l10n.assistantEditLocalToolScreenTimeSubtitle,
          );
        case LocalToolNames.calendarQuery:
          return (
            title: l10n.assistantEditLocalToolCalendarQueryTitle,
            subtitle: l10n.assistantEditLocalToolCalendarQuerySubtitle,
          );
        case LocalToolNames.calendarCreate:
          return (
            title: l10n.assistantEditLocalToolCalendarCreateTitle,
            subtitle: l10n.assistantEditLocalToolCalendarCreateSubtitle,
          );
        default:
          return uiMetadata[name]!;
      }
    }

    return Map<String, ({String title, String subtitle})>.unmodifiable({
      for (final name in uiMetadata.keys) name: entry(name),
    });
  }

  static Set<String> readOnlyToolIds() => Set<String>.unmodifiable(
    specs.where((spec) => spec.readOnly).map((spec) => spec.name),
  );

  /// 按资源占用类型取工具名（lane 调度据此分流，见 [ToolResourceClass]）。
  static Set<String> namesWithResourceClass(ToolResourceClass resourceClass) =>
      Set<String>.unmodifiable(
        specs
            .where((spec) => spec.resourceClass == resourceClass)
            .map((spec) => spec.name),
      );

  static Set<String> namesAtTier(LocalToolTier tier, {String? track}) =>
      Set<String>.unmodifiable(
        specs
            .where((spec) => spec.tiers.contains(tier))
            .where((spec) => track == null || spec.tracks.contains(track))
            .map((spec) => spec.name),
      );

  static Set<String> completionToolNames() => Set<String>.unmodifiable(
    specs.where((spec) => spec.marksCompletion).map((spec) => spec.name),
  );
}
