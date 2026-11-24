import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';

void main() {
  test('Agent 与 MCP 原样复用同一判断和结果预算契约', () {
    expect(
      AssistantProvider.apkModSystemPrompt,
      contains(ApkAgentPolicy.sharedDecisionPolicy),
    );
    expect(
      McpHttpServer.mcpInstructions,
      contains(ApkAgentPolicy.sharedDecisionPolicy),
    );
    // v6（2026-09-18 提示词精简）：13 条压到 8 条，但 v5 那七条纪律（同轮批
    // 探针 / 思考纪律 / 状态口径 / 写后回读 / 失败封顶 / 结论引用 / 反奉承）
    // 逐条保留——只是措辞更短，不是被弱化，这里按新措辞继续锁。
    expect(ApkAgentPolicy.version, 'evidence-composition-v6');
    final policy = ApkAgentPolicy.sharedDecisionPolicy;
    expect(policy, contains('run independent read-only probes in one round'));
    expect(policy, contains('Three consecutive failures of the same tool'));
    expect(policy, contains('Analyzed / Located / dryRun'));
    expect(policy, contains('read the changed location back'));
    expect(policy, contains('carries a locator'));
    expect(policy, contains('Familiarity is a hypothesis, not evidence'));
    // 预算契约 2026-08-28 拆分：App 内 LLM 面保持 16KB 内联 + 续读（省
    // token）；MCP 面消费方多为程序型 Agent 且无续读工具，提到 512KB
    // （= ToolHandlerService 结果存储上限）保证尾部可达，超限才截断。
    expect(McpHttpServer.maxResultChars, 512 * 1024);
    expect(
      ApkAgentPolicy.maxVisibleToolResultChars,
      16000,
      reason: 'App 内联阈值独立演进；若调整需同步核对 get_tool_result 续读体验',
    );
  });

  test('互斥双模分区：MCP=执行核心，agent 上下文/技能扩展留在 Agent', () {
    final agentTools = AssistantProvider.apkModToolIds.toSet();
    final mcpTools = McpHttpServer.exposedToolIds.toSet();

    // 共享执行核心：MCP ⊆ Agent，同一 handler 表与 schema 生成器。
    //
    // 唯一豁免是 phone_control：无障碍读屏是隐私敏感工具，必须由用户在助手
    // 的本地工具里显式授权（local_tool_toggle.dart:46-62 —— 先走
    // PhoneControlSettingsPage 让用户确认并开启无障碍服务，返回 true 才把 id
    // 写进 localToolIds）。因此它不能出现在内置助手默认清单里；用户授权后
    // agent 面照样拿得到。豁免集合写死为恰好这一个：既解释现状，又继续拦住
    // 新的漂移（任何新工具只上 MCP 不上 agent 面会立刻红）。
    expect(
      mcpTools.difference(agentTools),
      <String>{LocalToolNames.phoneControl},
      reason: 'MCP 面不得出现 agent 面拿不到的工具；'
          '唯一豁免是需要用户显式授权的 phone_control',
    );
    expect(
      agentTools,
      containsAll(<String>{
        LocalToolNames.apkPatchMemory,
        LocalToolNames.apkNoteRead,
      }),
    );
    // 分区红线：Agent 独有的上下文/技能扩展与 UI 交互工具不出 MCP 面。
    // （2026-11-24 v111：路由层删除后，路由工具的 agentContextTools
    // 随之消失；分区本身仍由以下断言锁定。）
    expect(mcpTools, isNot(contains(LocalToolNames.askUser)));
    expect(mcpTools, isNot(contains(LocalToolNames.agentRuntimeGuide)));
    expect(mcpTools, isNot(contains(LocalToolNames.apkSkill)));
    expect(mcpTools, isNot(contains(LocalToolNames.apkKnowledge)));
    expect(mcpTools, isNot(contains(LocalToolNames.installedSkills)));
    // 真机实测缺陷回归锁：外部 Agent 必须能按文件指纹识别「已验证成品
    // 基线」，否则会从原始包重做（2026-08-28 万能乐器模拟器会话）。
    // 补丁经验/笔记是改包工作流的状态件，归共享执行核心而非助手记忆。
    expect(
      mcpTools,
      contains(LocalToolNames.apkPatchMemory),
      reason: 'get_apk_patch_memory(lookupArtifactPath) 是 MCP 面唯一的成品指纹反查入口',
    );
    expect(mcpTools, contains(LocalToolNames.apkSavePatchMemory));
    expect(mcpTools, contains(LocalToolNames.apkRecordPatchVerification));
    expect(mcpTools, contains(LocalToolNames.apkNoteWrite));
  });
}
