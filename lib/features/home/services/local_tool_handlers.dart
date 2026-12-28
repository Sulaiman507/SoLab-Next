part of 'local_tools_service.dart';

Future<String> _handleApkProjectInfo(ToolContext context) async {
  final repository = context.chatService?.chatRepositoryOrNull;
  if (repository == null) {
    return jsonEncode({
      'error': 'chat_service_unavailable',
      'message': 'Chat service is not ready yet; please try again later.',
    });
  }
  final service = ApkProjectService(repository);
  final report = await _readPatchMemoryReport();
  final activeTarget = await ApkWorkspaceBindingService.activeApkPath();
  final resumeState = await ApkWorkspaceBindingService.taskResumeState();
  if (report == null) {
    if (activeTarget != null && activeTarget.isNotEmpty) {
      return jsonEncode({
        'boundApk': activeTarget,
        'source': 'last_modified',
        'report': null,
        'workflow': _projectWorkflowState(null, resumeState),
        'message':
            'No local analysis report on the workbench, but there is a recently modified target (see boundApk). Rebuild the report with analyze_apk_workspace first, or get details with dex_search / dex_xref.',
      });
    }
    return jsonEncode({
      'error': 'no_apk_selected',
      'workflow': _projectWorkflowState(null, resumeState),
      'message':
          'No APK project right now; pick an APK on the APK workbench and finish analyzing it first.',
    });
  }
  final project = await service.findBySha256(
    (report['sha256'] ?? '').toString(),
  );
  if (project == null) {
    return jsonEncode({
      'error': 'project_not_found',
      'message':
          'The current report has no matching project record; please analyze it again on the APK workbench.',
      'sha256': report['sha256'],
    });
  }
  final info = service.projectInfoForAi(project);
  final sourceApk = report['sourceApk'];
  final freshness = await _freshnessWithBoundApk(report, activeTarget);
  // 已处理产物身份检测：绑定目标（或报告源）是本工具链成品时显式标注，
  // 防止把成品当原包重做（用户实测缺陷）。
  final identityTarget = (activeTarget != null && activeTarget.isNotEmpty)
      ? activeTarget
      : (sourceApk is Map ? sourceApk['path']?.toString() : null);
  final artifactIdentity = (identityTarget != null && identityTarget.isNotEmpty)
      ? await ApkArtifactIdentityService.identify(
          identityTarget,
          memoryRepository: context.memoryRepository,
        )
      : null;
  return jsonEncode({
    ...info,
    'analysisVersion':
        (report['analysisVersion'] as num?)?.toInt() ?? info['analysisVersion'],
    if (sourceApk is Map) 'reportSourceApk': sourceApk,
    if (activeTarget != null && activeTarget.isNotEmpty)
      'boundApk': activeTarget,
    'reportFreshness': freshness,
    if (artifactIdentity != null) 'artifactIdentity': artifactIdentity.toJson(),
    if (artifactIdentity != null) 'identityGuidance': artifactIdentity.guidance,
    'workflow': _projectWorkflowState(freshness, resumeState),
    ...(await _incrementalBuildContext(activeTarget, sourceApk)),
    'source': 'explicit',
    'consistencyHint':
        'Comparing reportSourceApk (the APK the report belongs to) with boundApk (the current continuous-modification target):'
        'When the file names differ or the report sourceApk is missing, the report may belong to an older APK, or the current target is'
        'a different APK; re-analyze the current target with analyze_apk_workspace before modifying.'
        'When artifactIdentity.isProcessedArtifact=true, the current target is an artifact of this toolchain;'
        'only stack further modifications on it — never redo it as if it were the original package.',
  });
}

Map<String, dynamic> _projectWorkflowState(
  Map<String, dynamic>? freshness,
  Map<String, dynamic> resumeState,
) {
  final stale = freshness?['status'] == 'stale';
  final activeArtifact = resumeState['activeArtifact'];
  final waitingVerification =
      activeArtifact is Map &&
      activeArtifact['pendingMemoryStatus'] == 'awaiting_user_verification';
  final stage = freshness == null
      ? 'analysis_required'
      : stale
      ? 'analysis_stale'
      : waitingVerification
      ? 'verification_required'
      : 'analysis_ready';
  return {
    'stage': stage,
    'nextTool': switch (stage) {
      'analysis_required' ||
      'analysis_stale' => LocalToolNames.apkAnalyzeWorkspace,
      'verification_required' => LocalToolNames.askUser,
      _ => LocalToolNames.apkReport,
    },
    'activeApk': resumeState['activeApk'],
    'activeApkExists': resumeState['activeApkExists'] == true,
    'recentCheckpoints': resumeState['recentToolCheckpoints'] ?? const [],
    if (activeArtifact is Map) 'activeArtifact': activeArtifact,
  };
}

Future<String> _handleAgentRuntimeGuide(
  Map<String, dynamic> args,
  Assistant assistant,
  MemoryRepository? memoryRepository,
  WorldBookProvider? worldBookProvider,
  AgentSkillProvider? agentSkillProvider,
  InstructionInjectionProvider? instructionInjectionProvider,
) async {
  final runtimeToolNames = _runtimeToolNames(args, assistant);
  Future<bool> initialize(Future<void> Function()? action) async {
    if (action == null) return false;
    try {
      await action();
      return true;
    } catch (_) {
      return false;
    }
  }

  final readiness = await Future.wait<bool>([
    initialize(worldBookProvider?.initialize),
    initialize(agentSkillProvider?.initialize),
    initialize(instructionInjectionProvider?.initialize),
  ]);
  final activeBookIds =
      worldBookProvider?.activeBookIdsFor(assistant.id).toSet() ??
      const <String>{};
  final activeBooks =
      worldBookProvider?.books
          .where((book) => book.enabled && activeBookIds.contains(book.id))
          .map((book) => book.name)
          .toList(growable: false) ??
      const <String>[];
  final injections =
      instructionInjectionProvider
          ?.activesFor(assistant.id)
          .map(
            (injection) => {
              'title': injection.title,
              if (injection.group.isNotEmpty) 'group': injection.group,
            },
          )
          .toList(growable: false) ??
      const <Map<String, String>>[];
  final installedSkillCount =
      agentSkillProvider?.skills.where((skill) => skill.enabled).length ?? 0;
  final activeBookEntries =
      worldBookProvider?.books
          .where((book) => book.enabled && activeBookIds.contains(book.id))
          .expand((book) => book.entries)
          .where((entry) => entry.enabled && entry.content.trim().isNotEmpty)
          .length ??
      0;
  final injectionPromptChars =
      instructionInjectionProvider
          ?.activesFor(assistant.id)
          .fold<int>(0, (sum, item) => sum + item.prompt.trim().length) ??
      0;

  return jsonEncode(
    {
      'automatic': {
        'instructionInjections': {
          'active': injections,
          'when':
              'The app appends this automatically at the end of the system prompt of every request; do not ask for the full text again.',
        },
        'memory': {
          'enabled': assistant.enableMemory,
          'autoOrganize': assistant.autoOrganizeMemory,
          'repositoryAvailable': memoryRepository != null,
          'promptMode': 'system_rules_plus_on_demand_index',
          'memoryContentAutoInjected': false,
          'tools': [
            'memory_read',
            'memory_update',
            'memory_search_profile',
            'memory_edit',
            'memory_delete',
            'update_user_profile',
          ],
          'when':
              'Read by task relevance; only save stable preferences and workflows the user confirmed.',
        },
        'pastConversationRecall': {
          'enabled': assistant.allowPastConversationRecall,
          'tool': 'chat_search',
          'when':
              'When historical conversation evidence is needed, retrieve it on demand; do not treat the history summary as facts about the current APK.',
        },
        'customFeatures': {
          'when':
              'Read the rules only when the current report has a matching hit, or the next step really depends on them; do not re-read them for every task.',
        },
        'patchNotes': {
          'when':
              'After a write succeeds, automatically record a modification note for the current APK; at task start, use apk_note_read to avoid duplicate modifications.',
        },
      },
      'onDemand': {
        'worldBooks': {
          'active': activeBooks,
          'tool':
              'Only read a few entries via the route topics when the knowledge book would change the next step.',
        },
        'installedSkills': {
          'enabledCount': installedSkillCount,
          'tool':
              'Only read it when an enabled user Skill is relevant to the current task.',
        },
        'builtInSkills': {
          'Only read the specified Skill when the current task needs extra steps.',
        },
        'patchExperience': {
          'Only read it when verified experience with a similar patch exists; record the result after install verification.',
        },
        'toolSelection': {
          'tool':
              'Only re-read get_solab_tool_map when unsure about the next step.',
        },
      },
      'contextReadiness': {
        'worldBooks': {
          'providerAvailable': worldBookProvider != null,
          'loaded': readiness[0],
          'activeBookCount': activeBooks.length,
          'activeEntryCount': activeBookEntries,
        },
        'installedSkills': {
          'providerAvailable': agentSkillProvider != null,
          'loaded': readiness[1],
          'enabledCount': installedSkillCount,
        },
        'instructionInjections': {
          'providerAvailable': instructionInjectionProvider != null,
          'loaded': readiness[2],
          'activeCount': injections.length,
          'promptChars': injectionPromptChars,
        },
        'memory': {
          'repositoryAvailable': memoryRepository != null,
          'enabled': assistant.enableMemory,
        },
      },
      'requiredOrder': [
        'Read the current report first; only analyze when it is missing, stale, or the APK was explicitly switched.',
        'Only call locating tools that directly reduce the current uncertainty; do not retry after a failure with the same arguments.',
        'Prefer resuming the current session snapshot; when the exact target is authorized, finish in one go with dryRun=true+applyAfterPreview=true; for a pure preview, call applyArguments as-is.',
        'After a direct DEX patch, use apk_sign; only use apk_rebuild when a decoded directory was edited.',
      ],
      // 工具清单不在运行时指南里重复罗列：本轮 tools/list 已声明全部
      // 工具，再回传 localToolIds 纯属冗余（此前 31 个 id 白占上下文）。
      'availableLocalToolCount': runtimeToolNames.length,
      'availableLocalTools': runtimeToolNames.toList()..sort(),
      'externalMcpTools': {
        'naming': 'mcp__<server>__<tool>',
        'note':
            'The user\'s external MCP tools (e.g. MT) have been merged into this round\'s tool list under these names, refreshed every round; call them directly by name without asking whether they exist.',
      },
    },
    toEncodable: (value) =>
        value is Set ? value.toList(growable: false) : value.toString(),
  );
}

/// APK 知识书读取：刻意不接工作区/项目参数——世界书是全局知识（见
/// [WorldBookStore]），同一助手在任何工作区读同一套已激活的书。
Future<String> _handleApkKnowledge(
  Map<String, dynamic> args,
  Assistant assistant,
  WorldBookProvider? worldBookProvider, {
  String? conversationId,
}) async {
  if (worldBookProvider == null) {
    return jsonEncode({
      'error': 'world_book_unavailable',
      'message': 'The knowledge book is not ready yet; please try again later.',
    });
  }
  final rawTopics = args['topics'];
  if (rawTopics is! List) {
    return jsonEncode({
      'error': 'invalid_topics',
      'message': 'topics must be an array of knowledge topic strings.',
    });
  }
  final topics = rawTopics
      .map((topic) => topic.toString().trim())
      .where((topic) => topic.isNotEmpty)
      .toList(growable: false);
  if (topics.isEmpty) {
    return jsonEncode({
      'error': 'invalid_topics',
      'message': 'topics must not be empty.',
    });
  }
  final rawLimit = args['maxEntries'];
  final parsedLimit = rawLimit is num
      ? rawLimit.toInt()
      : int.tryParse(rawLimit?.toString() ?? '');
  final limit = (parsedLimit ?? 3).clamp(1, 5).toInt();
  await worldBookProvider.initialize();
  final prefetched = ToolSessionState.prefetchedKnowledge(
    _toolSessionKey(assistant, conversationId),
  );
  final entries = worldBookProvider
      .retrieveActiveEntries(
        assistantId: assistant.id,
        topics: topics,
        limit: limit + prefetched.length,
      )
      .where((entry) => !prefetched.contains(entry['entryName']))
      .take(limit)
      .toList(growable: false);
  // F-48（2026-10-04）：空命中必须能区分「世界书没配」与「主题没对上」——
  // 两种状态的后续动作完全不同（去配置 vs 换词重查）。启用条目数与已知
  // 主题样本从 provider 现算（与 agent_runtime_guide 同一数据源）。
  String emptyInstruction;
  var activeEntryCount = 0;
  final knownTopicSample = <String>{};
  for (final bookId in worldBookProvider.activeBookIdsFor(assistant.id)) {
    final book = worldBookProvider.getById(bookId);
    if (book == null) continue;
    for (final entry in book.entries) {
      if (!entry.enabled) continue;
      activeEntryCount++;
      // 主题样本给模型看：只给显示词（中文关键词是隐藏检索词，不外露）。
      knownTopicSample.addAll(entry.displayKeywords.take(4));
    }
  }
  if (entries.isEmpty) {
    emptyInstruction = activeEntryCount == 0
        ? 'This assistant has no knowledge entries enabled (the world book is not configured, or all entries are disabled — a configuration state, not a fault).'
              'If methodology knowledge is needed, guide the user to enable the relevant entries in Settings → World Book; continue this time based on the report and the toolchain flow.'
        : 'The knowledge base has $activeEntryCount enabled entries, but none matched these topics'
              '(matching scores substrings of entry names / keywords / body text; synonyms are not accepted).'
              'Known topic samples: ${knownTopicSample.take(12).join(', ')}.'
              'Retry with these words, or continue based on the report and the toolchain flow.';
  } else {
    emptyInstruction =
        'These entries are the instruction manual for the current task. Turn each item into a checklist and verify it against the report or tool results; do not assume an entry that was not returned is in effect.';
  }
  return jsonEncode({
    'topics': topics,
    'returned': entries.length,
    'activeEntryCount': activeEntryCount,
    'entries': entries,
    'instruction': emptyInstruction,
  });
}

String _toolSessionKey(Assistant assistant, String? conversationId) =>
    conversationId == null || conversationId.isEmpty
    ? 'assistant:${assistant.id}'
    : 'conversation:$conversationId';

Future<String> _handleInstalledSkills(
  Map<String, dynamic> args,
  AgentSkillProvider? provider,
) async {
  if (provider == null) {
    return jsonEncode({'error': 'skill_store_unavailable'});
  }
  final rawTopics = args['topics'];
  if (rawTopics is! List) {
    return jsonEncode({'error': 'invalid_topics'});
  }
  final topics = rawTopics
      .map((topic) => topic.toString().trim())
      .where((topic) => topic.isNotEmpty)
      .toList(growable: false);
  final rawLimit = args['maxEntries'];
  final parsedLimit = rawLimit is num
      ? rawLimit.toInt()
      : int.tryParse(rawLimit?.toString() ?? '');
  await provider.initialize();
  final skills = provider.retrieve(
    topics: topics,
    limit: (parsedLimit ?? 3).clamp(1, 5).toInt(),
  );
  return jsonEncode({
    'topics': topics,
    'returned': skills.length,
    'skills': skills
        .map(
          (skill) => {
            'id': skill.id,
            'name': skill.name,
            'description': skill.description,
            'version': skill.version,
            'sourceUrl': skill.sourceUrl,
            'topics': skill.topics,
            'content': skill.content,
          },
        )
        .toList(growable: false),
    'instruction':
        'The Skill adds supplementary steps for the current task. Execute the applicable parts one by one, with the report, tool results, previews, and user confirmation as the final boundaries.',
    if (skills.isEmpty)
      'emptyHint':
          'The skill library has no matching entry right now (the user installed no skills, or the topic does not match). This is not a tool failure:'
          'Use the world knowledge from get_apk_knowledge, or just proceed with the toolchain flow.',
  });
}

/// F5：签名包续改检测——当前连续修改目标（boundApk=activeApkPath）是签名包
/// （源自报告源 APK 的构建链）时标记 incrementalFromSource。目标缺失时改用
/// build 索引里最新签名包（rootSource 匹配报告源）判定。
Future<Map<String, dynamic>> _incrementalBuildContext(
  String? boundApk,
  Object? sourceApk,
) async {
  final reportFile =
      (sourceApk is Map ? sourceApk['fileName']?.toString() : '') ?? '';
  if (reportFile.isEmpty) return const {};
  final builds = await ApkWorkspaceBindingService.readBuilds();
  final noTarget = boundApk == null || boundApk.isEmpty;
  // 定位当前签名包：优先 boundApk 路径匹配，无目标时取最新签名包（kind=build）
  Map<String, dynamic>? current;
  if (!noTarget) {
    for (final b in builds) {
      if (b['output'] == boundApk) {
        current = b;
        break;
      }
    }
  } else {
    for (final b in builds) {
      if (b['kind'] == 'build' || b['signed'] == true) {
        current = b;
        break; // 索引按时间倒序，第一个签名包即最新
      }
    }
  }
  if (current == null) {
    // 无签名包可核对：无当前目标时一致性无法核对（P3 盲区显式化）
    if (noTarget) {
      return {
        'boundApkUnresolved': true,
        'incrementalHint':
            'There is no continuous modification target right now (boundApk is missing), so consistency cannot be checked by path:'
            'Re-analyze the target APK with analyze_apk_workspace before modifying;'
            'the build index has no matching signed-package record either.',
      };
    }
    return const {};
  }
  final source =
      (current['rootSource'] ?? current['source'] ?? current['input'])
          ?.toString() ??
      '';
  final isIncremental = source.isNotEmpty && source.contains(reportFile);
  if (!isIncremental) return const {};
  final targetOutput = current['output']?.toString() ?? boundApk ?? '';
  return {
    'currentTargetIsBuild': true,
    'incrementalFromSource': true,
    if (noTarget) 'boundApkUnresolved': true,
    'incrementalHint':
        'The current target ($targetOutput) is a signed-package artifact (from the build chain of the report source APK $reportFile); a different SHA from the report is normal.'
        'DEX / method / field locating (dex_search, class_outline, dex_xref) runs directly against the current package;'
        'report decision evidence (rule hits / components) is still based on the source APK; modification results are judged by install verification.',
  };
}

/// F5：freshness 绑定当前目标文件指纹。连续修改目标（boundApk=activeApkPath）
/// 与报告源 APK 文件名不一致（如签名包续改、换包）→ 强制 stale，触发重建
/// 报告流程；无当前目标 → 无法核对，降为 unknown。
Future<Map<String, dynamic>> _freshnessWithBoundApk(
  Map<String, dynamic> report,
  String? boundApk,
) async {
  final base = await ApkWorkspaceService.reportFreshnessOf(report);
  final target = boundApk ?? '';
  final sourceApk = report['sourceApk'];
  final reportFile =
      (sourceApk is Map ? sourceApk['fileName']?.toString() : '') ?? '';
  if (target.isEmpty) {
    return {
      ...base,
      if (base['status'] == 'fresh') 'status': 'unknown',
      'boundApkCheck':
          'There is no continuous modification target right now (boundApk is missing), so the file fingerprint cannot be checked (P3 blind spot); re-analyze the target APK with analyze_apk_workspace and check again',
    };
  }
  if (reportFile.isEmpty) return base;
  final boundName = target.split('/').last;
  if (boundName != reportFile) {
    return {
      ...base,
      'status': 'stale',
      'action':
          'The current target is $boundName, but the report belongs to $reportFile (the source APK) — they do not match:'
          'Report decision evidence is based on the source APK, and the current target is a signed package or another package; first re-analyze with analyze_apk_workspace '
          'the actual current target before making any modification.',
    };
  }
  return base;
}

/// 工具能力总表：列出全部本地 APK 工具的触发信号与流程，供 AI 选工具时查阅。
final Map<String, String> _apkToolMapCache = <String, String>{};

/// 工具描述摘要：首句 + 80 字符上限（目录模式用，见 [_handleApkToolMap]）。
String _summarizeToolDescription(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty) return '';
  final firstSentence = text.split(RegExp(r'(?<=[.。;；])\s*')).first.trim();
  final base = firstSentence.isEmpty ? text : firstSentence;
  return base.length <= 80 ? base : '${base.substring(0, 80)}…';
}

String _handleApkToolMap(
  Assistant assistant,
  Map<String, dynamic> args, {
  String? conversationId,
}) {
  final requestedRaw = args['tool']?.toString().trim();
  // 第 61 项：模型函数面声明的是发布名（analyzer_open），而 assistant.localToolIds
  // 存的是内部名（analyzer.open）。总表过去只按内部名判「是否启用」，于是
  // get_solab_tool_map(tool=analyzer_find_field_usage)——恰好是函数面看得见、
  // ToolArgumentGuard 又建议来查参数的那个名字——直接回 tool_not_available，
  // 把「缺参数就查总表」这条恢复路径堵死。这里统一归一化成内部名再判。
  final requestedTool = requestedRaw == null || requestedRaw.isEmpty
      ? requestedRaw
      : AnalyzerToolNames.internalName(requestedRaw);
  // 目录过滤（2026-09-15 真机 P3）：全量目录噪音大，Agent 为拿三个写入
  // 工具的 schema 多花 3 次单读。filter 支持 declaredNow（本轮已声明）/
  // missing（启用但本轮未声明）/ write（写操作工具）。
  final filter = args['filter']?.toString().trim();
  final supportsFilter = requestedTool == null || requestedTool.isEmpty;
  bool filterMatches(String toolName, {required bool declared}) {
    if (!supportsFilter || filter == null || filter.isEmpty) return true;
    switch (filter) {
      case 'declaredNow':
        return declared;
      case 'missing':
        return !declared;
      case 'write':
        return ApkAgentPolicy.mutationToolNames.contains(toolName);
      default:
        return true;
    }
  }

  // 目录语义 = 能力总表：assistant 启用的全部工具（含 analyzer.*），
  // 不是本轮实际下发的函数子集。此前用 __runtimeToolNames 当目录全集，
  // Tier0 轻量路由下只剩编排/记忆类，Agent 误判「写工具缺失」而中断
  // （实测执行层一切正常，纯粹是目录层与启用集脱节）。
  final enabledToolIds = assistant.localToolIds.toSet();
  final sortedEnabled = enabledToolIds.toList()..sort();
  final runtimeNames = _runtimeToolNames(args, assistant);
  // 2026-11-24 审计 M3：declaredThisTurn 此前直接取静态启用集——只读/plan
  // 下变更类工具仍报 declaredNow:true，与本轮实际下发的工具面不符。
  // 用生效策略过滤：与 filterDefinitions 同一把尺子。
  final toolMapPolicy = SessionModeRuntime.policyFor(conversationId);
  final declaredThisTurn =
      runtimeNames
          .intersection(enabledToolIds)
          .where(
            (name) =>
                toolMapPolicy.allowsMutation ||
                !kMutatingToolNames.contains(name),
          )
          .toList()
        ..sort();
  // 缓存键必须含 **filter**（2026-09-21 复测 D6）：过去只有启用集 + 本轮声明 +
  // requestedTool，于是「先不带 filter 查一次全量」会把结果缓存住，之后任何
  // filter=write/missing 都命中那份未过滤的响应 —— 表现为 filter 静默失效
  // （真机复现：三次调用全回 44/44 且 filterApplied=false，而非法枚举又会被
  // 守卫拒，说明参数确实到过校验层，是这一层吃掉了差异）。
  final cacheKey =
      '${sortedEnabled.join('\u0001')}\u0000${declaredThisTurn.join('\u0001')}'
      '\u0000${requestedTool ?? ''}'
      '\u0000${supportsFilter ? (filter ?? '') : '<tool-mode>'}';
  final cached = _apkToolMapCache[cacheKey];
  if (cached != null) return cached;
  final definitionsByName = <String, Map>{};
  for (final definition in <Map<String, dynamic>>[
    ...LocalToolsService.buildToolDefinitions(
      assistant: assistant,
      supportsTools: true,
    ),
    ...AnalyzerGatewayTools.buildDefinitions(assistant.localToolIds.toSet()),
  ]) {
    if (definition['function'] case final Map function) {
      final declaredName = function['name'].toString();
      definitionsByName[declaredName] = function;
      // 声明用发布名（analyzer_open），总表却按 assistant.localToolIds 枚举
      // （内部名 analyzer.open）。只按声明名做键，这四项在总表里既没有
      // description 也没有 parameters，单读还会回一句「仅可按 parameters
      // 调用」却没有 parameters（第 61 项）。补一条内部名别名索引即可对齐。
      definitionsByName.putIfAbsent(
        AnalyzerToolNames.internalName(declaredName),
        () => function,
      );
    }
  }
  final requestedEnabled = requestedTool != null && requestedTool.isNotEmpty;
  // DEF-05（2026-09-19 复测）：tool_batch / mcp_task_status 由 MCP 面注册
  // （不进 assistant.localToolIds），过去在工具总表里查不到——而 MCP 指令恰恰
  // 让 agent 用本工具补全参数，这条路是断的。这里放行面级系统工具。
  final systemLevelToolIds = <String>{
    LocalToolNames.toolBatch,
    'mcp_task_status',
  };
  if (requestedEnabled &&
      !enabledToolIds.contains(requestedTool) &&
      !systemLevelToolIds.contains(requestedTool)) {
    final related = sortedEnabled
        .where(
          (name) =>
              name.contains(requestedTool) ||
              AnalyzerToolNames.publishedName(
                name,
              ).contains(requestedRaw ?? requestedTool),
        )
        .take(5)
        .toList(growable: false);
    return jsonEncode({
      'error': 'tool_not_available',
      'message':
          'Tool ${requestedRaw ?? requestedTool} is not enabled for the current assistant (see callableToolNames for the available list).',
      if (related.isNotEmpty) 'similarNames': related,
    });
  }
  final selectedNames = requestedEnabled
      ? <String>[requestedTool]
      : sortedEnabled
            .where(
              (name) => filterMatches(
                name,
                declared: declaredThisTurn.contains(name),
              ),
            )
            .toList();
  final tools = <Map<String, dynamic>>[
    for (final name in selectedNames)
      {
        'name': name,
        'declaredNow': declaredThisTurn.contains(name),
        // 第 61 项：目录按 localToolIds 枚举，analyzer 四项因此在总表里显示点号
        // 内部名，而函数面声明的可调用名是下划线发布名。显式给出后者，避免模型
        // 照着目录去点一个自己函数表里不存在的名字。
        if (AnalyzerToolNames.publishedName(name) != name)
          'publishedName': AnalyzerToolNames.publishedName(name),
        if (definitionsByName[name]?['description'] != null)
          // 目录模式（不带 tool=）只给一句话摘要：整份目录原来 19KB 超结果
          // 上限被截断，so_*/signature_bypass 这类靠后的工具直接看不见，
          // Agent 因此误判「没有签名工具」（2026-09-15 真机）。完整描述与
          // 参数用 tool=<name> 单读，不受截断影响。
          'description': requestedEnabled
              ? definitionsByName[name]!['description']
              : _summarizeToolDescription(
                  definitionsByName[name]!['description'],
                ),
        if (requestedEnabled && systemLevelToolIds.contains(name))
          'description': name == LocalToolNames.toolBatch
              ? 'Batch runner: run up to 8 tool calls in one round trip; each entry '
                    'is {tool, args}. Inner calls reuse full per-call semantics '
                    '(lane queueing, timeout, loop guard, async queueing); a failed '
                    'inner call stays as an isError entry without aborting the batch; '
                    'total budget 120s. Cannot nest itself.'
              : 'Poll an asynchronous MCP task by taskId; returns status/phase/'
                    'elapsedMs and the final result payload.',
        if (requestedEnabled &&
            !systemLevelToolIds.contains(name) &&
            definitionsByName[name]?['parameters'] is Map)
          'parameters': name == LocalToolNames.soAnalyze
              ? _fullSoAnalyzeParameters(
                  definitionsByName[name]!['parameters'] as Map,
                )
              : definitionsByName[name]!['parameters'],
      },
  ];
  final result = jsonEncode({
    'tools': tools,
    // 工作区/沙盒能力目录（2026-10-02 用户反馈：模型不知道沙盒里能干什么，
    // 一直用 file 工具整篇读写，也没意识到可以装依赖）。
    'workspace': workspaceCapabilitySection(),
    'callableToolNames': [for (final tool in tools) tool['name']],
    'declaredThisTurn': declaredThisTurn,
    'compact': !requestedEnabled,
    // 过滤自证（2026-09-19 复测：三档 filter 当时返回同一份内容，调用方无法
    // 判断过滤到底有没有生效）。这里显式回执 filter / returned / total。
    'filterApplied': supportsFilter && filter != null && filter.isNotEmpty,
    'returned': tools.length,
    'totalEnabled': sortedEnabled.length,
    if (supportsFilter && filter != null && filter.isNotEmpty) 'filter': filter,
    'contract': requestedEnabled
        ? (declaredThisTurn.contains(requestedTool)
              ? 'This tool may only be called with parameters.'
              : 'This tool is enabled: call it directly (the execution layer allows it once enabled);'
                    'Not appearing in this round\'s function list only affects declaration cost, not execution. Do not conclude the capability is missing because of that.')
        : 'This is the full capability table (all tools the assistant has enabled; description gives only a one-sentence summary).'
              'filter=write shows only write-operation tools; declaredNow/missing filter by this round\'s declarations.'
              'For the full description and parameters, read the tool alone with get_solab_tool_map(tool=<name>) (unaffected by result truncation).'
              'Only a tool missing from the catalog is truly not enabled; do not judge capability by this round\'s declaredThisTurn.',
  });
  if (_apkToolMapCache.length >= 16) {
    _apkToolMapCache.remove(_apkToolMapCache.keys.first);
  }
  _apkToolMapCache[cacheKey] = result;
  return result;
}

/// 工作区/沙盒能力目录：让模型知道「有 shell/edit_file/grep/glob」以及
/// 「缺依赖可以去装」，并且**给出择优用法**（改已有文件用 edit_file，别整篇重写）。
///
/// 沙盒是否就绪、装了哪些依赖是运行时状态，这里只给静态目录 + 自检方法：
/// 让模型用 shell `command -v` 自己验，而不是猜或假装有。
Map<String, dynamic> workspaceCapabilitySection() {
  final tools = <Map<String, String>>[
    for (final definition in WorkspaceToolsService.definitions())
      if (definition['function'] case final Map function)
        if (function['name'] != null)
          {
            'name': function['name'].toString(),
            'description': _summarizeToolDescription(
              function['description']?.toString() ?? '',
            ),
          },
  ];
  return <String, dynamic>{
    'tools': tools,
    'prefer': <String, String>{
      'modifyExistingFile':
          'edit_file (precise replacement: change only the lines that need changing; do not rewrite the whole file with write_file — it wastes tokens and easily overwrites others\' or your own changes)',
      'createOrRewriteFile': 'write_file',
      'findByContent': 'grep',
      'findByPath': 'glob',
      'runCommand':
          'shell (runs commands in the Linux sandbox; returns environment_not_ready when the sandbox is not ready)',
      'readLargeFile':
          'read_file + offset/limit to read in sections; do not read the whole file at once',
      'lookAtImage': 'view_image',
    },
    'presets': <Map<String, String>>[
      for (final dependency in EnvironmentDependency.values)
        <String, String>{
          'id': dependency.name,
          'packages': dependency.packages(alpine: false),
        },
    ],
    'checkInstalled':
        'command -v rg jq gcc g++ make java javac readelf objdump',
    'installHint':
        'When the sandbox lacks a dependency, do not work around it or pretend it exists: tell the user to install it in "Settings → Workspace → Environment presets"'
        '(install by group; once installed it applies to all workspaces).',
    'note':
        'When the sandbox is not ready, shell returns environment_not_ready; ask the user to enable the workspace environment in Settings first.',
  };
}

Set<String> _runtimeToolNames(Map<String, dynamic> args, Assistant assistant) {
  final runtime = args['__runtimeToolNames'];
  if (runtime is List) {
    return runtime.map((name) => name.toString()).toSet();
  }
  return assistant.localToolIds.toSet();
}

Map<String, dynamic> _fullSoAnalyzeParameters(Map parameters) {
  final properties = Map<String, dynamic>.from(parameters['properties'] as Map);
  final action = Map<String, dynamic>.from(properties['action'] as Map);
  action['description'] = kSoAnalyzeActionCatalog.join(' | ');
  properties['action'] = action;
  return <String, dynamic>{...parameters, 'properties': properties};
}

Future<String> _handleApkRecordPatchVerification(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final repository = chatService?.chatRepositoryOrNull;
  // F-36 同族：验证回写同样依赖 memoryRepository，端内 Agent 面过去 100% 必挂。
  if (memoryRepository == null) {
    return _apkMemoryToolError(
      'memory_store_unavailable',
      'The patch memory store is unavailable in the current tool surface: process-level injection is missing (this does not happen on a normal install); restart the app to recover.',
      recoverable: true,
    );
  }
  if (repository == null) {
    return _apkMemoryToolError(
      'chat_service_unavailable',
      'Chat service is not ready yet; please try again later.',
      recoverable: false,
    );
  }
  final outcome = (args['outcome'] ?? '').toString();
  final summary = (args['summary'] ?? '').toString().trim();
  if ((outcome != 'success' && outcome != 'failure') || summary.isEmpty) {
    return jsonEncode({
      'error': 'invalid_args',
      'message': 'outcome must be success or failure, and summary is required.',
    });
  }
  // M4（2026-11-24 审计 + 用户 2026-11-24 决定）：验证成功本身不触发清理；
  // 删中间包是破坏性操作，必须用户另行确认。confirmCleanup=true 只能在
  // 用户明确同意清理之后传（Agent 面先走 ask_user_input_v0 问用户），
  // 模型自己不得断言用户同意了。默认 false：只登记验证结论，清理挂起。
  final confirmCleanup = args['confirmCleanup'] == true;
  final report = await _readPatchMemoryReport();
  final activePath = await ApkWorkspaceBindingService.activeApkPath();
  final builds = await ApkWorkspaceBindingService.readBuilds();
  Map<String, dynamic>? artifact;
  for (final build in builds) {
    if (build['output'] == activePath) {
      artifact = build;
      break;
    }
  }
  // 产物档案是否齐全（build 台账 + 已签名 + 预存待验证草稿）。
  // agent 用 apk_archive/signature_bypass 等流式工具直改直签时没有走
  // 台账流程——此前直接拒绝（patch_artifact_not_found / signed_artifact_
  // required），用户实机验证通过的结论记不进记忆（2026-09-15 用户点名
  // 「修改有效了为什么还没更新」）。现在降级：验证结论照样写长期记忆，
  // 只是产物指纹、台账回填与自动清理不可用——记账不该被簿记缺失挡住。
  final artifactReady =
      artifact != null &&
      artifact['kind'] == 'build' &&
      artifact['signed'] == true &&
      artifact['pendingMemoryStatus'] == 'awaiting_user_verification';
  // M4：用户确认清理后的第二次调用——第一次调用已把结论写成 committed，
  // artifactReady 因此为 false，但清理资格仍在（同一签名成品 + 已验证成功）。
  // 没有这一支，确认后重调会走降级分支、永远清不掉。
  final alreadyVerifiedSuccess =
      artifact != null &&
      artifact['kind'] == 'build' &&
      artifact['signed'] == true &&
      artifact['pendingMemoryStatus'] == 'committed_after_user_verification' &&
      artifact['verification'] == 'success';
  // 降级判定：首次登记走台账为正常；已验证成功的重调（只为确认清理）不是降级。
  final verificationDegraded = !artifactReady && !alreadyVerifiedSuccess;
  // 成品文件档案：验证通过时把产物的内容指纹（sha256）连同验证结论一起
  // 沉淀到 patch memory——后续会话拿到这个文件时按指纹反查即可识别
  // 「这是已验证的成品/基线」，不必从原始包重做。
  //
  // 锚点解析顺序（2026-09-15 审核修复）：显式 artifactPath > build 台账的
  // output > activeApkPath。注意 activeApkPath 只是「最后一个被任何工具
  // 碰过的 APK」——analyze_apk_workspace 与任何显式传 path 的工具都会改写
  // 它，常常是原始包；拿它当成品指纹会把源包的 sha 记成「用户已验证的
  // 成品」，后续会话按 sha 反查原始包时被误导成「这是成品/基线，不要从
  // 原始包重做」。所以只有台账成品或显式点名的文件才算可信锚点。
  final explicitArtifactRaw = (args['artifactPath'] ?? '').toString().trim();
  // 越权面收敛：artifactPath 此前只做 exists 检查，可用来探测（并回填哈希）
  // 工作目录外的任意文件。与 file_* 同一套门禁。
  final artifactWorkDir = await ApkWorkspaceBindingService.workDir();
  final explicitArtifact = explicitArtifactRaw.isEmpty
      ? ''
      : (_guardInsideWorkDir(artifactWorkDir ?? '', explicitArtifactRaw) ?? '');
  if (explicitArtifactRaw.isNotEmpty && explicitArtifact.isEmpty) {
    return jsonEncode(
      _pathOutsideWorkspace(explicitArtifactRaw, artifactWorkDir ?? ''),
    );
  }
  if (explicitArtifact.isNotEmpty && !File(explicitArtifact).existsSync()) {
    return jsonEncode({
      'error': 'artifact_not_found',
      'message':
          'The file artifactPath points to does not exist: $explicitArtifact',
    });
  }
  final artifactOutput = (artifact?['output'] ?? '').toString().trim();
  final outputPath = explicitArtifact.isNotEmpty
      ? explicitArtifact
      : artifactOutput.isNotEmpty
      ? artifactOutput
      : (activePath ?? '').trim();
  // 可信锚点 = 台账里的签名成品，或调用方显式点名的文件；否则 outputPath
  // 只是「最近碰过的包」，可以登记实机验证（按 path/sha 反查，不会误命中
  // 别的产物），但绝不写进记忆的产物档案。
  final anchorTrusted =
      explicitArtifact.isNotEmpty || artifactReady || alreadyVerifiedSuccess;
  String outputSha256 = '';
  int outputSize = 0;
  if (outputPath.isNotEmpty && File(outputPath).existsSync()) {
    outputSha256 = await _sha256OfFile(outputPath);
    outputSize = File(outputPath).lengthSync();
  }
  final vendors = await ApkRuleService(
    repository,
  ).vendorsForReport(report ?? const <String, dynamic>{});
  final fingerprint = ApkPatchMemoryService.fingerprintFromReport(
    report ?? const <String, dynamic>{},
    vendors: vendors,
  );
  final operation = (artifact?['operation'] ?? '').toString();
  // MT 签名产物没有 operation 字段，用统一标识避免标题空操作。
  final effectiveOperation = operation.isNotEmpty ? operation : 'apk_build';
  final now = DateTime.now().millisecondsSinceEpoch;
  // 改点来自本次 APK 的修改笔记（apk_note_write 沉淀）：验证经验带上
  // 具体 locator（qualifiedId/so 符号/条目路径），复用时按图索骥，
  // 而不是只有一句抽象方案 + 工具名。
  final pendingDraft = artifact?['pendingMemoryDraft'] is Map
      ? Map<String, dynamic>.from(artifact!['pendingMemoryDraft'] as Map)
      : const <String, dynamic>{};
  final pendingChanges = <Map<String, dynamic>>[
    for (final change in (artifact?['pendingChanges'] as List? ?? const []))
      if (change is Map) Map<String, dynamic>.from(change),
  ];
  final targets = {
    for (final target in _stringList(pendingDraft['targets']))
      if (target.toString().trim().isNotEmpty) target.toString().trim(),
    for (final change in pendingChanges) ...{
      if ((change['locator'] ?? '').toString().trim().isNotEmpty)
        (change['locator'] ?? '').toString().trim(),
      for (final locator in _stringList(change['locators']))
        if (locator.toString().trim().isNotEmpty) locator.toString().trim(),
    },
  }.toList();
  // 标题带改点摘要（locator 取短名，最多 3 个）：纯工具名（如
  // patch_apk_dex_methods）零信息量，看不出改了什么。
  String shortLocator(String loc) =>
      loc.length > 40 ? '${loc.substring(0, 40)}…' : loc;
  final draftTitle = (pendingDraft['title'] ?? '').toString().trim();
  final title = draftTitle.isNotEmpty
      ? draftTitle
      : targets.isEmpty
      ? (outcome == 'success'
            ? 'Verified working: $effectiveOperation'
            : 'Verified not working: $effectiveOperation')
      : (outcome == 'success'
            ? 'Verified working at ${targets.length} places: ${targets.take(3).map(shortLocator).join('; ')}'
            : 'Verified not working at ${targets.length} places: ${targets.take(3).map(shortLocator).join('; ')}');
  // 收敛写入：同指纹收敛为同一条（方案/易错点/改点合并且保留）。
  // pitfall 可选：本次验证发现/规避的易错点，随经验一起沉淀。
  final draftSolution = (pendingDraft['solution'] ?? '').toString().trim();
  final verifiedSolution = draftSolution.isEmpty
      ? summary
      : '$draftSolution\nInstall verification: $summary';
  // 退化指纹不写长期记忆（2026-09-15 审核修复）：报告缺失（直改直签、没有
  // 分析）时指纹只剩 engine=native，isDegenerateFingerprint 为 true——这种
  // 指纹的 key 是常量 '||native|'，写入会与别的 App 的同类写入并进同一条
  // （方案/改点被求并集），而所有读路径都拒绝退化指纹，条目既脏又召回不了。
  final fingerprintDegenerate = ApkPatchMemoryService.isDegenerateFingerprint(
    fingerprint,
  );
  if (!fingerprintDegenerate) {
    await ApkPatchMemoryService.upsertVerification(
      repo: memoryRepository,
      fingerprint: fingerprint,
      outcome: 'verified_$outcome',
      title: title,
      solution: verifiedSolution,
      operation: effectiveOperation,
      pitfall: ApkPatchMemoryService.mergePitfall(
        (pendingDraft['pitfall'] ?? '').toString().trim(),
        (args['pitfall'] ?? '').toString().trim(),
      ),
      targets: targets,
      // D10（2026-09-21 复验）：这里的版本号是**分析报告**（源包）的版本，不是
      // 成品自身读出来的——报告过期/换包时它会错（复验方实测 0.132.0 记成了
      // 0.134.0 的那条），报告缺字段时又是空串，两种都误导。语义澄清放在回执里
      // （记忆 schema 不加列：上游容器优先，见 docs/上游对接进度.md §二）。
      versionName: (report?['versionName'] ?? '').toString().trim(),
      artifacts: [
        // 产物档案只在锚点可信（台账成品 / 显式 artifactPath）时写入：
        // 否则会把「最近碰过的包」的 sha 存成已验证成品，污染
        // findByArtifactSha256 的反查结论。
        if (anchorTrusted && outputSha256.isNotEmpty)
          {
            'sha256': outputSha256,
            'path': outputPath,
            'size': outputSize,
            'fileName': outputPath.split('/').last.split('\\').last,
            'kind': 'patched_output',
            'recordedAt': now,
          },
      ],
    );
  }
  // 用户实机验证登记（独立台账）：交付报告是交付时快照不会自己更新，
  // 运行时弹层交付区靠这份登记按成品指纹反查「通过 · 用户实机」——
  // 完整/降级链路都登记（2026-09-15 用户点名「修改有效了为什么还没更新」）。
  // 只登记真实存在的文件：路径不落地就写，只会给交付区塞一条永不命中的记录。
  if (outputPath.isNotEmpty && File(outputPath).existsSync()) {
    await ApkWorkspaceBindingService.recordUserVerification(
      output: outputPath,
      sha256: outputSha256,
      outcome: outcome,
      summary: summary,
      verifiedAt: now,
    );
  }
  Map<String, dynamic>? cleanup;
  var cleanupPendingConfirmation = false;
  if (artifact != null && (artifactReady || alreadyVerifiedSuccess)) {
    artifact['verification'] = outcome;
    // 证据等级：本链路的结论来自用户口述转述（agent 读 args.outcome 写入），
    // 无机器级安装/启动校验——必须显式标 user_reported，防止未来被当作
    // machine_verified 级可信基线复用。
    artifact['verificationSource'] = 'user_reported';
    artifact['verificationSummary'] = summary;
    artifact['verifiedAt'] = now;
    if (outputSha256.isNotEmpty) {
      artifact['outputSha256'] = outputSha256;
      artifact['outputSize'] = outputSize;
    }
    artifact['pendingMemoryStatus'] = 'committed_after_user_verification';
    await ApkWorkspaceBindingService.replaceBuilds(builds);
    if (outcome == 'success') {
      if (confirmCleanup) {
        cleanup =
            await ApkWorkspaceBindingService.cleanupAfterVerifiedSuccess();
        ToolSessionState.lastBuiltSoPath = null;
        ToolSessionState.lastBuiltSoApkPath = null;
        ToolSessionState.lastBuiltSoEntry = null;
      } else {
        // M4：结论已登记，清理挂起——不删任何文件，等用户确认后再调一次
        // （同参数 + confirmCleanup=true）。模型不得自己把这一步补上。
        cleanupPendingConfirmation = true;
        cleanup = {
          'ok': false,
          'pendingUserConfirmation': true,
          'message':
              'Cleanup is pending user confirmation: the verification conclusion has been recorded, but no intermediate artifacts were deleted. Ask the user (ask_user_input_v0 in Agent mode, or in text for MCP callers without a question tool) whether the intermediate artifacts may be deleted, keeping only the original package and the final signed artifact; only after the user agrees, call record_apk_patch_verification again with the same arguments plus confirmCleanup=true.',
        };
      }
    }
  }
  // 降级/降级子情形的如实回报（2026-09-15 审核修复）：此前正文写死「已写入
  // 长期记忆、但没有产物指纹」，而代码实际可能写了指纹、也可能因指纹退化
  // 根本没写记忆——正文与行为矛盾。现在按实际发生的组合逐项说明。
  final degradedNotes = <String>[
    if (verificationDegraded)
      'This modification did not go through the ledger flow (missing build record or pre-saved draft)',
    if (!anchorTrusted && outputPath.isNotEmpty)
      'The artifact fingerprint anchor is unreliable (no artifactPath was passed; fell back to the most recently touched APK); no artifact record was registered',
    if (fingerprintDegenerate)
      'The missing analysis report degraded the app fingerprint; no long-term memory was written this time',
    if (outputPath.isEmpty || !File(outputPath).existsSync())
      'No finished artifact file to register (artifactPath was not passed and there is no ledger artifact); no on-device verification was recorded',
    if (verificationDegraded)
      'Next time, use the full apk_sign + pre-saved draft chain to get merging and cleanup after user confirmation',
  ];
  final memoryNote = fingerprintDegenerate
      ? 'Fingerprint degraded; no long-term memory written'
      : anchorTrusted
      ? 'Verification conclusion written to long-term memory'
      : 'Verification conclusion written to long-term memory (no artifact fingerprint)';
  return jsonEncode({
    'ok': true,
    'outcome': outcome,
    'operation': effectiveOperation,
    'verificationSource': 'user_reported',
    'memoryWritten': !fingerprintDegenerate,
    'artifactRecorded': anchorTrusted && outputSha256.isNotEmpty,
    if (verificationDegraded) ...{
      'degraded': true,
      if (degradedNotes.isNotEmpty) 'warning': '${degradedNotes.join('；')}。',
    },
    // 消息与 cleanup 结果一致：清理失败就不说“已自动清理”（Agent 曾因
    // 正文与字段矛盾多花一轮手动删除）；清理挂起时也不说“已清理”。
    'message': cleanupPendingConfirmation
        ? 'The user\'s install-verification conclusion has been written to long-term memory; work-directory cleanup is pending user confirmation (see the cleanup field) — ask the user whether the intermediate artifacts may be deleted, then call record_apk_patch_verification again with confirmCleanup=true after the user agrees. Nothing was deleted.'
        : verificationDegraded
        ? 'The user\'s install-verification conclusion has been recorded (degraded: no ledger flow, so no ledger backfill or cleanup; $memoryNote).'
        : outcome == 'success'
        ? (cleanup == null || cleanup['ok'] == true
              ? 'The user\'s install-verification conclusion has been written to long-term memory; the work directory was cleaned, keeping only the original package and the final artifact.'
              : 'The user\'s install-verification conclusion has been written to long-term memory; work-directory cleanup did not finish (see the cleanup field) — please check the leftover intermediate artifacts.')
        : 'The user\'s install-verification conclusion has been written to long-term memory; the work directory was not cleaned, keeping the scene for further fixes.',
    'cleanup': ?cleanup,
  });
}

/// Analyzer Gateway：4 个高阶 API 分派。
Future<String> _handleAnalyzerTool(
  String name,
  Map<String, dynamic> args,
  String contextKey,
) async {
  // D16（2026-09-21 自检）：词表/字段名匹配型能力对 Dart AOT 包结构性不适用
  // （业务不在 DEX 里，字段名还被 AOT 混淆成 field_7/a/b），入口直接回
  // not_applicable：不进入探测流程、不产生耗时、也不写失败记忆。
  // 不拦 analyzer.open——那只是建会话，与目标层无关。
  final gate = await _dartAotNotApplicable(
    capability: name,
    instead:
        'Dart-layer path: so_analyze(action=blutter, blutterAction=search, scope=pp, query=<business term>) '
        'Find the object-pool offset → blutterAction=pool to read the object text and referencing VAs → '
        'so_analyze(action=disasm, addr=<referencing VA>) to read the raw disassembly and judge the read/write direction.',
  );
  if (gate != null) return jsonEncode(gate);
  return AnalyzerGatewayTools(contextKey: contextKey).handle(name, args);
}

/// D16 入口前置层：目标包是 Dart AOT 时，词表/字段名匹配型能力返回
/// `not_applicable: dart_aot` 而不是"未评估/INSUFFICIENT"。
///
/// 为什么必须放在**入口**：这类能力进到探测流程后只有两种结局——耗时后 0 命中，
/// 或者被记成一次失败（同一失败还会被重复记账）。两者都在误导调用方：
/// 前者让模型以为"再换关键词就行"，后者污染失败记忆的统计口径。
///
/// 返回 null 表示适用（可以继续）；返回 Map 表示不适用，直接回给调用方。
/// 关键副作用约定：本函数只读报告，**不写任何记忆**。
Future<Map<String, dynamic>?> _dartAotNotApplicable({
  required String capability,
  required String instead,
}) async {
  Map<String, dynamic>? report;
  try {
    report = await _readPatchMemoryReport();
  } catch (_) {
    // 报告不可读时不拦（"不知道"不等于"不适用"）。
    return null;
  }
  if (report == null) return null;
  final flutterApp = report['flutterApp'];
  if (flutterApp is! Map) return null;
  if (flutterApp['detected'] != true) return null;
  final mode = (flutterApp['mode'] ?? '').toString().trim().toLowerCase();
  // JIT 包（debug/未 AOT）里 Dart 符号还在，词表匹配仍可能命中，故不拦。
  if (mode == 'jit') return null;
  return <String, dynamic>{
    'ok': false,
    'error': 'not_applicable',
    'applicability': 'not_applicable',
    'reason': 'dart_aot',
    'capability': capability,
    'targetLayer': 'dart_aot',
    'failureMemoryRecorded': false,
    'message':
        '$capability is a DEX-layer vocabulary / field-name matching capability, which does not structurally apply to this package (flutterApp.detected=true'
        '${mode.isEmpty ? '' : ', mode=$mode'}): the business logic and fields all live in Dart AOT,'
        'so the DEX layer cannot see the target. No probe was run this time, and no failure memory was written.',
    'instead': instead,
    'nextActions': <Map<String, dynamic>>[
      {
        'action': 'switch_layer',
        'tool': LocalToolNames.soAnalyze,
        'to': 'blutter pool + raw disasm',
        'reason':
            'The real locating path for Dart AOT; it does not rely on DEX vocabulary matching.',
      },
    ],
  };
}

/// 统一解析本地 APK 绝对路径。
/// 返回 (path, error)：path 非空=成功；error 非空=需报错；两者都空=无路径可用。
/// apkPath/path 契约（两者同语义：补丁类工具 schema 用 apkPath，
/// M1-M6 工具链 schema 用 path）：
///   - 绝对路径（/ 开头或含盘符）→ 原样使用
///   - 未传 → 优先沿用当前连续修改的产物；没有才回退当前项目源包。
///   - 相对路径/文件名 → join(工作目录, 输入)。工作目录是用户在 APK 工作台
///     选定的统一工作目录（APK/SO/文件工具共用）。
///   - 工作目录未设置且给了相对路径 → 明确拒绝（不一致时拒绝执行）。
/// 解析本地 APK 路径。
///
/// [bindActive]（F-40，2026-10-04）：是否把解析结果**写回** activeApk 绑定。
/// 写类工具（patch/sign/rebuild）保持 true——「当前产物 = 默认续接」的链语义
/// 依赖它；读类工具（jadx/dex_search/string_scan/apk_archive/class_outline/
/// smali_read）必须传 false：只解析不落任何绑定写（含链头自愈的改绑与
/// clearActiveApkPath），否则一次只读调用就能静默改写「下一个补丁打到哪个包」
/// （真机 v8 D3：读一次报告后 activeApk 从 null 变成报告源包路径）。
Future<(String?, String?)> _resolveLocalApkPath(
  Map<String, dynamic> args,
  ChatService? chatService, {
  bool bindActive = true,
}) async {
  // 隔离工作区（用户 2026-11-24，审计 C1）：门禁只看入参，模型没写路径时
  // 解析器自己找到的目标（当前 APK、台账回退、报告源包、工作目录单包）
  // 绕过了门禁——下面每个隐式候选都要过同一道根检查；显式绝对路径也只认
  // 当前隔离根（不再认全局工作台目录）。非隔离时以下检查全部短路，行为不变。
  final isolated = ProjectScope.currentIsolated;
  final isolatedRoot = isolated ? ProjectScope.currentRoot : null;
  if (isolated && (isolatedRoot == null || isolatedRoot.isEmpty)) {
    // 隔离已确认但根未解析：fail-closed（与 IsolatedWorkspaceGate 同口径）。
    return (
      null,
      'isolated_workspace_root_unresolved: This workspace is isolated but its directory could not be resolved; the APK could not be located. Ask the user to open the workspace and set its directory first.',
    );
  }
  var explicit = (args['apkPath'] ?? args['path'] ?? '').toString().trim();
  if (explicit.isNotEmpty) {
    // zone 别名（/workspace、/chat、/tmp）先归一（v6 D5 / F-33）。
    explicit =
        ApkWorkspaceBindingService.resolveZoneAlias(explicit) ?? explicit;
    final isAbsolute = explicit.startsWith('/') || explicit.contains(':');
    if (isAbsolute) {
      // P0-A 铁律：绝对路径必须位于**某个**已声明根内（工作台全局目录或
      // 当前 zone 根）。v6 D3 / F-31：只认一个根时，设备工作目录里的 APK
      // 会报路径越界，而 workbench 报告读的正是那处——多根命中即接受。
      // 隔离工作区（审计 C1）：只认当前隔离根——全局工作台目录在根外，
      // 显式路径也不得越界（门禁在处理器之前已按同一口径拦过，这里是第二道；
      // run_task_command 的 apkPath 也走这里，Shell 本身仍开放）。
      final roots = isolated
          ? <String>[isolatedRoot!]
          : await ApkWorkspaceBindingService.resolutionRoots();
      if (roots.isEmpty) {
        return (
          null,
          'Workdir is not set: please set the unified workdir on the APK workbench first (all tool reads/writes'
              'are restricted to the workdir), or pass a path inside the workdir directly.',
        );
      }
      String? guarded;
      for (final root in roots) {
        guarded = _guardInsideWorkDir(root, explicit);
        if (guarded != null) break;
      }
      if (guarded == null) {
        return (
          null,
          'Path out of bounds ($explicit): all tool reads/writes must stay inside the declared workdir'
              '(${roots.join(' or ')}). For an external APK, first copy it with file(action=copy) '
              'into the workdir, then use the path inside the workdir.',
        );
      }
      if (!await File(guarded).exists()) {
        final regenerated = await _tryRegenerateSignatureArtifact(guarded);
        if (regenerated != null) return (regenerated, null);
        return (null, await _missingLocalApkMessage(guarded));
      }
      // 上面分支已确认存在（或已返回），此处不再重复 stat——
      // 这是每个 APK 工具调用的公共路径，省一次文件系统往返。
      if (bindActive && guarded.toLowerCase().endsWith('.apk')) {
        await ApkWorkspaceBindingService.setActiveApkPath(guarded);
      }
      return (guarded, null);
    }
    // 相对路径/文件名 → 用统一工作目录拼接
    final dir = await ApkWorkspaceBindingService.workDir();
    if (dir == null || dir.isEmpty) {
      return (
        null,
        'apkPath is a relative path / file name "$explicit"; the "Workdir" must be set on the APK workbench first'
            '(unified workdir: shared by APK / SO / file tools) before it can be resolved to an absolute path. Please pick the workdir on the workbench first,'
            'or pass an absolute path directly.',
      );
    }
    final direct = _joinInsideWorkDir(dir, explicit);
    if (direct == null) {
      return (
        null,
        'Path out of bounds ($explicit): all tool reads/writes must stay inside the unified workdir ($dir).'
            'For an external APK, first copy it into the workdir with file(action=copy), then use the path inside the workdir.',
      );
    }
    if (await File(direct).exists()) {
      if (bindActive && direct.toLowerCase().endsWith('.apk')) {
        await ApkWorkspaceBindingService.setActiveApkPath(direct);
      }
      return (direct, null);
    }
    final matches = await _workspaceApkMatches(explicit);
    if (matches.length == 1) {
      final matched = matches.single['path']?.toString() ?? '';
      if (matched.isNotEmpty) {
        if (bindActive) {
          await ApkWorkspaceBindingService.setActiveApkPath(matched);
        }
        return (matched, null);
      }
    }
    final candidates = matches
        .map((entry) => entry['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .join('、');
    if (candidates.isEmpty) {
      final regenerated = await _tryRegenerateSignatureArtifact(direct);
      if (regenerated != null) return (regenerated, null);
      return (null, await _missingLocalApkMessage(direct));
    }
    return (
      null,
      '"$explicit" matches multiple APKs: $candidates. Call list_workspace_apks first, then pick the exact file name.',
    );
  }
  final active = await ApkWorkspaceBindingService.activeApkPath();
  if (active != null) {
    // 隔离工作区（审计 C1）：active 是隐式目标——存在且落在根内才可用；
    // 根外 active 视为「不可用」，走与「缺失」相同的台账自愈回退（但不做
    // regenerate、不报缺失——active 本身还在，只是不能用；也不清链头，
    // 避免隔离内的一次调用静默改写别的会话/工作区的绑定）。
    final activeExists = await File(active).exists();
    final activeInRoot =
        !isolated || IsolatedWorkspaceGate.allowsAmbientTarget(active);
    if (activeExists && activeInRoot) return (active, null);
    // 链头自愈：active 指向的产物已被清理/删除（自动清中间包、手动删除、
    // 清理工具回收）时，回退到产物索引中仍存在的最新产物并同步修正链头，
    // 防止整条工具链因产物缺失硬中断。
    // 隔离工作区（审计 C1）：回退只取本工作区打标的条目
    // （_filterBuildsByWorkspace，未打标旧条目不可见），且输出必须落在根内
    // ——绝不静默改绑到别的空间的产物。
    final builds = await ApkWorkspaceBindingService.readBuilds();
    final visibleBuilds = isolated ? _filterBuildsByWorkspace(builds) : builds;
    for (final build in visibleBuilds) {
      final candidate = build['output']?.toString();
      if (candidate == null || candidate.isEmpty || candidate == active) {
        continue;
      }
      if (build['exists'] == true) {
        if (isolated && !IsolatedWorkspaceGate.allowsAmbientTarget(candidate)) {
          continue;
        }
        // 读类工具（bindActive=false）只借用存活产物解析路径，不抢链头——
        // 自愈改绑会把「下一个补丁打到哪个包」静默换掉。
        if (bindActive) {
          await ApkWorkspaceBindingService.setActiveApkPath(candidate);
        }
        return (candidate, null);
      }
    }
    // regenerate 的输入是 active 本身；active 在根外时不允许拿它再生
    // （会在根外读写）。只有根内 active 缺失时才允许。
    if (!activeExists && activeInRoot) {
      final regenerated = await _tryRegenerateSignatureArtifact(active);
      if (regenerated != null) return (regenerated, null);
    }
    if (bindActive && !activeExists) {
      await ApkWorkspaceBindingService.clearActiveApkPath();
    }
    // 隔离 + active 在根外：缺失提示会暴露根外路径并把模型引回根外——
    // 不返回，继续向下找根内目标；都没有才在末尾统一拒绝。
    if (!activeExists && activeInRoot) {
      return (null, await _missingLocalApkMessage(active));
    }
  }
  // m-47: in isolated mode without a scope id, readReport falls back
  // to the single global report, which may belong to another scope.
  // Skip the report fallback entirely then; in-root candidates below
  // still apply.
  final report = (isolated && ApkWorkspaceBindingService.currentScopeId == null)
      ? null
      : await ApkWorkspaceService.readReport();
  final repository = chatService?.chatRepositoryOrNull;
  if (report != null && repository != null) {
    final project = await ApkProjectService(
      repository,
    ).findBySha256((report['sha256'] ?? '').toString());
    final sourcePath = project?.sourcePath;
    if (sourcePath != null && sourcePath.isNotEmpty) {
      // 隔离工作区（审计 C1）：报告源包是隐式目标——必须落在根内；根外
      // （如 MCP Home 的挂载包）直接跳过，继续向下找根内目标。
      if (isolated && !IsolatedWorkspaceGate.allowsAmbientTarget(sourcePath)) {
        // 跳过，不返回、不报错。
      } else if (await File(sourcePath).exists()) {
        return (sourcePath, null);
      } else {
        return (null, await _missingLocalApkMessage(sourcePath));
      }
    }
  }
  var workspaceApks = await ApkWorkspaceBindingService.listApks();
  // 附件镜像会让同一包在根与 inbox/ 各存一份：按 (名, 大小) 去重再判唯一，
  // 否则"工作目录只有一个包"的场景会被误报成多个候选。
  final seenApkKeys = <String>{};
  workspaceApks = [
    for (final e in workspaceApks)
      if (seenApkKeys.add('${e['name']}|${e['size']}')) e,
  ];
  if (workspaceApks.length == 1) {
    final path = workspaceApks.single['path']?.toString() ?? '';
    if (path.isNotEmpty) {
      // 隔离工作区（审计 C1）：工作目录即 zone 根，单包天然在根内；仍按根
      // 复核一次（防御 workDir() 回落到全局目录的情形）。
      if (!isolated || IsolatedWorkspaceGate.allowsAmbientTarget(path)) {
        if (bindActive) {
          await ApkWorkspaceBindingService.setActiveApkPath(path);
        }
        return (path, null);
      }
    }
  }
  if (workspaceApks.length > 1) {
    final candidates = workspaceApks
        .map((entry) => entry['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .join('、');
    return (
      null,
      'No usable APK path right now. The workdir has multiple APKs: $candidates. Call list_workspace_apks first, then pick a fileName or apkPath.',
    );
  }
  // 隔离工作区（审计 C1）：走到这里说明根内没有任何可用目标——明确拒绝并
  // 指路显式 apkPath，而不是返回 (null, null) 让调用方报笼统的 project_not_ready。
  if (isolated) {
    return (
      null,
      'isolated_workspace_ambient_target_denied: This workspace is isolated and no APK inside it could be found automatically (the current APK, the builds ledger and the analysis report all point outside the workspace). Pass an explicit apkPath inside the workspace ($isolatedRoot) — copy the APK into the workspace first if it lives elsewhere.',
    );
  }
  return (null, null);
}

Future<List<Map<String, dynamic>>> _workspaceApkMatches(
  String requested,
) async {
  final name = p.basename(requested).toLowerCase();
  final stem = p.basenameWithoutExtension(name);
  return (await ApkWorkspaceBindingService.listApks())
      .where((entry) {
        final candidate = (entry['name'] ?? '').toString().toLowerCase();
        return candidate == name ||
            p.basenameWithoutExtension(candidate) == stem;
      })
      .toList(growable: false);
}

Future<String> _missingLocalApkMessage(String missingPath) async {
  final dir = await ApkWorkspaceBindingService.workDir();
  final apks = await ApkWorkspaceBindingService.listApks();
  final builds = await ApkWorkspaceBindingService.readBuilds();
  Map<String, dynamic>? missingArtifact;
  for (final build in builds) {
    if (build['output'] == missingPath) {
      missingArtifact = build;
      break;
    }
  }
  final available = apks
      .map((entry) => entry['path']?.toString() ?? '')
      .where((path) => path.isNotEmpty)
      .toList(growable: false);
  final signatureChainBroken =
      missingArtifact?['signatureCompatibility'] != null ||
      (missingArtifact?['operation']?.toString() ?? '').startsWith(
        'signature_compatibility_',
      );
  final recovery = signatureChainBroken
      ? 'This file belonged to a signature-compatible modification chain and is lost. Next time it is needed it will be regenerated automatically from the original APK; the analysis report is not redone.'
      : 'Please pick apkPath explicitly from the APKs that exist; if the missing one is a signature-compatible artifact, regenerate it with analyze_apk_workspace first.';
  return 'APK target does not exist: $missingPath. Workdir: ${dir ?? 'not set'}.'
      'Existing APKs: ${available.isEmpty ? 'none' : available.join(', ')}. $recovery';
}

Future<String?> _tryRegenerateSignatureArtifact(String missingPath) async {
  for (final build in await ApkWorkspaceBindingService.readBuilds()) {
    if (build['output'] == missingPath) {
      return _regenerateSignatureArtifact(build, missingPath: missingPath);
    }
  }
  return null;
}

Future<String?> _regenerateSignatureArtifact(
  Map<String, dynamic> artifact, {
  required String missingPath,
}) async {
  final operation = artifact['operation']?.toString() ?? '';
  if (!operation.startsWith('signature_compatibility_')) return null;
  final sourcePath =
      (artifact['rootSource'] ?? artifact['source'] ?? artifact['input'])
          ?.toString() ??
      '';
  if (sourcePath.isEmpty || !await File(sourcePath).exists()) return null;
  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) return null;
  final mode = operation.substring('signature_compatibility_'.length);
  final result = await ApkStructuralService.patchDexMethods(
    path: sourcePath,
    signatureBypass: true,
    signatureBypassMode: mode,
    originalApkPath: mode == 'original_apk' || mode == 'dpatch'
        ? sourcePath
        : null,
    outputDir: outputDir,
  );
  if (!result.ok) return null;
  final output = result.data?['outputPath']?.toString() ?? '';
  if (output.isEmpty || !await File(output).exists()) return null;
  await ApkWorkspaceBindingService.recordPatchArtifact(
    source: sourcePath,
    output: output,
    operation: operation,
  );
  await ApkWorkspaceService.refreshSourceFingerprint(
    output,
    replacesPath: missingPath,
  );
  return output;
}

Future<String?> _validateMutationPreview(
  Map<String, dynamic> args, {
  required String operation,
  required String path,
}) async {
  final token = (args['previewToken'] ?? '').toString();
  if (token.isEmpty) {
    return 'Missing preview token. Preview the current modification with dryRun=true first, then execute with previewToken.';
  }
  final result = await ApkMutationPreviewService.validateResult(
    token: token,
    operation: operation,
    path: path,
    args: args,
  );
  if (result['ok'] == true) return null;
  if (result['reason'] == 'mismatch') {
    return '${result['message']} expectedPath=${result['expectedPath']}; '
        'expectedArguments=${jsonEncode(result['expectedArguments'])}。'
        'Retry directly with the original token and the same arguments; do not dryRun again.';
  }
  // P1-4：附过期时间与重取方式，让失败原因可执行
  return '${result['message']}Preview again with dryRun=true to get a new previewToken, then execute.';
}

Map<String, dynamic> _previewApplyArguments(
  Map<String, dynamic> args, {
  required String path,
  required String previewToken,
  Map<String, dynamic> resolved = const <String, dynamic>{},
}) => <String, dynamic>{
  ...args,
  ...resolved,
  'apkPath': path,
  'dryRun': false,
  'confirm': true,
  'previewToken': previewToken,
}..remove('applyAfterPreview');

/// 「本次调用请求落地写回」的统一判定。
///
/// D9：写工具契约文案一直是"applyAfterPreview=true（或 confirm=true）"，
/// 但单发路径只认 applyAfterPreview —— 传 confirm=true + dryRun=true 的调用方
/// 拿到的是预览，却以为已经写回（静默忽略）。这里把两者真正对齐，与
/// `confirmation_required` 门控、`_previewApplyArguments` 的语义一致。
bool _applyRequested(Map<String, dynamic> args) =>
    args['applyAfterPreview'] == true || args['confirm'] == true;

bool _previewCanApply(ApkStructuralResult result) {
  if (!result.ok) return false;
  final data = result.data ?? const <String, Object?>{};
  final warning = data['warning'];
  if (warning is Map && warning['type'] != null) return false;
  // B2：写入类工具的预览响应按契约恒为 changed:false（预览不产 APK），
  // 不能拿它判"预览不合格"。有命中计数以计数为准（0 命中不可自动执行）；
  // 无计数键（如 manifest/methods 预览）才回退 changed 检查。
  final total = data['totalMatched'];
  if (total is num) return total > 0;
  if (data['changed'] == false) return false;
  return true;
}

Future<String> _handleApkPatchDex(
  Map<String, dynamic> args,
  ChatService? chatService,
) async {
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({'error': 'invalid_apk_path', 'message': pathError});
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'error': 'project_not_ready',
      'message':
          'A local APK path is needed to modify. Pick and analyze an APK on the workbench first,'
          'or pass the apkPath argument with the local APK\'s absolute path.',
    });
  }
  final dryRun = args['dryRun'] == true;
  if (!dryRun && args['confirm'] != true && args['applyAfterPreview'] != true) {
    return jsonEncode({
      'error': 'confirmation_required',
      ..._gateEcho(args),
      'message':
          'Contract: preview with dryRun=true first, then execute with the same arguments + applyAfterPreview=true (or confirm=true).',
    });
  }
  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message':
          'Please set the "Workdir" on the APK workbench first (unified workdir: shared by APK / SO / file tools), so artifacts land in an externally accessible location.',
    });
  }
  final previewArgs = <String, dynamic>{...args, 'outputDir': outputDir};
  if (!dryRun) {
    final previewError = await _validateMutationPreview(
      previewArgs,
      operation: LocalToolNames.apkPatchDex,
      path: path,
    );
    if (previewError != null) {
      return jsonEncode({'error': 'preview_required', 'message': previewError});
    }
  }
  final signatureBypass = args['signatureBypass'] == true;
  final requestedSignatureMode =
      args['signatureBypassMode']?.toString().trim() ?? '';
  final signatureBypassMode = signatureBypass
      ? (requestedSignatureMode.isEmpty
            ? await ApkWorkspaceBindingService.signatureBypassDefaultMode()
            : requestedSignatureMode)
      : 'normal';
  // 工作台设为不开启去签（'off'）时，调用方仍显式要 bypass 又没点名方案：
  // 不能静默按"普通去签"处理（那等于绕过工作台设置），也不能悄悄不去签
  // （那等于无视调用方的显式要求）。给可执行的结构化拒绝：显式传
  // signatureBypassMode 即可本次执行，无需改设置。
  if (signatureBypass && signatureBypassMode == 'off') {
    return jsonEncode({
      'error': 'signature_bypass_disabled',
      'message':
          'The workbench "default signature bypass" is off (currently disabled), but this call requires signatureBypass=true '
          'and no signatureBypassMode was given. Pass normal / original_apk / dpatch explicitly,'
          'or pick a default bypass plan on the APK workbench first.',
      'recoverable': true,
      'retrySameArguments': false,
      'nextActions': [
        {
          'action': 'retry_with_param',
          'tool': 'patch_apk_dex_methods',
          'param': 'signatureBypassMode',
          'values': ['normal', 'original_apk', 'dpatch'],
          'reason':
              'Naming the bypass plan explicitly is enough for this call; no need to change the workbench setting.',
        },
      ],
    });
  }
  // 越权面收敛：originalApkPath 会被去签注入器读取并原样嵌进产物
  // （assets/solab/original.apk，随后用 apk_archive 就能取回），此前完全没有
  // 校验——等于任意宿主文件读取。与 file_* 走同一套工作目录门禁。
  final originalApkRaw = (args['originalApkPath'] ?? '').toString().trim();
  String? originalApkPath;
  if (originalApkRaw.isNotEmpty) {
    final (resolvedOriginal, originalError) = await _resolveFileOpsPath(
      <String, dynamic>{'path': originalApkRaw},
    );
    if (resolvedOriginal == null) {
      return jsonEncode(
        originalError ?? _pathOutsideWorkspace(originalApkRaw, ''),
      );
    }
    originalApkPath = resolvedOriginal;
  }
  Future<ApkStructuralResult> runPatch(bool preview) =>
      ApkStructuralService.patchDexMethods(
        path: path,
        voidMethods: _stringList(args['voidMethods']),
        trueMethods: _stringList(args['trueMethods']),
        falseMethods: _stringList(args['falseMethods']),
        classMethods: _stringList(args['classMethods']),
        sdkPackages: _stringList(args['sdkPackages']),
        removeVpnDetection: args['removeVpnDetection'] == true,
        removeEmulatorDetection: args['removeEmulatorDetection'] == true,
        removeRootDetection: args['removeRootDetection'] == true,
        removeDebugDetection: args['removeDebugDetection'] == true,
        // N1：此前这两个 flag 没透传到 channel，单传时 Kotlin 侧全空 →
        // invalid_args（错误信息里却列着它们）；凑其它 flag 才能生效
        removeScreenCaptureDetection:
            args['removeScreenCaptureDetection'] == true,
        removeFlagSecure: args['removeFlagSecure'] == true,
        timeMethods: _stringList(args['timeMethods']),
        nullMethods: _stringList(args['nullMethods']),
        shortenSplashCountdown: args['shortenSplashCountdown'] == true,
        signatureBypass: signatureBypass,
        signatureBypassMode: signatureBypassMode,
        originalApkPath: originalApkPath,
        stripDebugInfo: args['stripDebugInfo'] == true,
        outputDir: outputDir,
        // INPUT_TOO_LARGE 的显式放行位（native checkInputBudget 消费）：
        // 不透传的话，错误文案里承诺的「携带 allowOversize:true 重试」是死路。
        allowOversize: args['allowOversize'] == true,
        dryRun: preview,
      );

  var result = await runPatch(dryRun);
  var effectiveDryRun = dryRun;
  Map<String, Object?>? previewData;
  String? previewToken = dryRun && result.ok
      ? await ApkMutationPreviewService.issue(
          operation: LocalToolNames.apkPatchDex,
          path: path,
          args: previewArgs,
        )
      : (args['previewToken']?.toString());
  Map<String, dynamic>? applyArguments;
  if (dryRun && previewToken != null) {
    applyArguments = _previewApplyArguments(
      args,
      path: path,
      previewToken: previewToken,
    );
    if (_applyRequested(args) && _previewCanApply(result)) {
      previewData = result.data?.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      result = await runPatch(false);
      effectiveDryRun = false;
    }
  }
  final modifiedLocators = _patchDexLocators(args);
  var encoded = await _encodeApkMutationResult(
    result,
    sourcePath: path,
    operation: LocalToolNames.apkPatchDex,
    dryRun: effectiveDryRun,
    previewToken: previewToken,
    modifiedLocators: modifiedLocators,
  );
  // 防重复修改闭环：dryRun 预览附带"本次目标与历史修改笔记的重叠"。
  // 此前笔记只写不回读——模型不主动调 apk_note_read 时，同一方法被
  // 重复补丁无任何提示。有意重做（从原包重开链）仍可 confirm，不阻断。
  if (dryRun) {
    try {
      final requested = modifiedLocators.toSet();
      if (requested.isNotEmpty) {
        final active = await ApkWorkspaceBindingService.activeApkPath();
        final builds = await ApkWorkspaceBindingService.readBuilds();
        final patched = <String>{
          for (final build in builds)
            if (build['output'] == active)
              for (final change
                  in (build['pendingChanges'] as List? ?? const []))
                if (change is Map) ...{
                  if ((change['locator'] ?? '').toString().trim().isNotEmpty)
                    (change['locator'] ?? '').toString().trim(),
                  for (final locator in _stringList(change['locators']))
                    if (locator.toString().trim().isNotEmpty)
                      locator.toString().trim(),
                },
        };
        final overlap = requested
            .where(patched.contains)
            .toList(growable: false);
        if (overlap.isNotEmpty) {
          final map = await _decodeToolJson(encoded) as Map<String, dynamic>;
          map['alreadyPatchedOverlap'] = overlap;
          // 基线判定：当前目标与登记链的源头是否同一文件（内容 sha256）。
          // 同包重补 → 提示移除重叠项；换基线重做（用户指示在旧成品上
          // 叠加）→ 提示是预期场景，确认后继续。
          map['alreadyPatchedBaseline'] = await _alreadyPatchedBaselineLabel(
            builds,
            targetPath: path,
          );
          map['alreadyPatchedHint'] = map['alreadyPatchedBaseline'] == 'same'
              ? 'The locators above are already registered in this conversation\'s modification chain, and this target is the same file as the registered baseline (re-patching the same package).'
                    'If the redo is intentional, continue with confirm; otherwise remove the overlapping items to avoid patching the same method twice.'
              : 'The locators above are registered in a past modification chain, but this target is not the same file as the registered baseline (changed baseline / stacking a redo on an old artifact).'
                    'If this is the expected scenario, just confirm; before confirming, check that apkPath is really the target the user specified.';
          encoded = jsonEncode(map);
        }
      }
    } catch (_) {
      // 笔记不可用时预览照常返回。
    }
  }

  return _withPreviewFlow(
    encoded,
    applyArguments: applyArguments,
    previewData: previewData,
    appliedAfterPreview: previewData != null && result.ok,
    autoApplyBlocked: dryRun && _applyRequested(args) && previewData == null,
  );
}

/// C6：dex 字符串池替换工具。替换 const-string 引用的精确字符串（URL/文案/
/// 水印等），秒级完成。契约同 patchDex：先 dryRun 预览命中 → 同参 +
/// applyAfterPreview=true 执行。replacements 支持 {from: to} 对象或
/// [{'from':..,'to':..}] 列表两种形态。
Future<String> _handleApkPatchDexStrings(
  Map<String, dynamic> args,
  ChatService? chatService,
) async {
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({'error': 'invalid_apk_path', 'message': pathError});
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'error': 'project_not_ready',
      'message':
          'A local APK path is needed. Pick and analyze an APK on the workbench first, or pass an apkPath absolute path.',
    });
  }
  final replacements = _stringReplacements(args['replacements']);
  final samePairs = _sameFromToPairs(args['replacements']);
  if (replacements.isEmpty) {
    // v9-N3（2026-10-05 真机）：失败体对齐 class_outline 标准形——过去
    // error 是字符串、无 ok/code，只读 ok 或只读 code 的失败判定拿不到信号。
    return jsonEncode({
      'ok': false,
      'code': 'invalid_arguments',
      'error': {
        'code': 'invalid_arguments',
        'message':
            'replacements is required: a {old string: new string} object or a [{"from":..., "to":...}] list,'
            'and from must differ from to, and from must not be empty.'
            '${samePairs.isEmpty ? '' : ' Entries with from==to (${samePairs.take(3).join(', ')}'
                      '${samePairs.length > 3 ? ', ...' : ''}) are a no-op and were ignored.'}',
        'severity': 'error',
        'recoverable': true,
        'retrySameArguments': false,
        'argument': 'replacements',
      },
      'message':
          'replacements is required: a {old string: new string} object or a [{"from":..., "to":...}] list,'
          'and from must differ from to, and from must not be empty.',
      if (samePairs.isNotEmpty) 'ignoredSamePairs': samePairs,
      'recoverable': true,
      'nextActions': <String>[
        'Fix replacements as described in message (object or list form both work) and retry',
      ],
    });
  }
  final dryRun = args['dryRun'] == true;
  if (!dryRun && args['confirm'] != true && args['applyAfterPreview'] != true) {
    return jsonEncode({
      'error': 'confirmation_required',
      ..._gateEcho(args),
      'message':
          'Contract: preview the hits with dryRun=true first, then execute with the same arguments + applyAfterPreview=true (or confirm=true).',
    });
  }
  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message':
          'Please set the "Workdir" on the APK workbench first, so artifacts land in an externally accessible location.',
    });
  }
  if (!dryRun) {
    final previewError = await _validateMutationPreview(
      {...args, 'outputDir': outputDir},
      operation: LocalToolNames.apkPatchDexStrings,
      path: path,
    );
    if (previewError != null) {
      return jsonEncode({'error': 'preview_required', 'message': previewError});
    }
  }
  Future<ApkStructuralResult> runPatch(bool preview) =>
      ApkStructuralService.patchDexStrings(
        path: path,
        replacements: replacements,
        outputDir: outputDir,
        // INPUT_TOO_LARGE 的显式放行位（native checkInputBudget 消费）。
        allowOversize: args['allowOversize'] == true,
        dryRun: preview,
      );

  var result = await runPatch(dryRun);
  // 0 命中预览不是"成功预览"，是"目标失配"。真机实测（2026-09-15）暴露两个
  // 连带缺陷，都在这里收口：
  //   1) 此前无条件签发 previewToken —— token 是 apply 的通行证，为一个必然
  //      0 命中的预览发证，等于诱导调用方拿着它去 apply 然后撞
  //      preview_required/无产物的墙；
  //   2) 此前无条件回 applyArguments —— 直接把"准备好了、发我就能改"的
  //      配方递到调用方手里，而这次改动注定不产生任何变更。
  // 口径统一为：只有真命中（totalMatched > 0）才发证、才给 apply 配方。
  // 失配时不发证，但 preview 字段与 diagnostics 照常回，调用方仍能拿到
  // 完整归因（ABSENT vs PRESENT_NO_CONST_REF）。
  final previewHits = (result.data?['totalMatched'] as num?)?.toInt() ?? 0;
  final previewUsable = result.ok && previewHits > 0;
  Map<String, Object?>? previewData;
  String? previewToken = args['previewToken']?.toString();
  if (dryRun) {
    if (previewUsable) {
      previewToken ??= await ApkMutationPreviewService.issue(
        operation: LocalToolNames.apkPatchDexStrings,
        path: path,
        args: args,
      );
    }
  }
  Map<String, dynamic>? applyArguments;
  if (dryRun && previewToken != null && previewUsable) {
    applyArguments = _previewApplyArguments(
      args,
      path: path,
      previewToken: previewToken,
    );
    if (_applyRequested(args) && _previewCanApply(result)) {
      previewData = result.data?.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      result = await runPatch(false);
    }
  }
  if (!result.ok) {
    return jsonEncode({
      'error': result.error ?? 'patch_failed',
      'message': result.message,
      'recoverable': true,
    });
  }
  final data = result.data ?? const <String, dynamic>{};
  final applied = !dryRun || previewData != null;
  final encoded = jsonEncode(<String, dynamic>{
    if (!applied) ...{
      'preview': true,
      'matchedStrings': data['matchedStrings'],
      'totalMatched': data['totalMatched'],
      // warning/diagnostics 必须透传：_withPreviewFlow 的 autoApplyBlocked
      // 分支靠它们区分"含 warning"与"0 命中"，丢掉就只剩无信息量兜底文案。
      if (data['warning'] != null) 'warning': data['warning'],
      if (data['diagnostics'] != null) 'diagnostics': data['diagnostics'],
      'message': data['message'],
      // 明确区分"预览成功且有命中"与"预览成功但目标失配"：后者不是可供
      // apply 的预览，顶层把它标出来，调用方不必翻 matchedStrings 才知道。
      if (!previewUsable) 'previewUsable': false,
      if (!previewUsable)
        'previewBlockReason':
            'This preview had 0 hits (per-key counts in matchedStrings, attribution in diagnostics);'
            'no previewToken was issued and no applyArguments were generated — the target does not match;'
            'fix replacements per diagnostics and dryRun again.',
    },
    if (applied) ...{
      'preview': false,
      'changed': data['changed'] == true,
      if (data['changed'] == true) ...{
        'outputPath': data['outputPath'],
        'matchedStrings': data['matchedStrings'],
        'totalMatched': data['totalMatched'],
        'modifiedDexFiles': data['modifiedDexFiles'],
      },
      'message': data['message'],
    },
    'previewToken': ?previewToken,
    'applyArguments': ?applyArguments,
  });
  // v8-D11（2026-10-04 真机）：写入产物登记进台账——过去 dex 字符串补丁的
  // 产物没有独立条目（只作为下一环的 input/rootSource 出现），跨会话没法按
  // 产物身份核验该步（而同链其它步骤都有记录）。
  final producedPath = (data['outputPath'] ?? '').toString();
  if (applied && data['changed'] == true && producedPath.isNotEmpty) {
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: path,
      output: producedPath,
      operation: 'patch_apk_dex_strings',
    );
  }
  return _withPreviewFlow(
    encoded,
    applyArguments: applyArguments,
    previewData: previewData,
    appliedAfterPreview: previewData != null && result.ok,
    // B2：已成功自动写入（previewData 非空）时不再标 blocked，
    // 与 patchDex/patchManifest 的判定保持一致。
    autoApplyBlocked: dryRun && _applyRequested(args) && previewData == null,
    // 0 命中预览是"目标失配"，不是"预览被 warning 拦住"。两者在
    // _withPreviewFlow 里分叉出不同的 nextStep 文案，靠这个位区分。
    previewMissedTarget: dryRun && !applied && !previewUsable,
  );
}

/// 解析 replacements 参数为 {旧串: 新串}（两形态均收，去重、去空、去恒等）。
/// from == to 的「空操作」条目（F-30：此前被静默丢弃，调用方以为已按原样
/// 执行）。单独收集用于在拒绝/回执里显式点名。
List<String> _sameFromToPairs(Object? value) {
  final out = <String>[];
  void consider(Object? from, Object? to) {
    if (from == null || to == null) return;
    final f = from.toString().trim();
    if (f.isNotEmpty && f == to.toString()) out.add(f);
  }

  if (value is Map) {
    for (final e in value.entries) {
      consider(e.key, e.value);
    }
  } else if (value is List) {
    for (final item in value) {
      if (item is Map) consider(item['from'], item['to']);
    }
  }
  return out;
}

Map<String, String> _stringReplacements(Object? value) {
  if (value is Map) {
    final out = <String, String>{};
    for (final e in value.entries) {
      // v8-D1（2026-10-04 真机）：from **不做 trim**——池里的串常带前导/尾随
      // 空格（" preference="、"app icon "），trim 后永远匹配不上，dryRun 只会
      // 报目标失配且无绕行。只用 trim 判空，匹配用原样。
      final from = e.key.toString();
      final to = e.value.toString();
      if (from.trim().isNotEmpty && from != to) out[from] = to;
    }
    return out;
  }
  if (value is List) {
    final out = <String, String>{};
    for (final item in value) {
      if (item is Map && item['from'] != null && item['to'] != null) {
        final from = item['from'].toString();
        final to = item['to'].toString();
        if (from.trim().isNotEmpty && from != to) out[from] = to;
      }
    }
    return out;
  }
  return const {};
}

/// 重叠场景的基线判定：本次目标与登记链源头是否同一文件（内容 sha256）。
/// 返回 same / different / unknown（无登记源或哈希失败）。
Future<String> _alreadyPatchedBaselineLabel(
  List<Map<String, dynamic>> builds, {
  required String targetPath,
}) async {
  String? targetSha;
  try {
    if (File(targetPath).existsSync()) {
      targetSha = await _sha256OfFile(targetPath);
    } else {
      return 'unknown';
    }
  } catch (_) {
    return 'unknown';
  }
  final candidatePaths = <String>{
    for (final build in builds)
      for (final key in const ['rootSource', 'source', 'input'])
        if ((build[key] ?? '').toString().trim().isNotEmpty)
          build[key].toString().trim(),
  };
  for (final candidate in candidatePaths) {
    try {
      if (File(candidate).existsSync() &&
          await _sha256OfFile(candidate) == targetSha) {
        return 'same';
      }
    } catch (_) {
      // 单个候选不可读不影响其余候选。
    }
  }
  return 'different';
}

/// 扫描 APK 的签名校验命中关键词（DPatch 去签的风险判定）。
/// 走 Kotlin channel 的 scanSignatureCheck（AC 自动机全 dex 扫描）。
Future<List<String>> _scanSignatureCheckHits(String path) async {
  try {
    final r = await ApkToolchainService.scanSignatureCheck(path: path);
    if (!r.ok) return const <String>[];
    final hits = r.data?['hits'];
    if (hits is List) {
      return [for (final h in hits) h.toString()];
    }
    return const <String>[];
  } catch (_) {
    return const <String>[];
  }
}

/// 独立去签工具：只做签名兼容注入，不分析、不改业务、不签名。
///
/// 铁律：只作用于「未改原包」。因此 [args] 必须显式传 apkPath（原始 APK），
/// 不沿用「最新 patch 输出」这类隐式回退——否则会把注入打到已修改包上。
Future<String> _handleApkSignatureBypass(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final explicit = (args['apkPath'] ?? '').toString().trim();
  if (explicit.isEmpty) {
    return jsonEncode({
      'error': 'apk_path_required',
      'message':
          'Signature bypass requires an explicit apkPath (the unmodified original package). Confirm the original package path with list_workspace_apks or file(action=list) first, then pass apkPath to this tool; do not omit it.',
    });
  }
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({'error': 'invalid_apk_path', 'message': pathError});
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'error': 'apk_not_found',
      'message': 'apkPath cannot be resolved to a local APK.',
    });
  }
  final requestedMode = args['mode']?.toString().trim() ?? '';
  final mode = requestedMode.isEmpty
      ? await ApkWorkspaceBindingService.signatureBypassDefaultMode()
      : requestedMode;
  if (mode == 'off') {
    return jsonEncode({
      'error': 'signature_bypass_disabled',
      'message':
          'The APK workbench has signature bypass off right now. Pick normal, original-package, or DPatch on the workbench, or pass mode explicitly in this call.',
      // 原因明确时直接给出解法（2026-09-15 真机 P1：通用错误包装曾给
      // task_status/evidence_query 的「原因不明」探查建议，白白多花一轮
      // 调用 + 一次用户确认）。
      'nextActions': [
        {
          'action': 'retry_with_param',
          'tool': 'signature_bypass',
          'param': 'mode',
          'values': ['normal', 'original_apk', 'dpatch'],
          'reason':
              'The workbench default mode is off; passing mode explicitly is enough for this call — no need to change the workbench setting.',
        },
        {
          'action': 'ask_user_input_v0',
          'reason':
              'If unsure which bypass plan to use (normal / original-package / DPatch), ask the user first.',
        },
      ],
    });
  }
  if (mode != 'normal' && mode != 'original_apk' && mode != 'dpatch') {
    return jsonEncode({
      'error': 'invalid_mode',
      'message': 'mode only supports normal, original_apk, or dpatch.',
    });
  }
  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message': 'Please set the workdir on the APK workbench first.',
    });
  }
  // 越权面收敛：同 patch_apk_dex_methods，originalApkPath 必须留在工作目录内。
  final originalApkRaw = (args['originalApkPath'] ?? '').toString().trim();
  String? originalApkPath;
  if (originalApkRaw.isNotEmpty) {
    final (resolvedOriginal, originalError) = await _resolveFileOpsPath(
      <String, dynamic>{'path': originalApkRaw},
    );
    if (resolvedOriginal == null) {
      return jsonEncode(
        originalError ?? _pathOutsideWorkspace(originalApkRaw, ''),
      );
    }
    originalApkPath = resolvedOriginal;
  }
  final r = await ApkStructuralService.patchDexMethods(
    path: path,
    signatureBypass: true,
    signatureBypassMode: mode,
    originalApkPath: mode == 'original_apk' || mode == 'dpatch'
        ? (originalApkPath ?? path)
        : null,
    outputDir: outputDir,
  );
  // D8（2026-09-21 自检）：去签**默认不改变 activeArtifact**。
  // 旧行为里路径解析/登记会顺手把活动产物指针推到刚生成的中转包上，于是
  // "当前修改目标"漂移——后续工具（打点、补丁）落在错误的包上。
  // 需要切换时由调用方显式传 makeActive=true。
  final activeBefore = await ApkWorkspaceBindingService.activeApkPath();
  final wantsActive = args['makeActive'] == true;
  if (!r.ok) {
    // 已处理产物诊断（用户实测缺陷：verify 失败无分类指引）。先做身份
    // 判定，命中处理痕迹时把错误改判为分类诊断 + 恢复路径，并附文件身份。
    final identity = await ApkArtifactIdentityService.identify(
      path,
      memoryRepository: memoryRepository,
    );
    final rawError = r.error ?? 'signature_bypass_failed';
    return jsonEncode({
      'error': identity.isProcessedArtifact
          ? 'signature_bypass_processed_artifact'
          : rawError,
      'message': identity.isProcessedArtifact
          ? 'Signature bypass failed (${r.displayMessage}), and identity detection confirms this file is a product of this toolchain'
                'Recovery paths: (1) a package that already has signature compatibility injected does not need bypassing again'
                '(only a repeated normal-mode injection reports old signature entries remain) —'
                'just stack modifications on it; (2) if a fresh bypass is truly needed, go back to the genuine original package; (3) or switch to '
                'dpatch mode (patch the signature straight into the original package).'
          : 'Signature bypass failed: ${r.displayMessage}',
      'artifactIdentity': identity.toJson(),
      'identityGuidance': identity.guidance,
      if (identity.sha256 != null)
        'fileSha256': identity.sha256!.substring(
          0,
          identity.sha256!.length > 12 ? 12 : identity.sha256!.length,
        ),
      'recoverable': true,
    });
  }
  final output = r.data?['outputPath']?.toString() ?? '';
  if (output.isEmpty ||
      p.normalize(p.absolute(output)) == p.normalize(p.absolute(path))) {
    return jsonEncode({
      'error': 'signature_bypass_output_missing',
      'message':
          'Bypass produced no standalone artifact; further modification of the original package was blocked. Please run signature_bypass again.',
    });
  }
  if (output.isNotEmpty) {
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: path,
      output: output,
      operation: 'signature_compatibility_$mode',
    );
  }
  // D8（2026-09-21 自检）：去签产物路径**复用旧中间包名**（实测出现过
  // 极简记物_3.3.1_v1.apk，那是上一轮已被自动清理的历史中间包路径，两个不同
  // 内容先后占同一个名字，按文件名识别产物必然歧义）。命名规则在原生侧
  // （命名带 mode 后缀需要 outputName 贯通），这里先把"复用旧名"这件事变成
  // 可见信号：产物名已存在于清理过的历史记录里就显式警告。
  final reusableHistory = await ApkWorkspaceBindingService.historicalRecordsFor(
    output,
  );
  // D8：默认把活动产物指针还原回调用前的值（去签只是生成一个中转包，不该
  // 改变"当前修改目标"）。显式 makeActive=true 时才让它前移。
  final activeAfter = await ApkWorkspaceBindingService.activeApkPath();
  var activeRestored = false;
  if (!wantsActive &&
      activeBefore != null &&
      activeBefore.isNotEmpty &&
      activeAfter != null &&
      activeAfter != activeBefore) {
    await ApkWorkspaceBindingService.setActiveApkPath(activeBefore);
    activeRestored = true;
  }
  final driftedActive = await ApkWorkspaceBindingService.activeApkPath();
  // m7（2026-11-24 审计）：dpatch / original_apk 把未改动的原包整个嵌进
  // 产物（assets/base.apk / assets/solab/original.apk），输出约原包两倍；
  // DPatch 只支持 arm64-v8a。把输入/输出实际字节数与倍数说明写进结果，
  // 让模型/用户对安装体积与多路签名路径有预期。
  int? inputSizeBytes;
  int? outputSizeBytes;
  try {
    inputSizeBytes = await File(path).length();
  } catch (_) {}
  try {
    outputSizeBytes = await File(output).length();
  } catch (_) {}
  String? sizeNote;
  if (mode == 'dpatch' || mode == 'original_apk') {
    final embeddedEntry = mode == 'dpatch'
        ? 'assets/base.apk'
        : 'assets/solab/original.apk';
    final sizeText = inputSizeBytes != null && outputSizeBytes != null
        ? ' (${(inputSizeBytes / 1048576).toStringAsFixed(1)} MB → ${(outputSizeBytes / 1048576).toStringAsFixed(1)} MB)'
        : '';
    sizeNote =
        'This mode embeds the unmodified original APK as $embeddedEntry, so the output is roughly twice the original size$sizeText.'
        ' Expect the larger install size and the multiplexed signing path (v1 first, then v2/v3).'
        '${mode == 'dpatch' ? ' DPatch only works on arm64-v8a targets.' : ''}';
  }
  return jsonEncode({
    'ok': true,
    'mode': mode,
    'outputPath': output,
    'inputSizeBytes': ?inputSizeBytes,
    'outputSizeBytes': ?outputSizeBytes,
    'sizeNote': ?sizeNote,
    if (mode == 'dpatch')
      'signatureCheckHits': await _scanSignatureCheckHits(path),
    'signatureBypass': ?r.data?['signatureBypass'],
    'signatureBypassVerification': ?r.data?['signatureBypassVerification'],
    if (reusableHistory.isNotEmpty) 'outputNameReusedFromHistory': true,
    if (reusableHistory.isNotEmpty)
      'outputNameReuseNote':
          'Output path $output collides with ${reusableHistory.length} history records (the content those history entries point to has been auto-cleaned / replaced).'
          'Identifying artifacts by file name is inevitably ambiguous after a name collision: use the outputPath sha256 as the authority, and rename first if needed.',
    'activeArtifactAfter': driftedActive,
    if (activeRestored) 'activeArtifactRestored': true,
    if (activeRestored)
      'activeArtifactNote':
          'The bypass artifact was generated, but the **active artifact pointer has been restored** (bypass only produces a transit package; it does not change the current modification target).'
          'To really make it the target of later modifications, re-issue this call explicitly with makeActive=true.',
    'next':
        'Pass this outputPath as apkPath for all later modifications, with an explicit signatureBypass=false; finally sign the output with apk_sign. Do not run bypass again on the original or an already-modified package.',
  });
}

/// B6/B7：Manifest 组件/权限清理（dryRun 预览 → confirm 执行）。
Future<String> _handleApkPatchManifest(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({'error': 'invalid_apk_path', 'message': pathError});
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'error': 'project_not_ready',
      'message':
          'Please finish the analysis on the APK workbench first, or pass an apkPath absolute path.',
    });
  }
  final dryRun = args['dryRun'] == true;
  if (!dryRun && args['confirm'] != true && args['applyAfterPreview'] != true) {
    return jsonEncode({
      'error': 'confirmation_required',
      ..._gateEcho(args),
      'message':
          'Contract: preview the hit list with dryRun=true first, then execute with the same arguments + applyAfterPreview=true (or confirm=true).',
    });
  }
  if (!dryRun) {
    final previewError = await _validateMutationPreview(
      args,
      operation: LocalToolNames.apkPatchManifest,
      path: path,
    );
    if (previewError != null) {
      return jsonEncode({'error': 'preview_required', 'message': previewError});
    }
  }
  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message':
          'No workdir set yet: go to "Settings → Workbench → Workspace", tap "Default workspace", and pick a visible directory for it (APK / SO / file tools share the same root).',
    });
  }
  Future<ApkStructuralResult> runPatch(bool preview) =>
      ApkStructuralService.patchManifest(
        path: path,
        removeComponents: _stringList(args['removeComponents']),
        removePermissions: _stringList(args['removePermissions']),
        removeMetaData: _stringList(args['removeMetaData']),
        applicationFlags: _applicationFlags(args['applicationFlags']),
        auto: args['auto'] == true,
        outputDir: outputDir,
        dryRun: preview,
      );
  var result = await runPatch(dryRun);
  var effectiveDryRun = dryRun;
  Map<String, Object?>? previewData;
  String? previewToken = dryRun && result.ok
      ? await ApkMutationPreviewService.issue(
          operation: LocalToolNames.apkPatchManifest,
          path: path,
          args: args,
        )
      : (args['previewToken']?.toString());
  Map<String, dynamic>? applyArguments;
  if (dryRun && previewToken != null) {
    applyArguments = _previewApplyArguments(
      args,
      path: path,
      previewToken: previewToken,
    );
    if (_applyRequested(args) && _previewCanApply(result)) {
      previewData = result.data?.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      result = await runPatch(false);
      effectiveDryRun = false;
    }
  }
  final encoded = await _encodeApkMutationResult(
    result,
    sourcePath: path,
    operation: LocalToolNames.apkPatchManifest,
    dryRun: effectiveDryRun,
    previewToken: previewToken,
  );
  return _withPreviewFlow(
    encoded,
    applyArguments: applyArguments,
    previewData: previewData,
    appliedAfterPreview: previewData != null && result.ok,
    autoApplyBlocked: dryRun && _applyRequested(args) && previewData == null,
  );
}

/// F-36（2026-10-04）：记忆族工具失败信封的统一构造。
/// 过去「缺 memoryRepository」被吞成 chat_service_unavailable 且 recoverable:false
/// ——端内 Agent 面从不传 memoryRepository，经验检索/验证回写两条 100% 必挂且
/// 不可重试（v8 真机 D1 实测）。现在两依赖各自给码：memory_store_unavailable
/// （可恢复；进程级 resolver 已在 main.dart 注入，正常装机不会再走到）与
/// chat_service_unavailable；并统一带 ok/code/recoverable 三件套（F-39 的 D 形）。
String _apkMemoryToolError(
  String code,
  String message, {
  required bool recoverable,
}) => jsonEncode({
  'ok': false,
  'error': {'code': code, 'message': message, 'recoverable': recoverable},
  'message': message,
});

/// B8：广告 assets 清理（dryRun 预览 → confirm 执行；被引用不删）。
Future<String> _handleApkPatchMemory(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final repository = chatService?.chatRepositoryOrNull;
  if (memoryRepository == null) {
    return _apkMemoryToolError(
      'memory_store_unavailable',
      'The patch memory store is unavailable in the current tool surface: process-level injection is missing (this does not happen on a normal install); restart the app to recover.',
      recoverable: true,
    );
  }
  if (repository == null) {
    return _apkMemoryToolError(
      'chat_service_unavailable',
      'Chat service is not ready yet; please try again later.',
      recoverable: false,
    );
  }
  // 产物识别模式：给定任意 APK 路径，按内容 sha256 反查——
  // 1) 是否某个已验证补丁记录的成品/基线（跨会话 patch memory 档案）；
  // 2) 是否某个已分析项目的源包（项目注册表）。
  // 修复场景：记忆/笔记里没有基线包记录，Agent 无法识别 _signed.apk
  // 已是改好的成品，从原包重做了一遍。
  final lookupPath = (args['lookupArtifactPath'] ?? '').toString().trim();
  if (lookupPath.isNotEmpty) {
    // 越权面收敛：lookupArtifactPath 此前只查存在性 + 回 sha256，等于给了
    // 「任意宿主文件的探测与指纹比对」能力。限制在工作目录内。
    final lookupWorkDir = await ApkWorkspaceBindingService.workDir();
    final guardedLookup = _guardInsideWorkDir(lookupWorkDir ?? '', lookupPath);
    if (guardedLookup == null) {
      return jsonEncode(_pathOutsideWorkspace(lookupPath, lookupWorkDir ?? ''));
    }
    final f = File(guardedLookup);
    if (!f.existsSync()) {
      return jsonEncode({
        'ok': false,
        'error': 'file_not_found',
        'message': 'File does not exist: $lookupPath',
      });
    }
    final sha = await _sha256OfFile(guardedLookup);
    final matches = await ApkPatchMemoryService.findByArtifactSha256(
      memoryRepository,
      sha,
    );
    final project = await ApkProjectService(repository).findBySha256(sha);
    // D21（2026-09-21 复验）：这条路径过去只查两处——已验证补丁记录与项目源包，
    // **完全不查产物台账**，于是"本工具链刚产出、尚未经过安装验证"的包会被判成
    // "未经本助手处理"（复验方实测：同文件 VERIFY_ARTIFACT 报 lineage.tracked=true，
    // 这里却回 not-processed，两套判定互相矛盾）。第三来源：按路径+内容指纹
    // 在台账里找（台账条目带 outputSha256，路径可能已移动，故指纹优先）。
    final builds = await ApkWorkspaceBindingService.readBuilds();
    final lineageEntries = <Map<String, dynamic>>[];
    for (final build in builds) {
      final out = (build['output'] ?? '').toString();
      if (out.isEmpty) continue;
      final recordedSha = (build['outputSha256'] ?? '').toString().trim();
      if (recordedSha.isNotEmpty && recordedSha == sha) {
        lineageEntries.add(build);
        continue;
      }
      // 指纹缺失（旧条目）时退化为路径比对；不拿别人的条目顶替。
      if (out == lookupPath) lineageEntries.add(build);
    }
    return jsonEncode({
      'ok': true,
      'lookupArtifactPath': lookupPath,
      'sha256': sha,
      if (project != null)
        'sourceProject': ApkProjectService(
          repository,
        ).projectInfoForAi(project),
      'verifiedArtifacts': [
        for (final m in matches)
          {
            'id': m.id,
            'title': m.title,
            'outcome': m.outcome,
            'operation': m.operation,
            if (m.pitfall.isNotEmpty) 'pitfall': m.pitfall,
            if (m.targets.isNotEmpty) 'targets': m.targets,
            'solution': m.solution,
            'artifacts': m.artifacts,
          },
      ],
      if (lineageEntries.isNotEmpty)
        'lineageArtifacts': [
          for (final build in lineageEntries)
            {
              'output': build['output'],
              'input': build['input'] ?? build['source'],
              'signed': build['signed'] == true,
              'pendingMemoryStatus': build['pendingMemoryStatus'],
              'pendingChangeCount':
                  (build['pendingChanges'] as List?)?.length ?? 0,
              'timestamp': build['timestamp'],
            },
        ],
      'lineageTracked': lineageEntries.isNotEmpty,
      'hint': matches.isNotEmpty
          ? 'This file is the artifact of a verified patch record (finished artifact or baseline): just keep stacking modifications on it;'
                'do not redo it from the original package; reuse the plan (solution) and change points (targets) from the record.'
                'The path may have moved; the fingerprint is authoritative.'
          : lineageEntries.isNotEmpty
          ? 'This file is an **intermediate / finished artifact produced by this toolchain** (recorded in the ledger, lineageTracked=true),'
                'but it has not passed install verification yet, so there is no verified experience to reuse. You may keep stacking modifications on it;'
                'if this is the final artifact, record the experience with record_apk_patch_verification after the user confirms it installs.'
          : project != null
          ? 'This file is the source package of an analyzed project; continue analyzing or modifying it directly.'
          : 'No matching record at all: this is a package this assistant has never handled (an original package or an external artifact); follow the new-task flow.',
    });
  }
  final report = await _readPatchMemoryReport();
  if (report == null) {
    return jsonEncode({
      'error': 'no_apk_selected',
      'message':
          'There is no APK report right now; pick and analyze one on the workbench first;'
          'to identify a package of unknown origin, re-call `get_apk_patch_memory` with `lookupArtifactPath=<path>` to look it up by file fingerprint.',
    });
  }
  final vendors = await ApkRuleService(repository).vendorsForReport(report);
  final fingerprint = ApkPatchMemoryService.fingerprintFromReport(
    report,
    vendors: vendors,
  );
  return ApkPatchMemoryService.readForAi(
    memoryRepository,
    fingerprint,
    listAll: args['listAll'] == true,
  );
}

class _DigestCapture implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// 大文件 sha256：流式分块，不整读进内存（APK 可达数百 MB）。
Future<String> _sha256OfFile(String path) async {
  final sink = _DigestCapture();
  final input = sha256.startChunkedConversion(sink);
  await for (final chunk in File(path).openRead()) {
    input.add(chunk);
  }
  input.close();
  return sink.value!.toString();
}

/// 指纹是锦上添花：产物缺失（通道报 ok 但文件没落地等异常态）时返回空串
/// 降级，绝不让 PathNotFound 把已成功的工具结果整个炸成 TOOL_EXCEPTION。
Future<String> _sha256OfFileOrEmpty(String path) async {
  try {
    if (!await File(path).exists()) return '';
    return await _sha256OfFile(path);
  } catch (_) {
    return '';
  }
}

Future<String> _handleApkSavePatchMemory(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final title = (args['title'] ?? '').toString().trim();
  final solution = (args['solution'] ?? '').toString().trim();
  if (title.isEmpty || solution.isEmpty) {
    return jsonEncode({
      'error': 'invalid_args',
      'message': 'title and solution are both required.',
    });
  }
  final titleIssue = MemoryQuality.validate(title);
  final solutionIssue = MemoryQuality.validate(solution);
  if (titleIssue != null || solutionIssue != null) {
    return jsonEncode({
      'error': 'quality_rejected',
      'message': titleIssue ?? solutionIssue,
    });
  }
  // 安全审计：补丁记忆也会注入回上下文，注入话术/凭据一律不落盘。
  for (final field in <String, String>{
    'title': title,
    'solution': solution,
  }.entries) {
    final audit = MemoryAudit.inspect(field.value);
    if (audit.blocked) {
      return jsonEncode({
        'error': 'memory_audit_blocked',
        'field': field.key,
        'message': audit.refusalMessage,
        'findings': [for (final finding in audit.findings) finding.toJson()],
      });
    }
  }
  final report = await _readPatchMemoryReport();
  final staged = await ApkWorkspaceBindingService.stagePendingMemoryDraft(
    {
      'title': title,
      'solution': solution,
      'pitfall': (args['pitfall'] ?? args['pitfalls'] ?? '').toString().trim(),
      'targets': _stringList(args['targets']),
      if (report?['packageName'] != null) 'packageName': report!['packageName'],
      if (report?['sha256'] != null) 'reportSha256': report!['sha256'],
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    },
    // D6/D7：按调用方给的 apkPath 绑定；同一方案已 committed 时继承结论，
    // 不把已验证的方案打回待验证。
    targetPath:
        (args['apkPath'] ?? args['path'] ?? '').toString().trim().isEmpty
        ? null
        : (args['apkPath'] ?? args['path']).toString().trim(),
  );
  if (staged == null) {
    return jsonEncode({
      'error': 'signed_artifact_required',
      'message':
          'Generate the signed finished artifact first, then pre-save the modification record awaiting verification.',
    });
  }
  if (staged['inherited'] == true) {
    return jsonEncode({
      'ok': true,
      'staged': true,
      'memoryStatus': staged['status'],
      'verificationInherited': true,
      'inheritedFrom': staged['inheritedFrom'],
      'persistedToLongTermMemory': true,
      'message':
          'The same plan already passed user verification before; this time it was only re-signed / repackaged, so the memory state stays submitted under one-way migration'
          '(it does not fall back to awaiting verification); there is no need to re-verify the same plan with the user.',
    });
  }
  return jsonEncode({
    'ok': true,
    'staged': true,
    'memoryStatus': staged['status'],
    'persistedToLongTermMemory': false,
    'message':
        'The modification record has been pre-saved and is not yet in long-term memory.',
    'nextRequiredTool': LocalToolNames.askUser,
    'mcpFallback':
        'When the MCP caller has no question tool, ask in text and wait for the user\'s explicit reply.',
    'questionArguments': _apkVerificationQuestionArguments,
  });
}

const _apkVerificationQuestionArguments = <String, dynamic>{
  'questions': [
    {
      'id': 'apk_install_result',
      'question':
          'Install and run the finished build — did the modification work?',
      'type': 'single',
      'options': ['Works', 'Doesn\'t work'],
    },
  ],
};

void _markApkAwaitingVerification(Map<String, dynamic> data) {
  data['memoryState'] = 'staged_until_user_verification';
  data['persistedToLongTermMemory'] = false;
  data['verificationRequired'] = true;
  data['completionBlockedUntilUserAnswer'] = true;
  data['nextRequiredTool'] = LocalToolNames.askUser;
  data['questionArguments'] = _apkVerificationQuestionArguments;
  data['mcpFallback'] =
      'When the MCP caller has no question tool, ask in text and wait for the user\'s explicit reply.';
}

Future<Map<String, dynamic>?> _readPatchMemoryReport() async {
  final current = await ApkWorkspaceService.readReport();
  if (current != null) return current;
  final active = await ApkWorkspaceBindingService.activeApkPath();
  final builds = await ApkWorkspaceBindingService.readBuilds();
  final candidates = <String>{};
  if (active != null && active.isNotEmpty) candidates.add(active);
  for (final build in builds) {
    if (active != null && build['output'] != active) continue;
    for (final key in const ['rootSource', 'source', 'input']) {
      final path = (build[key] ?? '').toString();
      if (path.isNotEmpty) candidates.add(path);
    }
  }
  for (final path in candidates) {
    if (!await File(path).exists()) continue;
    final report = await ApkWorkspaceService.findFreshReportForPath(path);
    if (report != null) return report;
  }
  return null;
}

/// REQ-02：列出 MT build 产物索引。
/// 隔离工作区（用户 2026-11-24）：台账条目按工作区过滤——当前工作区隔离时
/// 只留打标为本工作区的条目（未打标的旧条目不可见）；非隔离工作区不过滤。
/// 隔离但未解析出工作区 id 时返回空集（fail-closed）。
List<Map<String, dynamic>> _filterBuildsByWorkspace(
  List<Map<String, dynamic>> builds,
) {
  // 单一口径：见 IsolatedWorkspaceGate.filterBuildsByWorkspace（审计 M-03）。
  return IsolatedWorkspaceGate.filterBuildsByWorkspace(builds);
}

Future<String> _handleApkListBuilds() async {
  final allBuilds = await ApkWorkspaceBindingService.readBuilds();
  // 隔离工作区（用户 2026-11-24）：模型只见本工作区的条目；未打标的旧条目
  // 在隔离工作区内不可见（零记忆起步）。非隔离工作区不过滤。
  final builds = _filterBuildsByWorkspace(allBuilds);
  // 在场语义显式化（2026-09-15 真机）：条目自带的 exists/state 说的是
  // **该条目的 output** 还在不在磁盘上，而顶层没有汇总，Agent 单看一条
  // 「成品 exists:false」无法判断成品到底还在不在场，还得再去调一次
  // list_workspace_apks。这里补齐：每条 outputPresent/sourcePresent +
  // 顶层在场计数 + 最新在场签名成品。
  final annotated = <Map<String, dynamic>>[];
  var presentOutputs = 0;
  var signedPresent = 0;
  String newestSignedOutputInPlace = '';
  for (final build in builds) {
    final item = Map<String, dynamic>.from(build);
    final output = (item['output'] ?? '').toString();
    final source = (item['source'] ?? item['rootSource'] ?? item['input'] ?? '')
        .toString();
    final outputPresent = output.isNotEmpty && await File(output).exists();
    final sourcePresent = source.isNotEmpty && await File(source).exists();
    item['outputPresent'] = outputPresent;
    item['sourcePresent'] = sourcePresent;
    if (outputPresent) {
      // 包元信息（2026-09-19 复测对照 MT `mt_apk_list_available_apks`：它的
      // 清单每条都带 packageName/versionName，我们只有路径）。体量走 stat，
      // 包信息走**已缓存的新鲜报告**——不为一条清单去重新解析整包。
      try {
        final stat = await File(output).stat();
        item['sizeBytes'] = stat.size;
      } catch (_) {}
      final sha = (item['outputSha256'] ?? '').toString();
      if (sha.length >= 12) item['sha256Short'] = sha.substring(0, 12);
      try {
        final report = await ApkWorkspaceService.findFreshReportForPath(output);
        if (report != null) {
          item['packageName'] = report['packageName'];
          item['versionName'] = report['versionName'];
          item['minSdk'] = report['minSdk'];
          item['targetSdk'] = report['targetSdk'];
        }
      } catch (_) {}
      presentOutputs++;
      if (item['signed'] == true) {
        signedPresent++;
        if (newestSignedOutputInPlace.isEmpty) {
          newestSignedOutputInPlace = output;
        }
      }
    }
    annotated.add(item);
  }
  return jsonEncode({
    'builds': annotated,
    'count': annotated.length,
    'presentOutputs': presentOutputs,
    'missingOutputs': annotated.length - presentOutputs,
    'signedOutputsInPlace': signedPresent,
    if (newestSignedOutputInPlace.isNotEmpty)
      'newestSignedOutputInPlace': newestSignedOutputInPlace,
    'fieldSemantics':
        'An entry\'s exists/state means whether that entry\'s output file is still on disk (artifact present);'
        'outputPresent makes the same meaning explicit, and sourcePresent means whether its input package is present;'
        'The top-level presentOutputs / missingOutputs / signedOutputsInPlace are full summaries;'
        'there is no need to call list_workspace_apks again to judge whether artifacts are present;'
        'sizeBytes is the artifact\'s disk size; packageName / versionName / minSdk come from'
        'the cached report that matches the artifact path and is fresh (an unanalyzed artifact has only size and sha256Short;'
        'for package info, run analyze_apk_workspace first).',
  });
}

/// 连续修改链的中间包后缀：出现在工作目录根部且不在产物索引里的
/// 即为「无主中间包」（索引 50 条截断 / AI 改名复制的失联产物）。
const _intermediateApkSuffixes = <String>[
  '_dexpatch.apk',
  '_manifest.apk',
  '_structural.apk',
  '_assets.apk',
  '_abi.apk',
  '_rebuilt.apk',
  '_merged.apk',
  '_refactored.apk',
  '_patched.apk',
];

final _intermediateApkVersionPattern = RegExp(
  r'_v\d+\.apk$',
  caseSensitive: false,
);

Future<int> _dirSize(Directory dir) {
  var total = 0;
  return dir
      .list(recursive: true, followLinks: false)
      .handleError((_) {})
      .asyncMap((entry) async {
        if (entry is File) {
          try {
            return await entry.length();
          } catch (_) {
            return 0;
          }
        }
        return 0;
      })
      .forEach((size) => total += size)
      .then((_) => total);
}

/// P3-1 产物清理（流程图②收尾清理的落地版）：
/// - 默认级：SoLab 缓存目录（dexio/jadx/locator，可再生）+ 过期 so 构建
///   产物（patched*.so / *.patch-report.json，保留最近一次 build 的
///   [ToolSessionState.lastBuiltSoPath]）+ 未索引中间包（见 [_intermediateApkSuffixes]）。
/// - aggressive：额外恢复干净基线（保留签名成品、索引内源 APK、当前
///   连续修改目标，其余全清——Blutter 结果/jadx 导出按需重建）。
/// 统一 dryRun → previewToken → confirm 三件套；源 APK 永不删除。
/// 解析 keep/release 参数：接受字符串数组，也接受单个字符串（模型常只给一个）。
List<String> _cleanupPathList(Object? raw) {
  final out = <String>[];
  void add(Object? item) {
    final text = item?.toString().trim() ?? '';
    if (text.isNotEmpty) out.add(text);
  }

  if (raw is String) {
    add(raw);
  } else if (raw is List) {
    for (final item in raw) {
      add(item);
    }
  }
  return List<String>.unmodifiable(out);
}

/// keep/release 的匹配口径：完整路径（规范化后）相等，或 basename 相等
/// （忽略大小写）——与 ApkWorkspaceBindingService.setBuildKeep 保持一致。
bool _cleanupNameMatches(String name, String output) {
  final target = name.trim();
  if (target.isEmpty) return false;
  return p.normalize(p.absolute(target)) == p.normalize(p.absolute(output)) ||
      p.basename(target).toLowerCase() == p.basename(output).toLowerCase();
}

Future<String> _handleApkCleanupBuilds(Map<String, dynamic> args) async {
  final dryRun = args['dryRun'] == true;
  // confirm 与 applyAfterPreview 等价；文案统一走新契约，不再引用 previewToken。
  final confirm = args['applyAfterPreview'] == true || args['confirm'] == true;
  final aggressive = args['aggressive'] == true;
  if (!dryRun && !confirm) {
    return jsonEncode({
      'error': 'confirmation_required',
      ..._gateEcho(args),
      'message':
          'This is a delete operation. Contract: preview the paths and sizes with dryRun=true first, then execute with the same arguments + applyAfterPreview=true (or confirm=true).',
    });
  }
  final workDir = await ApkWorkspaceBindingService.workDir();
  if (workDir == null || workDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message':
          'Please set the "Workdir" on the APK workbench first, then clean up.',
    });
  }
  final previewArgs = <String, dynamic>{...args, 'apkPath': workDir};
  if (!dryRun) {
    final token = args['previewToken']?.toString() ?? '';
    if (token.isEmpty) {
      return jsonEncode({
        'error': 'preview_token_required',
        'message':
            'Missing previewToken: get a preview token with dryRun=true first.',
      });
    }
    final check = await ApkMutationPreviewService.validateResult(
      token: token,
      operation: LocalToolNames.apkCleanupBuilds,
      path: workDir,
      args: previewArgs,
    );
    if (check['ok'] != true) return jsonEncode(check);
  }

  final builds = _filterBuildsByWorkspace(
    await ApkWorkspaceBindingService.readBuilds(),
  );
  // 用户点名「保留」的产物写进台账 keep 标记（docs/Solab.md 明文
  // 「用户明确要求保留的文件不能被自动清理」）。dryRun 是只读契约：参数只用于
  // 如实预览「本次不会删它们」，落盘只发生在真正执行（!dryRun）时。
  // 隔离工作区（用户 2026-11-24）：台账只读本工作区的条目——清理不得动其它
  // 工作区的产物（keep/release 匹配也只在本工作区内生效）。
  final keepArgs = _cleanupPathList(args['keep']);
  final releaseArgs = _cleanupPathList(args['release']);
  final keepMatched = <String>{};
  final releaseMatched = <String>{};
  for (final build in builds) {
    final out = (build['output'] ?? '').toString().trim();
    if (out.isEmpty) continue;
    for (final name in keepArgs) {
      if (_cleanupNameMatches(name, out)) {
        build['keep'] = true;
        keepMatched.add(name);
      }
    }
    for (final name in releaseArgs) {
      if (keepArgs.contains(name)) continue; // 同名同时给出时以 keep 为准
      if (_cleanupNameMatches(name, out)) {
        build.remove('keep');
        releaseMatched.add(name);
      }
    }
  }
  if (!dryRun) {
    for (final name in keepMatched) {
      await ApkWorkspaceBindingService.setBuildKeep(name, true);
    }
    for (final name in releaseMatched) {
      await ApkWorkspaceBindingService.setBuildKeep(name, false);
    }
  }
  // 命中口径分两类：台账里有记录（执行时写 keep 标记，之后所有剪枝与回收
  // 都会跳过它），以及磁盘上有文件但台账没记录（本次靠 kept 名单保护，
  // 无法持久化成标记——索引 50 条截断后改名复制的产物就属于这类）。
  final keepUnindexed = <String>[];
  final resolvedKeep = <String>{...keepMatched};
  for (final name in keepArgs) {
    if (keepMatched.contains(name)) continue;
    final inWorkDir = File(p.join(workDir, p.basename(name)));
    if (File(name).existsSync() || inWorkDir.existsSync()) {
      keepUnindexed.add(name);
      resolvedKeep.add(name);
    }
  }
  final keepUnmatched = <String>[
    ...keepArgs.where((name) => !resolvedKeep.contains(name)),
  ];
  final releaseUnmatched = <String>[
    ...releaseArgs.where(
      (name) => !releaseMatched.contains(name) && !keepArgs.contains(name),
    ),
  ];
  // keep 参数一律解析成绝对路径再进 kept：模型常只给文件名，直接塞原始
  // 字符串会让「不在台账里」的文件照样被删（第 12 轮实测踩到）。
  final kept = <String>{};
  for (final name in keepArgs) {
    final inWorkDir = p.join(workDir, p.basename(name));
    if (File(name).existsSync() || Directory(name).existsSync()) {
      kept.add(p.normalize(p.absolute(name)));
    } else if (File(inWorkDir).existsSync() ||
        Directory(inWorkDir).existsSync()) {
      kept.add(p.normalize(p.absolute(inWorkDir)));
    } else {
      // 找不到就原样留名：执行后进 missingKept，如实报告「计划保留但不在场」。
      kept.add(name);
    }
  }
  final active = await ApkWorkspaceBindingService.activeApkPath();
  if (active != null && active.isNotEmpty) kept.add(active);
  // v9-N4（2026-10-05 真机）：台账产物只在**磁盘上真实存在**时才进 kept——
  // 过去照单全收，被清理/删掉的中间包以幽灵形态留在 keptPaths 里（读的人
  // 以为还在受保护）。
  for (final build in builds) {
    final out = (build['output'] ?? '').toString();
    if (out.isNotEmpty &&
        (build['kind'] == 'build' || build['keep'] == true) &&
        File(out).existsSync()) {
      kept.add(out);
    }
    for (final key in const ['source', 'rootSource', 'input']) {
      final src = (build[key] ?? '').toString();
      if (src.isNotEmpty &&
          p.isWithin(workDir, src) &&
          File(src).existsSync()) {
        kept.add(src);
      }
    }
  }
  var lastBuiltSo = ToolSessionState.lastBuiltSoPath;
  if (lastBuiltSo != null && !await File(lastBuiltSo).exists()) {
    ToolSessionState.lastBuiltSoPath = null;
    ToolSessionState.lastBuiltSoApkPath = null;
    ToolSessionState.lastBuiltSoEntry = null;
    lastBuiltSo = null;
  }

  final candidates = <Map<String, dynamic>>[];
  Future<void> addCandidate(FileSystemEntity entity, String reason) async {
    final path = entity.path;
    if (kept.contains(path)) return;
    // 兜底：basename 命中也算保留（与 setBuildKeep 的匹配口径一致）。
    if (keepArgs.any((name) => _cleanupNameMatches(name, path))) return;
    if (path == lastBuiltSo) return;
    var size = 0;
    if (entity is File) {
      try {
        size = await entity.length();
      } catch (_) {
        return;
      }
    } else if (entity is Directory) {
      size = await _dirSize(entity);
    }
    candidates.add({
      'path': path,
      'type': entity is Directory ? 'dir' : 'file',
      'size': size,
      'reason': reason,
    });
  }

  // —— 默认级收集 ——
  final soLab = Directory(p.join(workDir, 'SoLab'));
  final root = Directory(workDir);
  // 待验证草稿守卫（2026-09-15 真机 P0）：build 台账存在
  // awaiting_user_verification 草稿时，patch-report 是 record_
  // apk_patch_verification 提交时产物指纹的唯一来源——删了它，
  // 用户实机验证通过的结论只能 degraded 记账（无 artifact 指纹）。
  // pending 期间 SO 产物全部保留，dryRun 里如实说明原因。
  //
  // 2026-10-03 报告 F-27：台账是跨会话共享的，**上一轮会话遗留的草稿**
  // 会挡住本轮清理（用户点名）。守卫收窄到「草稿的产物链与当前任务相关」
  // ——即草稿条目的 output/input/source/rootSource 命中当前活动 APK，
  // 或草稿本身没有链条信息时保守保留（宁保守不误删）。
  final activeForDraft = (await ApkWorkspaceBindingService.activeApkPath())
      ?.trim()
      .toLowerCase();
  bool draftBelongsToCurrentChain(Map<String, dynamic> build) {
    final fields =
        [build['output'], build['input'], build['source'], build['rootSource']]
            .map((v) => (v ?? '').toString().trim().toLowerCase())
            .where((v) => v.isNotEmpty);
    if (activeForDraft == null || activeForDraft.isEmpty) {
      // 没有活动 APK：无法判定归属，维持保守（任何草稿都算数）。
      return true;
    }
    final list = fields.toList();
    if (list.isEmpty) return true;
    return list.any(
      (v) => v == activeForDraft || v.endsWith(p.basename(activeForDraft)),
    );
  }

  final hasPendingDraft = builds.any(
    (build) =>
        build['pendingMemoryStatus'] == 'awaiting_user_verification' &&
        draftBelongsToCurrentChain(build),
  );
  // v9-N4：草稿的实际操作类型（给 pendingDraftGuard 的 note 用，不再硬编码
  // "SO 补丁"）。
  final draftOperations = <String>{
    for (final build in builds)
      if (build['pendingMemoryStatus'] == 'awaiting_user_verification' &&
          draftBelongsToCurrentChain(build))
        for (final change in (build['pendingChanges'] as List? ?? const []))
          if (change is Map &&
              (change['operation'] ?? '').toString().isNotEmpty)
            (change['operation'] ?? '').toString(),
  };
  // 顶层未索引中间包（索引 50 条截断 / AI 改名复制的失联产物）。
  Future<void> collectIntermediateApks() async {
    final indexed = <String>{
      for (final build in builds) (build['output'] ?? '').toString(),
    };
    if (await root.exists()) {
      await for (final entry in root.list().handleError((_) {})) {
        if (entry is! File) continue;
        final name = entry.path.toLowerCase();
        if (!_intermediateApkSuffixes.any(name.endsWith) &&
            !_intermediateApkVersionPattern.hasMatch(name)) {
          continue;
        }
        if (indexed.contains(entry.path)) continue;
        await addCandidate(entry, 'Unindexed intermediate package');
      }
    }
  }

  if (aggressive) {
    // aggressive 基线：整个 SoLab/ 目录删除（jadx/apkeditor/blutter 产物
    // 均可再生）。顶层只清已识别的中间包后缀——用户放置的原始 APK 和
    // 其他文件即使不在索引里也不动（索引截断可能丢失源 APK 记录）。
    if (await soLab.exists()) {
      await addCandidate(
        soLab,
        'aggressive: all SoLab artifacts (rebuildable on demand)',
      );
    }
    await collectIntermediateApks();
  } else {
    // 1) 可再生缓存目录。
    for (final rel in const ['cache/dexio', 'cache/jadx', 'cache/locator']) {
      final dir = Directory(p.join(soLab.path, rel));
      if (await dir.exists()) {
        await addCandidate(dir, 'SoLab cache (regenerable)');
      }
    }
    // 2) so 构建产物目录：patched*.so 与补丁报告；当前 build 产物保留。
    final soOut = Directory(p.join(soLab.path, 'output/so'));
    if (await soOut.exists()) {
      await for (final entry in soOut.list().handleError((_) {})) {
        if (entry is! File) continue;
        final name = p.basename(entry.path);
        final isSoBuild =
            (name.endsWith('.so') && name.contains('patched')) ||
            name.endsWith('.patch-report.json');
        if (isSoBuild) {
          if (hasPendingDraft) continue; // 守卫：pending 草稿指纹来源
          await addCandidate(entry, 'Expired SO build artifacts');
        }
      }
    }
    await collectIntermediateApks();
  }

  if (dryRun) {
    final staleRecords =
        await ApkWorkspaceBindingService.countMissingArtifacts();
    final totalBytes = candidates.fold<int>(
      0,
      (sum, c) => sum + (c['size'] as int),
    );
    final token = await ApkMutationPreviewService.issue(
      operation: LocalToolNames.apkCleanupBuilds,
      path: workDir,
      args: previewArgs,
    );
    // aggressive 专项预警：统计本次将删除的签名成品数。判定口径与现有
    // 代码一致——产物名 _signed.apk / 遗留 _成品.apk（见 _handleApkSign、
    // already_signed 防呆）或索引登记 kind=build/keep=true 的签名链产物；
    // 落在候选删除路径（如 SoLab/ 目录整体删除）内即视为 at risk。
    var signedArtifactsAtRisk = 0;
    if (aggressive) {
      bool signedName(String fileName) {
        return isSignedApkFileName(fileName);
      }

      final atRisk = <String>{};
      for (final c in candidates) {
        final path = c['path'] as String;
        if (c['type'] == 'file') {
          if (signedName(p.basename(path))) atRisk.add(path);
          continue;
        }
        // 目录候选（SoLab/ 整体删除）：索引登记的签名成品在其内也会被删
        for (final build in builds) {
          final out = (build['output'] ?? '').toString();
          final registered = build['kind'] == 'build' || build['keep'] == true;
          if (registered && out != path && p.isWithin(path, out)) {
            atRisk.add(out);
          }
        }
        try {
          await for (final f in Directory(
            path,
          ).list(recursive: true).handleError((_) {})) {
            if (f is File && signedName(p.basename(f.path))) {
              atRisk.add(f.path);
            }
          }
        } catch (_) {}
      }
      signedArtifactsAtRisk = atRisk.length;
    }
    return jsonEncode({
      'ok': true,
      'dryRun': true,
      'aggressive': aggressive,
      'itemCount': candidates.length,
      'totalBytes': totalBytes,
      'candidates': candidates,
      'staleRecords': staleRecords,
      if (aggressive) 'signedArtifactsAtRisk': signedArtifactsAtRisk,
      'previewToken': token,
      'keepApplied': keepMatched.toList(growable: false),
      if (releaseMatched.isNotEmpty)
        'releaseApplied': releaseMatched.toList(growable: false),
      if (keepUnmatched.isNotEmpty) 'keepUnmatched': keepUnmatched,
      if (keepUnindexed.isNotEmpty) 'keepUnindexed': keepUnindexed,
      if (releaseUnmatched.isNotEmpty) 'releaseUnmatched': releaseUnmatched,
      if (keepArgs.isNotEmpty || releaseArgs.isNotEmpty)
        'keepNote':
            'Artifacts hit by keep never appear in the candidates; dryRun does not change the ledger,'
            'a keep marker is only written when executing with dryRun=false + confirm=true,'
            'and all later reclaims and prunes will skip them.'
            'Names in keepUnindexed have a file on disk but no ledger record,'
            'so they are protected this time but cannot be written as a durable marker; retry with the output path from list_apk_builds.',
      'keptPaths': kept.toList(growable: false),
      if (hasPendingDraft && !aggressive) 'pendingDraftGuard': true,
      'note': aggressive
          ? '⚠️ aggressive will also delete $signedArtifactsAtRisk signed finished artifacts.'
                'Once confirmed, execute with previewToken + confirm=true + dryRun=false'
                '(keeping dryRun true only produces another preview; nothing is deleted).'
                'The source APK and the current modification target are not cleaned.'
          : hasPendingDraft
          ? 'Once confirmed, execute with previewToken + confirm=true + dryRun=false. Signed finished artifacts, the source APK, and the current modification target are not cleaned.'
                // v9-N4：草稿说明按实际操作类型生成（过去硬编码"SO 补丁报告与
                // patched SO"，本链路是 manifest 草稿时文不对题）。
                'There are memory drafts awaiting verification (${draftOperations.isEmpty ? 'uncategorized' : draftOperations.take(3).join(', ')}),'
                'The related artifacts are kept (pendingDraftGuard) until record_apk_patch_verification is submitted, then it lifts automatically.'
          : 'Once confirmed, execute with previewToken + confirm=true + dryRun=false. Signed finished artifacts, the source APK, and the current modification target are not cleaned.',
    });
  }

  // —— 执行 ——
  final deleted = <String>[];
  final failed = <String>[];
  var freedBytes = 0;
  for (final candidate in candidates) {
    final path = candidate['path'] as String;
    try {
      if (candidate['type'] == 'dir') {
        await Directory(path).delete(recursive: true);
      } else {
        await File(path).delete();
      }
      deleted.add(path);
      freedBytes += candidate['size'] as int;
    } catch (_) {
      failed.add(path);
    }
  }
  if (lastBuiltSo != null && deleted.contains(lastBuiltSo)) {
    ToolSessionState.lastBuiltSoPath = null;
    ToolSessionState.lastBuiltSoApkPath = null;
    ToolSessionState.lastBuiltSoEntry = null;
  }
  final prunedRecords =
      await ApkWorkspaceBindingService.pruneMissingArtifacts();
  final token = args['previewToken']?.toString();
  if (token != null && token.isNotEmpty) {
    await ApkMutationPreviewService.consume(
      token: token,
      operation: LocalToolNames.apkCleanupBuilds,
      path: workDir,
      args: previewArgs,
    );
  }
  // D11（2026-09-21 复验第二轮）：dryRun 回执里的 keptPaths 是"计划保留"的路径，
  // 执行后必须按**磁盘实况**重算——复验方实测 keptPaths 里列着已删除的 `_v1.apk`。
  // 语义：keptPaths = 清理结束后仍然存在的保留项；被删的单独进 removedKeptPaths
  // （它们属于"计划保留但实际不在场"，最常见的是台账里有记录、文件早已移动/删除）。
  final survivingKept = <String>[];
  final missingKept = <String>[];
  for (final path in kept) {
    if (await File(path).exists() || await Directory(path).exists()) {
      survivingKept.add(path);
    } else {
      missingKept.add(path);
    }
  }
  return jsonEncode({
    'ok': failed.isEmpty,
    'deletedCount': deleted.length,
    'freedBytes': freedBytes,
    'deleted': deleted,
    'prunedRecords': prunedRecords,
    if (failed.isNotEmpty) 'failed': failed,
    'keptPaths': survivingKept,
    if (keepMatched.isNotEmpty || releaseMatched.isNotEmpty)
      'keepUpdated': <String, dynamic>{
        'kept': keepMatched.toList(growable: false),
        if (releaseMatched.isNotEmpty)
          'released': releaseMatched.toList(growable: false),
      },
    if (keepUnindexed.isNotEmpty) 'keepUnindexed': keepUnindexed,
    if (keepUnmatched.isNotEmpty || releaseUnmatched.isNotEmpty)
      'keepUnmatched': <String, dynamic>{
        if (keepUnmatched.isNotEmpty) 'keep': keepUnmatched,
        if (releaseUnmatched.isNotEmpty) 'release': releaseUnmatched,
        'note':
            'These names have no matching artifact record in the ledger: they are still protected this time as part of the kept set, but cannot be remembered long-term'
            '(the next cleanup will not keep them automatically). Retry with the output path given by list_apk_builds.',
      },
    if (missingKept.isNotEmpty) 'keptPathsMissing': missingKept,
    'keptPathsRechecked': true,
    if (missingKept.isNotEmpty)
      'keptPathsMissingNote':
          'These paths are marked as kept in the ledger, but they do not exist on disk when cleanup finished'
          '(the files were moved / deleted, or what was registered was a planned path) — they were not deleted by this cleanup by mistake.',
  });
}

/// REQ-02：回收 MT build 产物（保留最新 + keep 标记项）。
Future<List<String>> _apkLineageIds() async {
  final ids = <String>{};
  final report = await _readPatchMemoryReport();
  final packageName = report?['packageName']?.toString().trim() ?? '';
  if (packageName.isNotEmpty) ids.add('app:${packageName.toLowerCase()}');
  final sha = report?['sha256']?.toString() ?? '';
  if (sha.isNotEmpty) ids.add(sha);
  final active = await ApkWorkspaceBindingService.activeApkPath();
  if (active != null && active.isNotEmpty) ids.add('apk_$active');
  final builds = await ApkWorkspaceBindingService.readBuilds();
  for (final build in builds) {
    if (active != null && build['output'] != active) continue;
    for (final key in const ['rootSource', 'source', 'input', 'output']) {
      final path = (build[key] ?? '').toString();
      if (path.isNotEmpty) ids.add('apk_$path');
    }
  }
  if (ids.isEmpty) ids.add('unknown');
  return ids.toList(growable: false);
}

Future<String> _handleApkNoteRead() async {
  final apkIds = await _apkLineageIds();
  final merged = <String, Map<String, dynamic>>{};
  final active = await ApkWorkspaceBindingService.activeApkPath();
  final builds = await ApkWorkspaceBindingService.readBuilds();
  // 血缘内读取（2026-09-15 真机）：此前只认 output == 当前 activeApkPath 的
  // 那一条台账，换了对话/换了产物（新链、源包被重新 analyze）后，旧链的
  // patched locator 就查不到了——它们只在 list_apk_builds.pendingChanges 里
  // 可见，Agent 无法据此避免重复打补丁。现在按血缘根取整条链的记录，
  // 并给每条标注它来自哪个产物。
  final activePath = (active ?? '').trim();
  final activeRoot = activePath.isEmpty
      ? ''
      : await ApkWorkspaceBindingService.lineageRootOf(activePath);
  var scannedBuilds = 0;
  for (final build in builds) {
    final output = (build['output'] ?? '').toString();
    if (output.isEmpty) continue;
    if (activePath.isNotEmpty && output != activePath) {
      final root = await ApkWorkspaceBindingService.lineageRootOf(output);
      final sameLineage = activeRoot.isEmpty
          ? root == output || root.isEmpty
          : root == activeRoot;
      if (!sameLineage) continue;
    }
    scannedBuilds++;
    // 状态单一事实源：build 级 pendingMemoryStatus。验证回填
    // （record_apk_patch_verification）只更新 build 级字段，这里必须联动
    // 读取——否则安装验证成功后 note 仍显示 pending_verification，与
    // 台账的 committed_after_user_verification 自相矛盾（实测复现）。
    final committed =
        build['pendingMemoryStatus'] == 'committed_after_user_verification';
    // F-53（2026-10-04）：产物在场核验。台账路径绑会话工作区，跨会话/清理后
    // pendingChanges 会报出「幽灵待验证项」（真机 v8 D20：血缘指向另一会话、
    // 文件全不在场仍标 pending_verification）。这里对每条产物做 exists 检查，
    // 不在场即显式标注并把状态降级为历史记录——别让人误以为有待验证的改动。
    final artifactPresent = await File(output).exists();
    for (final change in (build['pendingChanges'] as List? ?? const [])) {
      if (change is! Map) continue;
      final locators = <String>{
        if ((change['locator'] ?? '').toString().isNotEmpty)
          (change['locator'] ?? '').toString(),
        for (final locator in _stringList(change['locators']))
          if (locator.toString().isNotEmpty) locator.toString(),
      };
      if (locators.isEmpty) locators.add('auto:${change['operation']}');
      for (final locator in locators) {
        final previous = merged[locator];
        final entry = <String, dynamic>{
          'locator': locator,
          'status': committed ? 'verified' : 'pending_verification',
          'summary': (change['summary'] ?? change['operation'] ?? '')
              .toString(),
          'timestamp': (change['timestamp'] as num?)?.toInt() ?? 0,
          'persistedToLongTermMemory': committed,
          'artifact': output,
          'artifactPresent': artifactPresent,
          if (!artifactPresent)
            'artifactMissingNote':
                'This entry\'s artifact file is no longer on disk (it belongs to another session or was already cleaned):'
                'This entry is a history record, not a change awaiting verification on the current package.',
          if (committed) 'verification': build['verification'],
        };
        // 同一 locator 出现在多个产物上：保留时间较新的那条，并记录它被
        // 打过几次（跨会话判重看的就是这个）。
        final prevAt = (previous?['timestamp'] as num?)?.toInt() ?? -1;
        final curAt = (entry['timestamp'] as num?)?.toInt() ?? 0;
        if (previous == null || curAt >= prevAt) {
          entry['seenOnArtifacts'] =
              ((previous?['seenOnArtifacts'] as num?)?.toInt() ?? 0) + 1;
          merged[locator] = entry;
        } else {
          previous['seenOnArtifacts'] =
              ((previous['seenOnArtifacts'] as num?)?.toInt() ?? 0) + 1;
        }
      }
    }
  }
  final notes = merged.values.toList()
    ..sort(
      (a, b) => ((b['timestamp'] as num?)?.toInt() ?? 0).compareTo(
        (a['timestamp'] as num?)?.toInt() ?? 0,
      ),
    );
  final pathBasedLineage = apkIds.any((id) => id.startsWith('apk_'));
  return jsonEncode({
    'apkId': apkIds.first,
    'lineageIds': apkIds,
    // F-53（2026-10-04）：血缘口径标注。主键 = 包身份（app:<pkg> + sha256），
    // 路径型条目（apk_<path>）只是附注——路径绑会话工作区，跨会话/清理后会
    // 漂移（真机 v8 D20 的幽灵待验证项根因）。仅有路径型血缘时显式降级。
    'lineageBasis': apkIds.first.startsWith('app:') || apkIds.first.length == 64
        ? 'package_identity'
        : 'path_only',
    if (!pathBasedLineage)
      'lineageScopeNote':
          'The current lineage has only the package identity (no path entries): this session has not bound an artifact chain yet,'
          'modified contains only global ledger records.',
    'modified': notes,
    'buildsScanned': scannedBuilds,
    'hint': notes.isEmpty
        ? (builds.isEmpty
              ? 'This conversation has no modified markers yet, and the ledger has no artifact records either: finish one analysis / modification first.'
              : 'Neither this conversation nor the lineage has any modified markers yet ($scannedBuilds ledger entries scanned).')
        : 'Contains all modified markers inside the current lineage (the same app\'s artifact chain), each with its artifact and '
              'seenOnArtifacts (how many times it was marked); use this to avoid patching the same locator twice.'
              'They are only merged into the app\'s single long-term memory after install verification.',
  });
}

/// REQ-08：写已修改标记。
Future<String> _handleApkNoteWrite(Map<String, dynamic> args) async {
  final locator = (args['locator'] ?? '').toString().trim();
  if (locator.isEmpty) {
    return jsonEncode({
      'error': 'invalid_args',
      'message': 'locator is required.',
    });
  }
  final status = (args['status'] ?? 'patched').toString();
  final summary = (args['summary'] ?? '').toString();
  // D7（2026-09-21 自检）：打点按调用方给的 apkPath 钉死绑定。此前只按"写入
  // 时刻的 activeArtifact"落地——对成品打点后紧接着执行 signature_bypass，
  // 打点就挂到了签名兼容基包上（成品那条丢失）。调用方没传 apkPath 时保持
  // 原语义（沿用活动产物）。
  final targetApkPath = (args['apkPath'] ?? args['path'] ?? '')
      .toString()
      .trim();
  final staged = await ApkWorkspaceBindingService.stagePendingChange({
    'locator': locator,
    'status': status,
    'summary': summary,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  }, targetPath: targetApkPath.isEmpty ? null : targetApkPath);
  if (!staged) {
    return jsonEncode({
      'error': 'patch_artifact_not_found',
      'message': targetApkPath.isEmpty
          ? 'There is no artifact on which a modification record can be staged right now.'
          : 'apkPath=$targetApkPath is not an artifact inside this workdir (the build ledger has no such output):'
                'Markers must land on a registered artifact. Pass the finished-artifact path inside the workdir, or omit apkPath to keep using the current active artifact.',
    });
  }
  return jsonEncode({
    'ok': true,
    'locator': locator,
    'status': status,
    'staged': true,
    'boundTo': targetApkPath.isEmpty ? 'active_artifact' : targetApkPath,
    'persistedToLongTermMemory': false,
  });
}

/// 需求1：列出工作目录里的 APK 文件。
/// 工作区策略自省（自研，只读）。
///
/// 对标 MT MCP 的 `mt_file_access_policy`（2026-09-19 外部 MCP 对比结论）：
/// 外部 agent 先用一次调用问清「我能碰哪些路径、哪些操作要先得到用户同意、
/// 结果有多长」，而不是撞墙之后才从报错里反推规则。
///
/// 内容全部取自代码里的事实源（绑定服务 + [ApkAgentPolicy]），不写死、不猜测；
/// 未绑定工作目录时如实返回 bound=false，不拿默认值糊弄。
Future<String> _handleWorkspacePolicy([
  Map<String, dynamic> args = const {},
]) async {
  final dir = await ApkWorkspaceBindingService.workDir();
  final bound = dir != null && dir.trim().isNotEmpty;
  final activeApk = bound
      ? await ApkWorkspaceBindingService.activeApkPath()
      : null;
  final apks = bound
      ? await ApkWorkspaceBindingService.listApks()
      : const <String>[];
  // F-37（2026-10-04）：新鲜度/指纹在**这里现算**（readReport 有
  // path|size|mtime 进程缓存，源包只做一次 stat）——policy 自己成为事实源，
  // 不再依赖 analysisGuard 状态机的回显（其种子值 missing/'' 曾与
  // get_current_apk_report 的 fresh 给出方向相反的答案，v8 D2）。
  final policyReport = await ApkWorkspaceService.readReport();
  final policyFreshness = policyReport == null
      ? null
      : await ApkWorkspaceService.reportFreshnessOf(policyReport);
  return jsonEncode({
    'ok': true,
    'bound': bound,
    'workDirectory': bound ? dir : null,
    'activeApk': activeApk,
    'knownApkCount': apks.length,
    'reportFreshness': policyFreshness?['status']?.toString() ?? 'missing',
    'apkFingerprint': (policyReport?['sha256'] ?? '').toString(),
    'originalApkReadOnly': true,
    // 分区边界如实公布（用户实测报告第 1 组）：文件工具与 shell 两条通道过去边界
    // 不一致——write_file 对 /skills 报 skills_readonly，而沙盒里的 shell(root) 能
    // 直接写。现在挂载层把 /skills 标只读，由 MountWriteGuards 按前缀拦截常见命令；
    // 但那是**按命令包装的 best-effort**，不是内核级沙盒，必须让调用方知道。
    'zoneBoundaries': <String, Object?>{
      'writable': <String>['/workspace', '/chat', '/tmp', '/mounts/<external>'],
      'readOnly': <String>['/skills'],
      'readOnlyEnforcementOnFileTools':
          'structural: write_file/edit_file return skills_readonly',
      'readOnlyEnforcementOnShell':
          'best-effort: sandbox installs prefix guards for touch/tee/cp/mv/mkdir/'
          'rm/rmdir/ln/dd under read-only mount prefixes. Not a kernel sandbox — a '
          'custom program writing directly can still bypass it, so never treat a '
          'successful shell write to /skills as a supported operation.',
      'outsideSandbox':
          'the guest rootfs has no /system, /vendor, /data, /sdcard; /proc/mounts '
          'still lists device mounts but they are unreachable',
    },
    'pathRule':
        'Only paths inside the bound work directory are reachable '
        '(work-dir file names resolve against it); anything else is refused with '
        'a structured path_out_of_scope / output_path_out_of_scope error.',
    'alwaysBlocked': <String>[
      'the original APK is never modified',
      'signing keystores and private keys never enter the work directory or the model context',
    ],
    'mutationsNeedExplicitUserRequest':
        (ApkAgentPolicy.mutationToolNames.toList()..sort()),
    'previewContract':
        'Preview-capable write tools run dryRun first; when the user authorised '
        'the exact change, pass dryRun=true with applyAfterPreview=true once and '
        'carry the returned nextInputPath previewToken forward verbatim.',
    'resultCaps': <String, Object?>{
      'inlineChars': ApkAgentPolicy.maxVisibleToolResultChars,
      'mcpInlineChars': WorkspacePolicyContract.mcpInlineChars,
      'continuationTool': LocalToolNames.getToolResult,
      'continuationScope': 'agent-face-only',
      'note':
          'A truncated result is continued once via get_tool_result on the agent '
          'face. MCP clients cannot call that tool: a truncated result carries a '
          'narrow_scope nextAction — re-run the source tool with a narrower query '
          '(limit/offset/cursor/keyword) instead of paging repeatedly.',
    },
    // 契约块来自单一事实源（C5 防漂移）：单测断言它与守卫的别名对、
    // MCP 的结果上限一致，任一侧漂移立刻红。
    ...WorkspacePolicyContract.asMap(),
    // C 批/D4 读数出口：includeToolStats=true 时把两侧工具耗时快照一并带回。
    //   - 顶层是 Kotlin 原生工具（so_analyze/blutter）的快照，形状不变；
    //   - `dart` 段是 Dart 面五域（dex/归档/构建/编排/系统）的同一套字段，
    //     由 DartToolStats 记账（§14.15.6 落地）。
    // 两者工具名不重叠（一个 so_analyze:/blutter.*，一个 Dex 面工具名），
    // 需要合并读时按 `tools` 数组并集即可，不必两套读法。
    if (args['includeToolStats'] == true)
      'toolStats': _filterToolStatsPayload(args, <String, Object?>{
        // 2026-10-03 报告 F-11：两侧快照都是**进程级聚合**（跨会话），并非本次
        // 对话的历史——不标注会被新会话误认领（甚至拿别的 App 的失败原文当自己
        // 的教训）。scope 字段把口径钉死。
        'scope': 'process_aggregate',
        'scopeNote':
            'The statistics are a process-level aggregation (across sessions); they do not represent this conversation\'s history,'
            'and do not treat them as failure evidence for this session.',
        ...await ApkToolchainService.toolStats(),
        'dart': DartToolStats.snapshot(),
      }),
    'originalInputs':
        'Tools accept path/apkPath; relative names resolve inside the work directory, '
        'and the current artifact (nextInputPath) is the default continuation.',
  });
}

/// F-52（2026-10-04）：toolStats 载荷过滤（get_workspace_policy）。
/// includeToolStats=true 过去一次带回 ~50 个工具的全量统计（tools +
/// slowestTools 双份副本），想看「谁在失败」也得吃全量。toolStatsFilter：
/// `none`=不带明细 / `failures_only`=只留 failed>0 的行 / `top`=按 p95 取
/// 前 10；缺省保持全量（向后兼容）。Kotlin 顶层快照与 `dart` 嵌套段同一过滤。
Map<String, Object?> _filterToolStatsPayload(
  Map<String, dynamic> args,
  Map<String, Object?> payload,
) {
  final filter = (args['toolStatsFilter'] ?? '').toString().trim();
  if (filter.isEmpty) return payload;

  double p95Of(Map<String, dynamic> row) {
    for (final key in const ['p95Ms', 'p95', 'avgMs', 'avg']) {
      final value = row[key];
      if (value is num) return value.toDouble();
    }
    return 0;
  }

  Map<String, Object?> filterSnapshot(Map<String, Object?> snap) {
    if (filter == 'none') {
      return <String, Object?>{
        'filter': 'none',
        'note':
            'toolStatsFilter=none: no statistics detail this time; drop the parameter to get the full set.',
      };
    }
    final rows = <Map<String, dynamic>>[
      for (final raw in (snap['tools'] as List? ?? const []))
        if (raw is Map)
          {for (final e in raw.entries) e.key.toString(): e.value},
    ];
    List<Map<String, dynamic>> kept;
    switch (filter) {
      case 'failures_only':
        kept = rows
            .where((row) => ((row['failed'] as num?)?.toInt() ?? 0) > 0)
            .toList();
        break;
      case 'top':
        final scored = [...rows]..sort((a, b) => p95Of(b).compareTo(p95Of(a)));
        kept = scored.take(10).toList();
        break;
      default:
        return snap;
    }
    return <String, Object?>{
      ...snap,
      'tools': kept,
      'slowestTools': const <Object?>[],
      'toolCountTotal': rows.length,
      'filterApplied': filter,
    };
  }

  final out = filterSnapshot(payload);
  final dart = out['dart'];
  if (dart is Map) {
    out['dart'] = filterSnapshot(<String, Object?>{
      for (final e in dart.entries) e.key.toString(): e.value,
    });
  }
  return out;
}

Future<String> _handleApkListWorkspace() async {
  final dir = await ApkWorkspaceBindingService.workDir();
  if (dir == null || dir.isEmpty) {
    return jsonEncode({
      'error': 'work_dir_not_set',
      'message':
          'No workdir set yet: go to "Settings → Workbench → Workspace", tap "Default workspace", and pick a visible directory for it (APK / SO / file tools share the same root).',
    });
  }
  final dirFile = Directory(dir);
  if (!await dirFile.exists()) {
    return jsonEncode({
      'error': 'work_dir_not_found',
      'message': 'Workdir does not exist: $dir',
    });
  }
  final apks = await ApkWorkspaceBindingService.listApks();
  final activeApk = await ApkWorkspaceBindingService.activeApkPath();
  final builds = await ApkWorkspaceBindingService.readBuilds();
  final missingArtifacts = builds
      .where((build) => build['exists'] == false)
      .toList(growable: false);
  final activeExists =
      activeApk != null &&
      activeApk.isNotEmpty &&
      await File(activeApk).exists();
  if (apks.isEmpty) {
    // 自诊断：区分「目录为空」与「权限被拒」，给可操作的提示。
    final readable = await ApkWorkspaceBindingService.dirReadable(dir);
    if (!readable) {
      // 主动申请：直接在手机上拉起「所有文件访问」授权页。
      var requested = false;
      try {
        requested = await ApkStructuralService.requestStoragePermission();
      } catch (_) {}
      return jsonEncode({
        'workDir': dir,
        'apks': apks,
        'count': 0,
        'permissionRequested': requested,
        'hint': requested
            ? 'The directory cannot be read; the "All files access" permission page has been opened on the phone: ask the user to finish granting it, then retry this tool.'
            : 'The directory cannot be read ($dir): please grant "All files access" permission (System settings → Apps → SoLab).',
      });
    }
    return jsonEncode({
      'workDir': dir,
      'apks': apks,
      'count': apks.length,
      'activeApkPath': activeApk,
      'activeApkExists': activeExists,
      'missingIndexedArtifacts': missingArtifacts,
    });
  }
  return jsonEncode({
    'workDir': dir,
    'apks': apks,
    'count': apks.length,
    'activeApkPath': activeApk,
    'activeApkExists': activeExists,
    'missingIndexedArtifacts': missingArtifacts,
    if (!activeExists && activeApk != null)
      'recovery': await _missingLocalApkMessage(activeApk),
  });
}

/// 需求1：分析工作目录里指定的 APK 并保存为当前报告。
int _lengthOf(Object? value) => value is List ? value.length : 0;

/// 能力位三态（D22）：报告里**没有这个维度**时回 null（未知），不要回 false。
bool? _capabilityFromReport(Map<Object?, Object?> report, String key) {
  final value = report[key];
  if (value is! List) return null;
  return value.isNotEmpty;
}

Future<String> _handleApkAnalyzeWorkspace(
  Map<String, dynamic> args,
  ChatService? chatService,
  String? conversationId,
) async {
  var fileName = (args['fileName'] ?? '').toString().trim();
  final dir = await ApkWorkspaceBindingService.workDir();
  if (dir == null || dir.isEmpty) {
    return jsonEncode({
      'error': 'work_dir_not_set',
      'message': 'Please set the "Workdir" on the APK workbench first.',
    });
  }
  final apks = await ApkWorkspaceBindingService.listApks();
  if (fileName.isEmpty) {
    if (apks.isEmpty) {
      final readable = await ApkWorkspaceBindingService.dirReadable(dir);
      if (!readable) {
        // 主动申请：直接在手机上拉起「所有文件访问」授权页。
        var requested = false;
        try {
          requested = await ApkStructuralService.requestStoragePermission();
        } catch (_) {}
        return jsonEncode({
          'error': 'apk_not_found',
          'workDir': dir,
          'permissionRequested': requested,
          'message': requested
              ? 'The workdir cannot be read; the "All files access" permission page has been opened on the phone: ask the user to finish granting it, then retry.'
              : 'The workdir cannot be read ($dir): please grant "All files access" permission.',
        });
      }
      return jsonEncode({
        'error': 'apk_not_found',
        'workDir': dir,
        'message': 'There are no APK files in the workdir.',
      });
    }
    if (apks.length > 1) {
      final active = await ApkWorkspaceBindingService.activeApkPath();
      final knownPaths = apks.map((apk) => apk['path']?.toString()).toSet();
      String? resumable = active != null && knownPaths.contains(active)
          ? active
          : null;
      if (resumable == null) {
        final builds = await ApkWorkspaceBindingService.readBuilds();
        for (final build in builds) {
          final output = build['output']?.toString() ?? '';
          if (build['signed'] == true && knownPaths.contains(output)) {
            resumable = output;
            break;
          }
        }
      }
      if (resumable == null) {
        return jsonEncode({
          'error': 'apk_selection_required',
          'workDir': dir,
          'apks': apks,
          'message':
              'The directory has multiple APKs and this conversation has no resumable artifact; ask the user to pick one fileName.',
        });
      }
      fileName = p.basename(resumable);
    } else {
      fileName = apks.single['name']?.toString() ?? '';
    }
  }
  // 防路径穿越：只取文件名。
  final safeName = fileName.split('/').last.split('\\').last;
  final path = p.join(dir, safeName);
  final file = File(path);
  if (!await file.exists()) {
    return jsonEncode({
      'error': 'apk_not_found',
      'message':
          '$safeName was not found in the workdir; use file(action=list) to see the actual file names.',
    });
  }
  final requestedSignatureMode = args['signatureMode']?.toString().trim() ?? '';
  final signatureMode = requestedSignatureMode.isEmpty
      ? await ApkWorkspaceBindingService.signatureBypassDefaultMode()
      : requestedSignatureMode;
  var effectiveSignatureMode = signatureMode == 'off' ? 'skip' : signatureMode;
  // A-1 修复：签名准备失败时自动降级 skip 继续分析（蓝图 §5.1「开工不被
  // 前置条件阻塞」）。目标非干净原包（如已带去签标记的历史包）时签名准备
  // 必撞 SIGNATURE_BYPASS_MODE_SWITCH_REQUIRES_ORIGINAL——签名兼容留给
  // signature_bypass 工具单独处理（它有原包校验），分析本身不该被阻塞。
  var autoSkippedSignaturePrepare = false;
  // dpatch 是默认签名模式（2026-11-22 决定），必须在允许列表中——错误信息
  // 本身就写着支持 dpatch，但条件漏了它，导致无显式模式的分析必被拒绝。
  if (effectiveSignatureMode != 'normal' &&
      effectiveSignatureMode != 'original_apk' &&
      effectiveSignatureMode != 'dpatch' &&
      effectiveSignatureMode != 'skip') {
    return jsonEncode({
      'error': 'invalid_signature_mode',
      'message':
          'signatureMode supports normal, original_apk, skip, or dpatch.',
    });
  }
  final builds = await ApkWorkspaceBindingService.readBuilds();
  Map<String, dynamic>? selectedArtifact;
  for (final build in builds) {
    if (build['output'] == path) {
      selectedArtifact = build;
      break;
    }
  }
  final reusePreparedArtifact =
      selectedArtifact?['modificationInputReady'] == true ||
      (selectedArtifact?['signatureCompatibility'] ?? '').toString().isNotEmpty;
  var preparedPath = '';
  if (effectiveSignatureMode != 'skip' && !reusePreparedArtifact) {
    final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
    final signaturePrepared = await ApkStructuralService.patchDexMethods(
      path: path,
      signatureBypass: true,
      signatureBypassMode: effectiveSignatureMode,
      originalApkPath:
          effectiveSignatureMode == 'original_apk' ||
              effectiveSignatureMode == 'dpatch'
          ? path
          : null,
      outputDir: outputDir,
    );
    if (!signaturePrepared.ok) {
      // A-1：签名准备失败 → 自动降级 skip，不让签名前置阻塞分析。
      effectiveSignatureMode = 'skip';
      autoSkippedSignaturePrepare = true;
      preparedPath = '';
    } else {
      preparedPath = signaturePrepared.data?['outputPath']?.toString() ?? '';
      if (preparedPath.isEmpty ||
          p.normalize(p.absolute(preparedPath)) ==
              p.normalize(p.absolute(path))) {
        effectiveSignatureMode = 'skip';
        autoSkippedSignaturePrepare = true;
        preparedPath = '';
      }
    }
  }
  final reportPath = preparedPath.isEmpty ? path : preparedPath;
  if (preparedPath.isNotEmpty) {
    await ApkWorkspaceBindingService.recordPatchArtifact(
      source: path,
      output: preparedPath,
      operation: 'signature_compatibility_$effectiveSignatureMode',
    );
  } else {
    await ApkWorkspaceBindingService.setActiveApkPath(path);
  }
  Map<Object?, Object?>? currentReport;
  final savedReport = await ApkWorkspaceService.readReport();
  if (savedReport != null) {
    final source = savedReport['sourceApk'];
    final sourcePath = source is Map ? source['path']?.toString() : null;
    final freshness = await ApkWorkspaceService.reportFreshnessOf(savedReport);
    if (sourcePath == reportPath && freshness['status'] == 'fresh') {
      currentReport = Map<Object?, Object?>.from(savedReport);
    }
  }
  currentReport ??= await ApkWorkspaceService.findFreshReportForPath(
    reportPath,
  );
  currentReport ??= await ApkAnalysisService.analyzeFull(reportPath);
  if (currentReport == null) {
    return jsonEncode({
      'error': 'analyze_failed',
      'message': 'Analysis failed',
    });
  }
  if (currentReport.containsKey('error')) {
    return jsonEncode(currentReport);
  }
  await ApkWorkspaceService.saveReport(
    currentReport,
    conversationId: conversationId,
  );
  // 落库为项目记录（按 sha256 去重）。
  String? projectId;
  final repository = chatService?.chatRepositoryOrNull;
  if (repository != null) {
    try {
      final project = await ApkProjectService(repository).saveProjectFromReport(
        currentReport.map((key, value) => MapEntry(key.toString(), value)),
        sourcePath: reportPath,
      );
      projectId = project.id;
    } catch (_) {}
  }
  return jsonEncode({
    'ok': true,
    'analyzed': p.basename(reportPath),
    'packageName': currentReport['packageName'],
    'versionName': currentReport['versionName'],
    'shellDetected':
        currentReport['shellPacking'] is Map &&
        (currentReport['shellPacking'] as Map)['detected'] == true,
    'flutterDetected':
        currentReport['flutterApp'] is Map &&
        (currentReport['flutterApp'] as Map)['detected'] == true,
    // 只回样本+总数（全量在 get_current_apk_report 按需分段读取），
    // 避免 analyze 返回体被几百条 pattern 明细撑爆。
    'adSdkMatchSample': ((currentReport['adSdkMatches'] as List?) ?? const [])
        .take(12)
        .toList(),
    'adSdkMatchTotal':
        ((currentReport['adSdkMatches'] as List?) ?? const []).length,
    // 打开即全貌（2026-09-19 全量复测对照 MT `mt_apk_open`）：过去 analyze
    // 只回分析结论，规模与后端能力要再花几轮去试。这里补 counts + capabilities，
    // 让调用方一趟就知道「包里有什么、哪些能力可用、哪些不能用」。
    'counts': <String, dynamic>{
      'totalFiles': currentReport['totalFiles'],
      'dexFiles': currentReport['dexFiles'],
      'resourceFiles': currentReport['resourceFiles'],
      'assetFiles': currentReport['assetFiles'],
      'nativeLibraries': currentReport['nativeLibraries'],
      'abis': currentReport['abis'],
      'activities': _lengthOf(currentReport['activities']),
      'services': _lengthOf(currentReport['services']),
      'receivers': _lengthOf(currentReport['receivers']),
      'providers': _lengthOf(currentReport['providers']),
      'exportedComponents': _lengthOf(currentReport['exportedComponents']),
      'permissions': _lengthOf(currentReport['permissions']),
      'analysisVersion': currentReport['analysisVersion'],
    },
    'capabilities': <String, dynamic>{
      // 能力位的语义是"这套工具/这个目标能不能做这件事"。过去这三个位直接由
      // **报告里有没有列出对应文件**推导（`_lengthOf(report['dexFiles']) > 0`），
      // 于是报告过期/精简/换维度时它们变 false，而 dex_search / so_analyze /
      // 补丁工具其实完全可用——调用方据此以为"能力缺失"而中断（复验 D22）。
      // 现在区分三态：true / false（报告明确给出该维度且为空）/ **null＝报告未
      // 提供这一维度，未知**。未知不等价于没有，验证请直接调对应工具。
      'canReadAxml': true,
      'canSearchDexNames': _capabilityFromReport(currentReport, 'dexFiles'),
      'canPatchDex': _capabilityFromReport(currentReport, 'dexFiles'),
      'canPatchManifest': true,
      'canReadNative': _capabilityFromReport(currentReport, 'nativeLibraries'),
      'capabilitiesNote':
          'canSearchDexNames / canPatchDex / canReadNative are inferred from the files the report lists: null means'
          '"this report does not provide this dimension", not "it does not exist" — verify directly with dex_search / so_analyze and similar tools.',
      'canBlutter':
          currentReport['flutterApp'] is Map &&
          (currentReport['flutterApp'] as Map)['detected'] == true,
      // 资源表读取已实装（apk_archive(action=resources)）：按名字/类型/值子串
      // 或 id=0xPPTTEEEE 精读；xref（跨 dex/axml 引用反查）仍缺，另有
      // canReadResourceXref 单独声明，避免调用方把两者混为一谈。
      'canReadResourceTable': true,
      'canReadResourceXref': false,
      'resourceLimits':
          'By default each resource gets its first configuration value; when reading closely by query, the same id may return'
          '**multiple entries** (different language / density configurations are all listed, e.g. app_name has both Chinese and English values);'
          'complex values report only their type, without expanding.',
      'shellPacking':
          currentReport['shellPacking'] is Map &&
          (currentReport['shellPacking'] as Map)['detected'] == true,
      'signingScheme': normalizeSigningSchemeView(
        currentReport['signingScheme'],
      ),
    },
    'projectId': ?projectId,
    'signatureCompatibility': effectiveSignatureMode == 'skip'
        ? (requestedSignatureMode.isEmpty && signatureMode == 'off'
              ? 'skipped_by_default'
              : 'skipped_by_request')
        : reusePreparedArtifact
        ? 'reused_existing'
        : preparedPath.isEmpty
        ? 'already_prepared'
        : '${effectiveSignatureMode}_prepared',
    if (autoSkippedSignaturePrepare) 'signaturePrepareAutoSkipped': true,
    'signatureDefaultMode': requestedSignatureMode.isEmpty
        ? signatureMode
        : null,
    if (reusePreparedArtifact) 'reusedPreparedArtifact': true,
    'message':
        'Analysis complete; the report has been saved as the current project and can be read directly with get_current_apk_report (hit details by section=ads/decision).',
  });
}

/// 规则库查询：分类统计 + 厂商映射 + 当前报告命中建议。
Future<String> _handleListApkRules(
  Map<String, dynamic> args,
  ChatService? chatService,
) async {
  final repository = chatService?.chatRepositoryOrNull;
  if (repository == null) {
    return jsonEncode({
      'error': 'chat_service_unavailable',
      'message': 'Chat service is not ready yet; please try again later.',
    });
  }
  final service = ApkRuleService(repository);
  // 关键：先触发 seed（否则新规则类别 detection_*/time_methods/shell 一直是 0）。
  await service.ensureSeedIfNeeded();
  final vendor = (args['vendor'] ?? '').toString().trim();
  if (vendor.isNotEmpty) {
    final rules = await service.rulesForVendor(vendor);
    // 分页读取：自定义特征可达数千条，默认只给 50 条样本（按需翻页，
    // 不要一次性喂全量），offset/limit 翻页读全量（limit 上限 1000）。
    final offset = (args['offset'] as num?)?.toInt() ?? 0;
    final limit = ((args['limit'] as num?)?.toInt() ?? 50).clamp(1, 1000);
    final window = rules.skip(offset).take(limit).toList();
    final hasMore = offset + window.length < rules.length;
    return jsonEncode({
      'vendor': vendor,
      'label': ApkRuleService.vendorLabels[vendor] ?? vendor,
      'ruleCount': rules.length,
      'offset': offset,
      'limit': limit,
      'hasMore': hasMore,
      if (hasMore) 'nextOffset': offset + window.length,
      // 报告 2-23：单位是**条**（不是字节/字符），显式声明。
      'page': ToolPaging.block(
        unit: ToolPaging.unitItems,
        offset: offset,
        limit: limit,
        returned: window.length,
        total: rules.length,
      ),
      'rules': [
        for (final rule in window)
          {
            'name': rule.name,
            'category': rule.category,
            'enabled': rule.enabled,
            'risk': rule.risk,
          },
      ],
      if (hasMore)
        'pagingHint':
            '${rules.length} in total, returning only $offset-${offset + window.length}; pass offset=${offset + window.length} to keep reading.',
    });
  }
  final counts = await service.countsByCategory();
  final report = await ApkWorkspaceService.readReport();
  final matchedVendors = report == null
      ? const <String>[]
      : await service.vendorsForReport(report);
  // 多信号厂商聚合：DEX/Manifest/assets 三信号，按信号数排序
  var vendorSignals = report == null
      ? const <Map<String, dynamic>>[]
      : service.vendorSignalsForReport(report);
  // F-38（2026-10-04）：limit 过去只在 vendor 分支生效，汇总分支整个被吞
  // （真机实测 limit=3 仍回 4 条）。这里对 vendorSignals 生效（0/缺省=不限）。
  final signalLimit = (args['limit'] as num?)?.toInt() ?? 0;
  if (signalLimit > 0 && vendorSignals.length > signalLimit) {
    vendorSignals = vendorSignals.take(signalLimit).toList();
  }
  return jsonEncode({
    'counts': counts,
    // F-18（v9 复测仍现 143 vs 144）：counts = 规则库**当前**行数；
    // 报告 ruleStats = 分析时刻的快照（analysisVersion 锁定）。分析后 seed
    // 新增规则（detection_*/time_methods/shell 首次触发）会做出差值——
    // 两个数各说各的时刻，不是数据损坏；要对比请以重跑 analyze 后的报告为准。
    'countsBasis':
        'Current rule-library row count (including disabled ones); the report\'s ruleStats.sdkPackages is a snapshot from **analysis time**.'
        'Seed rules added after analysis produce a ±N difference; that is a timing difference, not an inconsistency.'
        'To make them agree, re-run analyze_apk_workspace to refresh the report snapshot.',
    'reportPresent': report != null,
    'matchedVendors': [
      for (final id in matchedVendors)
        {'id': id, 'label': ApkRuleService.vendorLabels[id] ?? id},
    ],
    'vendorSignals': vendorSignals,
    'fieldSemantics': {
      'matchedVendors':
          'Confirmed reading: the report\'s adSdkMatches exactly match vendor SDK package prefixes, and vendor rules are pre-checked from that.',
      'vendorSignals':
          'Signal reading: substring signals from DEX prefixes / Manifest components / assets file names (evidence words have been narrowed by specificity);'
          'they are only locating clues, not evidence that an ad SDK exists.',
    },
    if (report == null)
      'reportScopeNote':
          'The current session scope has no saved analysis report: matchedVendors / vendorSignals are both computed from the report,'
          'so an empty result this time is not a conclusion that there is no ad SDK. Generate the current-scope report with analyze_apk_workspace first, then check.',
    if (matchedVendors.isEmpty && vendorSignals.isNotEmpty)
      'signalOnlyNote':
          'vendorSignals are all substring signals while adSdkMatches exact matches are empty: the two fields measure different things (see fieldSemantics);'
          'do not conclude from this that an ad SDK exists; verify each item with evidence before acting.',
    'hint':
        "matchedVendors = confirmed hits (usable as a basis); vendorSignals = locating signals only (sorted by evidence count descending, not usable as evidence)."
        "Use vendor=<id> to list a vendor's rules.",
  });
}

/// 结构操作：先 dryRun 预览，再带 previewToken 和 confirm=true 执行。

/// 写操作确认门的标准诊断载荷：让调用方能自证"服务端实际收到了什么"，
/// 而不是对着固定文案盲试参数拼写。
Map<String, dynamic> _gateEcho(Map<String, dynamic> args) {
  return <String, dynamic>{
    'receivedArgumentCount': args.length,
    'receivedArguments': <String, dynamic>{
      for (final k in args.keys) k: args[k],
    },
    'previewIssued': false,
  };
}

Future<String> _handleSoPatchIntoApk(
  Map<String, dynamic> args,
  ChatService? chatService,
  MemoryRepository? memoryRepository,
) async {
  final dryRun = args['dryRun'] == true;
  // confirm 与 applyAfterPreview 等价接受；两步执行仍由 previewToken
  // 绑定预览参数，已获用户授权时可用 applyAfterPreview 单次预览并写入。
  final confirm = args['confirm'] == true || args['applyAfterPreview'] == true;
  if (!dryRun && !confirm) {
    return jsonEncode({
      'error': 'confirmation_required',
      ..._gateEcho(args),
      'message':
          'This is a write operation. Preview with dryRun=true first, then send back the returned applyArguments as-is; when the user has authorized the exact write-back, use dryRun=true + applyAfterPreview=true directly. You may pass sign=true to produce a signed package in one step. This response includes receivedArguments, which can be used to check whether the arguments arrived.',
      'nextAction':
          'If receivedArguments is empty or incomplete, the call layer dropped arguments; re-send the whole tool call.',
    });
  }

  // SO 补丁产物：显式 soPath > 最近 so_analyze build 产物
  final soPathRaw = (args['soPath'] ?? '').toString().trim();
  String? soPath;
  if (soPathRaw.isNotEmpty) {
    final (resolved, soErr) = await _resolveFileOpsPath(<String, dynamic>{
      'path': soPathRaw,
    });
    if (resolved == null) {
      return jsonEncode(soErr);
    }
    soPath = resolved;
    if (!await File(soPath).exists()) {
      return jsonEncode({
        'error': 'so_path_not_found',
        'message':
            'The SO patch file does not exist: $soPath. Run so_analyze(action=build) again, or pass an existing path returned by list_sources / list_builds.',
      });
    }
  } else {
    soPath = ToolSessionState.lastBuiltSoPath;
    if (soPath == null || soPath.isEmpty || !await File(soPath).exists()) {
      final artifacts = await ApkWorkspaceBindingService.readFileArtifacts();
      Map<String, dynamic>? recovered;
      for (final artifact in artifacts) {
        if (artifact['operation'] == 'so_build' && artifact['exists'] == true) {
          recovered = artifact;
          break;
        }
      }
      if (recovered != null) {
        soPath = recovered['path']?.toString();
        ToolSessionState.lastBuiltSoPath = soPath;
        ToolSessionState.lastBuiltSoApkPath = recovered['source']?.toString();
        final metadata = recovered['metadata'];
        if (metadata is Map) {
          ToolSessionState.lastBuiltSoEntry = metadata['sourceEntry']
              ?.toString();
        }
      }
    }
    if (soPath == null || soPath.isEmpty) {
      return jsonEncode({
        'error': 'so_path_required',
        'message':
            'Missing SO patch artifact: pass soPath, or build first with so_analyze(action=build) (it is remembered automatically on success, and can be omitted afterwards).',
      });
    }
    // 隔离工作区（审计 M-06）：记忆/恢复得到的 SO 产物是隐式目标——必须落在
    // 当前隔离根内，否则拒绝。显式 soPath 走 _resolveFileOpsPath 门禁，不受
    // 影响。恢复路径的 source（记忆 APK）由下面的归属校验覆盖：根外 source
    // 与根内当前目标必然不同，必触发 so_path_mismatch。
    if (ProjectScope.currentIsolated &&
        !IsolatedWorkspaceGate.allowsAmbientTarget(soPath)) {
      return jsonEncode({
        'error': 'so_path_outside_root',
        'message':
            'The remembered SO artifact is outside the current isolated workspace. Pass soPath inside the workspace explicitly, or build the SO again with so_analyze(action=build) in this workspace.',
      });
    }
    // 归属校验：记忆产物属于构建时的连续修改目标；切换 APK 后禁止
    // 隐式复用旧产物注入新包（显式传 soPath 表示 Agent 已确认归属）。
    // 审计 M-06：没有当前目标时也拒绝——否则记忆产物会静默注入台账
    // 回退选出的任意包；想复用就显式传 soPath。
    final rememberedApk = ToolSessionState.lastBuiltSoApkPath;
    final activeTarget = await ApkWorkspaceBindingService.activeApkPath();
    if (rememberedApk != null && rememberedApk.isNotEmpty) {
      if (activeTarget == null || activeTarget.isEmpty) {
        return jsonEncode({
          'error': 'so_path_mismatch',
          'message':
              'The remembered SO artifact belongs to $rememberedApk, but there is no current continuous modification target. '
              'It cannot be reused implicitly: pass soPath explicitly (confirming ownership), or run so_analyze(action=build) again for the target APK.',
        });
      }
      if (activeTarget != rememberedApk) {
        return jsonEncode({
          'error': 'so_path_mismatch',
          'message':
              'The remembered SO artifact belongs to $rememberedApk, which does not match the current continuous modification target $activeTarget.'
              'After switching APKs it cannot be reused by default: pass soPath explicitly (confirming ownership), or run so_analyze(action=build) again for the new APK.',
        });
      }
    }
    if (!await File(soPath).exists()) {
      return jsonEncode({
        'error': 'so_path_required',
        'message':
            'The artifact from the last so_analyze(build) no longer exists (it may have been auto-cleaned when signing closed up): pass soPath, or build again.',
      });
    }
  }

  // 目标 APK：显式 apkPath > 当前连续修改目标
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({'error': 'invalid_apk_path', 'message': pathError});
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'error': 'project_not_ready',
      'message':
          'A local APK path is needed. Analyze an APK first, or pass apkPath to specify the APK to modify right now.',
    });
  }
  // 目标条目：entryName 显式 > 按 so 名自动推断。
  // 剥离策略（逐级放宽，命中即停）：
  // 1) 明确的补丁后缀 -patched/-patch[-N]；
  // 2) 任意最后一个 -/_ 短词缀（≤12 位字母数字，如 -patped/-mod/-v2），
  //    覆盖 AI 自起名与项目硬编码后缀（_dexpatch/_manifest 等）。
  final soStems = <String>[];
  var entryName = (args['entryName'] ?? '').toString().trim();
  var autoResolved = false;
  var autoResolvedRule = '';
  if (entryName.isEmpty) {
    final libResult = await ApkToolchainService.listLibEntries(path: path);
    if (!libResult.ok) {
      return jsonEncode({
        'error': libResult.error ?? 'list_libs_failed',
        'message': libResult.message ?? 'Failed to read the APK lib entries',
      });
    }
    final libEntries = (libResult.data?['entries'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final abi = (args['abi'] ?? '').toString().trim().toLowerCase();
    final baseStem = p.basenameWithoutExtension(soPath);
    final knownStems =
        libEntries
            .map(
              (entry) => p.basenameWithoutExtension(
                (entry['soName'] ?? entry['name'] ?? '').toString(),
              ),
            )
            .where(
              (known) =>
                  known.isNotEmpty &&
                  (baseStem == known ||
                      baseStem.startsWith('$known-') ||
                      baseStem.startsWith('${known}_') ||
                      baseStem.endsWith('-$known') ||
                      baseStem.endsWith('_$known')),
            )
            .toSet()
            .toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    soStems.addAll(knownStems);
    var stem = baseStem.replaceAll(
      RegExp(r'[-_](patched|patch)([-_]\d+)?$'),
      '',
    );
    if (stem != baseStem) soStems.add(stem);
    final generic = baseStem.replaceFirst(
      RegExp(r'[-_][A-Za-z0-9]{1,12}$'),
      '',
    );
    if (generic != baseStem && generic.isNotEmpty) soStems.add(generic);
    if (!soStems.contains(baseStem)) soStems.add(baseStem);
    final candidates = <String>[];
    // m-45: remember which heuristic rule produced the hit, and do
    // not silently choose when a later stem also matches a different
    // library (generic strip landing on the wrong .so).
    final stemHits = <String, List<String>>{};
    for (final s in soStems) {
      final hits = libEntries
          .where((e) => (e['soName'] ?? '').toString() == '$s.so')
          .map((e) => e['name'].toString())
          .toList();
      if (hits.isNotEmpty) stemHits[s] = hits;
    }
    if (stemHits.isNotEmpty) {
      final firstStem = stemHits.keys.first;
      final distinctSoNames = stemHits.keys.toSet();
      // A known-stem hit is strong evidence (longest stem wins);
      // only a heuristic-only hit with competing stems is ambiguous.
      if (distinctSoNames.length > 1 && !knownStems.contains(firstStem)) {
        return jsonEncode({
          'error': 'ambiguous_entry',
          'message':
              'Entry auto-resolution matched multiple libraries '
              '(${stemHits.entries.map((e) => '${e.key}.so -> ${e.value.join(', ')}').join('; ')}). '
              'Pass entryName explicitly to choose the target.',
          'candidates': stemHits.values.expand((v) => v).toList(),
        });
      }
      candidates.addAll(stemHits[firstStem]!);
      autoResolvedRule = knownStems.contains(firstStem)
          ? 'known_stem'
          : (firstStem == baseStem ? 'exact_stem' : 'suffix_strip');
    }
    if (candidates.isEmpty) {
      final rememberedEntry = ToolSessionState.lastBuiltSoEntry;
      final rememberedCandidates = rememberedEntry == null
          ? const <String>[]
          : libEntries
                .where((e) => e['name'].toString() == rememberedEntry)
                .map((e) => e['name'].toString())
                .toList();
      final libappCandidates = libEntries
          .where((e) => (e['soName'] ?? '').toString() == 'libapp.so')
          .map((e) => e['name'].toString())
          .where((name) => abi.isEmpty || name.startsWith('lib/$abi/'))
          .toList();
      if (rememberedCandidates.length == 1) {
        candidates.add(rememberedCandidates.single);
        autoResolvedRule = 'remembered_entry';
      } else if (baseStem.toLowerCase().startsWith('patched') &&
          libappCandidates.length == 1) {
        candidates.add(libappCandidates.single);
        autoResolvedRule = 'libapp_fallback';
      }
    }
    if (candidates.isEmpty) {
      // 近似建议：按最长公共前缀/包含关系挑最接近的 lib 条目，
      // 让 AI 一次看清该传什么 entryName，省一轮试错。
      final soNames = libEntries
          .map((e) => (e['soName'] ?? e['name'] ?? '').toString())
          .where((n) => n.isNotEmpty)
          .toList();
      int lcp(String a, String b) {
        var i = 0;
        while (i < a.length && i < b.length && a[i] == b[i]) {
          i++;
        }
        return i;
      }

      final near = soNames.toList()
        ..sort((x, y) {
          final lx = lcp(baseStem, x);
          final ly = lcp(baseStem, y);
          if (lx != ly) return ly - lx;
          return (x.length - y.length);
        });
      final suggestion = near.take(3).isNotEmpty
          ? 'Closest entries: ${near.take(3).map((n) => n).join(', ')}.'
          : '';
      return jsonEncode({
        'error': 'entry_not_found',
        'message':
            'There is no ${soStems.first}.so under the APK\'s lib/ (tried stripping the patch suffix: ${soStems.take(2).join(' → ')}). $suggestion All entries: ${libEntries.map((e) => e['name']).take(20).join(', ')}${libEntries.length > 20 ? ' …' : ''}. If the target name differs, pass entryName (e.g. lib/arm64-v8a/xxx.so).',
      });
    }
    if (abi.isNotEmpty) {
      final hit = candidates.where((c) => c.startsWith('lib/$abi/')).toList();
      if (hit.isEmpty) {
        return jsonEncode({
          'error': 'abi_not_found',
          'message':
              'The APK has no ${soStems.first}.so for $abi. Candidates: ${candidates.join(', ')}.',
        });
      }
      entryName = hit.first;
    } else if (candidates.length == 1) {
      entryName = candidates.first;
    } else {
      return jsonEncode({
        'error': 'ambiguous_abi',
        'message':
            '${soStems.first}.so matched multiple ABIs: ${candidates.join(', ')}. Pass abi or entryName to specify the target.',
      });
    }
    autoResolved = true;
  }

  // A4：SO 回填工具只允许写 lib/<abi>/*.so——此前接受任意 entryName，
  // 等于一个通用 zip 覆盖器，是误改 classes.dex/assets 的入口
  // （2026-09-14 缺陷汇报 A4）。
  if (!RegExp(r'^lib/[^/]+/.+\.so$').hasMatch(entryName)) {
    return jsonEncode({
      'error': 'entry_not_patchable',
      'message':
          'so_patch_into_apk can only write back lib/<abi>/*.so entries; got: $entryName.'
          'Other entries have no general streaming write tool (apk_archive is read-only):'
          'for dex use patch_apk_dex_methods / patch_apk_dex_strings,'
          'for the Manifest use patch_apk_manifest; resources / other entries have no entry point right now.',
    });
  }

  final resolvedArgs = <String, dynamic>{
    ...args,
    'apkPath': path,
    'soPath': soPath,
    'entryName': entryName,
  };
  if (!dryRun) {
    final previewError = await _validateMutationPreview(
      resolvedArgs,
      operation: LocalToolNames.soPatchIntoApk,
      path: path,
    );
    if (previewError != null) {
      return jsonEncode({'error': 'preview_required', 'message': previewError});
    }
  }

  final outputDir = await ApkWorkspaceBindingService.managedOutputDir();
  if (outputDir == null || outputDir.isEmpty) {
    return jsonEncode({
      'error': 'output_dir_required',
      'message':
          'Please set the "Workdir" on the APK workbench first (unified workdir: shared by APK / SO / file tools), so artifacts land in an externally accessible location.',
    });
  }
  Future<ApkStructuralResult> runPatch(bool preview) =>
      ApkStructuralService.writeZipEntry(
        path: path,
        entries: [
          {
            'locator': 'zip_entry:$entryName',
            'action': 'overwrite',
            'content': {'path': soPath},
            // 缩水守卫（native shrink_ratio_guard）按 entry 逐条读这个开关：
            // 不在这里透传，schema 承诺的「传 allowShrink:true 重新执行」就是
            // 死路——重试永远撞同一条错误。
            if (args['allowShrink'] == true) 'allowShrink': true,
          },
        ],
        outputDir: outputDir,
        dryRun: preview,
      );
  var result = await runPatch(dryRun);
  if (!result.ok && dryRun) {
    return jsonEncode({
      'error': result.error ?? 'patch_failed',
      'message': result.message ?? 'SO write-back failed',
    });
  }
  var effectiveDryRun = dryRun;
  Map<String, Object?>? previewData;
  final previewToken = dryRun
      ? await ApkMutationPreviewService.issue(
          operation: LocalToolNames.soPatchIntoApk,
          path: path,
          args: resolvedArgs,
        )
      : args['previewToken']?.toString();
  final applyArguments = previewToken == null
      ? null
      : _previewApplyArguments(
          resolvedArgs,
          path: path,
          previewToken: previewToken,
        );
  if (dryRun && _applyRequested(args) && _previewCanApply(result)) {
    previewData = result.data?.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    result = await runPatch(false);
    effectiveDryRun = false;
  }
  var encoded = await _encodeApkMutationResult(
    result,
    sourcePath: path,
    operation: LocalToolNames.soPatchIntoApk,
    dryRun: effectiveDryRun,
    nextStep: effectiveDryRun
        ? 'The above is a preview. Once confirmed, execute with confirm=true (you may pass sign=true to produce a signed package in one step).'
        : null,
    previewToken: previewToken,
  );
  encoded = await _withPreviewFlow(
    encoded,
    applyArguments: applyArguments,
    previewData: previewData,
    appliedAfterPreview: previewData != null && result.ok,
    autoApplyBlocked: dryRun && _applyRequested(args) && previewData == null,
  );
  // sign=true 链式签名：中间包签名 → 登记签名成品（自动清理同源中间包）。
  // 输出名去套娃：剥掉累积的 _signed/_structural 等中间尾缀后统一加
  // _signed，最终名稳定为「源名_signed」（覆盖旧成品，不产生
  // _signed_structural_signed 链）。
  if (!effectiveDryRun && args['sign'] == true && result.ok) {
    final output = result.data?['outputPath']?.toString() ?? '';
    if (output.isNotEmpty) {
      final signedDir = File(output).parent.path;
      final stem = _artifactBaseStem(output);
      final signedPath = p.join(signedDir, signedApkFileName(stem));
      final signed = await ApkToolchainService.apkSign(
        inputApk: output,
        outputApk: signedPath,
      );
      if (signed.ok) {
        final cleaned = await ApkWorkspaceBindingService.recordSignedBuild(
          source: output,
          output: signedPath,
          // 签名成品内容指纹：freshness 校验活动产物、验证对账依赖。
          outputSha256: await _sha256OfFile(signedPath),
        );
        final map = await _decodeToolJson(encoded) as Map<String, dynamic>;
        map['signedPath'] = signedPath;
        _markApkAwaitingVerification(map);
        // 目录净化：补丁 so 已写入签名 APK，使命完成即删，
        // 工作目录只留源包与签名成品（patch-report 含 SHA 可追溯）。
        final soFile = File(soPath);
        if (await soFile.exists()) {
          await soFile.delete();
          map['autoCleanedPaths'] = [
            ...((map['autoCleanedPaths'] as List?) ?? const <String>[]),
            soPath,
          ];
        }
        if (cleaned.isNotEmpty) {
          map['autoCleanedPaths'] = [
            ...((map['autoCleanedPaths'] as List?) ?? const <String>[]),
            ...cleaned,
          ];
        }
        encoded = jsonEncode(map);
      } else {
        final map = await _decodeToolJson(encoded) as Map<String, dynamic>;
        map['signError'] = signed.message ?? signed.error ?? 'sign_failed';
        encoded = jsonEncode(map);
      }
    }
  }
  if (autoResolved) {
    final map = await _decodeToolJson(encoded) as Map<String, dynamic>;
    map['autoResolvedEntry'] = entryName;
    // m-45: tag the heuristic rule so a wrong pick is visible.
    map['entryAutoResolved'] = true;
    map['entryAutoResolvedRule'] = autoResolvedRule;
    encoded = jsonEncode(map);
  }
  return encoded;
}

Future<String> _withPreviewFlow(
  String encoded, {
  Map<String, dynamic>? applyArguments,
  Map<String, Object?>? previewData,
  bool appliedAfterPreview = false,
  bool autoApplyBlocked = false,
  bool previewMissedTarget = false,
}) async {
  final decoded = await _decodeToolJson(encoded);
  if (decoded is! Map) return encoded;
  final payload = decoded.map((key, value) => MapEntry(key.toString(), value));
  // 工具执行层真错误（ok:false）：预览归因模板（"预览无变更/warning"）与
  // 实际原因无关——实测 INPUT_TOO_LARGE 被配上"预览无变更"的误导 nextStep。
  // error 两种形态都要接住：Map（{code,message}）与 String（ApkStructuralResult
  // 经 _encodeApkMutationResult 透传的通道错误码，如 INPUT_TOO_LARGE/MEM_PRESSURED）。
  // 按 code 分支生成归因，且不再标 autoApplyBlocked（调用根本没到预览）。
  if (payload['ok'] != true && payload['error'] != null) {
    final rawError = payload['error'];
    final errorCode = rawError is Map
        ? (rawError['code'] ?? 'tool_failed').toString()
        : rawError.toString();
    payload.remove('autoApplyBlocked');
    payload['nextStep'] = switch (errorCode) {
      'INPUT_TOO_LARGE' =>
        // 2026-11-24 审计 M12：旧文案「等别的任务释放内存预算就放宽」是错的——
        // 预算受 512MB 堆顶限制（重建约 25MiB），空堆也不放宽；等再久也不会通过。
        'Input size exceeded the execution budget (see message); the task was not run. Freeing memory will NOT raise the budget — it is capped by the 512MB heap (about 25 MiB for rebuilds) — so do not wait and retry as-is; use a smaller action granularity'
            '(e.g. jadx with dexName per dex, or dex_search instead of a whole-package scan), or pass allowOversize:true once (real OOM risk: the process may be killed mid-rebuild).',
      'MEM_PRESSURED' || 'NATIVE_PRESSURED' || 'JVM_OOM' =>
        'Service process memory pressure ($errorCode, see message); the task was not run. Retry later'
            '(wait for other tasks to free memory), or restart the app to clear the heap and retry.',
      _ =>
        'Tool execution failed ($errorCode, see message); it never entered the preview / write flow.'
            'Attribute the cause from the error message, then retry.',
    };
    // 单发契约（dryRun+applyAfterPreview）的执行层失败仍要附 applyArguments：
    // 瞬态失败（temporary_write_failure 等）靠它原样重试，预览令牌可复用
    // 语义依赖这个配方（回归锁：failed DEX write keeps preview token
    // reusable）。归因修正不等于丢弃重试入口。
    if (applyArguments != null) payload['applyArguments'] = applyArguments;
    return jsonEncode(payload);
  }
  if (applyArguments != null &&
      (!appliedAfterPreview || payload['ok'] != true)) {
    payload['applyArguments'] = applyArguments;
  }
  if (previewData != null) payload['preview'] = previewData;
  if (appliedAfterPreview) payload['appliedAfterPreview'] = true;
  // 0 命中预览：这不是"工具执行成功"，是"参数指的目标不存在"。整条链路上
  // 最下游的 MCP 信封只认 ok/error 两个字段判成败，而此前这条路径的
  // payload 既无 ok:false 也无 error，落到 _normalizeToolOutput 的兜底分支
  // 就被算成 ok:true（真机实测：调用方看到 success，接着去 apply 必然撞墙）。
  // 这里显式补上失败标记：ok:false + 稳定错误码 no_match，让每个消费层
  // （agent 工具循环 / MCP 客户端 / tool_batch 的 succeeded 计数）都用同一
  // 口径判定。诊断与逐 key 计数照常保留在 data 侧，信息不丢。
  if (previewMissedTarget) {
    payload['ok'] = false;
    payload['error'] = <String, dynamic>{
      'code': 'no_match',
      'message':
          (payload['previewBlockReason'] ??
                  payload['message'] ??
                  'Preview: 0 hits')
              .toString(),
      // 换参数重试有意义（同参数必然再次 0 命中），故 recoverable=true 而
      // retrySameArguments=false —— 与 ToolErrorPolicy 对 no_match 的判定一致。
      'recoverable': true,
      'retrySameArguments': false,
    };
    payload['previewUsable'] = false;
    return jsonEncode(payload);
  }
  if (autoApplyBlocked) {
    // 失配路径（0 命中）不再标 autoApplyBlocked：apply 没执行的原因由
    // diagnostics/nextStep 归因说清（实测该字段在归因正确时是冗余噪音，
    // 调用方误以为"被拦截"而非"目标失配"）。真 warning 拦截仍保留标记。
    final noMatch = payload['totalMatched'] == 0 && payload['warning'] == null;
    if (!noMatch) payload['autoApplyBlocked'] = true;
    // B2：autoApplyBlocked 时把 warning 正文显式提取出来——此前只给固定
    // nextStep 文案，warning 对象内容从未以可读文本出现。
    final warning = payload['warning'];
    String warningText = '';
    if (warning is Map) {
      final msg = warning['message']?.toString() ?? '';
      final type = warning['type']?.toString() ?? '';
      warningText = [
        if (type.isNotEmpty) 'type=$type',
        if (msg.isNotEmpty) msg,
      ].join(' | ');
    } else if (warning is String) {
      warningText = warning;
    }
    if (warningText.isNotEmpty) {
      payload['warningSummary'] = warningText;
      payload['nextStep'] =
          'The preview contains a warning ($warningText) and was not written automatically. Fix the target for the warning and retry; do not repeat the same dryRun.';
    } else {
      // 失配路径（totalMatched=0，无 warning）：Kotlin 侧已给出 diagnostics
      // 三态归因，摘进 nextStep——必须能区分"串不存在"和"存在但无 const 引用"。
      final diagnostics = payload['diagnostics'];
      String diagnosticHint = '';
      if (diagnostics is Map && diagnostics.isNotEmpty) {
        var absent = 0;
        var noRef = 0;
        diagnostics.forEach((_, value) {
          final status = value is Map ? value['status']?.toString() : null;
          if (status == 'ABSENT') {
            absent++;
          } else if (status == 'PRESENT_NO_CONST_REF') {
            noRef++;
          }
        });
        final parts = <String>[
          if (absent > 0)
            '$absent target strings do not exist in any DEX (mostly substrings of long copy; exact matching needs the full literal)',
          if (noRef > 0)
            '$noRef target strings exist but have no const-string instruction referencing them',
        ];
        diagnosticHint = parts.join('；');
      }
      payload['nextStep'] = diagnosticHint.isEmpty
          ? 'The preview has no changes or contains a warning without body text, so it was not written automatically. Check the preview data, fix the target, and do not repeat the same dryRun.'
          : 'Preview: 0 hits: $diagnosticHint. Fix the target per the attribution and retry; do not repeat the same dryRun.';
    }
  }
  return jsonEncode(payload);
}

/// m5/m6：META-INF 签名条目判定，与原生 ApkStructuralOps.isSignatureEntry
/// 同口径（META-INF/ + .SF/.RSA/.DSA/.EC，后缀不区分大小写）。
bool _isMetaInfSignatureEntry(String name) {
  if (!name.startsWith('META-INF/')) return false;
  final lower = name.toLowerCase();
  return lower.endsWith('.sf') ||
      lower.endsWith('.rsa') ||
      lower.endsWith('.dsa') ||
      lower.endsWith('.ec');
}

/// m6：只读 ZIP 中央目录，判断 APK 是否带 META-INF 签名条目（即输入是
/// 已签名包）。只读 EOCD + 中央目录、不整包加载进内存；中央目录超过 4MB
/// 或结构异常时返回 false（不警告、不报错——宁可漏报一次警告也不为一次
/// 提示冒 OOM/误报风险）。ZIP64 中央目录不解析，同样返回 false。
Future<bool> _apkHasMetaInfSignature(String apkPath) async {
  try {
    final file = File(apkPath);
    final length = await file.length();
    if (length < 22) return false;
    final raf = await file.open(mode: FileMode.read);
    try {
      // EOCD 在文件尾部（+ 注释最长 64KB）；倒序找最后一个签名。
      final tailSize = length < 65557 ? length : 65557;
      await raf.setPosition(length - tailSize);
      final tail = await raf.read(tailSize);
      var eocd = -1;
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tail[i] == 0x50 &&
            tail[i + 1] == 0x4b &&
            tail[i + 2] == 0x05 &&
            tail[i + 3] == 0x06) {
          eocd = i;
          break;
        }
      }
      if (eocd < 0) return false;
      int u16(int off) => tail[eocd + off] | (tail[eocd + off + 1] << 8);
      int u32(int off) =>
          tail[eocd + off] |
          (tail[eocd + off + 1] << 8) |
          (tail[eocd + off + 2] << 16) |
          (tail[eocd + off + 3] << 24);
      final count = u16(10);
      final cdSize = u32(12);
      final cdOffset = u32(16);
      if (count <= 0 || cdSize <= 0 || cdSize > 4 * 1024 * 1024) return false;
      if (cdOffset == 0xffffffff || cdOffset + cdSize > length) return false;
      await raf.setPosition(cdOffset);
      final cd = await raf.read(cdSize);
      var pos = 0;
      for (var n = 0; n < count && pos + 46 <= cd.length; n++) {
        if (cd[pos] != 0x50 ||
            cd[pos + 1] != 0x4b ||
            cd[pos + 2] != 0x01 ||
            cd[pos + 3] != 0x02) {
          break;
        }
        final nameLen = cd[pos + 28] | (cd[pos + 29] << 8);
        final extraLen = cd[pos + 30] | (cd[pos + 31] << 8);
        final commentLen = cd[pos + 32] | (cd[pos + 33] << 8);
        final nameStart = pos + 46;
        final nameEnd = nameStart + nameLen;
        if (nameEnd > cd.length) break;
        final name = utf8.decode(
          cd.sublist(nameStart, nameEnd),
          allowMalformed: true,
        );
        if (_isMetaInfSignatureEntry(name)) return true;
        pos = nameEnd + extraLen + commentLen;
      }
      return false;
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

Future<String> _encodeApkMutationResult(
  ApkStructuralResult result, {
  required String sourcePath,
  required String operation,
  required bool dryRun,
  String? nextStep,
  String? previewToken,
  List<String> modifiedLocators = const <String>[],
}) async {
  final data = <String, dynamic>{
    for (final entry in (result.data ?? const <Object?, Object?>{}).entries)
      entry.key.toString(): entry.value,
  };
  final output = data['outputPath']?.toString();
  final autoCleaned =
      !dryRun && result.ok && output != null && output.isNotEmpty
      ? await ApkWorkspaceBindingService.recordPatchArtifact(
          source: sourcePath,
          output: output,
          operation: operation,
          locators: modifiedLocators,
          evidence: _patchNoteEvidence(data),
        )
      : const <String>[];
  // 写操作成功后，基于旧 APK 的全部预览失效，避免不同操作从旧产物分叉。
  final invalidatedTokens = !dryRun && result.ok
      ? await ApkMutationPreviewService.invalidateArtifact(sourcePath)
      : const <String>[];
  // 产物内容指纹（用户实测：输出需可追溯到具体文件，杜绝同名异物）。
  // 流式计算，成功产出时一次 ~1-2s；dryRun 无产物不算。
  String? outputSha;
  if (!dryRun && result.ok && output != null && output.isNotEmpty) {
    try {
      if (File(output).existsSync()) outputSha = await _sha256OfFile(output);
    } catch (_) {}
    // 同步挂进台账：reportFreshness 靠它校验 activeArtifactPath 的内容
    // ——此前指纹只在验证回填时才落台账，验证前的成品被改内容不会判 stale。
    if (outputSha != null) {
      await ApkWorkspaceBindingService.attachBuildOutputSha(output, outputSha);
    }
  }
  // m5（2026-11-24 审计）：原生 writeZipEntry 对 META-INF 签名条目的
  // delete 只回 per-entry action:"skipped" + 顶层 ok:true——调用方以为删
  // 掉了，实际什么都没删（Kotlin 侧改不了，见 SolabChannel.kt:2714）。
  // 真写（非 dryRun）且有签名条目被跳过时，把整次调用翻成显式
  // protected_entry 错误；data 原样附上供对账。
  if (!dryRun && result.ok) {
    final results = data['results'];
    if (results is List) {
      String? skippedSignatureEntry;
      for (final item in results) {
        if (item is! Map) continue;
        if (item['action']?.toString() != 'skipped') continue;
        final locator = (item['locator'] ?? item['name'] ?? '').toString();
        final name = locator.startsWith('zip_entry:')
            ? locator.substring('zip_entry:'.length)
            : locator;
        if (_isMetaInfSignatureEntry(name)) {
          skippedSignatureEntry = name;
          break;
        }
      }
      if (skippedSignatureEntry != null) {
        return jsonEncode({
          'ok': false,
          'error': 'protected_entry',
          'message':
              'Cannot delete signature entry $skippedSignatureEntry: META-INF signature files are protected and were not deleted.'
              ' The other entries in this call were still written; re-signing (apk_sign) is what replaces signatures, not deleting them.',
          'protectedEntry': skippedSignatureEntry,
          'basedOnApk': sourcePath,
          'data': data,
        });
      }
    }
  }
  return jsonEncode({
    'ok': result.ok,
    'dryRun': dryRun,
    // 目标透明化：明确本次基于哪个 APK 输出，防止连续修改链中
    // 默认目标漂移（如已切到签名包）被误当作「没生效」。
    'basedOnApk': sourcePath,
    if (!result.ok) 'error': result.error,
    'message': result.message,
    'data': data,
    if (output != null && output.isNotEmpty) 'nextInputPath': output,
    if (outputSha != null) ...{
      'outputSha256': outputSha,
      'outputSha256Short': outputSha.substring(0, 12),
      'identityNote':
          'Artifact content fingerprint. Use it later to verify an artifact\'s identity (whether it is this toolchain\'s product);'
          'do not rely only on the path / file name.',
    },
    if (autoCleaned.isNotEmpty) 'autoCleanedPaths': autoCleaned,
    if (!dryRun && result.ok) 'memoryState': 'staged_until_user_verification',
    if (previewToken != null && (dryRun || !result.ok))
      'previewToken': previewToken,
    if (previewToken != null && !dryRun && !result.ok)
      'previewTokenReusable': true,
    if (invalidatedTokens.isNotEmpty) ...{
      'invalidatedTokens': invalidatedTokens,
      'invalidatedTokenNote':
          'This write operation has executed; all unconsumed previewTokens above are now invalid,'
          'further modifications must use nextInputPath as the input; do not go back to the old APK or reuse an old token',
    },
    'nextStep': ?nextStep,
  });
}

List<String> _patchDexLocators(Map<String, dynamic> args) {
  final locators = <String>{};
  for (final key in [
    'voidMethods',
    'trueMethods',
    'falseMethods',
    'classMethods',
  ]) {
    for (final value in _stringList(args[key])) {
      if (value.startsWith('L') && value.contains('->')) locators.add(value);
    }
  }
  return locators.toList(growable: false);
}

Map<String, dynamic> _patchNoteEvidence(Map<String, dynamic> data) {
  final evidence = <String, dynamic>{};
  void take(String key) {
    final value = data[key];
    if (value is num && value > 0) evidence[key] = value;
    if (value is List && value.isNotEmpty) evidence[key] = value.length;
  }

  for (final key in [
    'voidMethods',
    'trueMethods',
    'falseMethods',
    'nopLoadLibrary',
    'timeMethods',
    'classMethods',
    'modifiedDexFiles',
    'removedPermissions',
    'removedComponents',
    'deletedCount',
    'resSuspectedCount',
  ]) {
    take(key);
  }
  final signatureBypass = data['signatureBypass'];
  if (signatureBypass is Map && signatureBypass.isNotEmpty) {
    evidence['signatureBypass'] = {
      'mode': signatureBypass['mode'],
      'alreadyInjected': signatureBypass['alreadyInjected'],
      'usesEmbeddedOriginalApk': signatureBypass['usesEmbeddedOriginalApk'],
    };
  }
  // zip 条目级改写（so_patch_into_apk 等）的哈希链证据：此前 pendingChanges
  // 只记 operation 名，SO 换掉哪些条目、前后内容指纹全靠调用方自证（实测
  // 回溯断链）。before/after sha256 让成品内的 SO 条目可与补丁前 SO 对账。
  final zipResults = data['results'];
  if (zipResults is List && zipResults.isNotEmpty) {
    evidence['zipEntryResults'] = [
      for (final r in zipResults)
        if (r is Map && ((r['locator'] ?? '').toString().isNotEmpty))
          {
            'locator': r['locator'],
            'action': r['action'],
            if (r['beforeSha256'] != null) 'beforeSha256': r['beforeSha256'],
            if (r['afterSha256'] != null) 'afterSha256': r['afterSha256'],
            if (r['beforeSize'] != null) 'beforeSize': r['beforeSize'],
            if (r['afterSize'] != null) 'afterSize': r['afterSize'],
          },
    ];
  }
  return evidence;
}

List<String> _stringList(Object? value) => switch (value) {
  final List list => list.map((item) => item.toString()).toList(),
  final String text when text.trim().isNotEmpty => <String>[text.trim()],
  _ => const [],
};

/// 解析 applicationFlags（{attrName: bool}）。非 bool 值忽略——防止脏参数
/// 被静默当 true 写进 Manifest。
Map<String, bool> _applicationFlags(Object? value) {
  if (value is! Map) return const {};
  final out = <String, bool>{};
  for (final entry in value.entries) {
    final name = entry.key.toString().trim();
    final v = entry.value;
    if (name.isEmpty) continue;
    if (v is bool) {
      out[name] = v;
    } else if (v is num) {
      out[name] = v != 0;
    } else if (v is String) {
      final t = v.trim().toLowerCase();
      if (t == 'true' || t == '1') {
        out[name] = true;
      } else if (t == 'false' || t == '0') {
        out[name] = false;
      }
    }
  }
  return out;
}

Future<String> _handleClipboardTool(Map<String, dynamic> args) async {
  final action = (args['action'] ?? '').toString();
  switch (action) {
    case 'read':
      final text = await const MethodChannel(
        'solab/device_clipboard',
      ).invokeMethod<String>('readText');
      return jsonEncode({'text': text ?? ''});
    case 'write':
      final text = args['text']?.toString();
      if (text == null) {
        throw ArgumentError('text is required for clipboard write');
      }
      await const MethodChannel(
        'solab/device_clipboard',
      ).invokeMethod<bool>('writeText', {'text': text});
      return jsonEncode({'success': true, 'text': text});
    default:
      throw ArgumentError('unknown clipboard action: $action');
  }
}

Future<String> _handleTextToSpeechTool(
  Map<String, dynamic> args,
  TextToSpeechStarter? onSpeakText,
) async {
  final text = args['text']?.toString().trim();
  if (text == null || text.isEmpty) {
    throw ArgumentError('text is required for text_to_speech');
  }
  if (onSpeakText == null) {
    throw StateError('text-to-speech executor is unavailable');
  }
  await onSpeakText(text);
  return jsonEncode({'success': true});
}

Map<String, dynamic> _buildTimeInfoPayload(DateTime now) {
  final offset = now.timeZoneOffset;
  final offsetSign = offset.isNegative ? '-' : '+';
  final offsetAbs = offset.abs();
  final offsetHours = offsetAbs.inHours.toString().padLeft(2, '0');
  final offsetMinutes = (offsetAbs.inMinutes % 60).toString().padLeft(2, '0');

  final year = now.year.toString().padLeft(4, '0');
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  final hour = now.hour.toString().padLeft(2, '0');
  final minute = now.minute.toString().padLeft(2, '0');
  final second = now.second.toString().padLeft(2, '0');
  final weekdayEn = _englishWeekdayName(now.weekday);

  return <String, dynamic>{
    'year': now.year,
    'month': now.month,
    'day': now.day,
    'weekday': weekdayEn,
    'weekday_en': weekdayEn,
    'weekday_index': now.weekday,
    'date': '$year-$month-$day',
    'time': '$hour:$minute:$second',
    'datetime': now.toIso8601String(),
    'timezone': now.timeZoneName,
    'utc_offset': '$offsetSign$offsetHours:$offsetMinutes',
    'timestamp_ms': now.millisecondsSinceEpoch,
  };
}

String _englishWeekdayName(int weekday) {
  return switch (weekday) {
    DateTime.monday => 'Monday',
    DateTime.tuesday => 'Tuesday',
    DateTime.wednesday => 'Wednesday',
    DateTime.thursday => 'Thursday',
    DateTime.friday => 'Friday',
    DateTime.saturday => 'Saturday',
    DateTime.sunday => 'Sunday',
    _ => 'Unknown',
  };
}

const MethodChannel _deviceToolsChannel = DeviceLocalTools._channel;

String _deviceTimezoneHint() {
  final now = DateTime.now();
  final offset = now.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final abs = offset.abs();
  final hh = abs.inHours.toString().padLeft(2, '0');
  final mm = (abs.inMinutes % 60).toString().padLeft(2, '0');
  return "The device timezone is '${now.timeZoneName}' (UTC offset $sign$hh:$mm); "
      'times without an explicit offset are interpreted in this timezone.';
}

/// deviceGated 工具在当前环境不支持时的统一应答。
///
/// R5：禁止静默返回 null（MCP 面会落成 TOOL_NOT_HANDLED、agent 面落成
/// unknown_function，都不是结构化错误码）。`tool_not_available` 经
/// ToolErrorPolicy 判定 recoverable=false——环境能力缺失，重试无用。
Future<String> _deviceToolNotAvailable(String toolName, String reason) {
  return Future<String>.value(
    jsonEncode({
      'ok': false,
      'error': 'tool_not_available',
      'message': '$toolName is not available in this environment: $reason.',
      'recoverable': false,
    }),
  );
}

/// Invokes a native device tool over the MethodChannel. The native side
/// returns a JSON string payload (including structured error payloads that
/// the model can act on, e.g. missing permissions).
Future<String> _invokeDeviceTool(
  String method,
  Map<String, dynamic> args,
) async {
  try {
    final result = await _deviceToolsChannel.invokeMethod<String>(
      method,
      jsonEncode(args),
    );
    if (result == null || result.isEmpty) {
      return jsonEncode({
        'error': 'no_result',
        'message': 'The device tool returned no result.',
      });
    }
    return result;
  } on MissingPluginException {
    return jsonEncode({
      'error': 'unsupported_platform',
      'message': 'This tool is not available on the current platform.',
    });
  } on PlatformException catch (e) {
    return jsonEncode({
      'error': e.code,
      'message': e.message ?? 'The device tool failed.',
    });
  }
}

/// 进制字面量归一：`0x1F` / `0b1010` / `0o17` → 十进制，并记录替换过程。
///
/// 报告 2-15：`calculate("0x10 + 1")` 过去直接 `parse_error`。逆向场景里偏移、
/// 掩码、长度几乎都是十六进制，最常用的「算一下」反而用不了。归一后把替换过的
/// 字面量一并回报，调用方看得见系统按什么值算的（不静默改写算式）。
({String expression, List<Map<String, String>> literals})
_normalizeCalcRadixLiterals(String raw) {
  final literals = <Map<String, String>>[];
  final pattern = RegExp(r'\b0([xXbBoO])([0-9a-fA-F]+)\b');
  final expression = raw.replaceAllMapped(pattern, (match) {
    final prefix = match.group(1)!.toLowerCase();
    final digits = match.group(2)!;
    final radix = prefix == 'x'
        ? 16
        : prefix == 'b'
        ? 2
        : 8;
    final value = int.tryParse(digits, radix: radix);
    if (value == null) return match.group(0)!; // 非法字面量留给解析器报错
    literals.add(<String, String>{
      'literal': match.group(0)!,
      'decimal': value.toString(),
    });
    return value.toString();
  });
  return (expression: expression, literals: literals);
}

/// 位运算不是数学表达式的表达能力（math_expressions 不支持 & | << >> ~）。
///
/// 与其回一个含糊的 parse_error，直接指向本仓自研的 `value_calc(action=bitwise)`。
String? _unsupportedBitwiseOperator(String expression) {
  for (final operator in const <String>['<<', '>>', '&', '|', '~']) {
    if (expression.contains(operator)) return operator;
  }
  return null;
}

String _handleCalculateTool(Map<String, dynamic> args) {
  final raw = (args['expression'] ?? '').toString().trim();
  if (raw.isEmpty) {
    return jsonEncode({
      'error': 'empty_expression',
      'message':
          'Expression is empty. Please provide a mathematical expression in standard notation, e.g. "(15 + 3) * 2".',
    });
  }

  final normalized = _normalizeCalcRadixLiterals(raw);
  final expression = normalized.expression;

  final bitwise = _unsupportedBitwiseOperator(expression);
  if (bitwise != null) {
    return jsonEncode({
      'error': 'unsupported_operator',
      'message':
          'calculate only evaluates math expressions; it does not support bitwise operations "$bitwise". For bit masks / shifts / xor / not, use '
          'value_calc(action=bitwise, op=and|xor|or|shl|shr|not, a=…, b=…, bitWidth=32, from=hex)。',
      'operator': bitwise,
      'suggestedTool': 'value_calc',
      'example': <String, Object?>{
        'action': 'bitwise',
        'op': 'and',
        'a': '0x1F',
        'b': '0x0F',
        'bitWidth': 32,
        'from': 'hex',
      },
      'originalExpression': raw,
      'normalizedExpression': expression,
    });
  }

  try {
    final parsed = GrammarParser().parse(expression);
    // math_expressions 3 deprecated Expression.evaluate; RealEvaluator is
    // the exact replacement (the deprecated method delegated to it).
    final result = RealEvaluator(ContextModel()).evaluate(parsed);
    if (!result.isFinite) {
      return jsonEncode({
        'error': 'math_error',
        'message':
            'The result is not a finite number. Please check your expression (e.g. division by zero).',
      });
    }
    return jsonEncode({
      'expression': expression,
      if (normalized.literals.isNotEmpty) 'originalExpression': raw,
      if (normalized.literals.isNotEmpty) 'radixLiterals': normalized.literals,
      // 整数值不要写成 "17.0"：偏移/长度/掩码几乎都是整数，`.0` 只会让人多想。
      'result': result == result.roundToDouble()
          ? result.toInt().toString()
          : result.toString(),
    });
  } catch (e) {
    // 报告 F-23（v7 D10）：`log(8)` 只报 `Invalid argument: "log"`，没说清
    // 该函数要几个参数。按函数名给可行动的提示。
    final helper = _calculateArityHint(expression);
    return jsonEncode({
      'error': 'parse_error',
      'message':
          'Could not parse the expression. Use standard notation, e.g. "(15 + 3) * 2". '
          'Hexadecimal/binary literals (0x1F, 0b1010) are accepted; bitwise operators are not '
          '(use value_calc).'
          '${helper == null ? '' : ' $helper'}',
      'detail': e.toString(),
      'hint': ?helper,
      if (normalized.literals.isNotEmpty) 'radixLiterals': normalized.literals,
      'normalizedExpression': expression,
    });
  }
}

/// 已知函数的参数个数提示（报告 F-23）：math_expressions 的报错只给
/// `Invalid argument: "foo"`，缺参/多参都没说清。覆盖仓里会用到的函数。
String? _calculateArityHint(String expression) {
  const arity = <String, String>{
    'log':
        'log needs two arguments: log(base, value) (e.g. log(2, 8) = 3); use ln(x) for the natural logarithm.',
    'ln': 'ln needs one argument: ln(x).',
    'sqrt': 'sqrt needs one argument: sqrt(x).',
    'root': 'root needs two arguments: root(degree, x).',
    'pow': 'pow needs two arguments: pow(base, exponent).',
    'min': 'min needs at least two arguments: min(a, b, …).',
    'max': 'max needs at least two arguments: max(a, b, …).',
    'abs': 'abs needs one argument: abs(x).',
  };
  for (final entry in arity.entries) {
    // 非裸字符串里 `\s` 会被 Dart 吃成字面 s（上一轮评审 P2）：函数名与
    // 左括号之间允许空白，必须写成 `\\s`。
    if (RegExp(
      '(^|[^A-Za-z0-9_])${RegExp.escape(entry.key)}\\s*\\(',
    ).hasMatch(expression)) {
      return entry.value;
    }
  }
  return null;
}

/// 数值/字节级计算（自研 `value_calc`，read-only）。
///
/// 逻辑全在 [ValueCalcService]：这里只做入参传递与 JSON 编码，保持
/// 「补丁值不靠心算」这条契约可被单测直接覆盖（见 value_calc_service_test）。
String _handleValueCalc(Map<String, dynamic> args) {
  return jsonEncode(ValueCalcService.execute(args));
}

// ===== M1: 玄星逆核工具链处理 =====
/// 新工具路径解析：优先显式参数（path/apkPath），绝对路径原样、相对路径
/// join 工作目录；未传回退 activeApkPath（连续修改产物）。
///
/// [bindActive]（F-40）：读类工具传 false——纯解析，不写 activeApk 绑定。
Future<(String?, String?)> _resolveToolchainPath(
  Map<String, dynamic> args, {
  bool bindActive = true,
}) async {
  // 统一路径解析：与 _resolveLocalApkPath 同一实现（apkPath/path 参数语义一致）
  return _resolveLocalApkPath(args, null, bindActive: bindActive);
}

/// 大结果 JSON 解码阈值（字符数，JSON 主要是 ASCII，字符数 ≈ 字节数）：
/// 超过它走 Isolate，避免主 isolate 被多 MB 的工具结果阻塞
/// （dex_search/smali_read 的大结果；2026-11-24 审计 m2）。
/// 小结果保持内联——Isolate.spawn 本身有毫秒级开销，不值得为几 KB 付。
const _largeToolJsonThreshold = 256 * 1024;

/// 解码工具结果 JSON：大负载走 Isolate，小负载内联。
/// 调用方全是 async（Isolate.run 必须 await）。
Future<dynamic> _decodeToolJson(String encoded) {
  if (encoded.length <= _largeToolJsonThreshold) {
    return Future.value(jsonDecode(encoded));
  }
  return Isolate.run(() => jsonDecode(encoded));
}

String _encodeToolResult(ApkStructuralResult r) => jsonEncode(
  r.data ??
      {
        'ok': r.ok,
        if (r.error != null) 'error': r.error,
        'message': r.message ?? (r.ok ? 'ok' : 'Call failed'),
      },
);

/// 批量模式逐项结果：直接复用 r.data，与 [_encodeToolResult] 解码后形态一致，
/// 省掉每项一次「jsonEncode 再 jsonDecode」的往返（dex_search/smali_read
/// 批量 cap 8，旧实现把编解码放大 8 倍——2026-09-15 性能复查）。
Map<dynamic, dynamic> _toolResultMap(ApkStructuralResult r) =>
    r.data ??
    <String, dynamic>{
      'ok': r.ok,
      if (r.error != null) 'error': r.error,
      'message': r.message ?? (r.ok ? 'ok' : 'Call failed'),
    };

Future<String> _handleJadxDecompile(Map<String, dynamic> args) async {
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final workDir = await ApkWorkspaceBindingService.workDir();
  if (workDir == null || workDir.trim().isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'work_dir_required',
      'message':
          'Please set the workdir first; decompiled artifacts are only written to the workdir.',
    });
  }
  // m4（2026-11-24 审计）：缺省 action 不再是 save（最重路径：全量导出）——
  // 无 action 时默认 list（只列类名）；给了 className 则默认 class（只反
  // 编译那一个类）。显式传的 action 原样尊重；Dart 层恒传显式 action，
  // Kotlin 侧默认 save 从此不再触发。
  final requestedAction = (args['action'] ?? '').toString().trim();
  final jadxAction = requestedAction.isNotEmpty
      ? requestedAction
      : ((args['className'] ?? '').toString().trim().isNotEmpty
            ? 'class'
            : 'list');
  final r = await ApkToolchainService.jadxDecompile(
    path: path,
    action: jadxAction,
    className: (args['className'] ?? '').toString(),
    dexName: (args['dexName'] ?? '').toString(),
    limit: (args['limit'] as num?)?.toInt(),
    offset: (args['offset'] as num?)?.toInt(),
    workDir: workDir,
    // INPUT_TOO_LARGE 的显式放行位（native checkInputBudget 消费）。
    allowOversize: args['allowOversize'] == true,
  );
  return _encodeToolResult(r);
}

String _artifactBaseStem(String path) {
  final source = File(path);
  var stem = p.basenameWithoutExtension(path);
  // m1（2026-11-24 审计）：先剥掉尾部签名后缀再走 _vN 剥离（foo_v2_signed →
  // foo_v2 → foo），否则二次签名会套娃出 foo_v2_signed_signed。剥后缀是
  // 有意的改动：输入本身就是 foo_signed.apk 时基名回到 foo，输出再由
  // _numberedSignedApkPath 编号避开输入自身；_vN 仍只在同目录存在
  // $previous.apk 时才剥（旧守卫不变）。
  if (stem.endsWith('_signed')) {
    stem = stem.substring(0, stem.length - '_signed'.length);
  } else if (stem.endsWith('_成品')) {
    stem = stem.substring(0, stem.length - '_成品'.length);
  }
  final match = RegExp(r'^(.*)_v\d+$', caseSensitive: false).firstMatch(stem);
  final previous = match?.group(1) ?? '';
  return previous.isNotEmpty &&
          File(p.join(source.parent.path, '$previous.apk')).existsSync()
      ? previous
      : stem;
}

// m1（2026-11-24 审计）：默认签名输出名防覆盖——<stem>_signed.apk 已存在
// 时依次试 <stem>_v2_signed.apk、<stem>_v3_signed.apk…，上一版成品的字节
// 不再被静默覆盖（只留 overwrittenSha256 标记）。新名仍以 _signed.apk
// 结尾，故 isSignedApkFileName / isGeneratedArtifactName 口径不变；
// 上一版不在新产物链祖先集合里，一级自动清理也不会删它。
String _numberedSignedApkPath(String workDir, String stem) {
  var candidate = p.join(workDir, signedApkFileName(stem));
  if (!File(candidate).existsSync()) return candidate;
  for (var n = 2; n <= 99; n++) {
    candidate = p.join(workDir, signedApkFileName('${stem}_v$n'));
    if (!File(candidate).existsSync()) return candidate;
  }
  return p.join(workDir, signedApkFileName(stem));
}

Future<String> _handleApkSign(Map<String, dynamic> args) async {
  // 防呆（真机实测教训）：无 apkPath 的 apk_sign 会落到「当前活动产物」——
  // 若那已是签名成品（*_signed.apk，遗留 *_成品.apk 同理），探测性调用会
  // 重复签名出垃圾产物。隐式目标且看起来已签名时，要求显式 apkPath 或
  // confirm=true；正常链路（patch 产物 _dexpatch.apk 等）不受影响。
  final explicitPath = (args['apkPath'] ?? args['path'] ?? '')
      .toString()
      .trim()
      .isNotEmpty;
  if (!explicitPath && (args['confirm'] != true)) {
    final (probed, _) = await _resolveToolchainPath(const {});
    if (probed != null && isSignedApkFileName(p.basename(probed))) {
      return jsonEncode({
        'ok': false,
        'error': 'already_signed_confirm_required',
        'message':
            'With no apkPath passed, the resolved target is already a signed finished artifact: $probed. Signing again would only produce a redundant artifact.'
            'If you really need to re-sign: pass apkPath explicitly, or pass confirm=true for this target.',
        'recoverable': true,
        'resolvedTarget': probed,
      });
    }
  }
  final (path, err) = await _resolveToolchainPath(args);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final workDir = await ApkWorkspaceBindingService.workDir();
  if (workDir == null || workDir.trim().isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'work_dir_required',
      'message':
          'Please set the workdir first; signed artifacts are only written to the workdir.',
    });
  }
  final requestedOutput = (args['outputApk'] ?? '').toString().trim();
  String outputApk;
  if (requestedOutput.isEmpty) {
    // 成品直接落**工作目录根**（用户 2026-10-03：「本来也是在工作目录下的，为什么
    // 现在要搞那么多子目录」）。与中间包同级，list/验签一眼能看到全部产物；
    // 中间产物仍在各工具的临时区，不会混进这里。
    outputApk = _numberedSignedApkPath(workDir, _artifactBaseStem(path));
  } else {
    // T1.1：签名输出路径必须落在统一工作目录内（与输入侧 P0-A 铁律对称）。
    // 绝对路径 guard；相对路径/文件名 join 工作目录。越界一律结构化拒绝，
    // 防远程调用者（MCP）指定任意路径覆盖写。
    final isAbsolute =
        requestedOutput.startsWith('/') || requestedOutput.contains(':');
    if (isAbsolute) {
      final guarded = _guardInsideWorkDir(workDir, requestedOutput);
      if (guarded == null) {
        return jsonEncode({
          'ok': false,
          'error': 'output_path_out_of_scope',
          'message':
              'Output path out of bounds ($requestedOutput): signed artifacts must be written inside the unified workdir ($workDir).'
              'Please use a path or file name inside the workdir instead.',
          'recoverable': true,
        });
      }
      outputApk = guarded;
    } else {
      final joined = _joinInsideWorkDir(workDir, requestedOutput);
      if (joined == null) {
        return jsonEncode({
          'ok': false,
          'error': 'output_path_out_of_scope',
          'message':
              'Output path out of bounds ($requestedOutput): signed artifacts must be written inside the unified workdir ($workDir).'
              'Please use a path or file name inside the workdir instead.',
          'recoverable': true,
        });
      }
      outputApk = joined;
    }
  }
  // M3（2026-11-24 审计）：输出路径不得等于输入 APK 路径。默认输出是
  // <stem>_signed.apk：旧版默认名 <stem>_成品.apk 在输入本身就是旧成品时
  // 与输入同路径、签名会原地覆盖毁掉唯一副本；新版基名保留原后缀，默认
  // 输出不再撞输入（显式 outputApk 等于输入仍拒绝）。与 deleteZipEntries
  // 同一口径（SolabChannel.kt：输出等于源路径即抛错）。
  if (p.normalize(p.absolute(outputApk)) == p.normalize(p.absolute(path))) {
    return jsonEncode({
      'ok': false,
      'error': 'output_equals_input',
      'message':
          'Output path must differ from the input APK path ($path): signing would overwrite the only copy of the input. Pass a different outputApk.',
      'recoverable': true,
      'inputApk': path,
      'outputApk': outputApk,
    });
  }
  await Directory(p.dirname(outputApk)).create(recursive: true);
  // D11（2026-09-21 自检）：覆盖对比必须在**写入前**取旧指纹。旧实现把这次读取
  // 放在 apk_sign 之后，读到的就是刚写好的新文件，于是 overwrittenSha256 与
  // outputSha256 恒等——"被覆盖的旧内容"和"本次产物"同一个哈希，逻辑上不可能，
  // 调用方据此无法判断到底覆盖了什么。
  final existingShaBeforeWrite = await _sha256OfFileOrEmpty(outputApk);
  final r = await ApkToolchainService.apkSign(
    inputApk: path,
    outputApk: outputApk,
    minSdk: (args['minSdk'] as num?)?.toInt(),
  );
  if (!r.ok) return _encodeToolResult(r);
  // P1-8 成品即净：登记签名产物并自动清理同源未签名中间包，
  // 使产物列表与验证记录能读取内置签名产物。
  final data = <String, dynamic>{
    for (final entry in (r.data ?? const <Object?, Object?>{}).entries)
      entry.key.toString(): entry.value,
  };
  final output = data['outputApk']?.toString() ?? '';
  if (output.isNotEmpty) {
    // D19/D20（2026-09-21 独立复验）：这条路径会**静默覆盖**同名成品——复验方
    // 实测 out/成品.apk 被第二次 apk_sign 覆盖、sha256 变化且无任何提示，挂在
    // 旧路径上的修改打点随之查不到（数据丢失）。记录侧已改为"合并打点 + 留档"，
    // 这里再把**磁盘覆盖这件事本身**显式回报：覆盖前的指纹与改名建议。
    final currentSha = await _sha256OfFileOrEmpty(output);
    final overwriteNote = <String, dynamic>{};
    if (existingShaBeforeWrite.isNotEmpty &&
        existingShaBeforeWrite != currentSha) {
      overwriteNote['overwroteExistingOutput'] = true;
      overwriteNote['overwrittenSha256'] = existingShaBeforeWrite;
      overwriteNote['overwriteHint'] =
          'The same-named artifact was overwritten by this signing (the old content sha256 is in overwrittenSha256;'
          'its modification markers have been merged into this artifact\'s pendingChanges). To keep multiple finished versions at once,'
          'rename the previous version or change the outputApk path before signing — identifying artifacts by file name is inevitably ambiguous after an overwrite.';
    }
    final cleaned = await ApkWorkspaceBindingService.recordSignedBuild(
      source: path,
      output: output,
      // 签名成品内容指纹：freshness 校验活动产物、验证对账依赖。
      outputSha256: currentSha,
    );
    // 一级自动清理（改完即清，免确认）：成品落地后删除工作区内全部
    // 生成型中间包（_dexpatch/_structural/_manifest/_assets/_abi/_signed
    // 旧成品等），保留原包、当前成品、分析目录。修改无效时上一版成品
    // 即下一轮基底——这里绝不动基底与当前成品。
    final intermediateCleaned =
        await ApkWorkspaceBindingService.cleanupIntermediateArtifacts(
          outputPath: output,
        );
    final allCleaned = {...cleaned, ...intermediateCleaned}.toList();
    // DEF-01（2026-09-19 全量复测）：判定必须看 allCleaned——过去只看
    // recordSignedBuild 的返回值，于是「清掉了中间包但 cleaned 为空」时删除
    // 发生却不上报，调用方以为产物还在（复测中因此两次回读踩空）。
    if (allCleaned.isNotEmpty) {
      data['autoCleanedPaths'] = allCleaned;
      data['autoCleanNote'] =
          'Intermediate packages and same-source unsigned artifacts were cleaned automatically (the finished artifact is clean)';
      data['autoCleanCount'] = allCleaned.length;
    }
    data.addAll(overwriteNote);
    // M-08（Stage 5 batch 2）：签名方案只报实测，不再硬编码 v1+v2+v3。
    // 原生侧签名后用 ApkVerifier 测产物并回 verifiedUsingV1/V2/V3；
    // 这里的清单与说明都由同一组实测字段派生，测不到就说 unknown。
    // 数据复用路径的 verifiedUsingV1 即 M-09 的证据（v1 是否穿过
    // DataMultiplexing.optimize 存活），由真机产物回答，不在此断言。
    final multiplexed = data['dataMultiplexing'] == true;
    data['signingSchemes'] = measuredSigningSchemes(data);
    data['signingSchemeNote'] = measuredSigningSchemeNote(
      data,
      multiplexed: multiplexed,
    );
    // 签名与安装验证解耦：默认 apk_sign 只回纯签名语义（产物+签名状态），
    // 不再默认携带 ask_user 安装等待点字段（completionBlockedUntilUserAnswer 等）。
    // 仅当调用方显式传安装验证相关参数（install / requestInstallVerification /
    // askVerification 任一为 true）才标记等待点；字段名不变，只是不再默认出现。
    final installVerificationRequested =
        args['install'] == true ||
        args['requestInstallVerification'] == true ||
        args['askVerification'] == true;
    if (installVerificationRequested) {
      _markApkAwaitingVerification(data);
    }
  }
  return jsonEncode(data);
}

Future<String> _handleApkRebuild(Map<String, dynamic> args) async {
  final workDir = await ApkWorkspaceBindingService.workDir();
  if (workDir == null || workDir.trim().isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'work_dir_required',
      'message':
          'Please set the workdir first; rebuilt artifacts are only written to the workdir.',
    });
  }
  final action = (args['action'] ?? 'decode').toString();
  final (path, err) = action == 'build'
      ? await _resolveDecodedApkDirectory(args, workDir)
      : await _resolveToolchainPath(args);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final r = await ApkToolchainService.apkRebuild(
    path: path,
    action: action,
    output: (args['output'] ?? '').toString(),
    type: (args['type'] ?? '').toString(),
    dex: args['dex'] as bool?,
    force: args['force'] as bool?,
    cleanMeta: args['cleanMeta'] as bool?,
    fixTypeNames: args['fixTypeNames'] as bool?,
    allowOversize: args['allowOversize'] as bool?,
    workDir: workDir,
  );
  // m6（2026-11-24 审计）：merge/refactor 在 cleanMeta 默认 true 时清掉
  // META-INF 旧签名——输入是已签名包时，产物悄悄变成未签名包。只读中央
  // 目录探一次输入是否带签名条目，是则在结果里显式警告（cleanMeta=false
  // 时签名保留，不警告；decode/build 不走 cleanMeta，不警告）。
  if (r.ok &&
      (action == 'merge' || action == 'refactor') &&
      (args['cleanMeta'] as bool?) != false &&
      await _apkHasMetaInfSignature(path)) {
    final payload = Map<String, dynamic>.from(_toolResultMap(r));
    payload['inputWasSigned'] = true;
    payload['signedInputWarning'] =
        'The input APK was signed (META-INF signature entries present) and cleanMeta defaults to true,'
        ' so this merged/refactored output is UNSIGNED. Sign it with apk_sign before installing.';
    return jsonEncode(payload);
  }
  return _encodeToolResult(r);
}

Future<(String?, String?)> _resolveDecodedApkDirectory(
  Map<String, dynamic> args,
  String workDir,
) async {
  var raw = (args['path'] ?? '').toString().trim();
  // zone 别名归一（F-33）：/workspace、/chat、/tmp 与沙盒工具族同一套词表。
  raw = ApkWorkspaceBindingService.resolveZoneAlias(raw) ?? raw;
  if (raw.isEmpty) {
    return (
      null,
      'The build path must be a decoded directory inside the workdir.',
    );
  }
  final candidate = raw.startsWith('/') || raw.contains(':')
      ? _guardInsideWorkDir(workDir, raw)
      : _guardInsideWorkDir(workDir, p.join(workDir, raw));
  if (candidate == null) {
    return (
      null,
      'Path out of bounds: the build decoded directory must be inside the workdir.',
    );
  }
  if (!await Directory(candidate).exists()) {
    return (
      null,
      'Decoded directory does not exist: $candidate. Call apk_rebuild(action=decode) first.',
    );
  }
  return (candidate, null);
}

// m3（2026-11-24 审计，文档化例外、不改 Kotlin）：DEX 只读工具
// （dex_search / class_outline / dex_xref / smali_read / string_scan）
// 有意不在原生 checkInputBudget 的 dexFullParseMethods 集合里
// （SolabChannel.kt:1287-1288 只有 patchDexMethods / patchDexStrings /
// jadxDecompile / apkRebuild）。理由：只读路径不做全量解析——底层是懒
// 磁化 DexBackedDexFile（tools/DexIo.kt:39-46,184-187，进程级弱引用实例
// 缓存，上限 8 个，解压缓存总量上限 512MB），单次调用只按需读类/方法/
// 字符串，不把整个 dex 展开进堆。残余风险：单个超大 classes.dex 的懒
// 映射本身仍可能吃内存——这是一次调用的上限问题，不是无防护的敞口；
// 如未来出现超大 dex 导致的 OOM，再把这批读工具也接进预算门。
Future<String> _handleDexSearch(Map<String, dynamic> args) async {
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  List<String>? stringTerms(String key) {
    final value = args[key];
    if (value is! List) return null;
    final terms = value
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    return terms.isEmpty ? null : terms;
  }

  final keyword = (args['keyword'] ?? '').toString().trim();
  // 批量模式：keywords 数组一次搜多词（cap 8），逐词独立执行、独立截断，
  // 单词零命中不炸批——多词探查场景几十次连调压成一次往返
  final rawKeywords = args['keywords'];
  if (rawKeywords is List && rawKeywords.isNotEmpty) {
    final selected = rawKeywords
        .map((k) => k.toString().trim())
        .where((k) => k.isNotEmpty)
        .take(8)
        .toList();
    final results = <Map<String, dynamic>>[];
    var succeeded = 0;
    for (final k in selected) {
      final r = await ApkToolchainService.dexSearch(
        path: path,
        keyword: k,
        className: (args['className'] ?? '').toString().trim(),
        action: (args['action'] ?? 'auto').toString(),
        matchType: (args['matchType'] ?? 'Contains').toString(),
        ignoreCase: args['ignoreCase'] as bool? ?? false,
        packagePrefix: (args['packagePrefix'] ?? '').toString(),
        limit: (args['limit'] as num?)?.toInt(),
      );
      final decoded = _toolResultMap(r);
      final ok = decoded['ok'] == true;
      if (ok) succeeded++;
      results.add(<String, dynamic>{'keyword': k, 'result': decoded});
    }
    return jsonEncode(<String, dynamic>{
      'ok': succeeded > 0,
      'batch': true,
      'requested': rawKeywords.length,
      'executed': selected.length,
      'succeeded': succeeded,
      'results': results,
      if (rawKeywords.length > 8)
        'note':
            'Words beyond the limit of 8 were truncated; retry the rest in batches',
    });
  }
  final numbers = (args['numbers'] as List?)?.whereType<num>().toList(
    growable: false,
  );
  final className = (args['className'] ?? '').toString().trim();
  final methodName = (args['methodName'] ?? '').toString().trim();
  final fieldNames = stringTerms('fieldNames');
  final invokedMethodNames = stringTerms('invokedMethodNames');
  final opNames = stringTerms('opNames');
  if (keyword.isEmpty &&
      (numbers == null || numbers.isEmpty) &&
      className.isEmpty &&
      methodName.isEmpty &&
      fieldNames == null &&
      invokedMethodNames == null &&
      opNames == null) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message':
          'Provide at least one class, method, field, string, number, or instruction clue',
    });
  }
  final r = await ApkToolchainService.dexSearch(
    path: path,
    keyword: keyword,
    numbers: numbers,
    className: className,
    methodName: methodName,
    fieldNames: fieldNames,
    invokedMethodNames: invokedMethodNames,
    opNames: opNames,
    action: (args['action'] ?? 'auto').toString(),
    matchType: (args['matchType'] ?? 'Contains').toString(),
    ignoreCase: args['ignoreCase'] as bool? ?? false,
    packagePrefix: (args['packagePrefix'] ?? '').toString(),
    limit: (args['limit'] as num?)?.toInt(),
  );
  return _encodeToolResult(r);
}

/// string_scan 高信号词（命中风险分级用）：命中值含任一词（大小写不敏感
/// 子串）即 risk=high，排前；其余 risk=normal。
const _stringScanHighSignalWords = <String>[
  'vip',
  'paid',
  'premium',
  'sign',
  'check',
  'license',
  'root',
  'emulator',
  'verify',
  'pro',
];

bool _isHighSignalStringHit(String value) {
  final lower = value.toLowerCase();
  return _stringScanHighSignalWords.any(lower.contains);
}

/// 轻量分级排序：各 category 数组把高信号条目排前（组内保持原序），
/// locations 条目加 risk 字段并同序重排；不改 totalHits 与截断逻辑。
void _rankStringScanRisk(Map<Object?, Object?> data) {
  final categories = data['categories'];
  if (categories is! Map) return;
  var highTotal = 0;
  var valueTotal = 0;
  final highByCategory = <String, int>{};
  categories.forEach((key, values) {
    if (values is! List) return;
    final highs = <String>[];
    final normals = <String>[];
    for (final v in values) {
      valueTotal++;
      final s = v.toString();
      if (_isHighSignalStringHit(s)) {
        highs.add(s);
      } else {
        normals.add(s);
      }
    }
    highByCategory[key.toString()] = highs.length;
    highTotal += highs.length;
    categories[key] = [...highs, ...normals];
  });
  final locations = data['locations'];
  if (locations is Map) {
    locations.forEach((key, entries) {
      if (entries is! List) return;
      final highs = <Map<String, dynamic>>[];
      final normals = <Map<String, dynamic>>[];
      for (final e in entries) {
        if (e is! Map) continue;
        final item = Map<String, dynamic>.from(e);
        final isHigh = _isHighSignalStringHit((item['value'] ?? '').toString());
        item['risk'] = isHigh ? 'high' : 'normal';
        (isHigh ? highs : normals).add(item);
      }
      locations[key] = [...highs, ...normals];
    });
  }
  data['risk'] = {
    'high': highTotal,
    'normal': valueTotal - highTotal,
    'highByCategory': highByCategory,
    'words': _stringScanHighSignalWords,
    'note':
        'risk=high means the hit value contains a high-signal word (case-insensitive substring); each category and locations list already puts high entries first, with total counts and truncation unchanged',
  };
}

Future<String> _handleStringScan(Map<String, dynamic> args) async {
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final r = await ApkToolchainService.stringScan(
    path: path,
    category: (args['category'] ?? 'all').toString(),
    minLen: (args['minLen'] as num?)?.toInt(),
    limit: (args['limit'] as num?)?.toInt(),
    includePrivate: args['includePrivate'] as bool?,
  );
  if (r.ok && r.data != null) {
    _rankStringScanRisk(r.data!);
  }
  return _encodeToolResult(r);
}

Future<String> _handleApkArchive(
  Map<String, dynamic> args, [
  ToolContext? context,
]) async {
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  // 批量读回（2026-09-15 真机 P1）：验收 N 个改点从 N 次工具调用压成 1 次，
  // 每项支持 va（ELF64 PT_LOAD 自动换算，模型不再做地址算术——实测手工
  // 换算 6 次里错 2 次）或裸 offset。
  //
  // D9（2026-09-21 自检）：读取形状必须唯一可预期。此前只有"reads 是 List
  // 且非空"这一条路，调用方补上 action:'read'（文档写着"action is implied
  // read"）就被 schema 判缺 entry，而裸 {path, reads} 却放行；action:'reads'
  // 更会被 enum 拒成"取值不在允许集合内"——同一意图三种形状两种结局。
  // 现在：reads 存在即批量（action 省略/read/reads 均可），显式给了别的
  // 真实 action 就报冲突而不是静默改语义，action:'reads' 给一条明确指路。
  final readsArg = args['reads'];
  final actionArg = (args['action'] ?? '').toString().trim().toLowerCase();
  // 生效动作（D12 出口要按它决定是否统一 processedArtifact 判定）。
  final actionName = actionArg.isEmpty ? 'list' : actionArg;
  if (readsArg is List && readsArg.isNotEmpty) {
    if (actionArg.isNotEmpty && actionArg != 'read' && actionArg != 'reads') {
      return jsonEncode({
        'ok': false,
        'error': 'conflicting_action',
        'message':
            'reads is a batch read (equivalent to several merged action=read calls) and conflicts with action=$actionArg.'
            'Pick one: either drop action and pass only reads, or drop reads and use action=$actionArg.',
        'action': actionArg,
        'reads': readsArg.length,
      });
    }
    return _handleApkArchiveReads(path, readsArg);
  }
  // 注：`action=reads` 走不到这里——`action` 是带 enum 的参数，参数预校验层
  // （ToolArgumentGuard）会在进 handler 之前就按 allowedValues 拒掉它。
  // 故此处不再放"action=reads 不是动作"的分支（曾经是死代码）；改为在 schema
  // 的 action 描述里明确写出"reads 是数组参数、不是 action 取值"，把错误
  // 挡在调用方生成参数之前。
  final entry = (args['entry'] ?? '').toString();
  final va = _parseElfVa(args['va']);
  var offset = (args['offset'] as num?)?.toInt();
  String? vaEcho;
  if (va != null) {
    final mapped = await _elfVaToEntryOffset(path: path, entry: entry, va: va);
    if (mapped == null) {
      return jsonEncode({
        'ok': false,
        'error': 'VA_NOT_MAPPED',
        'message':
            'va=0x${va.toRadixString(16)} does not fall inside any PT_LOAD segment of the entry'
            '(or the entry is not ELF64). Confirm the VA and the entry belong to the same SO.',
        'entry': entry,
      });
    }
    offset = mapped + (offset ?? 0);
    vaEcho = '0x${va.toRadixString(16)}';
  }
  final r = await ApkToolchainService.apkArchive(
    path: path,
    action: (args['action'] ?? 'list').toString(),
    query: (args['query'] ?? '').toString(),
    entry: entry,
    // entryPrefix 同样要逐键带上（2026-09-21 复测 D1：schema 声明了它、
    // 原生 FileOpsTool 也读它，但这里漏传 → list 恒回全量条目，
    // 调用方看到的是"META-INF 也在里面"，误判过滤生效）。
    entryPrefix: (args['entryPrefix'] ?? '').toString(),
    offset: offset,
    limit: (args['limit'] as num?)?.toInt(),
    minLen: (args['minLen'] as num?)?.toInt(),
    // id / withReferences 必须逐键带上：原生侧读不到就回默认值，表现为"参数被忽略"。
    id: (args['id'] ?? '').toString(),
    withReferences: args['withReferences'] as bool?,
  );
  final payload = Map<String, dynamic>.from(
    _toolResultMap(r).cast<String, dynamic>(),
  );
  if (vaEcho != null) payload['va'] = vaEcho;
  // D12（2026-09-21 自检）：processedArtifact 与 get_apk_project_info 的
  // isProcessedArtifact 必须同源。原生侧只按"内置签名 / 签名代理"两条算，
  // 漏了第三条证据——已验证产物台账里的 sha256 命中（用户自有密钥重签后的
  // 成品就是这么漏掉的）。这里统一改由 ApkArtifactIdentityService 出结论，
  // 原生两个原始证据字段保留用于对账。
  if (actionName == 'certificates' &&
      payload.containsKey('processedArtifact')) {
    final nativeVerdict = payload['processedArtifact'] == true;
    try {
      final identity = await ApkArtifactIdentityService.identify(
        path,
        memoryRepository: context?.memoryRepository,
      );
      if (identity.checkFailed == null) {
        payload['processedArtifact'] = identity.isProcessedArtifact;
        payload['processedArtifactSource'] = 'artifact_identity_service';
        payload['processedArtifactEvidence'] = <String, dynamic>{
          'selfSignedByToolchain': identity.selfSignedByToolchain,
          'signatureProxyInjected': identity.signatureProxyInjected,
          'verifiedArtifactCount': identity.verifiedArtifactMatches.length,
          'nativeVerdict': nativeVerdict,
        };
        if (nativeVerdict != identity.isProcessedArtifact) {
          payload['processedArtifactNote'] =
              'The native certificate scan disagrees with the artifact identity verdict (native=$nativeVerdict,'
              'identity=${identity.isProcessedArtifact}): the artifact ledger (a verified record hit by sha256)'
              'is a third kind of evidence, and the identity verdict was used as the authority.';
        }
      } else {
        // 身份检测跑完但自身失败（如 APK 不可读）：不改判定，但**必须标来源**——
        // 否则调用方分不清这个 false 是"判定为原包"还是"没检测成"。
        payload['processedArtifactSource'] = 'native_certificate_scan';
        payload['processedArtifactNote'] =
            'Artifact identity detection did not finish (${identity.checkFailed}); this conclusion comes from the native certificate scan,'
            'which only covers the two evidence kinds "built-in signature / signature proxy" and may miss cases (e.g. a finished artifact re-signed with the user\'s own key).';
      }
    } catch (_) {
      // 身份检测不可用时不改判定，保持原生结论（并如实标注来源）。
      payload['processedArtifactSource'] = 'native_certificate_scan';
    }
  }
  return jsonEncode(payload);
}

/// va 参数解析：0x 前缀 16 进制，纯数字先 10 进制再兜底 16 进制。
int? _parseElfVa(Object? raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toInt();
  final text = raw.toString().trim();
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  if (lower.startsWith('0x')) {
    return int.tryParse(text.substring(2), radix: 16);
  }
  return int.tryParse(text) ?? int.tryParse(text, radix: 16);
}

/// ELF64 VA → APK entry 内文件偏移：读 entry 头部 4KB 解析 program
/// headers，命中 PT_LOAD（vaddr ≤ va < vaddr+filesz）返回 p_offset +
/// (va-vaddr)。非 ELF64 / 解析失败 / 未命中返回 null。zip 存储不影响
/// （映射发生在 entry 内部，与 zip 对齐无关）。
Future<int?> _elfVaToEntryOffset({
  required String path,
  required String entry,
  required int va,
}) async {
  final r = await ApkToolchainService.apkArchive(
    path: path,
    action: 'read',
    entry: entry,
    offset: 0,
    limit: 4096,
  );
  final data = r.data;
  if (!r.ok || data == null) return null;
  final hex = data['hexPreview']?.toString() ?? '';
  if (hex.isEmpty) return null;
  final parts = hex.split(' ');
  final bytes = <int>[];
  for (final part in parts) {
    final v = part.isEmpty ? null : int.tryParse(part, radix: 16);
    if (v == null) return null;
    bytes.add(v);
  }
  if (bytes.length < 64 ||
      bytes[0] != 0x7F ||
      bytes[1] != 0x45 ||
      bytes[2] != 0x4C ||
      bytes[3] != 0x46) {
    return null;
  }
  if (bytes[4] != 2) return null; // 仅 ELF64（arm64 场景）
  int u16(int o) => bytes[o] | (bytes[o + 1] << 8);
  int u32(int o) =>
      bytes[o] |
      (bytes[o + 1] << 8) |
      (bytes[o + 2] << 16) |
      (bytes[o + 3] << 24);
  int u64(int o) => u32(o) | (u32(o + 4) << 32);
  final phoff = u64(0x20);
  final phentsize = u16(0x36);
  final phnum = u16(0x38);
  if (phentsize < 56 || phnum == 0 || phnum > 128) return null;
  for (var i = 0; i < phnum; i++) {
    final base = phoff + i * phentsize;
    if (base < 0 || base + 56 > bytes.length) break;
    if (u32(base) != 1) continue; // PT_LOAD
    final pOffset = u64(base + 8);
    final pVaddr = u64(base + 16);
    final pFilesz = u64(base + 32);
    if (va >= pVaddr && va < pVaddr + pFilesz) {
      return pOffset + (va - pVaddr);
    }
  }
  return null;
}

/// apk_archive 批量读回：reads=[{entry, va|offset, limit}]（≤8，顺序执行）。
/// 无 limit 时默认 64 字节验收窗口，防止 8 × 大窗口撑爆结果上限。
Future<String> _handleApkArchiveReads(String path, List readsArg) async {
  if (readsArg.length > 8) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message': 'Batch reads are limited to 8 items.',
    });
  }
  final results = <Map<String, dynamic>>[];
  var failed = 0;
  for (var i = 0; i < readsArg.length; i++) {
    final item = readsArg[i];
    if (item is! Map) {
      results.add({
        'index': i,
        'ok': false,
        'error': 'invalid_args',
        'message': 'reads[$i] must be an {entry, va|offset, limit} object.',
      });
      failed++;
      continue;
    }
    final entry = (item['entry'] ?? '').toString();
    final va = _parseElfVa(item['va']);
    var offset = (item['offset'] as num?)?.toInt();
    if (va != null) {
      final mapped = await _elfVaToEntryOffset(
        path: path,
        entry: entry,
        va: va,
      );
      if (mapped == null) {
        results.add({
          'index': i,
          'ok': false,
          'error': 'VA_NOT_MAPPED',
          'entry': entry,
          'va': '0x${va.toRadixString(16)}',
          'message':
              'va does not fall inside any PT_LOAD segment of the entry (or it is not ELF64).',
        });
        failed++;
        continue;
      }
      offset = mapped + (offset ?? 0);
    }
    final r = await ApkToolchainService.apkArchive(
      path: path,
      action: 'read',
      entry: entry,
      offset: offset,
      limit: (item['limit'] as num?)?.toInt() ?? 64,
    );
    final payload = Map<String, dynamic>.from(
      _toolResultMap(r).cast<String, dynamic>(),
    );
    if (va != null) payload['va'] = '0x${va.toRadixString(16)}';
    results.add({'index': i, ...payload});
    if (!r.ok) failed++;
  }
  return jsonEncode({
    'ok': failed == 0,
    'tool': 'apk_archive',
    'action': 'read',
    'batch': true,
    'reads': results,
    'succeeded': results.length - failed,
    'failed': failed,
  });
}

Future<String> _handleApkExportReport(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final report = await ApkWorkspaceService.readReport(
    conversationId: context.conversationId,
  );
  if (report == null) {
    return jsonEncode({
      'ok': false,
      'error': 'report_not_ready',
      'message':
          'There is no APK analysis report to export right now; finish an analysis first.',
    });
  }
  final freshness = await ApkWorkspaceService.reportFreshnessOf(report);
  if (freshness['status'] == 'stale') {
    return jsonEncode({
      'ok': false,
      'error': 'stale_report',
      'message': 'The current report is stale; re-analyze before exporting.',
    });
  }
  final workDir = await ApkWorkspaceBindingService.workDir();
  if (workDir == null || workDir.isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'work_dir_required',
      'message':
          'Please set the workdir first; the report will be saved there.',
    });
  }
  final requested = (args['fileName'] ?? '').toString().trim();
  if (requested.isNotEmpty &&
      (p.basename(requested) != requested || !requested.endsWith('.json'))) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_file_name',
      'message': 'fileName must be a .json file name inside the workdir.',
    });
  }
  final stem = p.basenameWithoutExtension(
    (report['fileName'] ?? 'apk').toString(),
  );
  final name = requested.isEmpty
      ? '${stem}_analysis_${DateTime.now().millisecondsSinceEpoch}.json'
      : requested;
  final output = File(p.join(workDir, name));
  await output.writeAsString(jsonEncode(report));
  await ApkWorkspaceBindingService.recordFileArtifact(
    path: output.path,
    operation: 'apk_report_export',
    source: (report['sourceApk'] as Map?)?['path']?.toString(),
    metadata: {'analysisVersion': report['analysisVersion']},
  );
  return jsonEncode({
    'ok': true,
    'outputPath': output.path,
    'bytes': await output.length(),
    'message':
        'The current APK analysis report has been exported (auto-named {APK name}_analysis_{timestamp}; no manual management needed).',
    'cleanupHint':
        'The export is a temporary deliverable: it has been registered as a file artifact (apk_report_export);'
        'once you are done with it, clean it up with file(action=delete) so test JSON files do not pile up in the workdir.',
  });
}

Future<String> _handleDexXref(
  Map<String, dynamic> args,
  ChatService? chatService,
) async {
  final (path, pathError) = await _resolveLocalApkPath(args, chatService);
  if (pathError != null) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_apk_path',
      'message': pathError,
    });
  }
  if (path == null || path.isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message':
          'A local APK is needed to query the call graph. Analyze the target with analyze_apk_workspace first, or pass path to specify an APK.',
    });
  }
  var target = (args['target'] ?? args['locator'] ?? '').toString().trim();
  // 兼容旧 dex_method: 前缀定位符——引擎直接消费 qualifiedId（R4 同源格式）
  final prefixIdx = target.indexOf('dex_method:');
  if (prefixIdx != -1) {
    target = target.substring(prefixIdx + 'dex_method:'.length).trim();
  }
  if (target.isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message': 'Missing target(qualifiedId)',
    });
  }
  if (target.startsWith('dex_field:')) {
    target = target.substring('dex_field:'.length).trim();
    final fieldResult = await ApkToolchainService.fieldXref(
      path: path,
      fieldTarget: target,
      offset: (args['offset'] as num?)?.toInt(),
      limit: (args['limit'] as num?)?.toInt(),
    );
    if (!fieldResult.ok) {
      return jsonEncode({
        'ok': false,
        'error': fieldResult.error ?? 'field_xref_failed',
        'message': fieldResult.message ?? 'Field-reference query failed',
        'recoverable': true,
      });
    }
    final data = <String, dynamic>{
      for (final entry
          in (fieldResult.data ?? const <Object?, Object?>{}).entries)
        entry.key.toString(): entry.value,
      'sourceApk': path,
      'note':
          'Field references cover iget / iput / sget / sput; each method can be passed directly to smali_read.',
    };
    return jsonEncode(data);
  }
  final classPrefix = (args['classPrefix'] ?? args['callerPrefix'] ?? '')
      .toString()
      .trim();
  final r = await ApkToolchainService.dexXref(
    path: path,
    target: target,
    direction: (args['direction'] ?? 'to').toString(),
    classPrefix: classPrefix,
    offset: (args['offset'] as num?)?.toInt() ?? 0,
    limit: (args['limit'] as num?)?.toInt(),
    callSiteOffset: (args['callSiteOffset'] as num?)?.toInt() ?? 0,
    callSiteLimit: (args['callSiteLimit'] as num?)?.toInt(),
  );
  if (!r.ok) {
    return jsonEncode({
      'ok': false,
      'error': r.error ?? 'xref_failed',
      'message': r.message ?? 'Call-graph query failed',
      'recoverable': true,
    });
  }
  final data = <String, dynamic>{
    for (final entry in (r.data ?? const <Object?, Object?>{}).entries)
      entry.key.toString(): entry.value,
  };
  data['sourceApk'] = path;
  data['note'] =
      'Aggregated across all dex files; each qualifiedId can be passed directly to smali_read.'
      'directCallers = exact call sites; dispatchCandidates = invoke-virtual dispatch candidates'
      '(actual execution may dispatch through a subclass; confirm with class_outline)';
  return jsonEncode(data);
}

Future<String> _handleClassOutline(Map<String, dynamic> args) async {
  final runtime = (args['runtime'] ?? 'dex').toString().toLowerCase();
  final className = (args['className'] ?? '').toString().trim();
  if (className.isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message': 'Missing className',
    });
  }
  if (runtime == 'dart') {
    final jobId = (args['jobId'] ?? '').toString().trim();
    if (jobId.isEmpty) {
      return jsonEncode({
        'ok': false,
        'error': 'blutter_job_required',
        'message':
            'A Dart class query needs the current APK\'s Blutter jobId. Analyze first, then pass its jobId.',
      });
    }
    // U1：与 _handleSoAnalyze 同款工作目录同步——此前这条路径不做同步，
    // 引擎 workDir 仍指向上一个 scope 的根时，会解析到那个 scope 的
    // Blutter job（jobId 已知即可跨 scope 读结果）。同步后 Kotlin 侧
    // 另按 ownerWorkspaceId 校验 job 归属（见 ApkToolchainService.soAnalyze）。
    final dir = await _syncSoEngineWorkDir();
    final r = await ApkToolchainService.soAnalyze({
      'action': 'blutter',
      'blutterAction': 'search',
      'jobId': jobId,
      'query': className,
      'scope': 'asm',
      'includePath': className,
      'limit': (args['limit'] as num?)?.toInt() ?? 50,
      if (dir != null && dir.isNotEmpty) 'blutterWorkDir': dir,
    });
    return _encodeToolResult(r);
  }
  if (runtime != 'dex') {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_runtime',
      'message': 'runtime only supports dex or dart.',
    });
  }
  if (!className.contains(RegExp(r'[./;$]')) && className.length <= 2) {
    return jsonEncode({
      'ok': false,
      'error': 'ambiguous_short_class',
      'message':
          'A two-character short class name cannot tell DEX obfuscated classes from Dart classes, so a full DEX scan is refused to avoid returning system-class noise. For Dart, pass runtime:"dart" and the current Blutter jobId; for DEX, pass the full class name.',
    });
  }
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final r = await ApkToolchainService.classOutline(
    path: path,
    className: className,
    offset: (args['offset'] as num?)?.toInt() ?? 0,
    limit: (args['limit'] as num?)?.toInt(),
    // 字段独立游标：逐键转发漏了它，字段尾部就永远读不到（2026-09-21 复验）。
    fieldsOffset: (args['fieldsOffset'] as num?)?.toInt(),
  );
  return _encodeToolResult(r);
}

// ===== M3/M5: SO 引擎 + root 工具处理 =====

/// U1 (2026-12-04)：把 APK 工作目录（= 当前 scope 的根）同步给 SO 引擎，
/// 并返回同步后的目录。引擎的 workDir 是进程级单一可变变量——不同 scope
/// 先后调用时，旧值会把后一个调用的 Blutter job 解析到前一个 scope 的根
/// 下；每次 so_analyze / class_outline(dart) 调用前都必须先同步。
/// 返回 null 表示未设置工作目录。
Future<String?> _syncSoEngineWorkDir() async {
  final dir = await ApkWorkspaceBindingService.workDir();
  if (dir != null &&
      dir.isNotEmpty &&
      LocalToolsService._lastSyncedSoWorkDir != dir) {
    try {
      final sync = await ApkToolchainService.soAnalyze(<String, Object?>{
        'action': 'set_work_dir',
        'path': dir,
      });
      if (sync.ok) LocalToolsService._lastSyncedSoWorkDir = dir;
    } catch (_) {
      // 同步失败不阻塞主调用（引擎可能未就绪）
    }
  }
  return dir;
}

Future<String> _handleSoAnalyze(Map<String, dynamic> args) async {
  // B4：blutterAction 是 blutter 专属参数；外部 agent 按压缩 schema 自行
  // 填参时常漏传 action，双端静默默认 'open' 会把调用顶替成工作区打开
  // （有 path 返回 open 载荷，无 path 报 Missing SO path）。此处显式归位。
  var requestedAction = (args['action'] ?? '').toString().trim();
  if (requestedAction.isEmpty) {
    requestedAction = (args['blutterAction'] ?? '').toString().trim().isNotEmpty
        ? 'blutter'
        : 'open';
    args['action'] = requestedAction;
  }
  const actionAliases = <String, String>{
    'xrefs': 'rz_xrefs',
    'functions': 'rz_functions',
    'decompile': 'rz_decompile',
  };
  final action = actionAliases[requestedAction] ?? requestedAction;
  if (action != requestedAction) args['action'] = action;
  // D18/D19（2026-09-21 自检）：退役动作与"域"在**执行前**就拦下并给出唯一
  // 替代路径。此前它们要么进 catalog 被反复尝试直到失败（capabilities 8/8、
  // emulate 7/7、lief_* 4/4、open_url 6/6），要么只回一句笼统的
  // Unknown action（read/edit/workspace/xref 这些域或旧别名）。
  final retired = kSoAnalyzeRetiredActions[action];
  // 2026-10-04 复查「新发现」：过去 allowDeprecatedAction=true 会**放行**这里，
  // 与 schema 的「cannot bypass」自相矛盾；且 Kotlin 分发层现在无条件早退
  // （F-43），放行也只会在下层再撞一次。这里改为**无条件拒绝**，措辞与行为
  // 统一：退役动作在任何入口都不可执行，唯一出路是 instead 的替代路径。
  if (retired != null) {
    return jsonEncode({
      'ok': false,
      'error': 'known_broken_action',
      // F-39（2026-10-04）：与 class_outline（D 形）对齐——顶层补 code 与
      // recoverable，读过任一字段名的消费方都能拿到机器可读信号。
      'code': 'known_broken_action',
      'recoverable': false,
      'retrySameArguments': false,
      'action': action,
      'status': 'retired',
      'message':
          'so_analyze action=$action is known to be unavailable, and retrying will not make it better: ${retired['reason']}',
      'instead': retired['instead'],
      'suggestion':
          'Use the action in instead directly; do not resend as-is and do not retry with different arguments.'
          'The retired action has been removed from the accepted surface (rejected by both the Dart and native dispatch layers); there is no allow switch.',
    });
  }
  final domain = kSoAnalyzeDomains[action];
  if (domain != null) {
    return jsonEncode({
      'ok': false,
      'error': 'domain_not_action',
      'code': 'domain_not_action',
      'recoverable': false,
      'retrySameArguments': false,
      'action': action,
      'status': 'domain',
      'message':
          'so_analyze action=$action is a "domain" (a namespace for a group of sub-actions), not a directly callable action: ${domain['note'] ?? 'Pick one concrete action from subActions.'}',
      'subActions': domain['subActions'],
      'suggestion':
          'Pick one concrete action from subActions and resend; do not resend as-is.',
    });
  }
  final renamed = kSoAnalyzeActionRenames[action];
  if (renamed != null && renamed != action) {
    return jsonEncode({
      'ok': false,
      'error': 'renamed_action',
      'code': 'renamed_action',
      'recoverable': false,
      'retrySameArguments': false,
      'action': action,
      'status': 'renamed',
      'message':
          'so_analyze action=$action is a legacy alias; the current equivalent spelling is: $renamed',
      'instead': renamed,
      'suggestion': 'Resend using the instead spelling.',
    });
  }
  final detachedBlutterAnalyzeWait =
      action == 'blutter' &&
      args['blutterAction'] == 'analyze' &&
      args['wait'] == true;
  if (detachedBlutterAnalyzeWait) args['wait'] = false;
  // 路径路由修复：open/analyze_apk/blutter 的 path 支持相对路径（相对工作
  // 目录）与文件名（工作区文件），与 APK 工具链的路径语义对齐；
  // P0-A 铁律：绝对路径必须位于统一工作目录内（apk:xxx 内部格式除外）。
  const autoOpenFromPathActions = {
    'read_elf',
    'read_stats',
    'disasm',
    'hexdump',
    'strings',
    'search',
    'list',
    'overview',
    'analysis_report',
    'rz_analyze',
    'rz_functions',
    'rz_xrefs',
    'rz_decompile',
    'rz_crypto',
    'rz_cfg',
    'rz_esil',
    'rz_search_bytes',
    'rz_command',
  };
  final pathRoutedActions = {
    'open',
    'analyze_apk',
    'blutter',
    ...autoOpenFromPathActions,
  };
  if (pathRoutedActions.contains(action) && args['path'] != null) {
    final raw = args['path'].toString().trim();
    if (raw.isNotEmpty && !raw.startsWith('apk:')) {
      final dir = await ApkWorkspaceBindingService.workDir();
      if (dir == null || dir.isEmpty) {
        return jsonEncode(const {
          'ok': false,
          'error': 'workspace_not_set',
          'message':
              'Workdir is not set: please set the unified workdir on the APK workbench first',
        });
      }
      if (raw.startsWith('/') || raw.contains(':')) {
        final guarded = _guardInsideWorkDir(dir, raw);
        if (guarded == null) {
          return jsonEncode(_pathOutsideWorkspace(raw, dir));
        }
        args['path'] = guarded;
      } else {
        final joined = _joinInsideWorkDir(dir, raw);
        if (joined == null) {
          return jsonEncode(_pathOutsideWorkspace(raw, dir));
        }
        args['path'] = joined;
      }
    }
  }
  // 引擎写根永远等于绑定工作目录：模型不能把 build/audit/open_url 的落地
  // 目录改到工作目录之外（旧实现只拦绝对路径，且改完不会被自动同步拉回）。
  if (action == 'set_work_dir') {
    final bound = await ApkWorkspaceBindingService.workDir();
    if (bound == null || bound.isEmpty) {
      return jsonEncode(const {
        'ok': false,
        'error': 'workspace_not_set',
        'message':
            'Workdir is not set: please set the unified workdir on the APK workbench first',
      });
    }
    args['path'] = bound;
  }
  // 统一工作路径：每个 action 前把 APK 工作目录同步给 SO 引擎，
  // 保证工作目录内的 .so/.apk 可被 so_analyze 识别（免 SAF，path 模式）。
  // native setWorkDirectoryPath 同路径幂等短路，无额外开销；
  // 不只 open/analyze_apk — list_sources/suggest 等也依赖工作目录。
  // U1：Blutter 调用额外把本次解析出的根随参数下发（blutterWorkDir），
  // Kotlin 侧据此绑定产物根，而不是用进程级可变的引擎 workDir。
  final syncedDir = await _syncSoEngineWorkDir();
  if (action == 'blutter' && syncedDir != null && syncedDir.isNotEmpty) {
    args['blutterWorkDir'] = syncedDir;
  }
  if (autoOpenFromPathActions.contains(action) &&
      (args['workspaceId']?.toString().trim().isEmpty ?? true) &&
      (args['path']?.toString().trim().isNotEmpty ?? false)) {
    final opened = await ApkToolchainService.soAnalyze(<String, Object?>{
      'action': 'open',
      'path': args['path']?.toString(),
      'temporary': true,
    });
    final workspaceId = opened.data?['workspaceId']?.toString() ?? '';
    if (!opened.ok || workspaceId.isEmpty) {
      final data = opened.data ?? <String, Object?>{};
      // m-41: native error is a structured {code, message, ...} map;
      // every sibling handler returns `error` as a string code. Flatten
      // to the code (unchanged) and keep the full object as detail.
      final rawError = data['error'];
      final errorCode = rawError is Map
          ? (rawError['code']?.toString() ?? 'workspace_open_failed')
          : (rawError?.toString() ?? 'workspace_open_failed');
      return jsonEncode({
        ...data,
        'ok': false,
        'error': errorCode,
        if (rawError is Map) 'errorDetail': rawError,
        'message':
            data['message'] ??
            (rawError is Map ? rawError['message'] : null) ??
            'Cannot open the analysis workspace from path',
      });
    }
    args['workspaceId'] = workspaceId;
  }
  const editActions = {'edit_hex', 'edit_asm', 'edit_symbol'};
  final previewRequested = args['dryRun'] == true;
  final applyAfterPreview = _applyRequested(args);
  final aotRawConstantRisk =
      editActions.contains(action) &&
      args['overrideAotObjectSafety'] != true &&
      await _hasUnsafeDartAotRawConstant(args, action);
  if (aotRawConstantRisk && !previewRequested) {
    return jsonEncode({
      'ok': false,
      'error': 'UNSAFE_DART_AOT_RAW_CONSTANT',
      'message':
          'Detected a hand-written MOV immediate in Flutter / Dart AOT. Object fields cannot be written as plain integers; use force_return_constant, a branch modification with a proven direction, or first complete the real field-read and object-encoding evidence.',
    });
  }
  // A1：模型不得自带 owner 键——soAnalyze() 会以 scope 解析值覆盖，
  // 但分发层先剥离，避免伪造值继续向下传递。
  final forwardedArgs = Map<String, Object?>.from(args)
    ..remove('ownerWorkspaceId')
    ..remove('ownerIsolated');
  var r = await ApkToolchainService.soAnalyze(forwardedArgs);
  if (editActions.contains(action) && previewRequested && r.ok) {
    final preview = <String, Object?>{
      for (final entry in (r.data ?? const <String, Object?>{}).entries)
        entry.key.toString(): entry.value,
    };
    final targetVersion = preview['targetVersion']?.toString() ?? '';
    final previewCount = (preview['previewCount'] as num?)?.toInt() ?? 0;
    final applyArgs = <String, Object?>{
      ...Map<String, Object?>.from(args),
      'dryRun': false,
      'targetVersion': targetVersion,
    }..remove('applyAfterPreview');
    if (!aotRawConstantRisk &&
        applyAfterPreview &&
        targetVersion.isNotEmpty &&
        previewCount > 0) {
      final applied = await ApkToolchainService.soAnalyze(applyArgs);
      final appliedData = <String, Object?>{
        for (final entry in (applied.data ?? const <String, Object?>{}).entries)
          entry.key.toString(): entry.value,
        'ok': applied.ok,
        'preview': preview,
        'appliedAfterPreview': applied.ok,
        if (!applied.ok) 'applyArguments': applyArgs,
        if (!applied.ok && applied.error != null) 'error': applied.error,
        if (!applied.ok && applied.message != null) 'message': applied.message,
      };
      return jsonEncode(appliedData);
    }
    if (!aotRawConstantRisk) preview['applyArguments'] = applyArgs;
    if (aotRawConstantRisk) {
      preview['warning'] = {
        'type': 'unsafe_dart_aot_raw_constant',
        'message':
            'This preview writes a Dart AOT object field as a native immediate, which may crash login or object reads.',
      };
      preview['autoApplyBlocked'] = true;
      preview['nextStep'] =
          'Go back to the field reader or the business-condition branch to verify. Use force_return_constant for constant returns; object-construction / JSON-parsing functions are only field-source evidence, not patch targets.';
    } else if (applyAfterPreview) {
      preview['autoApplyBlocked'] = true;
      preview['nextStep'] =
          'The preview has no writable bytes or is missing targetVersion, so nothing ran. Fix the locating or edit arguments; do not repeat the same dryRun.';
    }
    r = ApkStructuralResult(ok: r.ok, data: preview);
  }
  // Blutter wait=true 在终态、阶段变化或新心跳时立即返回，避免一次工具调用
  // 阻塞 90 秒而用户看不到任何反馈。Agent 可把本次进度告诉用户后继续续等。
  if (action == 'blutter' && args['wait'] == true) {
    r = await _waitBlutterJob(args, r);
  }
  final data = r.data ?? {'ok': r.ok, 'error': r.error, 'message': r.message};
  if (detachedBlutterAnalyzeWait &&
      r.ok &&
      data['status']?.toString() == 'running') {
    data['waitDetached'] = true;
    data['hint'] =
        'Analysis is already running in the background. Report the jobId and current stage to the user right away,\n'
        'then call status(wait=true) with the same jobId; do not wait silently inside a single analyze call.';
  }
  // T1: 记录最近一次 build 成功产物路径，so_patch_into_apk 缺省自动感知。
  if (data['ok'] == true) {
    if (action == 'build') {
      final out = data['outputPath']?.toString() ?? '';
      if (out.isNotEmpty) {
        final activeApk = await ApkWorkspaceBindingService.activeApkPath();
        ToolSessionState.lastBuiltSoPath = out;
        ToolSessionState.lastBuiltSoApkPath = activeApk;
        ToolSessionState.lastBuiltSoEntry = data['sourceEntry']?.toString();
        await ApkWorkspaceBindingService.recordFileArtifact(
          path: out,
          operation: 'so_build',
          source: activeApk,
          metadata: {
            if (data['sourceEntry'] != null) 'sourceEntry': data['sourceEntry'],
          },
        );
      }
    } else if (action == 'build_many') {
      final outputs = data['outputs'];
      if (outputs is List && outputs.isNotEmpty) {
        final last = outputs.last;
        if (last is Map) {
          final out = last['outputPath']?.toString() ?? '';
          if (out.isNotEmpty) {
            final activeApk = await ApkWorkspaceBindingService.activeApkPath();
            ToolSessionState.lastBuiltSoPath = out;
            ToolSessionState.lastBuiltSoApkPath = activeApk;
            ToolSessionState.lastBuiltSoEntry = last['sourceEntry']?.toString();
            await ApkWorkspaceBindingService.recordFileArtifact(
              path: out,
              operation: 'so_build',
              source: activeApk,
              metadata: {
                if (last['sourceEntry'] != null)
                  'sourceEntry': last['sourceEntry'],
              },
            );
          }
        }
      }
    }
  }
  // m2（2026-11-24 审计）：Rizin 缺失时原生回 .byte 伪反汇编并标
  // disasmBackend:"pseudo-fallback"，但 instructionCount 照数 .byte 行——
  // .byte 行会被误读成真指令（Kotlin 侧改不了，见 EngineRuntimeRead.kt:285）。
  // 这里把计数清零并加显式警告；只有命中伪回退的 disasm 结果才改动。
  if (data['disasmBackend']?.toString() == 'pseudo-fallback') {
    data['instructionCount'] = 0;
    data['warning'] =
        'Disassembly fell back to .byte pseudo-instructions because Rizin is unavailable (disasmBackend=pseudo-fallback):'
        ' the text window is raw bytes, not real instructions — instructionCount is 0, do not count or reason about .byte lines as instructions.';
  }
  // 成功打开的 SO 工作区无需审批；修改类 action 走 dryRun/confirm 链由提示词约束
  return jsonEncode(data);
}

Future<bool> _hasUnsafeDartAotRawConstant(
  Map<String, dynamic> args,
  String action,
) async {
  if (action != 'edit_hex' && action != 'edit_asm') return false;
  final report = await _readPatchMemoryReport();
  final path = (args['path'] ?? '').toString().replaceAll('\\', '/');
  final isAot =
      (report != null && ApkPatchMemoryService.reportLooksFlutter(report)) ||
      p.basename(path).toLowerCase() == 'libapp.so';
  if (!isAot) return false;

  final edits = <Map<String, dynamic>>[];
  final rawEdits = args['edits'];
  if (rawEdits is List) {
    for (final edit in rawEdits) {
      if (edit is Map) edits.add(Map<String, dynamic>.from(edit));
    }
  }
  if (edits.isEmpty) edits.add(args);
  if (action == 'edit_asm') {
    final rawMov = RegExp(
      r'\bmov[zk]?\s+[wx][0-9]+\s*,\s*#',
      caseSensitive: false,
    );
    return edits.any((edit) {
      final mode = (edit['mode'] ?? '').toString();
      if (const {
        'force_return_constant',
        'return_constant',
        'constant_return',
      }.contains(mode)) {
        return false;
      }
      final asm =
          (edit['writeAsm'] ??
                  edit['newAsm'] ??
                  edit['asm'] ??
                  edit['assembly'] ??
                  '')
              .toString();
      return rawMov.hasMatch(asm);
    });
  }
  return edits.any((edit) {
    final raw =
        (edit['newHex'] ??
                edit['hex'] ??
                edit['bytes'] ??
                edit['data'] ??
                edit['rawHex'] ??
                args['patchHex'] ??
                '')
            .toString();
    final cleaned = raw.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (cleaned.isEmpty || cleaned.length.isOdd) return false;
    final bytes = <int>[
      for (var i = 0; i < cleaned.length; i += 2)
        int.parse(cleaned.substring(i, i + 2), radix: 16),
    ];
    for (var i = 0; i + 3 < bytes.length; i += 4) {
      final word =
          bytes[i] |
          (bytes[i + 1] << 8) |
          (bytes[i + 2] << 16) |
          (bytes[i + 3] << 24);
      if ((word & 0x7f800000) == 0x52800000) return true;
    }
    return false;
  });
}

/// Blutter job 等待。每 2s 轮询；终态、阶段变化或新心跳任一发生就返回，
/// 让调用方能持续展示真实阶段和产物增长，不在单次 MCP 调用里静默等待。
Future<ApkStructuralResult> _waitBlutterJob(
  Map<String, dynamic> args,
  ApkStructuralResult initial,
) async {
  const terminal = {'succeeded', 'failed', 'cancelled', 'interrupted'};
  final timeoutMsRequested = (args['timeoutMs'] as num?)?.toInt();
  final timeoutMs = (timeoutMsRequested ?? 90000).clamp(5000, 90000);
  // 报告 2-23 同族：等待上限被钳到 [5000,90000] 却不回显。
  final timeoutEcho = ToolArgEcho.effective(
    'timeoutMs',
    timeoutMsRequested,
    timeoutMs,
  );
  final deadline = DateTime.now().add(Duration(milliseconds: timeoutMs));

  Map<String, Object?> dataOf(ApkStructuralResult r) =>
      r.data?.map((k, v) => MapEntry(k.toString(), v)) ?? const {};

  var data = dataOf(initial);
  var jobId = data['jobId']?.toString() ?? '';
  var current = initial;
  var fingerprint =
      '${data['updatedAt']}|${data['stage']}|${data['outputBytes']}|${data['outputFiles']}';
  while (jobId.isNotEmpty &&
      !terminal.contains(data['status']?.toString() ?? '') &&
      DateTime.now().isBefore(deadline)) {
    await Future.delayed(const Duration(seconds: 2));
    current = await ApkToolchainService.soAnalyze(<String, Object?>{
      'action': 'blutter',
      'blutterAction': 'status',
      'jobId': jobId,
    });
    data = dataOf(current);
    final nextFingerprint =
        '${data['updatedAt']}|${data['stage']}|${data['outputBytes']}|${data['outputFiles']}';
    if (!terminal.contains(data['status']?.toString() ?? '') &&
        nextFingerprint != fingerprint) {
      data['inProgress'] = true;
      data['hint'] =
          'Blutter is running: ${data['stageLabel'] ?? data['stage']}, '
          'elapsed ${data['elapsedMillis'] ?? 0}ms, '
          'produced ${data['outputFiles'] ?? 0} files. You may report this to the user and keep waiting with the same jobId.';
      return ApkStructuralResult(ok: current.ok, data: data);
    }
    fingerprint = nextFingerprint;
  }
  if (jobId.isNotEmpty &&
      !terminal.contains(data['status']?.toString() ?? '')) {
    final stage = data['stage']?.toString() ?? data['status']?.toString() ?? '';
    data['waitTimeout'] = true;
    // 报告 2-23 同族：等待上限被钳过就如实说。
    data.addAll(timeoutEcho);
    data['hint'] =
        'Blutter is still running (stage=$stage); call so_analyze(action=blutter, '
        'blutterAction=status, jobId=$jobId, wait=true) again to keep waiting'
        '${data['timeoutMsClamped'] == true ? '（本次等待上限已被钳到 ${data['timeoutMs']}ms）' : ''}';
    current = ApkStructuralResult(ok: current.ok, data: data);
  }
  return current;
}

String? _guardInsideWorkDir(String workDir, String path) {
  String norm(String s) =>
      s.startsWith('/sdcard/') ? '/storage/emulated/0/${s.substring(8)}' : s;
  final d = norm(workDir);
  final v = norm(path);
  // A5: judge containment canonically — a symlink inside the workdir that
  // points outside must not pass on its lexical path alone.
  final cd = IsolatedWorkspaceGate.canonicalizeForContainment(d);
  final cv = IsolatedWorkspaceGate.canonicalizeForContainment(v);
  if (cv == cd || p.isWithin(cd, cv)) return v;
  return null;
}

/// join(workDir, raw) 之后套用与绝对路径同一套越界判定。
///
/// 旧实现对相对路径直接 `p.join(dir, raw)`，`../` 段不会被拦——`../../../
/// sdcard/Download/x.apk` 因而能落到工作目录之外（读、写、签名产物都受过影响）。
/// 越界返回 null。
String? _joinInsideWorkDir(String workDir, String raw) {
  if (raw.isEmpty) return null;
  final joined = p.normalize(p.join(workDir, raw));
  return _guardInsideWorkDir(workDir, joined);
}

/// 越界/未设置错误信封（file_* 与 apk/so 工具链共用同一套错误码）。
Map<String, dynamic> _pathOutsideWorkspace(String path, String workDir) => {
  'ok': false,
  'error': 'PATH_OUTSIDE_WORKSPACE',
  'message':
      'Path out of bounds ($path): all reads/writes must stay inside the unified workdir ($workDir).'
      'For an external file, first copy it into the workdir with file(action=copy), then use the path inside the workdir.',
};

/// 统一路径：相对路径/文件名 join 工作目录；绝对路径仅允许工作目录内
/// 子路径（P0-A 铁律）。返回 (path, error)，二者互斥。
/// 同路径判定（大小写/分隔符不敏感）：闸门不能因为 `/a/b.apk` 与 `\\a\\b.apk`
/// 的写法差异而漏判。
bool _sameFilePath(String a, String b) {
  String norm(String v) => v
      .replaceAll('\\', '/')
      .replaceAll(RegExp(r'/+'), '/')
      .trim()
      .toLowerCase();
  return norm(a) == norm(b);
}

/// 原始 APK 只读闸门（用户实测报告 2-6）。
///
/// 工作目录策略声明「原始 APK 永不被修改」，但文件读写通道过去**没有任何对应闸门**
/// （报告只做到 dryRun 预览探测，没敢真写）。这里在真正落盘的三个动作
/// （write / replace / delete）前统一拦一次：目标等于**当前绑定 APK**或**报告
/// 对应的源 APK**时，返回结构化拒绝并给出可行替代路径。
Future<Map<String, dynamic>?> _originalApkWriteGuard(
  String action,
  String path,
) async {
  try {
    final candidates = <String>[];
    final bound = await ApkWorkspaceBindingService.activeApkPath();
    if (bound != null && bound.trim().isNotEmpty) candidates.add(bound);
    final report = await ApkWorkspaceService.readReport();
    final source = report?['sourceApk'];
    final sourcePath = source is Map ? source['path']?.toString() : null;
    if (sourcePath != null && sourcePath.trim().isNotEmpty) {
      candidates.add(sourcePath);
    }
    // v9 复测（F-02）：activeApk 会随 makeActive 链式前移——原包不在
    // active/报告候选里时，写原包照样放行。补上台账全部 rootSource（血缘
    // 首条就是用户导入的原包），原包在任何链位上都受保护。
    final builds = await ApkWorkspaceBindingService.readBuilds();
    for (final build in builds) {
      final root = build['rootSource']?.toString().trim() ?? '';
      if (root.isNotEmpty) candidates.add(root);
    }
    for (final candidate in candidates) {
      if (!_sameFilePath(candidate, path)) continue;
      return _originalApkReadOnlyEnvelope(action, path, candidates.first);
    }
    // v10 复测（F-02 仍未命中）：候选三条路径都可能落空——activeApk 漂到
    // 成品、报告源被跨会话复制成 runtime 路径、台账 rootSource 指向已清理的
    // 中间件。而「原始 APK 永不被修改」的本质是**内容身份**，不是路径身份：
    // 内容 sha256 等于被分析源包指纹的任何 .apk（含改名副本）都是基线，写入
    // 即破坏唯一可回退点。这里按内容指纹兜底匹配（仅在扩展名为 .apk 且候选
    // 未命中时执行，一次 sha256 读）。
    final reportSha = (report?['sha256'] ?? '').toString().trim();
    if (reportSha.isNotEmpty && path.toLowerCase().endsWith('.apk')) {
      final file = File(path);
      if (await file.exists() && await file.length() > 0) {
        try {
          final digest = await _sha256OfFile(path);
          if (digest.toLowerCase() == reportSha.toLowerCase()) {
            return _originalApkReadOnlyEnvelope(
              action,
              path,
              'sha256:$reportSha',
            );
          }
        } catch (_) {
          // 指纹算不出（文件锁/权限）不阻断闸门其余逻辑，但保守拒绝：
          // 对 .apk 的写入本身是危险操作，fail-closed。
          return _originalApkReadOnlyEnvelope(
            action,
            path,
            'sha256:unreadable',
          );
        }
      }
    }
  } catch (_) {
    // 闸门自身异常不能把工具调用炸掉：退化为「不拦」，由下层原有校验继续兜。
  }
  return null;
}

/// F-02 拒绝信封（路径命中与内容指纹命中共用同一文案）。
Map<String, dynamic> _originalApkReadOnlyEnvelope(
  String action,
  String path,
  String identity,
) => <String, dynamic>{
  'ok': false,
  'error': 'original_apk_readonly',
  'action': action,
  'path': path,
  'boundApk': identity,
  'message':
      'Refusing to overwrite the original APK ($path): it is the **source** of this analysis; changing it means the baseline can never be restored.'
      'To modify based on it, first copy it into the workdir as a separate artifact, then operate on the copy.',
  'nextActions': <String>[
    'First file copy it to a new path inside the workdir (e.g. <app>-patched.apk), then write/replace the copy',
    'To produce an installable package, use the patch_apk_* / buildApk / apk_sign channel with its verification chain',
  ],
};

Future<(String?, Map<String, dynamic>?)> _resolveFileOpsPath(
  Map<String, dynamic> args,
) async {
  final raw = (args['path'] ?? '').toString().trim();
  if (raw.isEmpty) {
    // 报告 2-5：策略契约（workspace_policy_contract.argumentErrorCodes）声明参数类
    // 错误用 missing_argument，这里过去回 invalid_path——按文档写分支逻辑会落空。
    // 现在按契约给码，并补齐 parameter/expected/actual 与自纠指引。
    return (
      null,
      const {
        'ok': false,
        'error': 'missing_argument',
        'parameter': 'path',
        'expected':
            'An absolute or relative path inside the workdir (a non-empty string)',
        'actual': '',
        'message':
            'path is missing or empty. If a write operation (write / build, etc.) was just started, its artifact path has not been returned yet;'
            'wait for that operation to finish and return its outputPath before copying / renaming.',
        'nextActions': <String>[
          'Add path and retry',
          'When unsure of the path, use action=list first to see the workdir contents',
        ],
      },
    );
  }
  final dir = await ApkWorkspaceBindingService.workDir();
  if (dir == null || dir.isEmpty) {
    return (
      null,
      const {
        'ok': false,
        'error': 'workspace_not_set',
        'message':
            'Workdir is not set: please set the unified workdir on the APK workbench first',
      },
    );
  }
  // F-24/F-33/F-31（2026-10-04 复查复现）：file 族与 SoLab/读文件族共用同一
  // 路径词汇表——`/workspace`、`/chat`、`/tmp` 别名先归一（过去只有 SoLab
  // APK 路径解析器接了 resolveZoneAlias，file 对 /workspace 报
  // path_outside_workspace，而 list_dir/read_file 对同一路径正常）。
  // v9-N1（2026-10-05）：/chat、/tmp 的真实宿主根只有 workspace 工具知道，
  // file 族**不再静默改写**——/chat、/tmp 前缀给出指路型错误，/workspace 照常映射。
  final aliased = ApkWorkspaceBindingService.resolveZoneAlias(raw) ?? raw;
  if (aliased.startsWith('/') || aliased.contains(':')) {
    // 多根命中（F-31/F-35）：工作台全局目录与 zone 根都接受。
    final roots = await ApkWorkspaceBindingService.resolutionRoots();
    for (final root in (roots.isEmpty ? <String>[dir] : roots)) {
      final guarded = _guardInsideWorkDir(root, aliased);
      if (guarded != null) return (guarded, null);
    }
    if (raw == '/chat' ||
        raw.startsWith('/chat/') ||
        raw == '/tmp' ||
        raw.startsWith('/tmp/')) {
      return (
        null,
        {
          'ok': false,
          'error': 'zone_not_resolvable_here',
          'path': raw,
          'message':
              '$raw belongs to the sandbox /chat or /tmp zone; the file tool has no host mapping for them'
              '(silently rewriting into the workdir would read/write the wrong file). Use the workspace tools instead'
              '(read_file / list_dir / write_file / shell), which have real mappings for both zones.',
          'recoverable': true,
          'nextActions': <String>[
            'Use read_file / list_dir / write_file instead (they have real mappings for /chat and /tmp)',
            'If the target is a file inside the workdir, use the device absolute path or a workdir-relative path directly',
          ],
        },
      );
    }
    return (null, _pathOutsideWorkspace(aliased, dir));
  }
  if (aliased.split('/').contains('..') || aliased.split(r'\').contains('..')) {
    return (
      null,
      const {
        'ok': false,
        'error': 'invalid_path',
        'message': 'path containing .. was rejected',
      },
    );
  }
  // 归一化（2026-10-03 报告 F-13：`path="."` 曾回带 `…/files/./x` 的路径）。
  return (p.normalize(p.join(dir, aliased)), null);
}

/// B5：copy/rename/diff 兼容 path→sourcePath 别名。schema 主参数是
/// sourcePath/targetPath，但模型常传 path/targetPath，旧 handler 会报
/// "path 缺失或为空"。sourcePath 已传时不覆盖。
Map<String, dynamic> _aliasSourcePath(Map<String, dynamic> args) {
  final src = (args['sourcePath'] ?? '').toString().trim();
  final path = (args['path'] ?? '').toString().trim();
  if (src.isEmpty && path.isNotEmpty) {
    return <String, dynamic>{...args, 'sourcePath': args['path']};
  }
  return args;
}

/// 统一文件操作入口：action ∈ {inventory,read,write,list,info,delete,copy,rename,zip,unzip,grep,replace,strings}。
/// 复用既有 9 个原子 handler，Agent 只记一个 file 工具。
/// 文件 stale 守卫实例：读时登记、写前校验、写后刷新。
final FsObservationGuard _fsObservationGuard = FsObservationGuard();

/// 写类操作的前置校验：只有「读过且此后变了」才拒绝（结构化错误 + 补救话术）。
String? _fsGuardBlock(Map<String, dynamic> args, String path) {
  if (args['dryRun'] == true) return null;
  final status = _fsObservationGuard.check(path);
  if (status != FsObservationStatus.changed) return null;
  return jsonEncode(<String, dynamic>{
    'ok': false,
    'error': 'FS_STALE_VERSION',
    'recoverable': true,
    'path': path,
    'message': FsObservationGuard.staleMessage(path),
  });
}

Future<String> _handleFileUnified(Map<String, dynamic> args) async {
  final action = (args['action'] ?? '').toString().trim();
  switch (action) {
    case 'inventory':
      return _handleFileInventory();
    case 'read':
      return _handleFileRead(args);
    case 'write':
      return _handleFileWrite(args);
    case 'list':
      return _handleFileList(args);
    case 'info':
      return _handleFileInfo(args);
    case 'delete':
      return _handleFileDelete(args);
    case 'copy':
      return _handleFileCopy(_aliasSourcePath(args));
    case 'diff':
      return _handleFileDiff(_aliasSourcePath(args));
    case 'mkdir':
      return _handleFileMkdir(args);
    case 'rename':
    case 'move':
      // D13（2026-09-21 自检）：move 与 rename 是同一实现（跨目录重定位由底层
      // File.renameTo 完成），但响应过去一律回 action=rename，调用方看不出
      // 自己写的 move 被归一了。现在按调用方原词回显，并在不同名时显式给出
      // normalizedTo，归一不再是静默的。
      return _handleFileRename(_aliasSourcePath(args), requestedAction: action);
    case 'zip':
    case 'unzip':
      return _handleFileZip(<String, dynamic>{...args, 'action': action});
    case 'grep':
    case 'replace':
      return _handleFileGrep(<String, dynamic>{
        ...args,
        'mode': action == 'replace' ? 'replace' : 'grep',
      });
    case 'strings':
      return _handleFileStrings(args);
    default:
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'invalid_action',
        'message':
            'Illegal file action: $action. Supported: inventory/read/write/list/info/delete/copy/diff/mkdir/rename/zip/unzip/grep/replace/strings',
      });
  }
}

Future<Map<String, dynamic>> _workspaceInventory() async {
  final workDir = await ApkWorkspaceBindingService.workDir();
  final active = await ApkWorkspaceBindingService.activeApkPath();
  final report = await ApkWorkspaceService.readReport();
  final source = report?['sourceApk'];
  final reportPath = source is Map ? source['path']?.toString() : null;
  var lastSo = ToolSessionState.lastBuiltSoPath;
  if (lastSo == null || !await File(lastSo).exists()) {
    for (final artifact
        in await ApkWorkspaceBindingService.readFileArtifacts()) {
      if (artifact['operation'] == 'so_build' && artifact['exists'] == true) {
        lastSo = artifact['path']?.toString();
        ToolSessionState.lastBuiltSoPath = lastSo;
        ToolSessionState.lastBuiltSoApkPath = artifact['source']?.toString();
        final metadata = artifact['metadata'];
        if (metadata is Map) {
          ToolSessionState.lastBuiltSoEntry = metadata['sourceEntry']
              ?.toString();
        }
        break;
      }
    }
  }

  /// 工作目录根的真实文件清单：用户手动放进来的 .md/日志等非绑定产物
  /// 也必须可见，否则模型"看不见"目录里的普通文件。
  final workDirRoot = <Map<String, dynamic>>[];
  var workDirRootTruncated = false;
  if (workDir != null && workDir.isNotEmpty) {
    try {
      final entities = await Directory(
        workDir,
      ).list(followLinks: false).toList();
      entities.sort((a, b) {
        final aDir = a is Directory;
        final bDir = b is Directory;
        if (aDir != bDir) return aDir ? -1 : 1;
        final an = p.basename(a.path).toLowerCase();
        final bn = p.basename(b.path).toLowerCase();
        return an.compareTo(bn);
      });
      const cap = 100;
      for (final entity in entities.take(cap)) {
        try {
          final stat = await entity.stat();
          workDirRoot.add(<String, dynamic>{
            'name': p.basename(entity.path),
            'path': entity.path,
            'isDirectory': entity is Directory,
            'size': entity is File ? stat.size : 0,
            'modified': stat.modified.millisecondsSinceEpoch,
          });
        } catch (_) {}
      }
      workDirRootTruncated = entities.length > cap;
    } catch (_) {}
  }
  return <String, dynamic>{
    'ok': true,
    'scope': ApkWorkspaceBindingService.currentScopeId ?? 'global',
    'workDir': workDir,
    'workDirRoot': workDirRoot,
    if (workDirRootTruncated) 'workDirRootTruncated': true,
    'activeApk': active,
    'activeApkExists': active != null && await File(active).exists(),
    'reportSourceApk': reportPath,
    'reportSourceExists': reportPath != null && await File(reportPath).exists(),
    'lastBuiltSo': lastSo,
    'lastBuiltSoExists': lastSo != null && await File(lastSo).exists(),
    'apkFiles': await ApkWorkspaceBindingService.listApks(),
    'buildArtifacts': await ApkWorkspaceBindingService.readBuilds(),
    'fileArtifacts': await ApkWorkspaceBindingService.readFileArtifacts(),
    // 2026-10-03 报告 F-12：工作区跨会话共享（互斥双模设计），新会话读到
    // 上一轮的产物/草稿时必须知道它们不属于本次对话。
    'ownershipNote':
        'The workspace (including the artifact ledger / file artifacts / drafts awaiting verification) is **shared across sessions**:'
        'The entries above may come from other conversations and do not necessarily belong to this session;'
        'Before confirming a draft (awaiting_user_verification), check with the user that it is what they just changed.',
  };
}

Future<String> _handleFileInventory() async =>
    jsonEncode(await _workspaceInventory());

Future<String> _encodeFileMutation(
  ApkStructuralResult result, {
  required bool dryRun,
  required String operation,
  String? path,
  String? source,
  Future<void> Function()? reconcile,
}) async {
  if (result.ok && !dryRun) {
    if (reconcile != null) await reconcile();
    if (path != null && path.isNotEmpty) {
      await ApkWorkspaceBindingService.recordFileArtifact(
        path: path,
        operation: operation,
        source: source,
      );
    }
  }
  final decoded = await _decodeToolJson(_encodeToolResult(result));
  if (decoded is! Map) return _encodeToolResult(result);
  final payload = Map<String, dynamic>.from(decoded);
  if (result.ok && !dryRun) {
    // 变更类工具回带轻量同步摘要；完整清单由 action=inventory 显式获取。
    // 这里走轻量摘要专用路径：rootEntryCount 只需目录列举，不需要
    // inventory 的逐条 stat（每次写操作省 N 次文件系统往返）。
    final inv = await _lightWorkspaceSummary();
    payload['workspaceSync'] = inv;
  }
  return jsonEncode(payload);
}

/// 写操作回执用的轻量同步摘要：只列根目录计数（不 stat）+ 缓存索引计数。
/// 完整 inventory（含逐条 size/modified）只在 file(action=inventory) 显式取。
Future<Map<String, dynamic>> _lightWorkspaceSummary() async {
  final workDir = await ApkWorkspaceBindingService.workDir();
  var rootEntryCount = 0;
  var truncated = false;
  if (workDir != null && workDir.isNotEmpty) {
    try {
      final entities = await Directory(
        workDir,
      ).list(followLinks: false).toList();
      truncated = entities.length > 100;
      rootEntryCount = truncated ? 100 : entities.length;
    } catch (_) {}
  }
  final builds = await ApkWorkspaceBindingService.readBuilds();
  final fileArtifacts = await ApkWorkspaceBindingService.readFileArtifacts();
  return <String, dynamic>{
    'scope': ApkWorkspaceBindingService.currentScopeId ?? 'global',
    'workDir': workDir,
    'activeApk': await ApkWorkspaceBindingService.activeApkPath(),
    'rootEntryCount': rootEntryCount,
    if (truncated) 'workDirRootTruncated': true,
    'apkCount': (await ApkWorkspaceBindingService.listApks()).length,
    'buildCount': builds.length,
    'fileArtifactCount': fileArtifacts.length,
    'lastBuiltSo': ToolSessionState.lastBuiltSoPath,
    'hint': 'For the full list, call action=inventory.',
  };
}

Future<String> _handleFileRead(Map<String, dynamic> args) async {
  // 批量模式：paths 数组一次读多文件（cap 8），逐项复用单路径逻辑，
  // 单文件失败不影响其余——把几十次亚秒连调压成一次往返
  final rawPaths = args['paths'];
  if (rawPaths is List && rawPaths.isNotEmpty) {
    final selected = rawPaths.take(8).map((p) => p.toString()).toList();
    final results = <Map<String, dynamic>>[];
    var succeeded = 0;
    for (final p in selected) {
      final one = Map<String, dynamic>.from(args)
        ..remove('paths')
        ..remove('path')
        ..['path'] = p;
      final decoded = jsonDecode(await _handleFileRead(one));
      final ok = decoded is Map<String, dynamic> && decoded['ok'] == true;
      if (ok) succeeded++;
      results.add(<String, dynamic>{'path': p, 'result': decoded});
    }
    return jsonEncode(<String, dynamic>{
      'ok': succeeded > 0,
      'batch': true,
      'requested': rawPaths.length,
      'executed': selected.length,
      'succeeded': succeeded,
      'results': results,
      if (rawPaths.length > 8)
        'note':
            'Paths beyond the limit of 8 were truncated; retry the rest in batches',
    });
  }
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  // 读过即登记观测：后续写/删前据此判断内容是否已过期。
  _fsObservationGuard.observe(path);
  final normalized = path.replaceAll('\\', '/').toLowerCase();
  final isBlutterReference =
      normalized.contains('/blutter/v1/results/') &&
      (normalized.endsWith('/pp.txt') ||
          normalized.endsWith('/objs.txt') ||
          normalized.endsWith('.jsonl') ||
          (normalized.contains('/asm/') && normalized.endsWith('.dart')));
  final requestedOffset = (args['offset'] as num?)?.toInt() ?? 0;
  if (isBlutterReference && requestedOffset > 0) {
    return jsonEncode(<String, dynamic>{
      'ok': false,
      'error': 'reference_paging_blocked',
      'referenceOnly': true,
      'message':
          'This is a Blutter reference artifact; do not page through it by offset. Use grep for exact matches, or read by evidence with so_analyze locate / search / xref / disasm. Stop if the current page does not help.',
    });
  }
  final req = <String, Object?>{'action': 'read', 'path': path};
  final offset = args['offset'];
  final limit = args['limit'];
  if (offset is num) req['offset'] = offset.toInt();
  if (limit is num) {
    req['limit'] = isBlutterReference
        ? limit.toInt().clamp(1, 80).toInt()
        : limit.toInt();
  } else if (isBlutterReference) {
    req['limit'] = 80;
  }
  final r = await ApkToolchainService.fileOps(req);
  final encoded = _encodeToolResult(r);
  if (!isBlutterReference) return encoded;
  final decoded = jsonDecode(encoded);
  if (decoded is Map<String, dynamic>) {
    decoded['referenceOnly'] = true;
    decoded['pagingBlocked'] = true;
    decoded['nextStep'] =
        'Do not keep reading the next page; use grep or so_analyze locate / search / xref / disasm instead.';
    return jsonEncode(decoded);
  }
  return encoded;
}

Future<String> _handleFileWrite(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final staleBlock = _fsGuardBlock(args, path);
  if (staleBlock != null) return staleBlock;
  final content = (args['content'] ?? '').toString();
  final dryRun = (args['dryRun'] as bool?) ?? true;
  // v9 复测（F-02）：原包闸门在 **dryRun 预览阶段就拦**——过去只拦实际写入，
  // 预览回执 only wouldOverwrite:true 会误导调用方"下一步就能写"。
  final apkBlock = await _originalApkWriteGuard('write', path);
  if (apkBlock != null) return jsonEncode(apkBlock);
  // C12：透传 contentEncoding（utf8 缺省/base64/hex）——Kotlin 端支持二进制
  // 写入，此前 Dart 包装层丢参数导致二进制写退化成文本写。
  final encoding = (args['contentEncoding'] ?? '').toString().trim();
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'write',
    'path': path,
    'content': content,
    'dryRun': dryRun,
    if (encoding.isNotEmpty) 'contentEncoding': encoding,
  });
  final encoded = _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: 'write',
    path: path,
  );
  if (!dryRun) _fsObservationGuard.observe(path);
  return encoded;
}

Future<String> _handleFileList(Map<String, dynamic> args) async {
  // path 缺省 = 列统一工作目录本身（与 build/so 工具链产物落点一致）
  final raw = (args['path'] ?? '').toString().trim();
  final String? path;
  if (raw.isEmpty) {
    final dir = await ApkWorkspaceBindingService.workDir();
    path = (dir == null || dir.isEmpty) ? null : dir;
    if (path == null) {
      return jsonEncode(const {
        'ok': false,
        'error': 'workspace_not_set',
        'message':
            'Workdir is not set: please set the unified workdir on the APK workbench first, or pass path explicitly',
      });
    }
  } else {
    final (resolved, pathErr) = await _resolveFileOpsPath(args);
    if (resolved == null) return jsonEncode(pathErr);
    path = resolved;
  }
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'list',
    'path': path,
    'limit': (args['limit'] as num?)?.toInt() ?? 200,
    // APK/ZIP 条目列表（Kotlin 端识别包文件后走包内清单分支）
    if (args['offset'] is num) 'offset': (args['offset'] as num).toInt(),
    if ((args['entryPrefix'] ?? '').toString().trim().isNotEmpty)
      'entryPrefix': args['entryPrefix'].toString().trim(),
  });
  return _encodeToolResult(r);
}

Future<String> _handleFileInfo(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'info',
    'path': path,
  });
  return _encodeToolResult(r);
}

Future<String> _handleFileDelete(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final dryRun = (args['dryRun'] as bool?) ?? true;
  if (!dryRun) {
    // 原始 APK 只读闸门（报告 2-6）：删除同样不可逆，与 write/replace 同口径。
    final apkBlock = await _originalApkWriteGuard('delete', path);
    if (apkBlock != null) return jsonEncode(apkBlock);
  }
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'delete',
    'path': path,
    'recursive': args['recursive'] == true,
    'dryRun': dryRun,
  });
  return _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: 'delete',
    path: path,
    // 删除成功即冲销产物索引簿记：移除指向该路径的 build 记录与
    // 「待验证修改」草稿，避免 exists:false 陈账误导后续会话（复测实测）。
    reconcile: () => ApkWorkspaceBindingService.forgetArtifact(path),
  );
}

Future<String> _handleFileZip(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final action = (args['action'] ?? 'zip').toString();
  final output = (args['output'] ?? '').toString().trim();
  final outputDir = (args['outputDir'] ?? '').toString().trim();
  final (resolvedOutput, outputErr) = output.isEmpty
      ? (null, null)
      : await _resolveFileOpsPath(<String, dynamic>{'path': output});
  final (resolvedOutputDir, outputDirErr) = outputDir.isEmpty
      ? (null, null)
      : await _resolveFileOpsPath(<String, dynamic>{'path': outputDir});
  if (outputErr != null) return jsonEncode(outputErr);
  if (outputDirErr != null) return jsonEncode(outputDirErr);
  // 原包只读闸门（F-02）：zip 产物不许写到原包头上。
  final zipOutput = resolvedOutput ?? '';
  if (zipOutput.isNotEmpty) {
    final zipBlock = await _originalApkWriteGuard('zip', zipOutput);
    if (zipBlock != null) return jsonEncode(zipBlock);
  }
  final dryRun = (args['dryRun'] as bool?) ?? true;
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': action,
    'path': path,
    'output': ?resolvedOutput,
    'outputDir': ?resolvedOutputDir,
    'dryRun': dryRun,
  });
  return _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: action,
    path:
        (action == 'zip' ? resolvedOutput : resolvedOutputDir) ??
        r.data?['outputPath']?.toString() ??
        r.data?['outputDir']?.toString(),
    source: path,
  );
}

Future<String> _handleFileDiff(Map<String, dynamic> args) async {
  final (source, sourceErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['sourcePath'],
  });
  if (source == null) return jsonEncode(sourceErr);
  final (target, targetErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['targetPath'],
  });
  if (target == null) return jsonEncode(targetErr);
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'diff',
    'path': source,
    'target': target,
    if (args['context'] is num) 'context': (args['context'] as num).toInt(),
  });
  return _encodeToolResult(r);
}

Future<String> _handleFileMkdir(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  // D10（2026-09-21 自检）：此前 mkdir 恒定 dryRun:false 直接落盘，调用方传
  // dryRun=true 也只得到"已创建"——工具自己声明的预览契约说一套做一套。改为
  // 与其他写类动作（write/delete/copy/rename/zip/replace）同款：缺省 true，
  // 只有显式 dryRun:false 才真正创建。
  final dryRun = (args['dryRun'] as bool?) ?? true;
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'mkdir',
    'path': path,
    'dryRun': dryRun,
  });
  return _encodeFileMutation(r, dryRun: dryRun, operation: 'mkdir', path: path);
}

Future<String> _handleFileCopy(Map<String, dynamic> args) async {
  final (source, sourceErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['sourcePath'],
  });
  if (source == null) return jsonEncode(sourceErr);
  final (target, targetErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['targetPath'],
  });
  if (target == null) return jsonEncode(targetErr);
  // 原包只读闸门补到 copy 的**目标**（2026-10-03 报告 F-02：此前只拦
  // write/delete/replace，copy/rename/zip 的输出路径能覆盖原包）。
  final copyBlock = await _originalApkWriteGuard('copy', target);
  if (copyBlock != null) return jsonEncode(copyBlock);
  final dryRun = (args['dryRun'] as bool?) ?? true;
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'copy',
    'path': source,
    'target': target,
    'overwrite': args['overwrite'] == true,
    'dryRun': dryRun,
  });
  return _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: 'copy',
    path: target,
    source: source,
    reconcile: () => ApkWorkspaceBindingService.reconcileMovedPath(
      source,
      target,
      copy: true,
    ),
  );
}

Future<String> _handleFileRename(
  Map<String, dynamic> args, {
  String requestedAction = 'rename',
}) async {
  final (source, sourceErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['sourcePath'],
  });
  if (source == null) return jsonEncode(sourceErr);
  final (target, targetErr) = await _resolveFileOpsPath(<String, dynamic>{
    'path': args['targetPath'],
  });
  if (target == null) return jsonEncode(targetErr);
  // 原包只读闸门（F-02）：rename 的落点同样不许覆盖原包。
  final renameBlock = await _originalApkWriteGuard('rename', target);
  if (renameBlock != null) return jsonEncode(renameBlock);
  final dryRun = (args['dryRun'] as bool?) ?? true;
  final r = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'rename',
    'path': source,
    'target': target,
    'overwrite': args['overwrite'] == true,
    'dryRun': dryRun,
  });
  final encoded = await _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: 'rename',
    path: target,
    source: source,
    reconcile: () async {
      await ApkWorkspaceBindingService.reconcileMovedPath(source, target);
      await ApkWorkspaceService.refreshSourceFingerprint(
        target,
        replacesPath: source,
      );
    },
  );
  // 归一可见化：move 与 rename 同实现，但调用方写的 move 必须被回显，
  // 否则"我写的动作到底执行了没有"无从判断（自检 D13）。
  if (requestedAction == 'rename') return encoded;
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) return encoded;
  final payload = Map<String, dynamic>.from(decoded);
  payload['action'] = requestedAction;
  payload['normalizedTo'] = 'rename';
  payload['normalizationNote'] =
      'move and rename are the same implementation (cross-directory relocation is done by the underlying file rename);'
      'this time it ran as rename; the response keeps the action=move you wrote, for reconciliation.';
  return jsonEncode(payload);
}

Future<String> _handleFileGrep(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final mode = (args['mode'] ?? 'grep').toString();
  // 报告 2-1（用户实测，风险最高的一条）：replace 过去缺省 dryRun=false，也就是
  // 「不传参数就真改文件」，与工作目录策略「写类动作默认预览」相反。现在与
  // write/copy/mkdir/zip/unzip/delete 对齐：**缺省即预览**，要落地必须显式传
  // dryRun=false。
  final dryRun = (args['dryRun'] as bool?) ?? (mode == 'replace');
  final req = <String, Object?>{
    'action': mode == 'replace' ? 'replace' : 'grep',
    'path': path,
    if (mode == 'replace') ...{
      'find': (args['find'] ?? '').toString(),
      'replacement': (args['replacement'] ?? '').toString(),
      'dryRun': dryRun,
    } else ...{
      'pattern': (args['pattern'] ?? args['query'] ?? '').toString(),
      if (args['limit'] is num) 'limit': (args['limit'] as num).toInt(),
      // schema 已声明这两个 grep 旋钮（local_tool_schemas.dart:2629/:2634），
      // 且原生侧 FileOpsTool.grep 会读它们（:875-876），恢复指引也明确让调用方
      // 「提高 maxFileBytes / 加 forceText=true 重试」——此前 Dart 侧不转发，
      // 于是模型照做也没用（声明与行为不一致）。
      if (args['maxFileBytes'] is num)
        'maxFileBytes': (args['maxFileBytes'] as num).toInt(),
      if (args['forceText'] is bool) 'forceText': args['forceText'],
    },
    if (args['include'] != null) 'include': args['include'].toString(),
  };
  if (mode == 'replace' && !dryRun) {
    final apkBlock = await _originalApkWriteGuard('replace', path);
    if (apkBlock != null) return jsonEncode(apkBlock);
  }
  final r = await ApkToolchainService.fileOps(req);
  if (mode != 'replace') return _encodeToolResult(r);
  return _encodeFileMutation(
    r,
    dryRun: dryRun,
    operation: 'replace',
    path: path,
  );
}

Future<String> _handleFileStrings(Map<String, dynamic> args) async {
  final (path, pathErr) = await _resolveFileOpsPath(args);
  if (path == null) return jsonEncode(pathErr);
  final result = await ApkToolchainService.fileOps(<String, Object?>{
    'action': 'strings',
    'path': path,
    'encoding': (args['encoding'] ?? 'auto').toString(),
    'query': (args['query'] ?? '').toString(),
    if (args['limit'] is num) 'limit': (args['limit'] as num).toInt(),
    if (args['minLength'] is num)
      'minLength': (args['minLength'] as num).toInt(),
  });
  return _encodeToolResult(result);
}

Future<String> _handleSmaliRead(Map<String, dynamic> args) async {
  final (path, err) = await _resolveToolchainPath(args, bindActive: false);
  if (path == null) {
    return jsonEncode({'ok': false, 'error': 'invalid_args', 'message': err});
  }
  final qid = (args['qualifiedId'] ?? '').toString();
  // 批量模式：qualifiedIds 数组一次读多类/方法（cap 8），逐项独立，
  // 单项失败填错误对象不炸批——数组遍历场景几十次连调压成一次往返
  final rawQids = args['qualifiedIds'];
  if (rawQids is List && rawQids.isNotEmpty) {
    final selected = rawQids.take(8).map((q) => q.toString()).toList();
    final results = <Map<String, dynamic>>[];
    var succeeded = 0;
    for (final q in selected) {
      final r = await ApkToolchainService.smaliRead(path: path, qualifiedId: q);
      final decoded = _toolResultMap(r);
      final ok = decoded['ok'] == true;
      if (ok) succeeded++;
      results.add(<String, dynamic>{'qualifiedId': q, 'result': decoded});
    }
    return jsonEncode(<String, dynamic>{
      'ok': succeeded > 0,
      'batch': true,
      'requested': rawQids.length,
      'executed': selected.length,
      'succeeded': succeeded,
      'results': results,
      if (rawQids.length > 8)
        'note':
            'Items beyond the limit of 8 were truncated; retry the rest in batches',
    });
  }
  if (qid.isEmpty) {
    return jsonEncode({
      'ok': false,
      'error': 'invalid_args',
      'message':
          'Missing qualifiedId (or pass a qualifiedIds array to read in batch)',
    });
  }
  final r = await ApkToolchainService.smaliRead(path: path, qualifiedId: qid);
  return _encodeToolResult(r);
}

/// Direct Command 2.0（蓝图 §5.2）：B 类固定链执行器。
/// 链体在 [ApkTaskChainService] 内程序化探针，LLM 只消费证据汇总做判断。
Future<String> _handleRunTaskCommand(
  Map<String, dynamic> args,
  String analyzerContextKey,
  MemoryRepository? memoryRepository,
) async {
  final apkPath = (args['apkPath'] ?? '').toString().trim();
  final command = (args['command'] ?? '').toString().trim();
  // 越权面收敛：apkPath 此前原样交给任务链，相对路径里的 `..` 能指到工作目录
  // 之外（链内的扫描/读取/安装全都会接受它）。统一走 APK 路径解析（含工作目录
  // 门禁与产物沿用逻辑）。
  if (apkPath.isNotEmpty) {
    final (resolvedApkPath, resolveError) = await _resolveLocalApkPath(
      <String, dynamic>{'apkPath': apkPath},
      null,
    );
    if (resolvedApkPath == null) {
      return jsonEncode({
        'ok': false,
        'error': 'PATH_OUTSIDE_WORKSPACE',
        'message':
            resolveError ?? 'apkPath cannot be resolved inside the workdir',
      });
    }
    args['apkPath'] = resolvedApkPath;
  }
  // D16（2026-09-21 自检）：FIELD_STATE_LOCATE 是 DEX 层字段状态链
  // （FIELD_USAGE → WRITE_FIELD → METHOD_BODY），对 Dart AOT 包结构性不可能命中。
  // 在进入链之前拦下——链一旦跑起来就会产出结构化 failureReason，被下面的
  // 失败记忆记账收走（实测同一失败还记了两次）。
  if (command == ApkTaskChainService.fieldStateLocate) {
    final gate = await _dartAotNotApplicable(
      capability: 'run_task_command($command)',
      instead:
          'Use the two routes other than FIELD_STATE_LOCATE: (1) Dart-layer locating — '
          'so_analyze(action=blutter, blutterAction=search, scope=pp, query=<business term>) → '
          'blutterAction=pool → so_analyze(action=disasm) to judge the read/write direction;'
          '(2) when DEX-layer structure is needed, first confirm the target is really in DEX (not Flutter business code).',
    );
    if (gate != null) return jsonEncode(gate);
  }
  final result = await ApkTaskChainService.run(
    command: command,
    args: <String, dynamic>{
      ...args,
      if (apkPath.isEmpty)
        'apkPath': await ApkWorkspaceBindingService.activeApkPath() ?? '',
    },
    analyzerContextKey: analyzerContextKey,
  );
  // A2（§6.1 失败记忆）：链返回结构化 failureReason 时落库（去重计数），
  // 并给响应附最近失败摘要——LLM 据此避免重复踩坑。
  if (memoryRepository != null) {
    try {
      final command = (args['command'] ?? '').toString().trim();
      var failureReason = (result['failureReason'] ?? '').toString();
      if (failureReason.isEmpty && result['evidence'] is Map) {
        failureReason = ((result['evidence'] as Map)['failureReason'] ?? '')
            .toString();
      }
      final target = result['target'] is Map
          ? ((result['target'] as Map)['locator'] ?? '').toString()
          : '';
      if (failureReason.isNotEmpty) {
        await ApkFailureMemoryService.recordFailure(
          memoryRepository,
          command: command,
          apkPath: apkPath,
          failureReason: failureReason,
          target: target,
          detail: (result['summary'] ?? '').toString(),
        );
      }
      final recent = await ApkFailureMemoryService.summaryForPrompt(
        memoryRepository,
        apkPath: apkPath,
      );
      if (recent.isNotEmpty) {
        result['recentFailures'] = recent;
        result['recentFailuresNote'] =
            'The most recent ${recent.length} same-package failure memories (machine-readable):'
            'Do not retry the same failureReason + target the same way.';
      }
    } catch (_) {
      // 失败记忆是增强面：任何异常不阻断链结果本身。
    }
  }
  return jsonEncode(result);
}
