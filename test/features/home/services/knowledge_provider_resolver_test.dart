import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/providers/agent_skill_provider.dart';
import 'package:solab/core/providers/world_book_provider.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

import '../../../support/business_test_harness.dart';

/// 报告 ⑤-b 守护：知识书 / 已装技能 / 指令注入三个 provider 必须在**两条真实链路**
/// 上都接得上。
///
/// 病根：这些工具读 `ToolContext` 上的可选 provider，而端内 Agent 面只传了
/// chatService、MCP 面的对应 getter 从未 configure → 真机上一律回
/// `world_book_unavailable` / `skill_store_unavailable`，功能做了却用不了。
/// 修法是进程级兜底 resolver（在 main.dart 的实例化点登记）。
///
/// 断言用「编码后的原文」而不是形状：分发咽喉会把 handler 的扁平
/// `{'error': ...}` 归一成结构化错误包，两处都该认，不让测试绑死形状。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BusinessTestHarness harness;

  setUp(() async {
    harness = await BusinessTestHarness.create();
  });

  tearDown(() async {
    LocalToolsService.agentSkillResolver = null;
    LocalToolsService.worldBookResolver = null;
    LocalToolsService.instructionInjectionResolver = null;
    await harness.close();
  });

  Future<String> call(String tool, Map<String, dynamic> args) async {
    final assistant = Assistant(
      id: 'resolver-test',
      name: 'resolver-test',
      localToolIds: <String>[tool],
    );
    final raw = await LocalToolsService.tryHandleToolCall(
      tool,
      args,
      assistant,
      analyzerContextKey: 'app',
    );
    expect(raw, isNotNull, reason: '$tool 没被分发（schema 或开关问题）');
    return raw!;
  }

  test('没登记兜底时：如实报 store 不可用（不假装成功）', () async {
    final raw = await call(LocalToolNames.installedSkills, <String, dynamic>{
      'topics': <String>['反调试'],
    });
    // 形状可能是扁平 {'error': ...}、{'code': ...}，或咽喉归一后的嵌套包；
    // 三种都该在原文里出现这个码，所以按原文断言，不绑形状。
    expect(raw, contains('skill_store_unavailable'));
    expect(raw, isNot(contains('"recoverable":true')));
  });

  test('登记兜底后：get_installed_skills 真的查技能库（不再报不可用）', () async {
    LocalToolsService.agentSkillResolver = () =>
        AgentSkillProvider(preferences: harness.preferences);
    final raw = await call(LocalToolNames.installedSkills, <String, dynamic>{
      'topics': <String>['反调试'],
    });
    expect(
      raw,
      isNot(contains('skill_store_unavailable')),
      reason: '兜底注入后必须真的执行查询，而不是继续报环境不可用',
    );
  });

  test('登记兜底后：get_apk_knowledge 真的查知识书（不再报不可用）', () async {
    LocalToolsService.worldBookResolver = () =>
        WorldBookProvider(preferences: harness.preferences);
    final raw = await call(LocalToolNames.apkKnowledge, <String, dynamic>{
      'topics': <String>['会员校验'],
    });
    expect(
      raw,
      isNot(contains('world_book_unavailable')),
      reason: '兜底注入后知识书查询应当真的执行',
    );
  });
}
