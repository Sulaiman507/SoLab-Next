import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/providers/agent_skill_provider.dart';
import 'package:solab/features/home/services/agent_capability_policy.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

import '../../../support/business_test_harness.dart';

/// 第 68 项（2026-09-29 用户：「除了目标模式，文档模式，别的都搞成开关，开了就
/// ai 自己判断使用」）：AI 能力面开关化的三层证据——
///   1) 工具面：开关关掉后 schema 真的没有那些工具（模型看不到）；
///   2) 执行期：关掉的工具即使被调用也被结构化拒绝（capability_disabled）；
///   3) 系统提示：开着才注入「什么时候该用」的策略段，且只点名真挂上的工具。
///
/// 只断策略对象不够：本会话踩过「策略写对了但调用点没接」的坑，所以这里走
/// LocalToolsService.buildToolDefinitions 与 tryHandleToolCall 这两条真实通道。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    createBusinessTestPreferences();
  });

  Set<String> publishedNames(Assistant assistant) {
    final defs = LocalToolsService.buildToolDefinitions(
      assistant: assistant,
      supportsTools: true,
    );
    return defs
        .map((entry) => ((entry['function'] as Map)['name'] as String))
        .toSet();
  }

  test('工具面：关掉「待办清单」后 todo_write / todo_read 真的不在 schema 里', () {
    const on = Assistant(
      id: 'cap-todo-on',
      name: 'on',
      localToolIds: [LocalToolNames.todoWrite, LocalToolNames.todoRead],
    );
    expect(
      publishedNames(on),
      containsAll([LocalToolNames.todoWrite, LocalToolNames.todoRead]),
    );

    final off = on.copyWith(
      agentCapabilities: const <String, bool>{'todo': false},
    );
    final names = publishedNames(off);
    expect(names, isNot(contains(LocalToolNames.todoWrite)));
    expect(names, isNot(contains(LocalToolNames.todoRead)));
  });

  test('工具面：关掉「技能调用」后 get_solab_skill / get_installed_skills 摘掉', () {
    const on = Assistant(
      id: 'cap-skills-on',
      name: 'on',
      localToolIds: [LocalToolNames.apkSkill, LocalToolNames.installedSkills],
    );
    expect(
      publishedNames(on),
      containsAll([LocalToolNames.apkSkill, LocalToolNames.installedSkills]),
    );

    final off = on.copyWith(
      agentCapabilities: const <String, bool>{'skills': false},
    );
    final names = publishedNames(off);
    expect(names, isNot(contains(LocalToolNames.apkSkill)));
    expect(names, isNot(contains(LocalToolNames.installedSkills)));
  });

  test('执行期：待办开关关闭 → capability_disabled；打开后同一调用不再被这道闸拦', () async {
    const assistant = Assistant(
      id: 'cap-todo-gate',
      name: 'gate',
      localToolIds: [LocalToolNames.todoWrite, LocalToolNames.todoRead],
    );
    final args = <String, dynamic>{
      'todos': <Map<String, String>>[
        {'text': '读现有实现', 'status': 'pending'},
      ],
    };

    final deniedRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoWrite,
      Map<String, dynamic>.of(args),
      assistant.copyWith(
        agentCapabilities: const <String, bool>{'todo': false},
      ),
      conversationId: 'cap-todo-off',
    );
    final denied = jsonDecode(deniedRaw!) as Map<String, dynamic>;
    expect(denied['ok'], isFalse, reason: '$denied');
    expect(denied['error'], 'capability_disabled');
    expect(denied['capability'], 'todo');
    expect(denied['recoverable'], isTrue);
    expect(denied['nextActions'], isNotEmpty);
    // 2026-11-24：能力名在中文扫荡后改为英文，旧中文断言恒不匹配。
    expect('${denied['message']}', contains('Todo list'));

    final okRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoWrite,
      Map<String, dynamic>.of(args),
      assistant,
      conversationId: 'cap-todo-on',
    );
    final ok = jsonDecode(okRaw!) as Map<String, dynamic>;
    expect(ok['ok'], isTrue, reason: '$ok');
    expect(ok['error'], isNot('capability_disabled'));
  });

  test('执行期：技能开关关闭 → get_installed_skills 被拒；打开后走真 handler', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final provider = AgentSkillProvider(
      preferences: BusinessPreferences(BusinessRepository(database)),
    );
    await provider.initialize();

    const assistant = Assistant(
      id: 'cap-skills-gate',
      name: 'gate',
      localToolIds: [LocalToolNames.installedSkills],
    );
    const args = <String, dynamic>{
      'topics': <String>['广告'],
    };

    final deniedRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.installedSkills,
      Map<String, dynamic>.of(args),
      assistant.copyWith(
        agentCapabilities: const <String, bool>{'skills': false},
      ),
      agentSkillProvider: provider,
    );
    final denied = jsonDecode(deniedRaw!) as Map<String, dynamic>;
    expect(denied['error'], 'capability_disabled');
    expect(denied['capability'], 'skills');
    // 2026-11-24：能力名在中文扫荡后改为英文，旧中文断言恒不匹配。
    expect('${denied['message']}', contains('Skill invocation'));

    final okRaw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.installedSkills,
      Map<String, dynamic>.of(args),
      assistant,
      agentSkillProvider: provider,
    );
    final ok = jsonDecode(okRaw!) as Map<String, dynamic>;
    expect(ok['error'], isNot('capability_disabled'), reason: '$ok');
  });

  test('系统提示：开着注入策略段，关掉整段消失（并把缺席工具一起摘掉）', () {
    const all = Assistant(
      id: 'cap-hint',
      name: 'hint',
      localToolIds: [
        LocalToolNames.subagent,
        LocalToolNames.todoWrite,
        LocalToolNames.todoRead,
        LocalToolNames.apkSkill,
        LocalToolNames.installedSkills,
      ],
    );
    final hint = AgentCapabilityPolicy.hintFor(all);
    expect(hint, contains('## Delegation'));
    expect(hint, contains('`todo_write`'));
    expect(hint, contains('`todo_read`'));
    expect(hint, contains('## Skills'));
    expect(hint, contains('`get_solab_skill`'));
    expect(hint, contains('`get_installed_skills`'));
    expect(hint, contains('## Independent verification'));
    expect(hint, contains('`subagent`'));

    final off = all.copyWith(
      agentCapabilities: const <String, bool>{
        'todo': false,
        'skills': false,
        'verify': false,
      },
    );
    final offHint = AgentCapabilityPolicy.hintFor(off);
    expect(offHint, contains('## Delegation'), reason: '子代理开关没关，派发策略还在');
    expect(offHint, isNot(contains('## Task list')));
    expect(offHint, isNot(contains('## Skills')));
    expect(offHint, isNot(contains('## Independent verification')));

    const bare = Assistant(
      id: 'cap-hint-bare',
      name: 'bare',
      localToolIds: [LocalToolNames.subagent],
    );
    final bareHint = AgentCapabilityPolicy.hintFor(bare);
    expect(
      bareHint,
      isNot(contains('`todo_write`')),
      reason: '开关开着但工具没挂上，不能点名一个不存在的调用',
    );
    expect(bareHint, isNot(contains('`get_solab_skill`')));
    expect(bareHint, isNot(contains('## Task list')));
    expect(bareHint, isNot(contains('## Skills')));

    expect(AgentCapabilityPolicy.hintFor(null), '');
    expect(AgentCapabilityPolicy.hintFor(const Assistant(id: 'x', name: 'x')), '');
  });

  test('系统提示：工作流段落只在挂了 run_workflow 时注入（判据 19/25）', () {
    const withWorkflow = Assistant(
      id: 'cap-wf',
      name: 'wf',
      localToolIds: [LocalToolNames.runWorkflow],
    );
    final hint = AgentCapabilityPolicy.hintFor(withWorkflow);
    expect(hint, contains('## Workflows'));
    expect(hint, contains('`run_workflow`'));

    const withoutWorkflow = Assistant(
      id: 'cap-wf-bare',
      name: 'bare',
      localToolIds: [LocalToolNames.todoWrite],
    );
    final bareHint = AgentCapabilityPolicy.hintFor(withoutWorkflow);
    expect(bareHint, isNot(contains('## Workflows')));
    expect(
      bareHint,
      isNot(contains('`run_workflow`')),
      reason: '没挂工具就不许在策略里点名它（策略教了工具没挂 = 判据 19 违规）',
    );
  });

  test('助手序列化：agentCapabilities 往返，缺键回落为开', () {
    const base = Assistant(
      id: 'cap-json',
      name: 'json',
      localToolIds: [LocalToolNames.todoWrite, LocalToolNames.installedSkills],
    );
    final off = base.copyWith(
      agentCapabilities: const <String, bool>{'todo': false, 'skills': false},
    );
    final restored = Assistant.fromJson(
      jsonDecode(jsonEncode(off.toJson())) as Map<String, dynamic>,
    );
    expect(restored.agentCapabilities['todo'], isFalse);
    expect(restored.agentCapabilities['skills'], isFalse);
    expect(AgentCapabilityPolicy.enabled(restored, AgentCapability.todo), isFalse);

    final legacyJson =
        jsonDecode(jsonEncode(base.toJson())) as Map<String, dynamic>
          ..remove('agentCapabilities');
    final legacy = Assistant.fromJson(legacyJson);
    expect(legacy.agentCapabilities, isEmpty);
    expect(
      AgentCapabilityPolicy.enabled(legacy, AgentCapability.todo),
      isTrue,
      reason: '老数据没有这个键 = 能力保持开启（与 subagentTeamsEnabled 同口径）',
    );
    expect(
      AgentCapabilityPolicy.enabled(legacy, AgentCapability.skills),
      isTrue,
      reason: 'string 键缺省即开启',
    );
    expect(
      AgentCapabilityPolicy.enabled(legacy, AgentCapability.subagent),
      isFalse,
      reason: '子代理能力跟着 localToolIds 走，这个助手没挂 subagent',
    );
  });

  test('策略对象：工具→能力映射、标签、以及开关打开时 denyReason 为 null', () {
    expect(
      AgentCapabilityPolicy.capabilityForTool(LocalToolNames.todoRead),
      AgentCapability.todo,
    );
    expect(
      AgentCapabilityPolicy.capabilityForTool(LocalToolNames.todoWrite),
      AgentCapability.todo,
    );
    expect(
      AgentCapabilityPolicy.capabilityForTool(LocalToolNames.apkSkill),
      AgentCapability.skills,
    );
    expect(
      AgentCapabilityPolicy.capabilityForTool(LocalToolNames.installedSkills),
      AgentCapability.skills,
    );
    expect(
      AgentCapabilityPolicy.capabilityForTool(LocalToolNames.subagent),
      isNull,
      reason: '子代理走 localToolIds 开关，不在能力 map 里重复治理',
    );
    expect(AgentCapabilityPolicy.mapKeyFor(AgentCapability.verify), 'verify');
    expect(AgentCapabilityPolicy.usesMapKey(AgentCapability.todo), isTrue);
    expect(AgentCapabilityPolicy.usesMapKey(AgentCapability.teams), isFalse);
    // 2026-11-24：标签在中文扫荡后改为英文，旧中文断言恒不匹配。
    expect(
      AgentCapabilityPolicy.labelFor(AgentCapability.verify),
      'Independent verification',
    );

    const on = Assistant(
      id: 'cap-deny',
      name: 'deny',
      localToolIds: [LocalToolNames.todoWrite],
    );
    expect(
      AgentCapabilityPolicy.denyReason(on, LocalToolNames.todoWrite),
      isNull,
    );
    expect(
      AgentCapabilityPolicy.denyReason(on, LocalToolNames.subagent),
      isNull,
      reason: '不受能力开关治理的工具不该在这里被拦',
    );
  });
}
