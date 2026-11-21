import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/goal_tools.dart';
import 'package:solab/features/home/services/session_mode.dart';

/// 目标工具：建/读/推进，并与会话模式（免审执行）保持一致。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const conversation = 'c-goal';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SessionModeRuntime.reset(conversation);
  });

  Map<String, dynamic> decode(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  test('create_goal 写入目标并进入目标模式（免审）', () async {
    final tools = GoalTools();
    final result = decode(
      await tools.handle(
        LocalToolNames.goalCreate,
        <String, dynamic>{'objective': '把 2.4.50 出包并装机验证'},
        conversationId: conversation,
      ),
    );

    expect(result['created'], isTrue);
    expect(result['mode'], 'goal');
    expect(result['status'], 'active');
    expect(result['objective'], '把 2.4.50 出包并装机验证');
    expect(result['bypassesApproval'], isTrue);

    // 与用户可见的会话模式一致：prefs + 进程内策略都切到 goal。
    final store = SessionModeStore();
    expect((await store.modeOf(conversation)).wireName, 'goal');
    expect(await store.goalOf(conversation), '把 2.4.50 出包并装机验证');
    expect(SessionModeRuntime.policyFor(conversation).bypassesApproval, isTrue);
  });

  test('get_goal 反映当前状态；没有目标时 status=none', () async {
    final tools = GoalTools();
    final before = decode(
      await tools.handle(
        LocalToolNames.goalGet,
        const <String, dynamic>{},
        conversationId: conversation,
      ),
    );
    expect(before['mode'], 'build');
    expect(before['status'], 'none');
    expect(before['objective'], '');
    expect(before['bypassesApproval'], isFalse);

    await tools.handle(
      LocalToolNames.goalCreate,
      <String, dynamic>{'objective': '目标 A'},
      conversationId: conversation,
    );
    final after = decode(
      await tools.handle(
        LocalToolNames.goalGet,
        const <String, dynamic>{},
        conversationId: conversation,
      ),
    );
    expect(after['status'], 'active');
    expect(after['objective'], '目标 A');
  });

  test('pause / resume / complete 的状态流转', () async {
    final tools = GoalTools();
    final store = SessionModeStore();
    await tools.handle(
      LocalToolNames.goalCreate,
      <String, dynamic>{'objective': '目标 B'},
      conversationId: conversation,
    );

    final paused = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'pause'},
        conversationId: conversation,
      ),
    );
    expect(paused['action'], 'pause');
    expect(paused['mode'], 'build');
    expect(paused['status'], 'paused', reason: '目标保留但退出目标模式');
    expect(paused['objective'], '目标 B');
    expect(await store.goalOf(conversation), '目标 B');

    final resumed = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'resume'},
        conversationId: conversation,
      ),
    );
    expect(resumed['mode'], 'goal');
    expect(resumed['status'], 'active');

    final completed = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'complete'},
        conversationId: conversation,
      ),
    );
    expect(completed['action'], 'complete');
    expect(completed['mode'], 'build');
    expect(completed['status'], 'none');
    expect(await store.goalOf(conversation), isEmpty);
    expect(SessionModeRuntime.policyFor(conversation).bypassesApproval, isFalse);
  });

  test('edit 换目标并保持目标模式', () async {
    final tools = GoalTools();
    await tools.handle(
      LocalToolNames.goalCreate,
      <String, dynamic>{'objective': '旧目标'},
      conversationId: conversation,
    );
    final edited = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'edit', 'objective': '新目标'},
        conversationId: conversation,
      ),
    );
    expect(edited['mode'], 'goal');
    expect(edited['objective'], '新目标');
    expect(edited['action'], 'edit');
  });

  test('结构化错误：缺会话 / 空目标 / 非法 action / 无目标可暂停', () async {
    final tools = GoalTools();

    final noConversation = decode(
      await tools.handle(
        LocalToolNames.goalCreate,
        <String, dynamic>{'objective': 'x'},
        conversationId: '  ',
      ),
    );
    expect(noConversation['error'], 'CONVERSATION_REQUIRED');

    final emptyObjective = decode(
      await tools.handle(
        LocalToolNames.goalCreate,
        <String, dynamic>{'objective': '   '},
        conversationId: conversation,
      ),
    );
    expect(emptyObjective['error'], 'INVALID_ARGUMENT');

    final tooLong = decode(
      await tools.handle(
        LocalToolNames.goalCreate,
        <String, dynamic>{
          'objective': 'x' * (GoalTools.maxObjectiveLength + 1),
        },
        conversationId: conversation,
      ),
    );
    expect(tooLong['error'], 'INVALID_ARGUMENT');
    expect(tooLong['length'], GoalTools.maxObjectiveLength + 1);

    final badAction = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'nope'},
        conversationId: conversation,
      ),
    );
    expect(badAction['error'], 'INVALID_ARGUMENT');

    final nothingToPause = decode(
      await tools.handle(
        LocalToolNames.goalUpdate,
        <String, dynamic>{'action': 'pause'},
        conversationId: conversation,
      ),
    );
    expect(nothingToPause['error'], 'NO_GOAL');
  });

  test('目标按会话隔离：改 A 不影响 B', () async {
    final tools = GoalTools();
    await tools.handle(
      LocalToolNames.goalCreate,
      <String, dynamic>{'objective': 'A 的目标'},
      conversationId: 'c-a',
    );
    await tools.handle(
      LocalToolNames.goalCreate,
      <String, dynamic>{'objective': 'B 的目标'},
      conversationId: 'c-b',
    );
    await tools.handle(
      LocalToolNames.goalUpdate,
      <String, dynamic>{'action': 'complete'},
      conversationId: 'c-a',
    );

    final store = SessionModeStore();
    expect(await store.goalOf('c-a'), isEmpty);
    expect(await store.goalOf('c-b'), 'B 的目标');
    expect((await store.modeOf('c-b')).wireName, 'goal');
  });
}
