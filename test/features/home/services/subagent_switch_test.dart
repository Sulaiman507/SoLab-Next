import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/local_tools/local_tool_registry.dart';
import 'package:solab/features/home/services/agent_delegation_policy.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_tool_handler.dart';
import 'package:solab/features/home/services/tool_handler_service.dart'
    show ToolLoadPolicy;
import 'package:solab/features/home/services/tool_router.dart';
import 'package:solab/features/home/services/tool_load_policy.dart';

/// 第 67 项（2026-09-29 用户反馈：「子智能体，专家团没有开关，对话模型不会
/// 主动调用？看看参考项目如何处理的」）。
///
/// 参考实现 deepseek-harness 把「能不能派」做成开关/部署组合（\`tool-subagent\`
/// 的 provider 生命周期、\`maxDepth\`），把「什么时候派」做成固定
/// system-prompt 段（\`TOOL_SUBAGENT\` / \`TEAM_POLICY\`）。这里锁住本仓的对应
/// 事实：①开关看得见、点得动（工具开关页有子代理行）；②专家团开关在 schema
/// 与执行期两道都生效（关掉后模型看不到 team/members，带老参数来也会被结构化
/// 拒绝）；③模型可见的派发策略段有三态，且它点名的 \`subagent\` 真存在。
void main() {
  // 未知团队那条反证会走到 SubAgentTeamRegistry（读 SharedPreferences）。
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Assistant assistant({bool teams = true}) => Assistant(
    id: 'switch-test',
    name: 'Switch Test',
    localToolIds: const <String>[LocalToolNames.subagent],
    subagentTeamsEnabled: teams,
  );

  Map<String, dynamic> subagentParameters(Assistant a) {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: a,
      supportsTools: true,
    );
    final definition = definitions.firstWhere(
      (item) => (item['function'] as Map)['name'] == LocalToolNames.subagent,
    );
    final function = definition['function'] as Map;
    return (function['parameters'] as Map)['properties'] as Map<String, dynamic>;
  }

  String subagentDescription(Assistant a) {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: a,
      supportsTools: true,
    );
    final definition = definitions.firstWhere(
      (item) => (item['function'] as Map)['name'] == LocalToolNames.subagent,
    );
    return (definition['function'] as Map)['description'] as String;
  }

  group('第 67 项：派发开关', () {
    test('策略段承诺的工具在闲聊轮也真实挂载（真机实测回归 2026-09-29）', () {
      // 实测缺陷：开发助手普通轮（非 apk_task）模型收到的工具面只有 Tier0
      // 基础设施（route_task/memory/…），subagent/todo_write/todo_read/file
      // 一个都没有——但能力策略段照助手配置承诺了可派发。模型于是向用户
      // 「空头承诺派子代理」。锁三面：
      // ① 轻轮（light）：coreNames 起步，必须含四工具；
      const casualText = '帮我把登录页改好看一点';
      final light = ToolRouter.resolveForExpansion(
        initialPolicy: ToolLoadPolicy.light,
        expansion: ToolExpansion(apkTask: false),
        userText: casualText,
      );
      expect(light, containsAll(<String>[
        LocalToolNames.subagent,
        LocalToolNames.todoWrite,
        LocalToolNames.todoRead,
        LocalToolNames.file,
      ]), reason: '轻轮工具面');

      // ② apk_task 轮：tier0 常驻集合同样包含；
      expect(
        ToolExpansion(apkTask: true).names(),
        containsAll(<String>[
          LocalToolNames.subagent,
          LocalToolNames.todoWrite,
          LocalToolNames.todoRead,
          LocalToolNames.file,
        ]),
        reason: 'apk_task 轮工具面',
      );

      // ③ 纯闲聊（none）：零工具零声明——策略段同步静默由
      // message_builder_service_test 锁（toolPolicy=none 不注入 capabilityHint）。
      expect(
        ToolRouter.resolveForExpansion(
          initialPolicy: ToolLoadPolicy.none,
          expansion: ToolExpansion(apkTask: false),
          userText: '你好',
        ),
        isEmpty,
      );
    });

    test('工具开关页有子代理行：开关不是只能改代码的摆设', () {
      final metadata = LocalToolRegistry.uiMetadata;
      expect(metadata.containsKey(LocalToolNames.subagent), isTrue);
      expect(metadata[LocalToolNames.subagent]!.title, isNotEmpty);
    });

    test('专家团开关在 schema 里生效：关掉后没有 team / members', () {
      final on = subagentParameters(assistant());
      expect(
        on.keys,
        containsAll(<String>['agent', 'task', 'team', 'members']),
      );

      final off = subagentParameters(assistant(teams: false));
      expect(off.keys, containsAll(<String>['agent', 'task']));
      expect(off.containsKey('team'), isFalse);
      expect(off.containsKey('members'), isFalse);
    });

    test('描述随开关改口径：关团时不再教模型用团形态', () {
      expect(subagentDescription(assistant()), contains('expert team'));
      final off = subagentDescription(assistant(teams: false));
      expect(off, contains('turned off'));
      expect(off, isNot(contains('expert team — pass team')));
    });

    test('执行期第二道闸：带 team / members 的老参数被结构化拒绝', () async {
      final handler = SubAgentToolHandler();
      final byTeam =
          jsonDecode(
                await handler.handle(
                  const <String, dynamic>{'team': 'dev-team', 'task': '目标'},
                  conversationId: 'c1',
                  teamsEnabled: false,
                ),
              )
              as Map<String, dynamic>;
      expect(byTeam['ok'], isFalse);
      expect(byTeam['error'], 'teams_disabled');
      expect('${byTeam['message']}', contains('专家团'));
      expect(byTeam['nextActions'], isNotEmpty);

      final byMembers =
          jsonDecode(
                await handler.handle(
                  <String, dynamic>{
                    'members': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'name': 'm',
                        'agent': '调研员',
                        'task': 't',
                      },
                    ],
                    'task': '目标',
                  },
                  conversationId: 'c1',
                  teamsEnabled: false,
                ),
              )
              as Map<String, dynamic>;
      expect(byMembers['error'], 'teams_disabled');

      // 同一条调用在开关打开时不该被这道闸拦下（未知团队另有结构化错误）。
      final on =
          jsonDecode(
                await handler.handle(
                  const <String, dynamic>{'team': 'nope', 'task': '目标'},
                  conversationId: 'c1',
                ),
              )
              as Map<String, dynamic>;
      expect(on['error'], 'unknown_team');
    });

    test('策略段三态：没挂工具=空串，开团含团纪律，关团只剩单发', () {
      expect(
        AgentDelegationPolicy.hintFor(subagentEnabled: false, teamsEnabled: true),
        isEmpty,
      );

      final withTeams = AgentDelegationPolicy.hintFor(
        subagentEnabled: true,
        teamsEnabled: true,
      );
      expect(withTeams, contains('subagent'));
      expect(withTeams, contains('dev-team'));
      expect(withTeams, contains('Start independent delegations together'));

      final singleOnly = AgentDelegationPolicy.hintFor(
        subagentEnabled: true,
        teamsEnabled: false,
      );
      expect(singleOnly, contains('subagent'));
      expect(singleOnly, contains('turned off'));
      expect(singleOnly, isNot(contains('dev-team')));
    });

    test('策略段按域注入预置团（各司其职）：开发域只提 dev-team，逆向域只提 apk-team', () {
      final dev = AgentDelegationPolicy.hintFor(
        subagentEnabled: true,
        teamsEnabled: true,
        domain: SubAgentDomain.dev,
      );
      expect(dev, contains('dev-team'));
      expect(dev, isNot(contains('apk-team')));

      final apk = AgentDelegationPolicy.hintFor(
        subagentEnabled: true,
        teamsEnabled: true,
        domain: SubAgentDomain.apk,
      );
      expect(apk, contains('apk-team'));
      expect(apk, isNot(contains('dev-team')));
    });

    test('助手 → 域映射：内置两助手各归各域，自建助手 any', () {
      expect(
        SubAgentRegistry.domainForAssistant(
          const Assistant(id: 'builtin-apk-mod', name: '逆向助手'),
        ),
        SubAgentDomain.apk,
      );
      expect(
        SubAgentRegistry.domainForAssistant(
          const Assistant(id: 'builtin-dev-agent', name: '开发助手'),
        ),
        SubAgentDomain.dev,
      );
      expect(
        SubAgentRegistry.domainForAssistant(const Assistant(id: 'mine', name: '自建')),
        SubAgentDomain.any,
      );
      expect(SubAgentRegistry.domainForAssistant(null), SubAgentDomain.any);
    });

    test('schema 名单面按域：开发助手看不到逆向角色与 apk-team', () {
      final devAssistant = assistant().copyWith(
        id: 'builtin-dev-agent',
        name: '开发助手',
      );
      final devProps = subagentParameters(devAssistant);
      final agentDesc =
          (devProps['agent'] as Map)['description'].toString();
      expect(agentDesc, contains('调研员'));
      expect(agentDesc, isNot(contains('逆向分析员')));
      expect(agentDesc, isNot(contains('补丁执行员')));
      final teamDesc = (devProps['team'] as Map)['description'].toString();
      expect(teamDesc, contains('dev-team'));
      expect(teamDesc, isNot(contains('apk-team')));

      final apkAssistant = assistant().copyWith(
        id: 'builtin-apk-mod',
        name: '逆向助手',
      );
      final apkProps = subagentParameters(apkAssistant);
      final apkAgentDesc =
          (apkProps['agent'] as Map)['description'].toString();
      expect(apkAgentDesc, contains('逆向分析员'));
      expect(apkAgentDesc, isNot(contains('调研员')));
      final apkTeamDesc = (apkProps['team'] as Map)['description'].toString();
      expect(apkTeamDesc, contains('apk-team'));
      expect(apkTeamDesc, isNot(contains('dev-team')));
    });

    test('助手字段持久化：copyWith / toJson / fromJson 都保住专家团开关', () {
      expect(assistant().subagentTeamsEnabled, isTrue);
      expect(assistant(teams: false).subagentTeamsEnabled, isFalse);
      expect(
        assistant().copyWith(subagentTeamsEnabled: false).subagentTeamsEnabled,
        isFalse,
      );
      expect(assistant(teams: false).copyWith().subagentTeamsEnabled, isFalse);

      final encoded = assistant(teams: false).toJson();
      expect(encoded['subagentTeamsEnabled'], isFalse);
      final roundTrip = Assistant.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(encoded)) as Map),
      );
      expect(roundTrip.subagentTeamsEnabled, isFalse);
      expect(
        Assistant.fromJson(<String, dynamic>{
          'id': 'a',
          'name': 'n',
        }).subagentTeamsEnabled,
        isTrue,
      );
    });
  });
}
