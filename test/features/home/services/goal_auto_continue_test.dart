import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/home/services/goal_auto_continue.dart';
import 'package:solab/features/home/services/session_mode.dart';

/// 目标模式自动推进循环（2026-10-03，对齐参考 CLI 的 goal 循环）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SessionModeRuntime.reset();
  });

  Future<(GoalAutoContinue loop, SessionModeStore store)> harness() async {
    final store = SessionModeStore();
    return (GoalAutoContinue(store: store), store);
  }

  Future<void> enterGoal(SessionModeStore store, String id, String goal) async {
    await store.setGoal(id, goal);
    await store.setMode(id, SessionMode.goal);
    SessionModeRuntime.apply(
      id,
      SessionModePolicy(mode: SessionMode.goal, goal: goal),
    );
  }

  test('解析哨兵：完成/受阻/启用，且只看尾部 600 字符', () {
    expect(GoalLoopProtocol.parse('干活中…').terminal, isFalse);
    expect(GoalLoopProtocol.parse('结论。\n[目标完成]').done, isTrue);
    final stuck = GoalLoopProtocol.parse('卡住了。\n[目标受阻] 等用户授权');
    expect(stuck.stuck, isTrue);
    expect(stuck.stuckReason, '等用户授权');
    final enable = GoalLoopProtocol.parse('明白。\n[启用目标模式] 把登录页修好');
    expect(enable.enableGoal, '把登录页修好');
    // 尾部 600 字符之外的引用不算数（教程/引用场景）：标记在开头、正文很长 → 不认。
    final long = '[目标完成]\n${'正文' * 400}';
    expect(GoalLoopProtocol.parse(long).done, isFalse);
  });

  test('目标模式推进中：自动接续并累计轮次；用户手动发送清零', () async {
    final (loop, store) = await harness();
    await enterGoal(store, 'c1', '修好登录');

    final first = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '第一步做完了，继续。',
      isActiveConversation: true,
    );
    expect(first.continueNow, isTrue);
    expect(first.round, 1);
    expect(first.continuationMessage, contains('[自动推进] 1/8'));

    final second = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '第二步做完了。',
      isActiveConversation: true,
    );
    expect(second.round, 2);

    loop.noteUserSend('c1');
    expect(loop.roundsOf('c1'), 0);
  });

  test('[目标完成] / [目标受阻]：停车并给提示', () async {
    final (loop, store) = await harness();
    await enterGoal(store, 'c1', '修好登录');

    final done = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '都改完并验证通过。\n[目标完成]',
      isActiveConversation: true,
    );
    expect(done.continueNow, isFalse);
    expect(done.terminal, isTrue);
    expect(done.notice, contains('目标已完成'));

    final stuck = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '需要授权才能继续。\n[目标受阻] 等待用户授权',
      isActiveConversation: true,
    );
    expect(stuck.terminal, isTrue);
    expect(stuck.notice, contains('等待用户授权'));
  });

  test('上限：连续 8 轮后停车（不再自动烧钱）', () async {
    final (loop, store) = await harness();
    await enterGoal(store, 'c1', '大目标');
    for (var i = 1; i <= 8; i++) {
      final decision = await loop.onTurnCompleted(
        conversationId: 'c1',
        replyText: '继续中。',
        isActiveConversation: true,
      );
      expect(decision.continueNow, isTrue, reason: '第 $i 轮');
    }
    final capped = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '还在推进。',
      isActiveConversation: true,
    );
    expect(capped.continueNow, isFalse);
    expect(capped.notice, contains('上限'));
  });

  test('模型自启用：非目标模式下见到 [启用目标模式] → 切模式并接续', () async {
    final (loop, store) = await harness();
    final decision = await loop.onTurnCompleted(
      conversationId: 'c9',
      replyText: '这个任务需要多轮。\n[启用目标模式] 重构设置页',
      isActiveConversation: true,
    );
    expect(decision.continueNow, isTrue);
    expect(decision.notice, contains('已自动进入目标模式'));
    expect(await store.modeOf('c9'), SessionMode.goal);
    expect(await store.goalOf('c9'), '重构设置页');
    // 运行时也同步（执行期拦截/审批门读的是它）。
    expect(SessionModeRuntime.modeFor('c9'), SessionMode.goal);
  });

  test('非目标模式且无标记：不打扰', () async {
    final (loop, _) = await harness();
    final decision = await loop.onTurnCompleted(
      conversationId: 'c-plain',
      replyText: '普通回答。',
      isActiveConversation: true,
    );
    expect(decision.continueNow, isFalse);
    expect(decision.terminal, isFalse);
    expect(decision.notice, isNull);
  });

  test('切走会话即暂停（不在后台无限续跑）', () async {
    final (loop, store) = await harness();
    await enterGoal(store, 'c1', '修好登录');
    final decision = await loop.onTurnCompleted(
      conversationId: 'c1',
      replyText: '推进中。',
      isActiveConversation: false,
    );
    expect(decision.continueNow, isFalse);
    expect(decision.terminal, isTrue);
    expect(decision.notice, contains('暂停'));
  });

  test('提示注入：goal 模式含自动推进协议，build 模式含自启用契约', () {
    final goalHint = SessionModePolicy(
      mode: SessionMode.goal,
      goal: '修好登录',
    ).promptHint;
    expect(goalHint, contains(GoalLoopProtocol.done));
    expect(goalHint, contains(GoalLoopProtocol.stuck));
    expect(goalHint, contains('automatically'));

    final buildHint = const SessionModePolicy(mode: SessionMode.build).promptHint;
    expect(buildHint, contains(GoalLoopProtocol.enable));
    expect(buildHint, contains('large goal that needs several autonomous rounds'));
  });
}
