import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/slash_commands.dart';

/// 用户 2026-09-29 真机反馈：选了模式（胶囊）之后，在后面接着打字再发送，
/// 文字就没了——命令「发不出消息」。这里把模式命令 + 尾随文字的行为钉住。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<({SessionModeStore store, List<String> sent})> context(
    String conversationId, {
    bool withSend = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = SessionModeStore();
    final sent = <String>[];
    return (store: store, sent: sent);
  }

  SlashCommandContext build(
    SessionModeStore store,
    String conversationId,
    List<String> sent, {
    bool withSend = true,
  }) => SlashCommandContext(
    conversationId: conversationId,
    modeStore: store,
    sendMessage: withSend ? (message) async => sent.add(message) : null,
  );

  test('/plan <文字>：切模式，且文字必须作为消息发出（不能被静默吞掉）', () async {
    final ctx = await context('conv-trail-plan');
    final parsed = SlashCommands.parse('/plan 帮我看看登录页')!;
    final result = await parsed.command.run(
      build(ctx.store, 'conv-trail-plan', ctx.sent),
      parsed.args,
    );
    expect(await ctx.store.modeOf('conv-trail-plan'), SessionMode.plan);
    expect(result.handled, isTrue);
    expect(ctx.sent, <String>['/plan 帮我看看登录页'],
        reason: '文字不能被丢弃；命令前缀保留在消息里（用户 2026-10-03：列表左侧要能看到 plan）');
  });

  test('/build <文字>：同样切模式 + 把文字发出去', () async {
    final ctx = await context('conv-trail-build');
    final parsed = SlashCommands.parse('/build 再来一次')!;
    await parsed.command.run(
      build(ctx.store, 'conv-trail-build', ctx.sent),
      parsed.args,
    );
    expect(await ctx.store.modeOf('conv-trail-build'), SessionMode.build);
    expect(ctx.sent, <String>['/build 再来一次']);
  });

  test('/plan（没有尾随文字）：只切模式，不发消息', () async {
    final ctx = await context('conv-trail-bare');
    final parsed = SlashCommands.parse('/plan')!;
    await parsed.command.run(
      build(ctx.store, 'conv-trail-bare', ctx.sent),
      parsed.args,
    );
    expect(await ctx.store.modeOf('conv-trail-bare'), SessionMode.plan);
    expect(ctx.sent, isEmpty);
  });

  test('/goal <目标>：记目标 + 切模式 + 目标文字作为第一条消息发出', () async {
    final ctx = await context('conv-trail-goal');
    final parsed = SlashCommands.parse('/goal 修好登录页')!;
    await parsed.command.run(
      build(ctx.store, 'conv-trail-goal', ctx.sent),
      parsed.args,
    );
    expect(await ctx.store.modeOf('conv-trail-goal'), SessionMode.goal);
    expect(await ctx.store.goalOf('conv-trail-goal'), '修好登录页');
    // 用户 2026-10-03：plan 中途切 goal「只会把横幅改成目标，消息不发」——
    // 目标必须作为第一条消息发出，模型才会开工。
    expect(ctx.sent, <String>['/goal 修好登录页']);
  });

  test('页面没有发送通道时不许静默丢弃：回草稿把原文留在输入框', () async {
    final ctx = await context('conv-trail-nosend');
    final parsed = SlashCommands.parse('/plan 帮我看看')!;
    final result = await parsed.command.run(
      build(ctx.store, 'conv-trail-nosend', ctx.sent, withSend: false),
      parsed.args,
    );
    expect(result.draft, '/plan 帮我看看');
    expect(result.handled, isTrue);
    expect(await ctx.store.modeOf('conv-trail-nosend'), SessionMode.plan);
  });

  test('面板写入的模式命令必须留出分隔空格（否则 /plan你好 不是命令）', () {
    final entries = buildSlashPalette(query: '');
    final plan = entries.firstWhere((entry) => entry.commandName == 'plan');
    final goal = entries.firstWhere((entry) => entry.commandName == 'goal');
    expect(plan.insertText, '/plan ', reason: '没有空格时继续打字会拼成 /plan你好，整串会被当普通消息发出');
    expect(goal.insertText, '/goal ');
  });

  test('反证用：/plan你好 确实不是命令（会被当普通消息）', () {
    expect(SlashCommands.parse('/plan你好'), isNull);
  });
}
