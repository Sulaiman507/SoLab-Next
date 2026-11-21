import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/local_tools/local_tool_registry.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/tool_router.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';

/// 注册点防漂移：同一个工具名目前登记在多处（LocalToolNames 常量、
/// schema 定义、UI 元数据表、MCP 白名单、ToolRouter 分层集合）。任何一处
/// 漏登记/改名都会造成「工具可调但 UI 无开关 / MCP 缺席 / 分层挂载失联」。
/// 本测试把所有注册点钉在同一个名单上，新增或改名工具必须五处同步。
void main() {
  // 全量工具名单（与 LocalToolNames 常量一一对应；analyzer.* 不在
  /// LocalToolNames 中，由 AnalyzerToolNames 单独管理）。
  const allLocalToolNames = <String>[
    LocalToolNames.timeInfo,
    LocalToolNames.clipboard,
    LocalToolNames.textToSpeech,
    LocalToolNames.askUser,
    LocalToolNames.calculate,
    LocalToolNames.valueCalc,
    LocalToolNames.screenTime,
    LocalToolNames.phoneControl,
    LocalToolNames.calendarQuery,
    LocalToolNames.calendarCreate,
    LocalToolNames.apkReport,
    LocalToolNames.apkSkill,
    LocalToolNames.apkKnowledge,
    LocalToolNames.installedSkills,
    LocalToolNames.agentRuntimeGuide,
    LocalToolNames.apkProjectInfo,
    LocalToolNames.apkRules,
    LocalToolNames.apkPatchDex,
    LocalToolNames.apkPatchDexStrings,
    LocalToolNames.apkSignatureBypass,
    LocalToolNames.apkPatchManifest,
    LocalToolNames.apkToolMap,
    LocalToolNames.apkPatchMemory,
    LocalToolNames.apkSavePatchMemory,
    LocalToolNames.apkRecordPatchVerification,
    LocalToolNames.apkListBuilds,
    LocalToolNames.apkCleanupBuilds,
    LocalToolNames.apkNoteRead,
    LocalToolNames.apkNoteWrite,
    LocalToolNames.apkListWorkspace,
    LocalToolNames.apkAnalyzeWorkspace,
    LocalToolNames.workspacePolicy,
    LocalToolNames.runTaskCommand,
    LocalToolNames.runWorkflow,
    LocalToolNames.apkArchive,
    LocalToolNames.apkExportReport,
    LocalToolNames.jadxDecompile,
    LocalToolNames.apkSign,
    LocalToolNames.apkRebuild,
    LocalToolNames.dexSearch,
    LocalToolNames.stringScan,
    LocalToolNames.dexXref,
    LocalToolNames.classOutline,
    LocalToolNames.smaliRead,
    LocalToolNames.soAnalyze,
    LocalToolNames.soPatchIntoApk,
    LocalToolNames.frida,
    LocalToolNames.todoWrite,
    LocalToolNames.todoRead,
    // 目标工具（2026-10-02）：接到会话模式 /goal 的模型侧入口。
    LocalToolNames.goalGet,
    LocalToolNames.goalCreate,
    LocalToolNames.goalUpdate,
    LocalToolNames.subagent,
    LocalToolNames.file,
    LocalToolNames.routeTask,
    // 第 72 项：运行时控制面 11 个工具已接到 Agent 面（MCP 面刻意不发布）。
    ...LocalToolNames.runtimeControl,
  ];

  test('all registry points agree on the same tool name set', () {
    final known = allLocalToolNames.toSet();
    expect(known.length, allLocalToolNames.length, reason: '名单自身不得有重复');

    // UI 元数据表：每个已登记工具都有开关条目，且没有失联条目。
    final uiKeys = kLocalToolUiMetadata.keys.toSet();
    expect(
      uiKeys.difference(known),
      isEmpty,
      reason: 'kLocalToolUiMetadata 存在未注册工具',
    );
    expect(
      known.difference(uiKeys),
      isEmpty,
      reason: 'LocalToolNames 有工具缺 UI 元数据',
    );

    // ToolRouter 分层集合：引用的名字必须都在注册表内（改名失联即报）。
    // memory_* / get_tool_result / analyzer.* 属于独立注册表，不计入本名单。
    final tierNames =
        <String>{
              ...ToolRouter.tier0Names,
              ...ToolRouter.tier1Names,
              ...ToolRouter.tier3Names,
              ...ToolRouter.modifyToolNames,
              ...ToolRouter.coreNames,
              ...ToolRouter.deviceNames,
              ...ToolRouter.workspaceNames,
              for (final tierTools in ToolRouter.tier2ByTrack.values)
                ...tierTools,
            }
            .where((name) => !name.startsWith('analyzer.'))
            .where((name) => !name.startsWith('memory_'))
            .where((name) => name != 'get_tool_result')
            .toSet();
    expect(
      tierNames.difference(known),
      isEmpty,
      reason: 'ToolRouter 分层集合引用了未注册的工具名',
    );

    // MCP 白名单：必须都是已注册工具（analyzer.* 由 AnalyzerToolNames 管理）。
    expect(
      McpHttpServer.exposedToolIds
          .where((name) => !name.startsWith('analyzer.'))
          .toSet()
          .difference(known),
      isEmpty,
      reason: 'MCP exposedToolIds 含未注册工具',
    );
  });

  test('buildToolDefinitions emits a schema for every registered tool', () {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: Assistant(
        id: 'all-tools',
        name: 'All',
        localToolIds: allLocalToolNames,
      ),
      supportsTools: true,
    );
    final schemaNames = definitions
        .map((def) => (def['function'] as Map)['name'].toString())
        .toSet();
    expect(
      allLocalToolNames.toSet().difference(schemaNames),
      isEmpty,
      reason: '注册的工具缺少 schema 定义',
    );
  });

  test('every declared tool name matches the gateway name pattern', () {
    // 回归锁：严格 OpenAI 兼容网关（deepseek/agnes）要求 function.name
    // 匹配 ^[a-zA-Z0-9_-]+$；analyzer.* 点号名曾漏进声明导致 HTTP 400
    // （tools[20].function.name invalid）。任何声明名不得含点号等非法字符。
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: Assistant(
        id: 'all-tools-plus-analyzer',
        name: 'All',
        localToolIds: [
          ...allLocalToolNames,
          'analyzer.open',
          'analyzer.global_search',
          'analyzer.find_field_usage',
          'analyzer.analyze_business_state',
        ],
      ),
      supportsTools: true,
    );
    final pattern = RegExp(r'^[a-zA-Z0-9_-]+$');
    for (final def in definitions) {
      final name = (def['function'] as Map)['name'].toString();
      expect(
        pattern.hasMatch(name),
        isTrue,
        reason: '工具名 "$name" 不符合网关 pattern ^[a-zA-Z0-9_-]+\$',
      );
    }
  });

  test('analyzer.* tools are declared when enabled in localToolIds', () {
    // 回归锁：analyzer.open/global_search/find_field_usage/business_state 的
    // handler 与 toolIds 均在，但 schema 声明层曾缺失。启用集含 analyzer.*
    // 时，buildToolDefinitions 必须输出发布名声明（analyzer_open 等——
    // 点号名会被严格网关 400 拒绝，声明必须用下划线发布名）。
    const analyzerInternal = <String>[
      'analyzer.open',
      'analyzer.global_search',
      'analyzer.find_field_usage',
      'analyzer.analyze_business_state',
    ];
    const analyzerPublished = <String>[
      'analyzer_open',
      'analyzer_global_search',
      'analyzer_find_field_usage',
      'analyzer_analyze_business_state',
    ];
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: Assistant(
        id: 'with-analyzer',
        name: 'Analyzer',
        localToolIds: [...allLocalToolNames, ...analyzerInternal],
      ),
      supportsTools: true,
    );
    final schemaNames = definitions
        .map((def) => (def['function'] as Map)['name'].toString())
        .toSet();
    expect(
      analyzerPublished.toSet().difference(schemaNames),
      isEmpty,
      reason: '启用的 analyzer.* 工具缺少 schema 声明（发布名）',
    );
    // 发布名必须是网关合法名（无点号）
    for (final name in analyzerPublished) {
      expect(
        RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(name),
        isTrue,
        reason: '$name 不符合网关工具名 pattern',
      );
    }
  });

  test('every registered local tool has a handler-table entry', () {
    final registryNames = LocalToolRegistry.specs
        .map((spec) => spec.name)
        .toSet();
    expect(
      registryNames.difference(LocalToolsService.handledToolNames),
      isEmpty,
      reason: '注册表工具缺少 handler-table 分发',
    );
  });

  test('schema-critical whitelist pins all strict-contract tools', () {
    // 回归锁（2026-09-15 审核）：schemaCriticalNames 是手写清单，已出过一次
    // 漏项故障（patch_apk_dex_strings 被懒加载砍成空参数，模型看不到参数
    // 只能靠猜）。mutation 工具与 analyzer 高阶 API 参数契约严格，缺一即
    // 报错，防止新增写工具时再漏登记。
    expect(
      ApkAgentPolicy.mutationToolNames.difference(
        ToolRouter.schemaCriticalNames,
      ),
      isEmpty,
      reason: 'mutation 工具未登记 schemaCriticalNames，agent 面会被懒加载砍参数',
    );
    const analyzerPublished = <String>{
      'analyzer_open',
      'analyzer_global_search',
      'analyzer_find_field_usage',
      'analyzer_analyze_business_state',
    };
    expect(
      analyzerPublished.difference(ToolRouter.schemaCriticalNames),
      isEmpty,
      reason: 'analyzer 高阶工具未登记 schemaCriticalNames',
    );
  });

  test('device-gated registry metadata is internally complete', () {
    expect(
      LocalToolRegistry.specs
          .where((spec) => spec.deviceGated)
          .map((spec) => spec.name),
      containsAll([
        LocalToolNames.screenTime,
        LocalToolNames.calendarQuery,
        LocalToolNames.calendarCreate,
      ]),
    );
  });

  test('MCP callable set = registry ∩ handlers − agent-only extensions', () {
    // 单一事实源回归锁：MCP 暴露名单由 mcpCallableToolNames 计算
    // （registry 的 mcpExposed/mcpOrder 死字段已删除——它只标了 24 个工具，
    // 与实际暴露面漂移，属误导性第二真相源）。
    final mcp = LocalToolsService.mcpCallableToolNames;
    // agent 专用扩展不得进入 MCP 面
    const agentOnly = <String>{
      LocalToolNames.askUser,
      LocalToolNames.textToSpeech,
      LocalToolNames.agentRuntimeGuide,
      LocalToolNames.apkSkill,
      LocalToolNames.apkKnowledge,
      LocalToolNames.installedSkills,
      // 第 72 项：运行时控制面 11 个工具只在 Agent 面发布。MCP 面的任务状态口
      // 已经是 mcp_task_status，再放一套 task_status 会出现两个互相打架的口径；
      // MCP 客户端要状态/产物就走 mcp_task_status + file/export_apk_report。
      ...LocalToolNames.runtimeControl,
      // 目标工具（2026-10-02）：改会话模式 = 运行时控制，同样只在 Agent 面发布。
      LocalToolNames.goalGet,
      LocalToolNames.goalCreate,
      LocalToolNames.goalUpdate,
    };
    expect(
      mcp.intersection(agentOnly),
      isEmpty,
      reason: 'agent 专用工具不得暴露到 MCP 面',
    );
    // 其余注册工具应全部可经 MCP 调用
    final registryNames = LocalToolRegistry.specs
        .map((spec) => spec.name)
        .toSet();
    expect(
      registryNames.difference(agentOnly).difference(mcp),
      isEmpty,
      reason: '非 agent 专用工具缺席 MCP 名单',
    );
  });
}
