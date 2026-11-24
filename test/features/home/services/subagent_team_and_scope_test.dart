import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_run_monitor.dart';
import 'package:solab/features/home/services/subagent_runner.dart';
import 'package:solab/features/home/services/subagent_team.dart';
import 'package:solab/features/home/services/subagent_tool_handler.dart';

/// 子代理的能力边界与专家团编排（用户 2026-09-28 的两条要求）：
/// 「各司其职」——开发助手派不出带 APK 工具的子代理，反之亦然；
/// 「专家团」——多角色协作、依赖成链、写范围重叠自动串行。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 开发助手的工具集（与 BuiltinDevAssistant.toolIds 同源）。
  /// 2026-11-24（v111）：路由工具已删除，不再列入。
  const devTools = <String>{
    LocalToolNames.workspacePolicy,
    LocalToolNames.file,
    LocalToolNames.todoWrite,
    LocalToolNames.todoRead,
    LocalToolNames.subagent,
    LocalToolNames.agentRuntimeGuide,
  };

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SessionModeRuntime.reset();
  });

  tearDown(() {
    SessionModeRuntime.reset();
  });

  group('各司其职：类别 ∩ 当前助手的工具', () {
    test('只读类别现在真的能读文件（此前 file 一个类别都不授予）', () {
      final read = SubAgentRegistry.toolNamesFor(
        <SubAgentCategory>{SubAgentCategory.read},
      );
      expect(read, contains(LocalToolNames.file));
      expect(read, contains(LocalToolNames.todoRead));
      final write = SubAgentRegistry.toolNamesFor(
        <SubAgentCategory>{SubAgentCategory.write},
      );
      expect(write, contains(LocalToolNames.file));
      expect(write, contains(LocalToolNames.todoWrite));
    });

    test('开发助手派子代理：拿不到任何 APK 工具', () {
      final grant = SubAgentRegistry.toolNamesFor(
        <SubAgentCategory>{SubAgentCategory.read, SubAgentCategory.write},
        allowed: devTools,
      );
      expect(grant, contains(LocalToolNames.file));
      expect(grant, contains(LocalToolNames.todoWrite));
      for (final apkTool in <String>[
        LocalToolNames.apkSign,
        LocalToolNames.dexSearch,
        LocalToolNames.soAnalyze,
        LocalToolNames.apkPatchDex,
        LocalToolNames.frida,
      ]) {
        expect(grant, isNot(contains(apkTool)), reason: apkTool);
      }
    });

    test('SoLab 派子代理：APK 工具在，开发助手独有的工作区策略也在', () {
      const solabTools = <String>{
        LocalToolNames.apkSign,
        LocalToolNames.dexSearch,
        LocalToolNames.file,
        LocalToolNames.todoWrite,
      };
      final grant = SubAgentRegistry.toolNamesFor(
        <SubAgentCategory>{SubAgentCategory.read, SubAgentCategory.write},
        allowed: solabTools,
      );
      expect(grant, contains(LocalToolNames.apkSign));
      expect(grant, contains(LocalToolNames.dexSearch));
      // 助手没声明的工具一样拿不到。
      expect(grant, isNot(contains(LocalToolNames.soAnalyze)));
    });

    testWidgets('只读子代理借 file 写盘会被拦，读类动作放行', (tester) async {
      final calls = <String>[];
      var steps = 0;
      final driver = SubAgentLoopDriver(
        allowedToolIds: devTools,
        step: ({required messages, required tools}) async {
          if (steps++ > 0) return const SubAgentStep(text: '完成');
          return SubAgentStep(toolCalls: <SubAgentToolCall>[
            const SubAgentToolCall(
              id: 'c1',
              name: LocalToolNames.file,
              arguments: <String, dynamic>{
                'action': 'write',
                'path': 'a.txt',
                'content': 'x',
                'dryRun': false,
              },
            ),
          ]);
        },
        invokeTool: (name, args) async {
          calls.add(name);
          return '{"ok":true}';
        },
        definitionFor: (name) => <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{'name': name},
        },
      );
      final result = await runSubAgentLoop(
        driver: driver,
        categories: const <SubAgentCategory>{SubAgentCategory.read},
        maxSteps: 3,
        timeoutMs: 5000,
        systemPrompt: 's',
        userPrompt: 'u',
      );
      expect(calls, isEmpty, reason: '只读子代理的写类调用不该真的执行');
      expect(result.status, SubAgentStatus.ok);
    });
  });

  group('专家团编排', () {
    test('依赖链按波次执行，无依赖的成员同波并行', () {
      final waves = planTeamWaves(const <SubAgentTeamMember>[
        SubAgentTeamMember(name: 'a', agent: 'x', task: 't', writeScope: <String>['src/a']),
        SubAgentTeamMember(name: 'b', agent: 'x', task: 't', writeScope: <String>['src/b']),
        SubAgentTeamMember(name: 'c', agent: 'x', task: 't', blockedBy: <String>['a']),
      ]);
      // 同一波的 lane 内成员并行：a 与 b 写范围不重叠 → 同一条 lane。
      expect(waves.first.single.length, 2, reason: 'a 与 b 写范围不重叠 → 同波并行');
      expect(waves.first.single.map((member) => member.name), <String>['a', 'b']);
      expect(waves.last.single.single.name, 'c', reason: 'c 等 a 完成 → 下一波');
    });

    test('写范围重叠 → 分到不同 lane（串行）', () {
      final waves = planTeamWaves(const <SubAgentTeamMember>[
        SubAgentTeamMember(name: 'a', agent: 'x', task: 't', writeScope: <String>['src/']),
        SubAgentTeamMember(name: 'b', agent: 'x', task: 't', writeScope: <String>['src/ui/']),
      ]);
      expect(waves.single.length, 2, reason: '重叠的写范围必须分 lane 串行');
    });

    test('依赖成环给结构化错误而不是死循环', () {
      expect(
        () => planTeamWaves(const <SubAgentTeamMember>[
          SubAgentTeamMember(name: 'a', agent: 'x', task: 't', blockedBy: <String>['b']),
          SubAgentTeamMember(name: 'b', agent: 'x', task: 't', blockedBy: <String>['a']),
        ]),
        throwsA(isA<StateError>()),
      );
    });

    testWidgets('团队跑完后：成员各自状态 + 合并报告 + 下游能看到上游结论', (tester) async {
      final prompts = <String>[];
      final runner = SubAgentRunner();
      runner.generator = ({
        required prompt,
        required systemPrompt,
        required conversationId,
      }) async {
        prompts.add(prompt);
        return '结论 ${prompts.length}';
      };
      const members = <SubAgentTeamMember>[
        SubAgentTeamMember(name: '调研', agent: '调研员', task: '看看现状'),
        SubAgentTeamMember(name: '复核', agent: '审核员', task: '复核一下', blockedBy: <String>['调研']),
      ];
      final outcome = await runSubAgentTeam(
        teamName: '测试团',
        goal: '把登录页改好',
        members: members,
        definitions: <String, SubAgentDefinition>{
          '调研员': SubAgentRegistry.devResearcher,
          '审核员': SubAgentRegistry.devReviewer,
        },
        runner: runner,
        conversationId: 'c-team',
      );
      final json = outcome.toJson();
      expect(json['ok'], isTrue);
      expect((json['members'] as List).length, 2);
      expect(json['merged'], contains('调研'));
      expect(json['merged'], contains('复核'));
      expect(
        prompts.last,
        allOf(contains('Team goal:'), contains('结论 1')),
        reason: '下游成员要能看到上游结论（简化 mailbox）',
      );
    });

    test('中止：余下成员不再派发，警告里点名', () async {
      SubAgentRunMonitor.instance.clear();
      final runner = SubAgentRunner();
      var stepCalls = 0;
      runner.loopDriver = SubAgentLoopDriver(
        step: ({required messages, required tools}) async {
          stepCalls++;
          return SubAgentStep(
            toolCalls: [
              SubAgentToolCall(
                id: 'c1',
                name: LocalToolNames.todoRead,
                arguments: const <String, dynamic>{},
              ),
            ],
          );
        },
        invokeTool: (name, args) async {
          // 第一个成员的工具执行期间，用户按了「中止」。
          for (final run in SubAgentRunMonitor.instance.active) {
            SubAgentRunMonitor.instance.requestCancel(run.id);
          }
          return '{"ok":true}';
        },
        definitionFor: (name) => <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{'name': name, 'parameters': <String, dynamic>{}},
        },
      );
      const members = <SubAgentTeamMember>[
        SubAgentTeamMember(name: '调研', agent: '调研员', task: '看看现状'),
        SubAgentTeamMember(name: '复核', agent: '审核员', task: '复核一下', blockedBy: <String>['调研']),
      ];
      final outcome = await runSubAgentTeam(
        teamName: '测试团',
        goal: '把登录页改好',
        members: members,
        definitions: <String, SubAgentDefinition>{
          '调研员': SubAgentRegistry.devResearcher,
          '审核员': SubAgentRegistry.devReviewer,
        },
        runner: runner,
        conversationId: 'c-team-cancel',
      );
      expect(outcome.members.length, 1, reason: '中止后第二波成员不该被派发');
      expect(outcome.members.single.member.name, '调研');
      expect(outcome.members.single.outcome.status, SubAgentStatus.cancelled);
      expect(outcome.ok, isFalse);
      expect(stepCalls, 1);
      expect(
        outcome.warnings.join('\n'),
        allOf(
          contains('The user aborted this expert-team run'),
          contains('复核'),
        ),
      );
      expect(SubAgentRunMonitor.instance.hasActive, isFalse);
    });
  });

  group('subagent 工具的派发前预检', () {
    test('开发助手派逆向域子代理 → 结构化拒绝并说明原因', () async {
      final handler = SubAgentToolHandler();
      final raw = await handler.handle(
        const <String, dynamic>{'agent': '逆向分析员', 'task': '看看这个包'},
        conversationId: 'c1',
        allowedToolIds: devTools,
        domain: SubAgentDomain.dev,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['ok'], isFalse);
      expect(decoded['error'], 'subagent_domain_mismatch');
      expect('${decoded['message']}', contains('reverse-engineering domain'));
    });

    test('名单面双向隔离：逆向助手点开发域角色 / 开发助手点 apk-team 都拒绝', () async {
      final handler = SubAgentToolHandler();
      // 逆向助手（apk 域）点名开发域「调研员」。
      final byAgent = await handler.handle(
        const <String, dynamic>{'agent': '调研员', 'task': '读一下代码'},
        conversationId: 'c1',
        domain: SubAgentDomain.apk,
      );
      final decodedAgent = jsonDecode(byAgent) as Map<String, dynamic>;
      expect(decodedAgent['ok'], isFalse);
      expect(decodedAgent['error'], 'subagent_domain_mismatch');
      expect('${decodedAgent['message']}', contains('development domain'));

      // 开发助手（dev 域）点名逆向域预置团 apk-team。
      final byTeam = await handler.handle(
        const <String, dynamic>{'team': 'apk-team', 'task': '分析这个包'},
        conversationId: 'c1',
        domain: SubAgentDomain.dev,
      );
      final decodedTeam = jsonDecode(byTeam) as Map<String, dynamic>;
      expect(decodedTeam['ok'], isFalse);
      expect(decodedTeam['error'], 'team_domain_mismatch');
      expect(decodedTeam['availableTeams'], contains('dev-team'));
      expect(decodedTeam['availableTeams'], isNot(contains('apk-team')));
    });

    test('availableAgents 按域过滤：开发助手只看到通用+开发域角色', () async {
      final handler = SubAgentToolHandler();
      final raw = await handler.handle(
        const <String, dynamic>{'agent': '不存在的人', 'task': '做事'},
        conversationId: 'c1',
        domain: SubAgentDomain.dev,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['error'], 'unknown_subagent');
      final available = (decoded['availableAgents'] as List).cast<String>();
      expect(available, containsAll(<String>['general', 'researcher', 'implementer', 'reviewer']));
      expect(available, isNot(contains('analyst')));
      expect(available, isNot(contains('patcher')));
      expect(available, isNot(contains('verifier')));
    });

  _reportFixes();

    test('写类子代理开了「需要确认」：非 /goal 模式派不出去', () async {
      final handler = SubAgentToolHandler();
      final raw = await handler.handle(
        const <String, dynamic>{'agent': '实现者', 'task': '改个文件'},
        conversationId: 'c1',
        allowedToolIds: devTools,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['ok'], isFalse);
      expect(decoded['error'], 'subagent_approval_required');
      expect('${decoded['message']}', contains('/goal'));
    });

    test('专家团：成员太多 / 未知团队都给结构化错误', () async {
      final handler = SubAgentToolHandler();
      final tooMany = await handler.handle(
        <String, dynamic>{
          'team': '临时',
          'task': '目标',
          'members': <Map<String, dynamic>>[
            for (var i = 0; i < 5; i++)
              <String, dynamic>{'name': 'm$i', 'agent': '调研员', 'task': 't'},
          ],
        },
        conversationId: 'c1',
        allowedToolIds: devTools,
      );
      expect(
        (jsonDecode(tooMany) as Map<String, dynamic>)['error'],
        'team_too_large',
      );

      final unknown = await handler.handle(
        const <String, dynamic>{'team': 'nope', 'task': '目标'},
        conversationId: 'c1',
        allowedToolIds: devTools,
      );
      final decoded = jsonDecode(unknown) as Map<String, dynamic>;
      expect(decoded['error'], 'unknown_team');
      expect(decoded['availableTeams'], contains('dev-team'));
    });

    test('开发助手跑开发专家团：成员按链执行并返回合并报告', () async {
      final runner = SubAgentRunner();
      var calls = 0;
      runner.generator = ({
        required prompt,
        required systemPrompt,
        required conversationId,
      }) async {
        calls++;
        return '第 $calls 棒结论';
      };
      final handler = SubAgentToolHandler(runner: runner);
      SessionModeRuntime.apply(
        'c1',
        const SessionModePolicy(mode: SessionMode.goal, goal: '改好登录页'),
      );
      final raw = await handler.handle(
        const <String, dynamic>{'team': 'dev-team', 'task': '把登录页的错误提示改清楚'},
        conversationId: 'c1',
        allowedToolIds: devTools,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['ok'], isTrue, reason: '$decoded');
      expect((decoded['members'] as List).length, 3);
      expect(decoded['merged'], contains('第 3 棒结论'));
      expect(calls, 3);
    });
  });
}

/// 真机实测缺陷报告（v4，2026-10-01）里团队侧的修复契约。
void _reportFixes() {
  group('实测报告修复（C1/B3/E1）', () {
    test('C1：只读成员不参与写范围重叠判定，同波并行', () {
      final members = <SubAgentTeamMember>[
        const SubAgentTeamMember(name: 'a', agent: 'researcher', task: 't'),
        const SubAgentTeamMember(name: 'b', agent: 'researcher', task: 't'),
      ];
      // 都不在 writableNames（= 只读）→ 同一 lane，并行。
      final readWaves = planTeamWaves(members, writableNames: const <String>{});
      expect(readWaves.single, hasLength(1), reason: '只读成员不该被串行');
      expect(readWaves.single.single, hasLength(2));

      // 都是写类且都没写范围 → 写范围重叠，分 lane 串行（旧行为保持）。
      final writeWaves =
          planTeamWaves(members, writableNames: const <String>{'a', 'b'});
      expect(writeWaves.single, hasLength(2), reason: '写类重叠才串行');
    });

    test('B3：部分成功带 partial 与 succeeded/failed 名单', () {
      final ok = SubAgentTeamMemberResult(
        member: const SubAgentTeamMember(name: '快', agent: 'researcher', task: 't'),
        definition: SubAgentRegistry.devResearcher,
        outcome: const SubAgentOutcome(status: SubAgentStatus.ok, text: '结论'),
      );
      final slow = SubAgentTeamMemberResult(
        member: const SubAgentTeamMember(name: '慢', agent: 'researcher', task: 't'),
        definition: SubAgentRegistry.devResearcher,
        outcome: const SubAgentOutcome(
          status: SubAgentStatus.timeout,
          error: '超时',
        ),
      );
      final outcome = SubAgentTeamOutcome(
        teamName: 't',
        members: <SubAgentTeamMemberResult>[ok, slow],
        merged: '合并文本',
      );
      final json = outcome.toJson();
      expect(json['ok'], isFalse, reason: 'ok 语义不变：全员成功才 true');
      expect(json['partial'], isTrue, reason: '部分成功必须可识别');
      expect(json['succeeded'], <String>['快']);
      expect(json['failed'], <String>['慢']);
      expect(json['merged'], '合并文本', reason: '可用结论不能被吞');
    });

    test('E1：团队成员带 grantedTools（与单发同名字段）', () {
      final result = SubAgentTeamMemberResult(
        member: const SubAgentTeamMember(name: 'r', agent: 'researcher', task: 't'),
        definition: SubAgentRegistry.devResearcher,
        outcome: const SubAgentOutcome(status: SubAgentStatus.ok),
      );
      final json = result.toJson();
      expect(json['grantedTools'], isA<List<dynamic>>());
      expect((json['grantedTools'] as List), isNotEmpty);
    });
  });
}
