import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../l10n/app_localizations.dart';
import '../../solab_apk/services/apk_agent_policy.dart';
import '../../../core/services/local_tools/local_tool_names.dart';
import 'tool_approval_service.dart';

/// 会话工作模式。
///
/// 用户 2026-09-28 定性：**这是斜杠命令，不是权限设置**——输入框打 `/` 选中
/// `/plan` `/goal` 即切换（用户 2026-09-28 定稿：只保留这两档）；「审批」只是模式带来的效果
/// 效果。设计见 docs/设计-斜杠命令与子代理.md。
enum SessionMode {
  build('build', '普通', '按工具自身配置审批'),
  // 说明对齐参考 CLI 的 plan/goal 语义（用户 2026-10-03：四字版
  // 「只出计划/免审执行」看不出与参考项目的对应关系）。
  plan('plan', '计划', '先出分步计划，经确认再执行'),
  goal('goal', '目标', '围绕目标自主推进（免审批）');

  const SessionMode(this.wireName, this.title, this.subtitle);

  final String wireName;

  /// Fallback display strings (used only when no [AppLocalizations] is
  /// available, e.g. in unit tests). UI code must prefer [localizedTitle] /
  /// [localizedSubtitle].
  final String title;
  final String subtitle;

  /// Localized mode title, e.g. Plan / Goal.
  String localizedTitle(AppLocalizations l10n) => switch (this) {
    SessionMode.build => l10n.sessionModeBuildTitle,
    SessionMode.plan => l10n.sessionModePlanTitle,
    SessionMode.goal => l10n.sessionModeGoalTitle,
  };

  /// Localized mode subtitle (one-line explanation shown in the palette).
  String localizedSubtitle(AppLocalizations l10n) => switch (this) {
    SessionMode.build => l10n.sessionModeBuildSubtitle,
    SessionMode.plan => l10n.sessionModePlanSubtitle,
    SessionMode.goal => l10n.sessionModeGoalSubtitle,
  };

  static SessionMode fromWire(String? value) => SessionMode.values.firstWhere(
    (m) => m.wireName == value,
    orElse: () => SessionMode.build,
  );
}

/// 目标循环哨兵标记（2026-10-03，对齐参考 CLI 的 goal 自动推进协议）。
abstract final class GoalLoopProtocol {
  static const String done = '[目标完成]';
  static const String stuck = '[目标受阻]';
  static const String enable = '[启用目标模式]';
  static const String autoContinue = '[自动推进]';
  static const int maxAutoRounds = 8;

  /// 解析一条回复的终局标记。只看尾部 600 字符：协议要求标记写在结尾，
  /// 正文里引用协议文字（教程/引用）不应误触发。
  ///
  /// 评审批 P1（2026-10-04）：哨兵必须**独立成行**（trim 后整行等于标记，
  /// 或以 stuck/enable 标记开头）。过去是尾部窗口内 contains 子串——而 build
  /// 模式提示词自己把 `[启用目标模式] <目标>` 教给了模型，模型在普通回答里
  /// 复述/引用该字样就会被误判：静默切进免审 goal 并自动续跑、引用
  /// `[目标完成]` 提前停车。
  static GoalTurnOutcome parse(String replyText) {
    final text = replyText.trimRight();
    final tail = text.length > 600 ? text.substring(text.length - 600) : text;
    var doneSeen = false;
    var stuckSeen = false;
    String? stuckReason;
    String? enableGoal;
    for (final rawLine in tail.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line == GoalLoopProtocol.done) {
        doneSeen = true;
        continue;
      }
      if (line.startsWith(GoalLoopProtocol.stuck)) {
        stuckSeen = true;
        final reason = line
            .substring(GoalLoopProtocol.stuck.length)
            .replaceFirst(RegExp(r'^[：:\s]+'), '')
            .trim();
        if (reason.isNotEmpty) stuckReason = reason;
        continue;
      }
      if (line.startsWith(GoalLoopProtocol.enable)) {
        final rest = line
            .substring(GoalLoopProtocol.enable.length)
            .replaceFirst(RegExp(r'^[：:\s]+'), '')
            .trim();
        if (rest.isNotEmpty) enableGoal = rest;
      }
    }
    return GoalTurnOutcome(
      done: doneSeen,
      stuck: stuckSeen,
      stuckReason: stuckReason,
      enableGoal: enableGoal,
    );
  }
}

/// 一条回复解析出的目标循环状态。
class GoalTurnOutcome {
  const GoalTurnOutcome({
    required this.done,
    required this.stuck,
    this.stuckReason,
    this.enableGoal,
  });

  final bool done;
  final bool stuck;
  final String? stuckReason;

  /// 非空 = 模型请求进入目标模式，值为目标描述。
  final String? enableGoal;

  bool get terminal => done || stuck;
}

/// 变更类工具（单一来源，勿在别处再抄一份）：PLAN 下从工具面摘掉，
/// GOAL 未设定目标前同样摘掉。基础集合复用 APK 侧已有的 mutationToolNames，
/// 再补上 Frida 注入入口；文档/笔记也在变更名单里（2026-11-24 审计 C3：
/// 此前 `..removeAll` 把 file/apk_note_write 摘出整个集合，读-only 边界下
/// 写文件/写笔记一路放行）。计划模式的豁免见 [kPlanModeExemptToolNames]——
/// 只在 plan 下、边界未设只读时生效。
///
/// 一致性测试会断言这里每个名字都真实存在于 [LocalToolNames.all]，
/// 工具改名后不同步就会红（Rikkahub-Next 的注释里也踩过同一个坑）。
final Set<String> kMutatingToolNames = <String>{
  ...ApkAgentPolicy.mutationToolNames,
  LocalToolNames.frida,
  // 第 72 项：运行时控制面里只有 workspace_cleanup 真删文件（中间产物），
  // 计划模式下不能给模型这把扫帚；其余控制工具只读状态/登记计划，不拦。
  LocalToolNames.workspaceCleanup,
  LocalToolNames.file,
  LocalToolNames.apkNoteWrite,
};

/// 计划模式豁免（用户 2026-09-28）：建立文档、记笔记、维护待办在计划模式
/// 下也要能正常用（计划本身要写成文档）。豁免只在 plan 模式且边界未设只读
/// 时生效；用户显式设定的只读边界是硬限制，优先于豁免。
final Set<String> kPlanModeExemptToolNames = <String>{
  LocalToolNames.file,
  LocalToolNames.apkNoteWrite,
};

/// run_task_command 是否是变更调用：工具名本身不在变更名单里（它同时承载
/// 读探针与写命令），是否变更取决于参数——SIGNATURE_BYPASS / SIGN_CURRENT_APK /
/// CLEAN_WORKSPACE 任一命令，或附带 install=true（系统安装）。
/// （2026-11-24 审计 C3：install 路径此前完全在边界之外。）
bool _isMutatingTaskCommand(String toolName, Map<String, dynamic>? args) {
  if (toolName != LocalToolNames.runTaskCommand || args == null) return false;
  if (args['install'] == true) return true;
  const mutatingCommands = <String>{
    'SIGNATURE_BYPASS',
    'SIGN_CURRENT_APK',
    'CLEAN_WORKSPACE',
  };
  return mutatingCommands.contains((args['command'] ?? '').toString());
}

/// 会话模式的持久化与策略。
///
/// 存放在独立 prefs 键里（按会话 id 索引），不动 Conversation 生成模型——
/// 模型加字段要跑 build_runner 且牵连迁移，收益不值当。
class SessionModeStore {
  SessionModeStore({SharedPreferences? preferences}) : _injected = preferences;

  static const String prefsKey = 'session_mode_v1';
  static const String _goalsKey = 'session_goals_v1';

  final SharedPreferences? _injected;
  SharedPreferences? _prefs;

  Future<SharedPreferences> _open() async =>
      _injected ?? (_prefs ??= await SharedPreferences.getInstance());

  Future<SessionMode> modeOf(String conversationId) async {
    if (conversationId.isEmpty) return SessionMode.build;
    final prefs = await _open();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return SessionMode.build;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return SessionMode.fromWire(map[conversationId]?.toString());
    } catch (_) {
      return SessionMode.build;
    }
  }

  Future<void> setMode(String conversationId, SessionMode mode) async {
    if (conversationId.isEmpty) return;
    final prefs = await _open();
    final map = _decodeMap(prefs.getString(prefsKey));
    map[conversationId] = mode.wireName;
    await prefs.setString(prefsKey, jsonEncode(map));
  }

  /// APK 边界（用户用边界按钮设定；null = 从未设定，走关键字兜底）。
  static const String apkBoundaryKey = 'apk_boundary_v1';

  Future<ApkExecutionMode?> boundaryOf(String conversationId) async {
    if (conversationId.isEmpty) return null;
    final prefs = await _open();
    final map = _decodeMap(prefs.getString(apkBoundaryKey));
    final raw = map[conversationId]?.toString().trim() ?? '';
    for (final mode in ApkExecutionMode.values) {
      if (mode.name == raw) return mode;
    }
    return null;
  }

  Future<void> setBoundary(
    String conversationId,
    ApkExecutionMode? boundary,
  ) async {
    if (conversationId.isEmpty) return;
    final prefs = await _open();
    final map = _decodeMap(prefs.getString(apkBoundaryKey));
    if (boundary == null) {
      map.remove(conversationId);
    } else {
      map[conversationId] = boundary.name;
    }
    await prefs.setString(apkBoundaryKey, jsonEncode(map));
  }

  /// GOAL 模式的目标文本；非空才允许改动。
  Future<String> goalOf(String conversationId) async {
    if (conversationId.isEmpty) return '';
    final prefs = await _open();
    final map = _decodeMap(prefs.getString(_goalsKey));
    return map[conversationId]?.toString().trim() ?? '';
  }

  Future<void> setGoal(String conversationId, String goal) async {
    if (conversationId.isEmpty) return;
    final prefs = await _open();
    final map = _decodeMap(prefs.getString(_goalsKey));
    if (goal.trim().isEmpty) {
      map.remove(conversationId);
    } else {
      map[conversationId] = goal.trim();
    }
    await prefs.setString(_goalsKey, jsonEncode(map));
  }

  /// 启动时把所有已持久化的会话模式/目标/边界一次性读进进程内表。
  ///
  /// 2026-11-24 审计次要项（边界恢复时序）：此前只有输入条的 ensureLoaded
  /// 在进会话时才装载；后台/子代理/MCP 在此之前发的调用看到的是默认
  /// build/modify——已设的「只读」边界短暂失效。启动预载后 policyFor 在
  /// 任何调用前已有正确值；ensureLoaded 仍按原样重载（无害）。
  Future<void> preloadIntoRuntime() async {
    final prefs = await _open();
    final modes = _decodeMap(prefs.getString(prefsKey));
    final goals = _decodeMap(prefs.getString(_goalsKey));
    final boundaries = _decodeMap(prefs.getString(apkBoundaryKey));
    final ids = <String>{...modes.keys, ...goals.keys, ...boundaries.keys};
    for (final id in ids) {
      final mode = SessionMode.fromWire(modes[id]?.toString());
      final goal = goals[id]?.toString().trim() ?? '';
      ApkExecutionMode? boundary;
      final raw = boundaries[id]?.toString().trim() ?? '';
      for (final value in ApkExecutionMode.values) {
        if (value.name == raw) boundary = value;
      }
      SessionModeRuntime.apply(
        id,
        SessionModePolicy(mode: mode, goal: goal, boundary: boundary),
      );
    }
  }

  /// 会话删除时清掉「模式 + 目标 + 边界」三条记录。
  ///
  /// 历史（已修，勿回退）：这两处 prefs 只写不清 —— 会话删掉后
  /// `session_mode_v1` / `session_goals_v1` 里的键永久残留（每建一个会话、
  /// 切过一次模式就多两条），且 `SessionModeRuntime.reset(id)` 的文档写着
  /// 「会话删除」但全仓没有任何删除路径调用它，进程内策略与免审批登记
  /// 也一起留在静态表里。现由 main.dart 的 onConversationDeleted 钩子调用。
  Future<void> clearConversation(String conversationId) async {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    final prefs = await _open();
    final modes = _decodeMap(prefs.getString(prefsKey));
    final goals = _decodeMap(prefs.getString(_goalsKey));
    final boundaries = _decodeMap(prefs.getString(apkBoundaryKey));
    final hadMode = modes.remove(id) != null;
    final hadGoal = goals.remove(id) != null;
    final hadBoundary = boundaries.remove(id) != null;
    if (!hadMode && !hadGoal && !hadBoundary) return;
    await prefs.setString(prefsKey, jsonEncode(modes));
    await prefs.setString(_goalsKey, jsonEncode(goals));
    await prefs.setString(apkBoundaryKey, jsonEncode(boundaries));
  }

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}

/// 进程内的会话模式（**按会话隔离**）。
///
/// 由聊天页在「切会话 / 执行斜杠命令 / 会话恢复」时写入；工具分发入口与审批门
/// 按 conversationId 查。作用域是"当前会话"——与 scopeId（产物物理状态）不同，
/// 模式是纯会话态，所以这里以会话 id 为键存策略。
///
/// 历史（已修，勿回退）：这里曾是一个进程级静态策略 + 一个全局开关
/// `ToolApprovalService.bypassAllApprovals`，后果是 A 会话 `/goal` 之后 B 会话的
/// 高风险工具（patch/sign/install）也全部免审——跨会话泄漏。现在策略与免审登记
/// 都按 id 查，**没有会话上下文的调用一律按 build 处理（不跳过审批）**：
/// 宁可多问一次，也不让来路不明的调用静默放行。
class SessionModeRuntime {
  SessionModeRuntime._();

  static final Map<String, SessionModePolicy> _policies =
      <String, SessionModePolicy>{};

  /// 用户显式设定的会话边界（按会话隔离；未设定 = 走关键字兜底）。
  /// 模式切换不得覆盖它——边界只由边界按钮改。
  static final Map<String, ApkExecutionMode> _boundaries =
      <String, ApkExecutionMode>{};

  /// 查某会话的用户边界；null = 用户从未设定过（关键字路由兜底）。
  static ApkExecutionMode? boundaryFor(String? conversationId) {
    final id = conversationId?.trim() ?? '';
    if (id.isEmpty) return null;
    return _boundaries[id] ?? _policies[id]?.boundary;
  }

  /// 设定某会话的用户边界（边界按钮调用；同时写进当前策略并刷新横幅）。
  static void setBoundary(String conversationId, ApkExecutionMode boundary) {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    final previous = _boundaries[id];
    _boundaries[id] = boundary;
    // 没有策略也建一个默认 build 策略 carry 边界——policyFor 是执行期
    // 拦截的唯一入口，边界不能只留在 _boundaries 里看不见。
    final current =
        _policies[id] ?? const SessionModePolicy(mode: SessionMode.build);
    _policies[id] = current.copyWith(boundary: boundary);
    if (previous != boundary) revision.value++;
  }

  /// 模式变更广播（2026-10-03）：模型自启用目标模式/自动推进改模式时，
  /// 输入框上方的模式横幅要跟着刷新。只在模式或目标**真的变了**时 +1，
  /// 消费方（composer）按值比对后重载——两边互相 apply 不会成环。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 查某会话的策略；未登记（含空 id）按默认 build。
  static SessionModePolicy policyFor(String? conversationId) =>
      _policies[conversationId?.trim() ?? ''] ??
      const SessionModePolicy(mode: SessionMode.build);

  static SessionMode modeFor(String? conversationId) =>
      policyFor(conversationId).mode;

  /// 写入某会话的策略（切会话 / 执行斜杠命令 / 会话恢复时调用）。
  /// 空 id 不登记——模式必须绑定到具体会话，否则会退化成全局开关。
  /// 边界一旦由用户设定就不再被模式切换覆盖：显式传入优先，其次沿用已存边界。
  static void apply(String conversationId, SessionModePolicy policy) {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    final previous = _policies[id];
    final boundary =
        policy.boundary ?? _boundaries[id] ?? previous?.boundary;
    final resolved = boundary == null
        ? policy
        : policy.copyWith(boundary: boundary);
    _policies[id] = resolved;
    if (boundary != null) _boundaries[id] = boundary;
    ToolApprovalService.setBypassApprovals(id, resolved.bypassesApproval);
    if (previous?.mode != resolved.mode ||
        previous?.goal != resolved.goal ||
        previous?.boundary != resolved.boundary) {
      revision.value++;
    }
  }

  /// 清掉某会话的模式（会话删除 / 切走）。不传则清空全部（登出与测试用）。
  static void reset([String? conversationId]) {
    final id = conversationId?.trim() ?? '';
    if (id.isEmpty) {
      _policies.clear();
      _boundaries.clear();
      ToolApprovalService.clearBypassApprovals();
      revision.value++;
      return;
    }
    if (_policies.remove(id) != null) revision.value++;
    _boundaries.remove(id);
    ToolApprovalService.setBypassApprovals(id, false);
  }

  /// 工具分发前的只读拦截：null = 放行。
  static Map<String, dynamic>? denyReason(
    String? conversationId,
    String toolName, [
    Map<String, dynamic>? args,
  ]) => policyFor(conversationId).denyReason(toolName, args);

  /// 某会话模式的系统提示片段（空串表示无需注入）。
  static String promptHintFor(String? conversationId) =>
      policyFor(conversationId).promptHint;
}

class SessionModePolicy {
  const SessionModePolicy({required this.mode, this.goal = '', this.boundary});

  /// 边界文案单一来源（2026-11-24 审计 M15）：promptHint 与各路由共用
  /// 同一文本，避免路由说一套、提示说一套。
  static const String readOnlyBoundaryText =
      'The user set this conversation\'s APK boundary to READ-ONLY: research and analyze only — mutating tools (patch, rebuild, sign, signature bypass, memory writes) are not declared to you. Do not try to work around the boundary; if the task needs changes, say so and let the user switch the boundary to modify with the boundary button above the input.';
  static const String modifyBoundaryText =
      'You may perform the modifications the user explicitly requested, based on evidence, and produce artifacts.';

  final SessionMode mode;
  final String goal;

  /// 用户用「边界」按钮显式设定的 APK 执行边界（null = 未设定，走关键字
  /// 路由的 executionModeFor 兜底）。قراءة = analyzeOnly（只读分析），
  /// تعديل = modify（允许变更）。按钮一旦设定就压过关键字判定，且模式
  /// 切换（/plan /goal /build）不得把它悄悄改回去。
  final ApkExecutionMode? boundary;

  /// 生效边界：显式设定优先，否则默认 modify（与此前行为一致）。
  ApkExecutionMode get effectiveBoundary =>
      boundary ?? ApkExecutionMode.modify;

  SessionModePolicy copyWith({
    SessionMode? mode,
    String? goal,
    ApkExecutionMode? boundary,
  }) => SessionModePolicy(
    mode: mode ?? this.mode,
    goal: goal ?? this.goal,
    boundary: boundary ?? this.boundary,
  );

  bool get allowsMutation =>
      effectiveBoundary == ApkExecutionMode.modify &&
      switch (mode) {
        SessionMode.build => true,
        SessionMode.plan => false,
        SessionMode.goal => goal.trim().isNotEmpty,
      };

  /// 是否跳过审批（YOLO / GOAL 免审批；PLAN 不放行变更类工具，谈不上审批）。
  bool get bypassesApproval => mode == SessionMode.goal;

  /// 执行期拦截：返回 null 表示放行，否则返回结构化拒绝（模型能据此自我纠正）。
  ///
  /// [args] 仅用于 run_task_command：它是「读探针 + 写命令」的二合一分发器，
  /// 工具名本身不在变更名单里，是否变更取决于 command/install 参数。
  Map<String, dynamic>? denyReason(String toolName, [Map<String, dynamic>? args]) {
    final isTaskCommandMutation = _isMutatingTaskCommand(toolName, args);
    if (!kMutatingToolNames.contains(toolName) && !isTaskCommandMutation) {
      return null;
    }
    // 计划模式豁免（用户 2026-09-28）：建文档/记笔记在 plan 下可用——
    // 但只在边界未设只读时；用户显式设定的只读边界是硬限制，优先于豁免。
    if (mode == SessionMode.plan &&
        effectiveBoundary == ApkExecutionMode.modify &&
        kPlanModeExemptToolNames.contains(toolName)) {
      return null;
    }
    if (allowsMutation) return null;
    final displayName = isTaskCommandMutation
        ? '$toolName (command ${args?['command'] ?? '?'})'
        : toolName;
    // 边界是用户显式设定的硬限制：优先于模式原因报错，让模型知道「谁」拦了它。
    if (effectiveBoundary != ApkExecutionMode.modify) {
      return {
        'ok': false,
        'error': 'boundary_readonly',
        'message':
            'The user set this conversation\'s APK boundary to read-only: mutating tools like $displayName '
            'are unavailable. Research and analyze only; do not try to work around the boundary. '
            'If the task needs changes, tell the user to switch the boundary to modify with the boundary button above the input.',
        'recoverable': true,
      };
    }
    return switch (mode) {
      SessionMode.plan => {
        'ok': false,
        'error': 'plan_mode_readonly',
        'message':
            'You are in /plan (plan mode): mutating tools like $displayName '
            'are unavailable. Research and present a plan first; send /build '
            'to return to normal mode, or /goal <goal> to switch to goal mode '
            'before making changes.',
        'recoverable': true,
      },
      SessionMode.goal => {
        'ok': false,
        'error': 'goal_not_set',
        'message':
            'You are in /goal mode but no goal is set yet: set a goal first '
            'with /goal <goal>, or send /build to return to normal mode, '
            'then you may call $displayName.',
        'recoverable': true,
      },
      _ => null,
    };
  }

  /// 从工具面摘掉当前不允许的变更类工具（模式变化时模型看到的工具就变了，
  /// 不必等执行期才报错）。
  List<Map<String, dynamic>> filterDefinitions(
    List<Map<String, dynamic>> definitions,
  ) {
    if (allowsMutation) return definitions;
    // 计划模式豁免与 denyReason 同步：plan 下、边界未设只读时保留 file /
    // apk_note_write（计划本身要写成文档）；其余情况一律摘掉。
    final planExempt =
        mode == SessionMode.plan &&
        effectiveBoundary == ApkExecutionMode.modify;
    return definitions
        .where((definition) {
          final fn = definition['function'];
          final name = fn is Map ? fn['name']?.toString() ?? '' : '';
          if (planExempt && kPlanModeExemptToolNames.contains(name)) {
            return true;
          }
          return !kMutatingToolNames.contains(name);
        })
        .toList(growable: false);
  }

  /// 注入系统提示的模式约束段。
  ///
  /// 用户 2026-09-29 定性：plan 模式必须**真的产出计划**（给出产出规格与
  /// 落点，而不是一句"出个计划"的空约束）；goal 模式的目标是用户私下交给
  /// 模型的方向，不是必须逐条达成的验收条件。
  String get promptHint {
    // 2026-11-24 审计 M10：只读与否决定 goal 基底版本，须在 switch 之前算出。
    final readOnly = effectiveBoundary != ApkExecutionMode.modify;
    final base = switch (mode) {
    SessionMode.build =>
      // 自启用契约（用户 2026-10-03：参考项目里模型能自己开目标模式）：
      // 只在用户交来的是需要多轮自主推进的大目标时才宣告，普通问答不要用。
      'If the user gives you a **large goal that needs several autonomous rounds** '
          '(not a question answerable in one or two turns), you may output '
          '`${GoalLoopProtocol.enable} <goal>` on **its own line** in your reply: '
          // 2026-11-24 审计 M9：审批规则与系统提示/M10 同一措辞——制品变更
          // 免逐项审批，shell/MCP 外部工具/删除仍须用户确认。
          'the system will switch this session to goal mode (artifact changes '
          'run without per-step approval there; shell, external MCP tools, and '
          'delete operations still go to the user for confirmation) and '
          'keep advancing automatically until you declare it done. '
          'Otherwise do not output that marker; just answer normally.',
    SessionMode.plan =>
      'You are in plan mode (the user switched with /plan): only research and '
          'analyze, do not try to change files or artifacts (mutating tools are '
          'offline). The core deliverable of this mode is a real plan — it must '
          'actually be produced, not hand-waved: ① first map the current state '
          'with read-only tools (or subagents), do not invent things; '
          '② list the plan step by step, each step stating what to do, which '
          'files/artifacts it touches, which tools to use, and how to verify it '
          'afterwards; ③ write the plan down as a document (use the file tool '
          'to write into the plans/ directory in the workspace, so the user can '
          'find it) and register it as a todo list with todo_write for '
          'step-by-step follow-up during execution; '
          '④ clearly mark "this is a plan, not yet executed". The user must send '
          '/build to return to normal mode, or /goal <goal> to switch to goal '
          'mode, before changes can be executed.',
    SessionMode.goal =>
      goal.trim().isEmpty
          ? 'You are in goal mode (the user switched with /goal) but no goal is '
                'set yet: ask the user to confirm the goal first, or prompt them '
                'to set one with /goal <goal>; do not change anything before the '
                'goal is set.'
          : readOnly
              // 2026-11-24 审计 M10：只读边界下的 goal 用只读版基底（仅研究），
              // 不再把「change, and verify」基底与只读附言拼在同一注入里。
              ? 'You are in goal mode with a READ-ONLY boundary set by the user. '
                  'The user gave you this goal: $goal — it is the direction for '
                  'you to pursue autonomously, not an acceptance checklist to '
                  'tick off one by one: research and gather evidence around it; '
                  'when ambiguous, decide by the goal without asking step by step; '
                  'if you find a better path or the goal itself does not hold, '
                  'state your judgment first, then report it. Do not change '
                  'anything: mutating tools (patch, rebuild, sign, signature '
                  'bypass) are not declared to you, and install/sign/bypass/'
                  'cleanup commands are refused. If the task needs changes, say '
                  'so and let the user switch the boundary to modify with the '
                  'boundary button above the input.\n'
                  'Auto-advance protocol: after each round the system will '
                  '**automatically** let you keep going (do not ask the user '
                  '"shall I continue?"). At the end, output a marker on **the last '
                  'line alone**: '
                  '① goal done → `${GoalLoopProtocol.done}` (a conclusion/evidence '
                  'line may follow); '
                  '② blocked by external conditions and cannot proceed on your own '
                  '→ `${GoalLoopProtocol.stuck}` + reason. '
                  'Do not output a marker while still making progress. Do not fake '
                  'completion to stop early — faking it is worse than running a few '
                  'more rounds.'
              : 'You are in goal mode. The user gave you this goal: $goal — it is the '
                'direction for you to pursue autonomously, not an acceptance '
                'checklist to tick off one by one: research, change, and verify '
                'around it; when ambiguous, decide by the goal without asking '
                'step by step; if you find a better path or the goal itself does '
                // 2026-11-24 审计 M9：审批规则与系统提示同一措辞。
                'not hold, state your judgment first, then act. Artifact changes '
                '(patch, rebuild, sign, signature bypass) run without per-step '
                'approval; shell, external MCP tools, and delete operations still '
                'go to the user for confirmation — that is the last gate left to '
                'the user; wait for the confirmation result, do not retry or try '
                'to bypass it.\n'
                'Auto-advance protocol: after each round the system will '
                '**automatically** let you keep going (do not ask the user '
                '"shall I continue?"). At the end, output a marker on **the last '
                'line alone**: '
                '① goal done → `${GoalLoopProtocol.done}` (a conclusion/evidence '
                'line may follow); '
                '② blocked by external conditions and cannot proceed on your own '
                '→ `${GoalLoopProtocol.stuck}` + reason. '
                'Do not output a marker while still making progress. Do not fake '
                'completion to stop early — faking it is worse than running a few '
                'more rounds.',
  };
    // 边界是用户亲手设定的硬限制：每轮都明确告诉模型，变相绕过不被允许。
    if (effectiveBoundary == ApkExecutionMode.modify) return base;
    // 2026-11-24 审计 M10：goal 只读版已自带只读基底，不再重复附加。
    if (mode == SessionMode.goal && goal.trim().isNotEmpty) return base;
    return '$base\n$readOnlyBoundaryText';
  }
}
