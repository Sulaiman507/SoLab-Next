import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/slash_commands.dart';
import 'package:solab/features/home/services/todo_store.dart';
import 'package:solab/features/home/services/todo_tool_handler.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('会话模式策略（斜杠命令的模式语义）', () {
    test('变更类工具名单只列一处，且都真实存在（工具改名后必须同步）', () {
      final unknown = kMutatingToolNames.where((name) => !LocalToolNames.all.contains(name));
      expect(unknown, isEmpty, reason: 'kMutatingToolNames 里有未登记的工具名：$unknown');
    });

    test('build 允许改动且不跳过审批', () {
      const policy = SessionModePolicy(mode: SessionMode.build);
      expect(policy.allowsMutation, isTrue);
      expect(policy.bypassesApproval, isFalse);
      expect(policy.denyReason(LocalToolNames.apkSign), isNull);
      // 2026-10-03：build 模式注入「大目标可自启用目标模式」的契约
      // （参考项目里模型能自己开目标模式），不再是空串。
      expect(policy.promptHint, contains('[启用目标模式]'));
    });

    test('plan 只读：产物类工具被执行期拦下；文档与待办放行（用户要求能建文档/待办）', () {
      const policy = SessionModePolicy(mode: SessionMode.plan);
      expect(policy.allowsMutation, isFalse);
      final denial = policy.denyReason(LocalToolNames.apkSign);
      expect(denial, isNotNull);
      expect(denial!['error'], 'plan_mode_readonly');
      expect(
        denial['message'],
        contains('/build'),
        reason: '拒绝文案必须点名真实出口 /build（历史文案谎称「直接说事」就能退出）',
      );
      expect(policy.denyReason(LocalToolNames.soAnalyze), isNull);
      // 文档、笔记、待办在计划模式下必须可用。
      expect(policy.denyReason(LocalToolNames.file), isNull);
      expect(policy.denyReason(LocalToolNames.apkNoteWrite), isNull);
      expect(policy.denyReason(LocalToolNames.todoWrite), isNull);
      // 用户 2026-09-29：要确保真的会生成计划——提示段必须带产出规格
      // （分步、落成文档、todo 登记、声明未执行），不是一句"出个计划"的空约束。
      // 2026-11-24：提示段在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(
        policy.promptHint,
        allOf(
          contains('step by step'),
          contains('file'),
          contains('plans/'),
          contains('todo_write'),
          contains('not yet executed'),
        ),
      );
    });

    test('plan 从工具面摘掉产物类工具；goal 不动工具面', () {
      final definitions = <Map<String, dynamic>>[
        {
          'function': {'name': LocalToolNames.apkSign}
        },
        {
          'function': {'name': LocalToolNames.soAnalyze}
        },
      ];
      const plan = SessionModePolicy(mode: SessionMode.plan);
      final filtered = plan.filterDefinitions(definitions);
      expect(filtered.length, 1);
      expect((filtered.single['function'] as Map)['name'], LocalToolNames.soAnalyze);

      const goal = SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好');
      expect(goal.filterDefinitions(definitions).length, 2);
      expect(goal.bypassesApproval, isTrue);
      expect(goal.denyReason(LocalToolNames.apkSign), isNull);
    });

    test('goal 未设目标前拒绝改动，设了目标就放行', () {
      const unset = SessionModePolicy(mode: SessionMode.goal);
      expect(unset.allowsMutation, isFalse);
      expect(unset.denyReason(LocalToolNames.apkSign)!['error'], 'goal_not_set');
      expect(unset.denyReason(LocalToolNames.apkSign)!['message'], contains('/build'));
      expect(unset.bypassesApproval, isTrue);

      const set = SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好');
      expect(set.allowsMutation, isTrue);
      expect(set.denyReason(LocalToolNames.apkSign), isNull);
      expect(set.promptHint, contains('把登录页改好'));
      // 用户 2026-09-29 定性：目标是自主推进的方向，不是必须逐条达成的
      // 验收条件——提示段按这个口径写，防退化回合同腔。
      // 2026-11-24：提示段在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(
        set.promptHint,
        allOf(contains('direction'), contains('not an acceptance checklist')),
      );
    });
  });

  group('斜杠命令', () {
    test('解析命令与参数', () {
      expect(SlashCommands.parse('/plan')!.command.name, 'plan');
      expect(SlashCommands.parse('/plan')!.args, '');
      final goal = SlashCommands.parse('/goal 修好登录页')!;
      expect(goal.command.name, 'goal');
      expect(goal.args, '修好登录页');
      expect(SlashCommands.parse('/not-a-command'), isNull);
      expect(SlashCommands.parse('普通消息'), isNull);
    });

    test('候选列表：空 / 列出全部，前缀过滤，打了参数就不再弹', () {
      expect(SlashCommands.candidates('/'), isNotEmpty);
      expect(
        SlashCommands.candidates('/pl').map((command) => command.name),
        contains('plan'),
      );
      expect(SlashCommands.candidates('/plan '), isEmpty);
      expect(SlashCommands.candidates('没有斜杠'), isEmpty);
    });

    test('模式命令写会话状态，goal 缺目标时给草稿', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = SessionModeStore();
      final context = SlashCommandContext(conversationId: 'conv-1', modeStore: store);

      final plan = SlashCommands.byName('plan')!;
      await plan.run(context, '');
      expect(await store.modeOf('conv-1'), SessionMode.plan);

      final goal = SlashCommands.byName('goal')!;
      final missing = await goal.run(context, '');
      expect(missing.draft, '/goal ');
      expect(missing.notice, contains('目标文本'));

      final withGoal = await goal.run(context, '把登录页改好');
      expect(withGoal.notice, contains('把登录页改好'));
      expect(await store.modeOf('conv-1'), SessionMode.goal);
      expect(await store.goalOf('conv-1'), '把登录页改好');

      final build = SlashCommands.byName('build')!;
      await build.run(context, '');
      expect(await store.modeOf('conv-1'), SessionMode.build);
    });

    test('/goal clear 清除目标并退出目标模式（此前目标一旦设下就没有清除路径）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = SessionModeStore();
      final context = SlashCommandContext(conversationId: 'conv-clear', modeStore: store);
      final goal = SlashCommands.byName('goal')!;
      await goal.run(context, '把登录页改好');
      expect(await store.goalOf('conv-clear'), '把登录页改好');
      expect(await store.modeOf('conv-clear'), SessionMode.goal);

      final cleared = await goal.run(context, 'clear');
      expect(await store.goalOf('conv-clear'), isEmpty);
      expect(await store.modeOf('conv-clear'), SessionMode.build,
          reason: '目标清掉后 goal 模式不成立（policy 返回 goal_not_set），必须退回 build');
      expect(cleared.notice, contains('清除'));

      // 不在 goal 模式时清除一个已存目标：只清目标，不动当前模式。
      await store.setGoal('conv-clear', '旧目标');
      await SlashCommands.byName('plan')!.run(context, '');
      final again = await goal.run(context, 'clear');
      expect(await store.goalOf('conv-clear'), isEmpty);
      expect(await store.modeOf('conv-clear'), SessionMode.plan);
      expect(again.notice, contains('清除'));

      // 本来就没有目标：不报错、不改模式。
      final none = await goal.run(context, 'clear');
      expect(none.notice, contains('无需清除'));
      expect(await store.modeOf('conv-clear'), SessionMode.plan);
    });

    test('沿用既有目标的提示里给出「更换 / 清除」两条出路', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = SessionModeStore();
      final context = SlashCommandContext(conversationId: 'conv-reuse', modeStore: store);
      final goal = SlashCommands.byName('goal')!;
      await goal.run(context, '修好登录页');
      final reuse = await goal.run(context, '');
      expect(reuse.notice, contains('修好登录页'));
      expect(reuse.notice, contains('/goal clear'));
      expect(await store.modeOf('conv-reuse'), SessionMode.goal);
    });

    test('会话删除清掉 prefs 里的模式与目标记录（此前只写不清）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = SessionModeStore();
      await store.setMode('conv-a', SessionMode.goal);
      await store.setGoal('conv-a', '把登录页改好');
      await store.setMode('conv-b', SessionMode.plan);
      await store.setGoal('conv-b', '另一个目标');

      await store.clearConversation('conv-a');
      expect(await store.modeOf('conv-a'), SessionMode.build);
      expect(await store.goalOf('conv-a'), isEmpty);
      expect(await store.modeOf('conv-b'), SessionMode.plan, reason: '别的会话不受影响');
      expect(await store.goalOf('conv-b'), '另一个目标');

      final prefs = await SharedPreferences.getInstance();
      final modesRaw = prefs.getString(SessionModeStore.prefsKey)!;
      final goalsRaw = prefs.getString('session_goals_v1')!;
      expect(modesRaw.contains('conv-a'), isFalse);
      expect(goalsRaw.contains('conv-a'), isFalse);

      // 空 id / 未知 id 不许动数据。
      await store.clearConversation('   ');
      await store.clearConversation('conv-never');
      expect(prefs.getString(SessionModeStore.prefsKey), modesRaw);
      expect(prefs.getString('session_goals_v1'), goalsRaw);
    });

    test('会话删除时 SessionModeRuntime.reset(id) 只清该会话（免审批一并收回）', () {
      SessionModeRuntime.reset();
      SessionModeRuntime.apply(
        'del-1',
        const SessionModePolicy(mode: SessionMode.goal, goal: 'x'),
      );
      SessionModeRuntime.apply(
        'keep-1',
        const SessionModePolicy(mode: SessionMode.goal, goal: 'y'),
      );
      expect(ToolApprovalService.bypassesApprovalsFor('del-1'), isTrue);

      SessionModeRuntime.reset('del-1');
      expect(SessionModeRuntime.modeFor('del-1'), SessionMode.build);
      expect(ToolApprovalService.bypassesApprovalsFor('del-1'), isFalse);
      expect(SessionModeRuntime.modeFor('keep-1'), SessionMode.goal);
      expect(ToolApprovalService.bypassesApprovalsFor('keep-1'), isTrue);
      SessionModeRuntime.reset();
      expect(ToolApprovalService.bypassesApprovalsFor('keep-1'), isFalse);
    });

    test('/subagent 拆出 agent 与任务，并把结论回给用户', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      String? seenAgent;
      String? seenTask;
      final context = SlashCommandContext(
        conversationId: 'conv-sub',
        modeStore: SessionModeStore(),
        dispatchSubAgent: (agent, task) async {
          seenAgent = agent;
          seenTask = task;
          return '{"ok":true,"status":"ok","text":"结论：签名校验没问题"}';
        },
      );
      final command = SlashCommands.byName('subagent')!;
      final result = await command.run(context, 'general 看下签名校验');
      expect(seenAgent, 'general');
      expect(seenTask, '看下签名校验');
      expect(result.notice, contains('签名校验没问题'));

      final noArgs = await command.run(context, '');
      expect(noArgs.draft, '/subagent ');
    });

    test('命令面板搜索：命令按前缀、技能与子代理按子串，空查询只列命令', () {
      const skills = <({String name, String description})>[
        (name: 'apk-network-evidence', description: '抓包取证方法'),
        (name: 'dex-unpack', description: '脱壳流程'),
      ];
      const subagents = <({String slug, String description})>[
        (slug: 'reviewer', description: '独立复核签名与补丁'),
      ];

      final all = buildSlashPalette(query: '', skills: skills, subagents: subagents);
      expect(all.every((entry) => entry.kind == SlashPaletteKind.command), isTrue);

      final plan = buildSlashPalette(query: 'pl', skills: skills, subagents: subagents);
      expect(plan.map((entry) => entry.displayName), contains('/plan'));

      final bySkillName = buildSlashPalette(query: 'dex', skills: skills);
      expect(bySkillName.map((entry) => entry.kind), contains(SlashPaletteKind.skill));
      expect(bySkillName.firstWhere((e) => e.kind == SlashPaletteKind.skill).insertText,
          '/skill dex-unpack ');

      final bySkillDesc = buildSlashPalette(query: '抓包', skills: skills);
      expect(bySkillDesc.map((entry) => entry.name), contains('apk-network-evidence'));

      final byAgent = buildSlashPalette(query: '复核', skills: skills, subagents: subagents);
      final agent = byAgent.firstWhere((entry) => entry.kind == SlashPaletteKind.subagent);
      expect(agent.insertText, '/subagent reviewer ');

      // 带上参数后不再有候选 → 面板自动收起。
      expect(buildSlashPalette(query: 'plan 只读'), isEmpty);
    });

    test('/skill 缺参数给草稿模板', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final context = SlashCommandContext(
        conversationId: 'conv-skill',
        modeStore: SessionModeStore(),
      );
      final command = SlashCommands.byName('skill')!;
      final result = await command.run(context, '');
      expect(result.draft, '/skill ');
    });

    test('模式策略写进运行时（审批门据此跳过，且只对绑定的会话生效）', () {
      const owner = 'conv-mode-owner';
      const other = 'conv-mode-other';
      SessionModeRuntime.reset();
      expect(ToolApprovalService.bypassesApprovalsFor(owner), isFalse);
      SessionModeRuntime.apply(
        owner,
        const SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好'),
      );
      expect(ToolApprovalService.bypassesApprovalsFor(owner), isTrue);
      // 跨会话泄漏回归：免审批只对这个会话生效。
      expect(ToolApprovalService.bypassesApprovalsFor(other), isFalse);
      SessionModeRuntime.reset();
      expect(ToolApprovalService.bypassesApprovalsFor(owner), isFalse);
    });
  });

  group('Todo 工具', () {
    test('整表替换 + 读回 + 状态计数', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final handler = TodoToolHandler();
      final written = await handler.handle(
        LocalToolNames.todoWrite,
        <String, dynamic>{
          'todos': [
            {'text': '定位登录入口', 'status': 'done'},
            {'text': '改校验逻辑', 'status': 'in_progress'},
            {'text': '真机复验', 'status': 'pending'},
          ],
        },
        conversationId: 'conv-2',
      );
      expect(written, contains('"ok":true'));
      expect(written, contains('"done":1'));
      expect(written, contains('"inProgress":1'));

      final read = await handler.handle(
        LocalToolNames.todoRead,
        <String, dynamic>{},
        conversationId: 'conv-2',
      );
      expect(read, contains('[x] 定位登录入口'));
      expect(read, contains('[~] 改校验逻辑'));

      // 会话隔离：另一个会话读不到。
      final other = await handler.handle(
        LocalToolNames.todoRead,
        <String, dynamic>{},
        conversationId: 'conv-3',
      );
      // 2026-11-24：渲染文案在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(other, contains('(No tasks yet)'));
    });

    test('缺会话上下文与非法入参都给结构化错误', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final handler = TodoToolHandler();
      final noConversation = await handler.handle(
        LocalToolNames.todoWrite,
        <String, dynamic>{'todos': <dynamic>[]},
        conversationId: null,
      );
      expect(noConversation, contains('conversation_required'));

      final badArgs = await handler.handle(
        LocalToolNames.todoWrite,
        <String, dynamic>{'todos': 'not-a-list'},
        conversationId: 'conv-4',
      );
      expect(badArgs, contains('invalid_arguments'));
    });

    test('渲染格式', () {
      // 2026-11-24：渲染文案在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(renderTodoList(const <TodoItem>[]), '(No tasks yet)');
      expect(
        renderTodoList(const <TodoItem>[
          TodoItem(text: 'a', status: TodoStatus.done),
          TodoItem(text: 'b', status: TodoStatus.pending),
        ]),
        '[x] a\n[ ] b',
      );
    });
  });
}
