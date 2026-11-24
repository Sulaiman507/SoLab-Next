import 'dart:convert';

import '../../../core/models/assistant.dart';
import '../../../core/services/local_tools/local_tool_names.dart';
import 'agent_capability_policy.dart';
import 'session_mode.dart';
import 'subagent_loop.dart';
import 'subagent_registry.dart';
import 'subagent_runner.dart';
import 'subagent_team.dart';

/// `subagent` 工具：把一件事派给独立实例去做（调研/审核/独立复核/动手），
/// 支持两种形态——
/// - 单发：`{agent, task}`，一个子代理干一件事；
/// - 专家团：`{team}`（预置团队）或 `{members:[…]}`（自定义成员），
///   成员可按 `blockedBy` 串成依赖链，写范围重叠的成员自动串行（见 subagent_team.dart）。
///
/// 设计取舍见 docs/设计-斜杠命令与子代理.md：子代理用一个工具 + `agent` 参数
/// 表达，而不是每个子代理一个工具名——本 fork 的工具注册表要五处同步 + 过
/// 一致性测试，动态工具名会把新增子代理的边际成本抬得比收益还高。
///
/// 能力边界（用户 2026-09-28「各司其职」）：
/// - 子代理的工具面 = 定义里的类别 ∩ **派发它的助手自己声明的工具**。
///   开发助手的子代理拿不到 APK 工具，逆向助手的子代理也拿不到开发工具；
/// - 只读子代理连 `file` 的写类动作也会被拦（类别只到工具名粒度，动作级再拦一次）；
/// - 开了「派发前需要我确认」的写类子代理，只能在 /goal（免审批目标模式）下派——
///   后台没有审批界面，与其跑几步再失败，不如在派发前就说清楚。
class SubAgentToolHandler {
  SubAgentToolHandler({SubAgentRegistry? registry, SubAgentRunner? runner})
      : _registry = registry ?? SubAgentRegistry(),
        _runner = runner ?? SubAgentRunner(),
        _teams = SubAgentTeamRegistry();

  final SubAgentRegistry _registry;
  final SubAgentRunner _runner;
  final SubAgentTeamRegistry _teams;

  /// 应用层用它注册模型调用口（那里才能解析 settings/provider）。
  set generator(SubAgentGenerator? value) => _runner.generator = value;

  /// 应用层用它注册「带工具循环」的驱动器；注册后优先走循环。
  set loopDriver(SubAgentLoopDriver? value) => _runner.loopDriver = value;

  bool get hasGenerator => _runner.hasGenerator;

  /// [assistant] 是派发者的单一来源（2026-09-29）：给了它就自动派生
  /// 工具面（类别 ∩ 助手自己的工具）、专家团开关与域，调用方不必各自
  /// 拼一遍——斜杠命令 /subagent 此前只传 conversationId，于是它派出的
  /// 子代理既不按域过滤、也不受专家团开关约束，和工具面两条口径。
  /// 显式传入的 [allowedToolIds] / [teamsEnabled] / [domain] 优先（MCP 面
  /// 与单测没有助手上下文时用）。
  Future<String> handle(
    Map<String, dynamic> args, {
    required String? conversationId,
    Assistant? assistant,
    String? mainSystemPrompt,
    Set<String>? allowedToolIds,
    bool? teamsEnabled,
    SubAgentDomain? domain,
  }) async {
    final resolvedAllowed =
        allowedToolIds ?? assistant?.localToolIds.toSet();
    final resolvedTeams =
        teamsEnabled ?? assistant?.subagentTeamsEnabled ?? true;
    final resolvedDomain =
        domain ?? SubAgentRegistry.domainForAssistant(assistant);
    // 助手级能力开关同样在斜杠面生效：关掉「子代理」后再打 /subagent，
    // 不能因为绕过了工具面就照跑（第 68 项：开关要在三条通道上都成立）。
    if (assistant != null &&
        !AgentCapabilityPolicy.enabled(assistant, AgentCapability.subagent)) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'capability_disabled',
        'message': 'This assistant has the "subagent" capability switched off (Settings → Subagents → AI capability switch).',
        'recoverable': true,
      });
    }
    // 深度闸门（对齐 deepseek-harness 的 depth）：到上限直接结构化拒绝，
    // 而不是让子代理再派子代理一路递归下去。
    if (SubAgentDepth.current >= kSubAgentMaxDepth) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'subagent_depth_exceeded',
        'message': 'Subagent nesting has hit the limit ($kSubAgentMaxDepth levels): cannot dispatch further down. '
            'Do this step yourself, or hand the conclusion to the main agent to decide.',
        'recoverable': true,
      });
    }
    final resolvedMainPrompt =
        mainSystemPrompt ?? assistant?.systemPrompt;
    final rawMembers = args['members'];
    final teamKey = (args['team'] ?? '').toString().trim();
    if ((rawMembers is List && rawMembers.isNotEmpty) || teamKey.isNotEmpty) {
      // 助手级专家团开关（设置 → 子智能体 → 派发开关）。schema 那侧已经把
      // team/members 摘掉；这里是执行期的第二道——MCP 面与旧会话仍可能带着
      // 老参数来，静默按单发跑会丢掉一半成员。
      if (!resolvedTeams) {
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'teams_disabled',
          'message': 'This assistant has expert teams switched off: use a single dispatch (agent + task), '
              'or turn expert teams on under "Settings → Subagents".',
          'nextActions': <String>[
            'Re-dispatch as a single job with agent + task',
            'Or ask the user to turn expert teams on in Settings',
          ],
        });
      }
      return _handleTeam(
        args,
        teamKey: teamKey,
        rawMembers: rawMembers,
        conversationId: conversationId,
        mainSystemPrompt: resolvedMainPrompt,
        allowedToolIds: resolvedAllowed,
        domain: resolvedDomain,
      );
    }
    return _handleSingle(
      args,
      conversationId: conversationId,
      mainSystemPrompt: resolvedMainPrompt,
      allowedToolIds: resolvedAllowed,
      domain: resolvedDomain,
    );
  }

  Future<String> _handleSingle(
    Map<String, dynamic> args, {
    required String? conversationId,
    String? mainSystemPrompt,
    Set<String>? allowedToolIds,
    SubAgentDomain domain = SubAgentDomain.any,
  }) async {
    final agentKey = (args['agent'] ?? SubAgentRegistry.generalId).toString().trim();
    final task = (args['task'] ?? '').toString().trim();
    if (task.isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'invalid_arguments',
        'message': 'task must not be empty: a subagent only does the one job it was given.',
      });
    }
    final definition = await _registry.bySlug(agentKey);
    if (definition == null) {
      return _unknownAgent(agentKey, domain);
    }

    Set<SubAgentCategory>? override;
    Set<String>? namedToolFilter;
    final rawTools = args['tools'];
    if (rawTools is List && rawTools.isNotEmpty) {
      if (!definition.builtIn) {
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'invalid_arguments',
          'message': 'Only built-in subagents allow specifying tools at dispatch time; a custom subagent\'s tool categories are fixed in its definition.',
        });
      }
      // 报告 2-10：`tools` 过去只认**类别**（read/write/shell），传 ["read"] 会展开成
      // 一批工具（实测拿到 5 个，含可再嵌套的 subagent）——想用它做「只读隔离」的
      // 调用方以为收窄了，实际没有。现在两类都认：
      //   类别（read/write/shell）→ 按类别展开；
      //   显式工具名（file/grep/todo_read…）→ 与展开结果**求交**，真正收窄。
      // 既不是类别也不是已知工具名 → 结构化报错并列出可选值。
      final parsed = <SubAgentCategory>{};
      final namedTools = <String>{};
      for (final entry in rawTools) {
        final raw = entry?.toString().trim() ?? '';
        final category = SubAgentCategory.fromWire(raw);
        if (category != null) {
          parsed.add(category);
          continue;
        }
        final internal = LocalToolNames.all.contains(raw) ? raw : null;
        if (internal != null) {
          namedTools.add(internal);
          continue;
        }
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'invalid_arguments',
          'message': 'tools only accepts the categories read / write / shell, or explicit tool names (file, grep, '
              'string_scan, todo_read …). Got "$raw", which is neither.',
          'parameter': 'tools',
          'actual': raw,
        });
      }
      if (parsed.isNotEmpty) override = parsed;
      if (namedTools.isNotEmpty) namedToolFilter = namedTools;
    }

    final categories = override ?? definition.categories;
    final blocked = _preflight(
      definition: definition,
      categories: categories,
      allowedToolIds: allowedToolIds,
      conversationId: conversationId,
      domain: domain,
    );
    if (blocked != null) return jsonEncode(blocked);

    // C2（2026-10-01 真机实测）：timeoutMs / maxSteps / maxToolCalls 此前
    // 传了不生效也不提示。现在真正生效（带边界钳制），并把生效值回显在返回
    // 里——调用方不该以为自己设了限制而实际没设。
    final timeoutOverride = _boundedInt(
      args['timeoutMs'],
      min: 1000,
      max: 1800000,
    );
    final maxStepsOverride = _boundedInt(args['maxSteps'], min: 1, max: 200);
    // 0 / 未传 = 不限（与循环判定一致）；显式传值才作为预算。
  final maxToolCalls = _boundedInt(args['maxToolCalls'], min: 0, max: 500) ?? 0;
    final request = SubAgentRunRequest(
      definition: definition,
      task: task,
      context: args['context']?.toString(),
      label: args['label']?.toString() ?? '',
      conversationId: conversationId,
      categoriesOverride: override,
      mainSystemPrompt: mainSystemPrompt,
      maxToolCalls: maxToolCalls,
      maxStepsOverride: maxStepsOverride,
      timeoutMsOverride: timeoutOverride,
    );
    final outcome = await _runner.run(request);
    final granted = SubAgentRegistry.toolNamesFor(
      categories,
      allowed: allowedToolIds,
      skills: definition.enabledSkills,
    ).toList(growable: false)
      ..sort();
    // 报告 2-10：显式工具名与类别展开结果求交，调用方写什么就是什么。
    final effective = namedToolFilter == null
        ? granted
        : granted.where(namedToolFilter.contains).toList(growable: false);
    final droppedByFilter = namedToolFilter == null
        ? <String>[]
        : namedToolFilter
              .where((name) => !granted.contains(name))
              .toList()
          ..sort();
    final truncated = outcome.truncated;
    return jsonEncode(<String, dynamic>{
      'ok': outcome.ok,
      if (truncated) 'truncated': true,
      if (truncated)
        'truncatedReason': outcome.finishReason == 'max_tool_calls'
            ? 'Tool-call budget exhausted (maxToolCalls=$maxToolCalls)'
            : 'Step budget exhausted (maxSteps=${request.effectiveMaxSteps})',
      if (truncated && outcome.text.trim().isEmpty)
        'truncationError': 'subagent_truncated',
      if (truncated && outcome.text.trim().isEmpty)
        'nextActions': <String>[
          'Re-dispatch with higher maxToolCalls / maxSteps, or split the task into smaller pieces',
          'Check steps/toolCalls to see where it got stuck, then decide whether to resume or switch approach',
        ],
      'agent': definition.slug,
      if ((args['label']?.toString() ?? '').isNotEmpty)
        'label': args['label']?.toString(),
      'grantedTools': effective,
      'toolsRequested': rawTools == null
          ? null
          : [for (final e in rawTools as List) e?.toString() ?? ''],
      'toolCategoriesEffective': categories
          .map((c) => c.name)
          .toList()
        ..sort(),
      if (namedToolFilter != null)
        'toolNameFilter': namedToolFilter.toList()..sort(),
      // 类别展开容易超出预期（read 会带出 subagent 等），把「展开前/收窄后」
      // 讲清楚；列表**完整**给出（2026-10-03 报告 F-07：省略号截断会掩盖缺失）。
      if (namedToolFilter == null && granted.length > categories.length)
        'toolsNote':
            'tools are **categories**: ${categories.map((c) => c.name).join('/')} expand to '
            '${granted.length} tools (${granted.join(', ')}). '
            'File reading/searching lives in the file tool (action=list/read/grep/info/strings). '
            'Pass explicit tool names for precise control.',
      if (categories.contains(SubAgentCategory.shell))
        'toolsNoteShell':
            'The shell category currently grants no tools: the sandbox shell belongs to the workspace tool surface, not the subagent tool surface (it will be ignored).',
      if (droppedByFilter.isNotEmpty)
        'toolsNoteFiltered':
            'These names are not in this subagent\'s tool surface and were ignored: ${droppedByFilter.join(', ')}',
      'effectiveLimits': <String, dynamic>{
        'timeoutMs': request.effectiveTimeoutMs,
        'maxSteps': request.effectiveMaxSteps,
        // 未设置就不返回（2026-10-03 报告 F-25：0 会被读成「一次调用都不行」）。
        if (maxToolCalls > 0) 'maxToolCalls': maxToolCalls,
      },
      ...outcome.toJson(),
      // 超时错误码：机读码固定 ASCII（2026-10-03 报告 F-09——自由文本码把
      // 中文空格替换成下划线还把步数内嵌进 code，无法作稳定枚举键）。
      if (outcome.status == SubAgentStatus.timeout)
        'error': <String, dynamic>{
          'code': 'SUBAGENT_TIMEOUT',
          'message': outcome.error ?? 'Subagent timed out',
          'detail': <String, dynamic>{
            'steps': outcome.steps,
            'toolCalls': outcome.toolCalls.length,
            'elapsedMs': outcome.elapsedMs,
            'timeoutMs': request.effectiveTimeoutMs,
          },
          'recoverable': true,
        },
      // 字段口径（2026-10-03 报告 F-10：steps 23 vs toolCalls 45 无法解释）。
      if (outcome.steps > 0)
        'fieldsNote': 'steps = model rounds; toolCalls = tool calls actually executed '
            '(one round can issue several calls, so the two usually differ); elapsedMs = wall-clock time.',
      // 零工具调用而工具面非空：如实标注。用户 2026-09-30 报的核心形态就是
      // 「说 OK 但没干活」——ok:true 之外必须能让主代理分清「真做完了」和
      // 「只说了句话」。纯问答任务不调工具是合法的，所以是 warning 不是错误。
      if (outcome.ok && outcome.toolCalls.isEmpty && granted.isNotEmpty)
        'warning': 'This subagent called no tools (${granted.length} available): '
            'if this task should have involved doing something, treat it as unfinished — continue it yourself, or re-dispatch with a narrower scope.',
      if (outcome.status == SubAgentStatus.cancelled)
        'nextActions': <String>[
          'The user aborted this subagent run: do not re-dispatch automatically; wait until they explicitly ask to continue',
          'To continue, re-dispatch with a narrower scope, or state in the main conversation where to resume',
        ]
      else if (!outcome.ok)
        'nextActions': <String>[
          'Retry with the task split smaller, or do this step yourself in the main conversation',
          ..._teamHintFor(domain, enabled: true),
        ],
    });
  }

  /// 读一个正整数控制参数并钳到边界（null = 未传，用默认）。
  static int? _boundedInt(Object? raw, {required int min, required int max}) {
    if (raw == null) return null;
    final value =
        raw is num ? raw.toInt() : int.tryParse(raw.toString().trim());
    if (value == null) return null;
    return value.clamp(min, max);
  }

  /// 单发失败后的团队提示按域给：只提本域能用的预置团（判据 19——点名的
  /// 调用必须真存在于当前助手的名单面）。
  static List<String> _teamHintFor(SubAgentDomain domain, {required bool enabled}) {
    if (!enabled) return <String>[];
    return switch (domain) {
      SubAgentDomain.dev => const <String>[
          'To collaborate with several roles, switch to an expert team: team=dev-team',
        ],
      SubAgentDomain.apk => const <String>[
          'To collaborate with several roles, switch to an expert team: team=apk-team',
        ],
      SubAgentDomain.any => const <String>[
          'To collaborate with several roles, switch to an expert team: team=dev-team / apk-team, or custom members',
        ],
    };
  }

  Future<String> _handleTeam(
    Map<String, dynamic> args, {
    required String teamKey,
    required Object? rawMembers,
    required String? conversationId,
    String? mainSystemPrompt,
    Set<String>? allowedToolIds,
    SubAgentDomain domain = SubAgentDomain.any,
  }) async {
    final goal = (args['task'] ?? '').toString().trim();
    List<SubAgentTeamMember> members;
    String teamName;
    if (rawMembers is List && rawMembers.isNotEmpty) {
      teamName = teamKey.isEmpty ? 'Ad-hoc expert team' : teamKey;
      if (rawMembers.length > kTeamMaxMembers) {
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'team_too_large',
          'message': 'At most $kTeamMaxMembers members at a time (currently ${rawMembers.length}): '
              'each member runs one model round, so more members does not mean faster.',
        });
      }
      members = <SubAgentTeamMember>[];
      for (final entry in rawMembers) {
        final member = SubAgentTeamMember.fromJson(entry);
        if (member == null) {
          return jsonEncode(<String, dynamic>{
            'ok': false,
            'error': 'invalid_member',
            'message': 'Every member needs name / agent / task: $entry',
          });
        }
        members.add(member);
      }
    } else {
      final team = await _teams.byKey(teamKey);
      if (team == null) {
        final available = (await _teams.all())
            .where((item) => SubAgentTeamRegistry.visibleInDomain(item, domain))
            .map((item) => item.id)
            .toList(growable: false);
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'unknown_team',
          'message': 'No expert team named $teamKey',
          'availableTeams': available,
        });
      }
      // 名单面第二道闸：域外预置团（如开发助手点名 apk-team）结构化拒绝。
      if (!SubAgentTeamRegistry.visibleInDomain(team, domain)) {
        final available = (await _teams.all())
            .where((item) => SubAgentTeamRegistry.visibleInDomain(item, domain))
            .map((item) => item.id)
            .toList(growable: false);
        return jsonEncode(<String, dynamic>{
          'ok': false,
          'error': 'team_domain_mismatch',
          'message': 'Expert team "${team.name}" belongs to the ${team.domain == SubAgentDomain.apk ? 'reverse-engineering' : 'development'} domain, '
              'while the current assistant is not in that domain (each role sticks to its own).',
          'availableTeams': available,
        });
      }
      teamName = team.name;
      members = team.members;
    }

    // 解析成员 → 定义，并做存在性 / 域 / 审批 / 授予非空的预检。
    final definitions = <String, SubAgentDefinition>{};
    final missing = <String>[];
    for (final member in members) {
      final definition = await _registry.bySlug(member.agent);
      if (definition == null) {
        missing.add(member.name);
        continue;
      }
      final blocked = _preflight(
        definition: definition,
        categories: definition.categories,
        allowedToolIds: allowedToolIds,
        conversationId: conversationId,
        domain: domain,
        memberName: member.name,
      );
      if (blocked != null) return jsonEncode(blocked);
      definitions[member.agent] = definition;
    }
    if (missing.isNotEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'unknown_subagent',
        'message': 'These members point to subagents that do not exist: ${missing.join(', ')}',
        'availableAgents': (await _registry.all())
            .where((item) => SubAgentRegistry.visibleInDomain(item, domain))
            .map((item) => item.slug)
            .toList(growable: false),
      });
    }

    try {
      final outcome = await runSubAgentTeam(
        teamName: teamName,
        goal: goal,
        members: members,
        definitions: definitions,
        runner: _runner,
        conversationId: conversationId,
        mainSystemPrompt: mainSystemPrompt,
      );
      return jsonEncode(outcome.toJson());
    } on StateError catch (error) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'invalid_dependency_graph',
        'message': error.message,
      });
    }
  }

  /// 派发前预检：域不匹配 / 工具面为空 / 写类子代理没开免审批 → 结构化拒绝。
  Map<String, dynamic>? _preflight({
    required SubAgentDefinition definition,
    required Set<SubAgentCategory> categories,
    required Set<String>? allowedToolIds,
    /// 派发它的会话：免审批按会话查，没有 id 一律按需要审批处理。
    String? conversationId,
    SubAgentDomain domain = SubAgentDomain.any,
    String? memberName,
  }) {
    final who = memberName == null || memberName.isEmpty
        ? definition.slug
        : '$memberName(${definition.slug})';
    // 与循环同口径：启用的技能也会带来技能读取工具，预检不能漏算。
    final granted = SubAgentRegistry.toolNamesFor(
      categories,
      allowed: allowedToolIds,
      skills: definition.enabledSkills,
    );
    // 名单面第二道闸：域外子代理即使被点名（MCP 面/旧会话残留提示词）也不放行。
    if (!SubAgentRegistry.visibleInDomain(definition, domain)) {
      return _domainMismatch(definition, domain, memberName: memberName);
    }
    if (granted.isEmpty) {
      return <String, dynamic>{
        'ok': false,
        'error': 'subagent_no_tools',
        'message': 'Subagent "$who" needs tools by category that the current assistant has none of: '
            'a subagent can only use tools its dispatching assistant has too.',
      };
    }
    if (definition.requiresApproval &&
        categories.contains(SubAgentCategory.write) &&
        !SessionModeRuntime.policyFor(conversationId).bypassesApproval) {
      return <String, dynamic>{
        'ok': false,
        'error': 'subagent_approval_required',
        'message': 'Subagent "$who" has "ask me before dispatching" on, but subagents run in the background with no approval UI: '
            'switch to the approval-free goal mode with /goal <target> before dispatching, or turn off its write permission (make it a read-only role).',
      };
    }
    return null;
  }

  /// 域不匹配的结构化拒绝（双方向通用：开发助手点逆向域、逆向助手点开发域都拦）。
  Map<String, dynamic> _domainMismatch(
    SubAgentDefinition definition,
    SubAgentDomain domain, {
    String? memberName,
  }) {
    final who = memberName == null || memberName.isEmpty
        ? definition.slug
        : '$memberName(${definition.slug})';
    final defDomain =
        definition.domain == SubAgentDomain.apk ? 'reverse-engineering' : 'development';
    final curDomain = switch (domain) {
      SubAgentDomain.apk => 'reverse-engineering',
      SubAgentDomain.dev => 'development',
      SubAgentDomain.any => 'general',
    };
    // 域标签拼成「reverse-engineering domain」这种整词：既有单测断的就是这个词
    // （原中文词「逆向域」，单测已同步更新，2026-11-24 v111）。
    final defLabel = '$defDomain domain';
    final curLabel = '$curDomain domain';
    return <String, dynamic>{
      'ok': false,
      'error': 'subagent_domain_mismatch',
      'message': 'Subagent "$who" is a $defLabel role, while the current assistant belongs to $curLabel (each role sticks to its own: '
          'the two role sets are never borrowed across). Switch to a role from this domain, or dispatch from a $defLabel assistant.',
    };
  }

  Future<String> _unknownAgent(String agentKey, SubAgentDomain domain) async {
    final available = (await _registry.all())
        .where((item) => SubAgentRegistry.visibleInDomain(item, domain))
        .map((item) => item.slug)
        .toList(growable: false);
    return jsonEncode(<String, dynamic>{
      'ok': false,
      'error': 'unknown_subagent',
      'message': 'No subagent named $agentKey',
      'availableAgents': available,
    });
  }

  static const String toolName = LocalToolNames.subagent;
}
