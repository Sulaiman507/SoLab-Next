import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_runner.dart';
import 'package:solab/features/home/services/subagent_tool_handler.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';

/// 派发装配契约（2026-09-29）：用户反馈「子代理只是一个能调用的壳，啥作用都没有」。
///
/// 本文件锁的是**入口一致性**：工具面与斜杠面必须由同一个助手上下文派生
/// （能力开关 / 工具面交集 / 域名单 / 专家团开关 / 嵌套深度 / 启用技能），
/// 以及子代理的嵌套工具调用必须带着派发它的会话模式上下文（写类工具能不能
/// 执行，取决于 /goal 是否真的传到了这一层）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SessionModeRuntime.reset();
  });

  SubAgentToolHandler handlerReturning(String text) {
    final handler = SubAgentToolHandler();
    handler.generator = ({
      required String prompt,
      required String systemPrompt,
      required String? conversationId,
    }) async =>
        text;
    return handler;
  }

  /// 真跑一次工具再收口的假循环（用来对照「没调工具」的 warning）。
  SubAgentToolHandler handlerReturningWithToolCall(String toolName) {
    final handler = SubAgentToolHandler();
    var step = 0;
    handler.loopDriver = SubAgentLoopDriver(
      allowedToolIds: <String>{toolName},
      step: ({required messages, required tools}) async {
        step++;
        if (step == 1) {
          return SubAgentStep(
            toolCalls: <SubAgentToolCall>[
              SubAgentToolCall(
                id: 'call-1',
                name: toolName,
                arguments: const <String, dynamic>{},
              ),
            ],
          );
        }
        return const SubAgentStep(text: '结论：工具跑过了');
      },
      invokeTool: (name, args) async => '{"ok":true}',
      definitionFor: (name) => <String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{'name': name},
      },
    );
    return handler;
  }

  Assistant devAssistant() => BuiltinDevAssistant.definition().copyWith(
    localToolIds: BuiltinDevAssistant.toolIds,
  );

  Assistant apkAssistant({bool teams = true}) =>
      BuiltinApkMod.definition().copyWith(
        localToolIds: BuiltinApkMod.toolIds,
        subagentTeamsEnabled: teams,
      );

  test('助手驱动装配：开发助手的子代理拿不到 APK 工具，跨域角色被结构化拒绝', () async {
    final handler = handlerReturning('结论：ok');
    final ok = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '读一读现有实现', 'agent': 'general'},
        conversationId: 'c-dev',
        assistant: devAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(ok['ok'], isTrue, reason: '$ok');
    final granted = (ok['grantedTools'] as List).cast<String>();
    expect(granted, contains(LocalToolNames.todoRead));
    expect(granted, isNot(contains(LocalToolNames.apkSign)));
    expect(granted, isNot(contains(LocalToolNames.dexSearch)));

    final cross = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '看看这个包', 'agent': '逆向分析员'},
        conversationId: 'c-dev',
        assistant: devAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(cross['error'], 'subagent_domain_mismatch', reason: '$cross');
  });

  test('能力开关：助手没挂 subagent 时，直连派发同样被拒（三条通道同一道闸）', () async {
    const bare = Assistant(id: 'bare', name: 'bare');
    final handler = handlerReturning('ok');
    final denied = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': 'x'},
        conversationId: 'c-bare',
        assistant: bare,
      ),
    ) as Map<String, dynamic>;
    expect(denied['error'], 'capability_disabled', reason: '$denied');
    expect(denied['recoverable'], isTrue);
  });

  test('专家团开关：关团后 team 形态被拒，单发照常', () async {
    final handler = handlerReturning('ok');
    final denied = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '分析并复核', 'team': 'apk-team'},
        conversationId: 'c-team-off',
        assistant: apkAssistant(teams: false),
      ),
    ) as Map<String, dynamic>;
    expect(denied['error'], 'teams_disabled', reason: '$denied');

    final single = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '读一读', 'agent': 'general'},
        conversationId: 'c-team-off',
        assistant: apkAssistant(teams: false),
      ),
    ) as Map<String, dynamic>;
    expect(single['ok'], isTrue, reason: '$single');
  });

  test('深度闸门：到上限不再授予 subagent，派发也被结构化拒绝', () async {
    expect(
      SubAgentRegistry.toolNamesFor(const {SubAgentCategory.read}),
      contains(LocalToolNames.subagent),
    );
    expect(
      SubAgentRegistry.toolNamesFor(
        const {SubAgentCategory.read},
        depth: kSubAgentMaxDepth - 1,
      ),
      isNot(contains(LocalToolNames.subagent)),
      reason: '最后一层子代理不能再往下派（对齐 deepseek-harness 的 depth 闸门）',
    );

    final handler = handlerReturning('ok');
    final denied = await SubAgentDepth.run(kSubAgentMaxDepth, () async {
      final raw = await handler.handle(
        <String, dynamic>{'task': '再派一层'},
        conversationId: 'c-depth',
      );
      return jsonDecode(raw) as Map<String, dynamic>;
    });
    expect(denied['error'], 'subagent_depth_exceeded', reason: '$denied');
    expect(denied['recoverable'], isTrue);
  });

  test('enabledSkills 生效：授予技能读取工具，并在系统提示里点名（没授予就不点名）', () async {
    final withSkills = SubAgentRegistry.toolNamesFor(
      const {SubAgentCategory.read},
      skills: const <String>{'so-lab'},
    );
    expect(
      withSkills,
      containsAll(<String>[LocalToolNames.apkSkill, LocalToolNames.installedSkills]),
    );
    final limited = SubAgentRegistry.toolNamesFor(
      const {SubAgentCategory.read},
      skills: const <String>{'so-lab'},
      allowed: const <String>{LocalToolNames.file},
    );
    expect(limited, isNot(contains(LocalToolNames.apkSkill)));

    String systemSeen = '';
    final driver = SubAgentLoopDriver(
      allowedToolIds: const <String>{
        LocalToolNames.apkSkill,
        LocalToolNames.installedSkills,
      },
      step: ({required messages, required tools}) async {
        systemSeen = (messages.first['content'] ?? '').toString();
        return const SubAgentStep(text: 'done');
      },
      invokeTool: (name, args) async => '{"ok":true}',
      definitionFor: (name) => <String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{'name': name},
      },
    );
    await runSubAgentLoop(
      driver: driver,
      categories: const {SubAgentCategory.read},
      maxSteps: 2,
      timeoutMs: 5000,
      systemPrompt: 'SYS',
      userPrompt: '看代码',
      skills: const <String>{'so-lab'},
    );
    expect(systemSeen, contains('so-lab'));
    expect(systemSeen, contains('get_solab_skill'));

    String noSkillSeen = '';
    final plainDriver = SubAgentLoopDriver(
      step: ({required messages, required tools}) async {
        noSkillSeen = (messages.first['content'] ?? '').toString();
        return const SubAgentStep(text: 'done');
      },
      invokeTool: (name, args) async => '{"ok":true}',
    );
    await runSubAgentLoop(
      driver: plainDriver,
      categories: const {SubAgentCategory.read},
      maxSteps: 2,
      timeoutMs: 5000,
      systemPrompt: 'SYS',
      userPrompt: '看代码',
    );
    expect(noSkillSeen, isNot(contains('本角色启用的技能')));
  });

  test('会话上下文：/goal 会话里子代理的写类调用放行，普通会话里拦在模型调用之前', () async {
    SessionModeRuntime.apply(
      'c-goal',
      const SessionModePolicy(mode: SessionMode.goal, goal: '改签名'),
    );

    Future<List<String>> runOneWrite(String conversationId) async {
      final calls = <String>[];
      final scopes = <String?>[];
      var step = 0;
      final driver = SubAgentLoopDriver(
        allowedToolIds: const <String>{LocalToolNames.apkSign},
        step: ({required messages, required tools}) async {
          step++;
          if (step == 1) {
            return const SubAgentStep(
              toolCalls: <SubAgentToolCall>[
                SubAgentToolCall(
                  id: 'call-1',
                  name: LocalToolNames.apkSign,
                  arguments: <String, dynamic>{'apkPath': '/tmp/a.apk'},
                ),
              ],
            );
          }
          return const SubAgentStep(text: '改完了');
        },
        invokeTool: (name, args) async {
          calls.add(name);
          // 循环把派发会话放进 Zone，工具侧（真实实现）据此查会话模式。
          scopes.add(SubAgentDispatchScope.conversationId);
          return '{"ok":true}';
        },
        definitionFor: (name) => <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{'name': name},
        },
      );
      await runSubAgentLoop(
        driver: driver,
        categories: const {SubAgentCategory.write},
        maxSteps: 4,
        timeoutMs: 5000,
        systemPrompt: 'SYS',
        userPrompt: '签名',
        conversationId: conversationId,
      );
      expect(
        scopes,
        everyElement(conversationId),
        reason: '嵌套调用必须带着派发它的会话 id 下到工具层',
      );
      return calls;
    }

    expect(
      await runOneWrite('c-goal'),
      <String>[LocalToolNames.apkSign],
      reason: 'goal 模式免审批要按派发它的会话查——会话 id 丢了，这一步必被 subagent_write_requires_mode 拒',
    );
    expect(await runOneWrite('c-build'), isEmpty);
  });

  test('零工具调用而工具面非空：结果带 warning（主代理能分清「做完」与「只说了句话」）', () async {
    final handler = handlerReturning('好的，我这就去分析。');
    final result = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '分析一下', 'agent': 'general'},
        conversationId: 'c-warn',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(result['ok'], isTrue, reason: '$result');
    expect(
      (result['grantedTools'] as List),
      isNotEmpty,
      reason: '工具面非空才有「给了工具却没用」这个判据',
    );
    expect(
      result['warning']?.toString(),
      contains('called no tools'),
      reason: '用户 2026-09-30 报的核心形态就是「说 OK 但没干活」：'
          'ok:true 之外必须给出可分辨的信号：$result',
    );

    // 反例：真的用了工具就不该报这个 warning。
    final used = jsonDecode(
      await handlerReturningWithToolCall(LocalToolNames.todoRead).handle(
        <String, dynamic>{'task': '现在几点', 'agent': 'general'},
        conversationId: 'c-warn-2',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(used['ok'], isTrue, reason: '$used');
    expect(
      used['warning'],
      isNull,
      reason: '调过工具的结果不该被标注为「没干活」：$used',
    );
  });

  test('子代理系统提示带执行纪律（不要只描述将要做什么）', () {
    final request = SubAgentRunRequest(
      definition: SubAgentRegistry.general,
      task: '看看这个包',
    );
    expect(
      request.systemPrompt,
      contains('instead of describing what you would do'),
      reason: 'lane 修好后，「只回一句计划就收工」是子代理剩下的主要假完成形态',
    );
  });

  test('C2：控制参数真正生效并回显（timeoutMs/maxSteps/maxToolCalls）', () async {
    final handler = handlerReturning('结论');
    final result = jsonDecode(
      await handler.handle(
        <String, dynamic>{
          'task': '看看',
          'agent': 'general',
          'timeoutMs': 5000,
          'maxSteps': 3,
          'maxToolCalls': 7,
        },
        conversationId: 'c-limits',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    final limits = result['effectiveLimits'] as Map<String, dynamic>;
    expect(limits['timeoutMs'], 5000, reason: '传了就要生效（实测 C2 此前被静默忽略）');
    expect(limits['maxSteps'], 3);
    expect(limits['maxToolCalls'], 7);
    // 超界钳制：不能让调用方以为自己设了一个荒谬的限制。
    final clamped = jsonDecode(
      await handlerReturning('结论').handle(
        <String, dynamic>{
          'task': '看看',
          'agent': 'general',
          'timeoutMs': 1,
          'maxSteps': 9999,
        },
        conversationId: 'c-limits-2',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    final clampedLimits = clamped['effectiveLimits'] as Map<String, dynamic>;
    expect(clampedLimits['timeoutMs'], 1000);
    expect(clampedLimits['maxSteps'], 200);
  });

  test('B2：返回体带 finishReason（完成与提前退出可区分）', () async {
    final result = jsonDecode(
      await handlerReturning('结论文本').handle(
        <String, dynamic>{'task': '看看', 'agent': 'general'},
        conversationId: 'c-finish',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(result['finishReason'], 'completed');
  });

  test('A3：general-purpose 别名可用（实测里按直觉命名会被直接拒）', () async {
    final result = jsonDecode(
      await handlerReturning('结论').handle(
        <String, dynamic>{'task': '看看', 'agent': 'general-purpose'},
        conversationId: 'c-alias',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(result['ok'], isTrue, reason: '$result');
    expect(result['agent'], 'general');
  });

  test('派发结果带回步数与工具轨迹（命令面板据此给结论摘要）', () async {
    final handler = SubAgentToolHandler();
    handler.generator = ({
      required String prompt,
      required String systemPrompt,
      required String? conversationId,
    }) async =>
        '结论：没问题';
    final ok = jsonDecode(
      await handler.handle(
        <String, dynamic>{'task': '看一眼', 'agent': 'general'},
        conversationId: 'c-summary',
        assistant: apkAssistant(),
      ),
    ) as Map<String, dynamic>;
    expect(ok['ok'], isTrue, reason: '$ok');
    expect(ok['status'], 'ok');
    expect(ok['text'], '结论：没问题');
    expect(ok['elapsedMs'], isA<int>());
  });
}