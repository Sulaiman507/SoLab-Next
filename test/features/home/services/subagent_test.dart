import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_loop.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_runner.dart';
import 'package:solab/features/home/services/subagent_tool_handler.dart';

SubAgentDefinition _definition({
  String id = 'reviewer',
  String name = 'Reviewer',
  Set<SubAgentCategory> categories = const <SubAgentCategory>{SubAgentCategory.read},
  bool builtIn = false,
}) =>
    SubAgentDefinition(
      id: id,
      name: name,
      description: 'review things',
      categories: categories,
      builtIn: builtIn,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('子代理注册表', () {
    test('内置自由子代理常驻且 slug 稳定', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final registry = SubAgentRegistry();
      final all = await registry.all();
      expect(all.first.id, SubAgentRegistry.generalId);
      expect(all.first.builtIn, isTrue);
      expect((await registry.bySlug('general'))!.id, SubAgentRegistry.generalId);
      expect(await registry.bySlug('nope'), isNull);
    });

    test('用户定义随 prefs 往返；脏数据不炸', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final registry = SubAgentRegistry();
      await registry.replaceAll(<SubAgentDefinition>[
        _definition(),
        _definition(id: 'writer', name: 'Writer', categories: const {SubAgentCategory.write}),
      ]);
      final all = await registry.all();
      // 内置角色常驻（用户 2026-09-28：逆向/开发各一套） + 2 个自定义。
      expect(all.length, SubAgentRegistry.builtIns.length + 2);
      final writer = await registry.bySlug('writer');
      expect(writer, isNotNull);
      expect(writer!.categories, contains(SubAgentCategory.write));

      SharedPreferences.setMockInitialValues(<String, Object>{
        SubAgentRegistry.prefsKey: 'not json',
      });
      final fallback = await SubAgentRegistry().all();
      expect(fallback.length, SubAgentRegistry.builtIns.length, reason: '脏数据只丢自定义，内置不受影响');
      expect(fallback.map((definition) => definition.slug), contains('general'));
    });

    test('类别 → 工具名：read 取只读集合，write 取变更类集合', () {
      final read = SubAgentRegistry.toolNamesFor(const {SubAgentCategory.read});
      expect(read, contains(LocalToolNames.todoRead));
      expect(read, isNot(contains(LocalToolNames.apkSign)));

      final write = SubAgentRegistry.toolNamesFor(const {SubAgentCategory.write});
      expect(write, contains(LocalToolNames.apkSign));
      expect(write, contains(LocalToolNames.todoWrite));

      expect(SubAgentRegistry.toolNamesFor(const {SubAgentCategory.shell}), isEmpty);
    });

    test('slug 化：大小写/空格收敛，中文名保留成可用标识', () {
      expect(SubAgentDefinition.slugify('Review Agent'), 'review_agent');
      expect(SubAgentDefinition.slugify('  A--B  '), 'a_b');
      // 中文名保留（旧行为会折叠成 agent，两个中文名的子代理直接撞车）。
      expect(SubAgentDefinition.slugify('审核'), '审核');
      expect(SubAgentDefinition.slugify('代码 审核'), '代码_审核');
      // 只有标点/空白时仍退回兜底标识。
      expect(SubAgentDefinition.slugify('——'), 'agent');
      expect(SubAgentDefinition.slugify('   '), 'agent');
    });
  });

  group('子代理运行器', () {
    test('正常返回 ok 与耗时', () async {
      final runner = SubAgentRunner(
        generator: ({required prompt, required systemPrompt, required conversationId}) async =>
            '结论：没问题',
      );
      final outcome = await runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: '看一眼',
        conversationId: 'c1',
      ));
      expect(outcome.ok, isTrue);
      expect(outcome.text, '结论：没问题');
      expect(outcome.elapsedMs, greaterThanOrEqualTo(0));
    });

    test('单发调用无人工超时：慢一点的模型调用也能跑完', () async {
      // 用户定案 2026-12-04：单发路径的 timeoutMs 已拆除——单次请求只受
      // provider 层无活动超时约束；200ms 的慢调用必须正常跑完。
      final runner = SubAgentRunner(
        generator: ({required prompt, required systemPrompt, required conversationId}) =>
            Future<String>.delayed(const Duration(milliseconds: 200), () => 'too late'),
      );
      final outcome = await runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: '慢慢来',
        conversationId: 'c2',
      ));
      expect(outcome.status, SubAgentStatus.ok);
      expect(outcome.text, 'too late');
      expect(outcome.ok, isTrue);
    });

    test('每会话并发上限：超出的第三次直接拒绝', () async {
      final gate = Completer<void>();
      final runner = SubAgentRunner(
        generator: ({required prompt, required systemPrompt, required conversationId}) async {
          await gate.future;
          return 'done';
        },
      );
      final first = runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: 'a',
        conversationId: 'c3',
      ));
      final second = runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: 'b',
        conversationId: 'c3',
      ));
      await Future<void>.delayed(Duration.zero);
      expect(SubAgentRunner.runningCount('c3'), 2);
      final third = await runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: 'c',
        conversationId: 'c3',
      ));
      expect(third.ok, isFalse);
      // 2026-11-24：文案在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(third.error, contains('limit'));
      gate.complete();
      await first;
      await second;
      expect(SubAgentRunner.runningCount('c3'), 0);
    });

    test('未注册模型调用口时明确报 unavailable，不当成功', () async {
      final runner = SubAgentRunner();
      final outcome = await runner.run(SubAgentRunRequest(
        definition: _definition(),
        task: 'x',
        conversationId: 'c4',
      ));
      expect(outcome.status, SubAgentStatus.unavailable);
      expect(outcome.ok, isFalse);
    });
  });

  group('subagent 工具', () {
    test('缺 task / 未知子代理 / 预设子代理传 tools 都是结构化拒绝', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final handler = SubAgentToolHandler();
      handler.generator = ({required prompt, required systemPrompt, required conversationId}) async => 'ok';

      final noTask = jsonDecode(await handler.handle(<String, dynamic>{}, conversationId: 'c')) as Map;
      expect(noTask['error'], 'invalid_arguments');

      final unknown = jsonDecode(await handler.handle(
        <String, dynamic>{'task': '看看', 'agent': 'ghost'},
        conversationId: 'c',
      )) as Map;
      expect(unknown['error'], 'unknown_subagent');
      expect(unknown['availableAgents'], contains('general'));

      final overridePreset = jsonDecode(await handler.handle(
        <String, dynamic>{
          'task': '看看',
          'agent': 'preset',
          'tools': ['write'],
        },
        conversationId: 'c',
      )) as Map;
      // 没有叫 preset 的子代理 → 也是 unknown_subagent（预设覆盖的判定在解析之后）
      expect(overridePreset['error'], 'unknown_subagent');
    });

    test('派发成功时回文本与授予的工具集合', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final handler = SubAgentToolHandler();
      handler.generator = ({required prompt, required systemPrompt, required conversationId}) async {
        expect(prompt, contains('看下签名检查'));
        expect(systemPrompt, contains('read'));
        return '结论：ok';
      };
      final result = jsonDecode(await handler.handle(
        <String, dynamic>{
          'task': '看下签名检查',
          'context': '目标是 com.demo',
          'label': '签名',
          'tools': ['read'],
        },
        conversationId: 'c5',
      )) as Map;
      expect(result['ok'], isTrue);
      expect(result['agent'], 'general');
      expect(result['text'], '结论：ok');
      expect(result['grantedTools'], contains(LocalToolNames.todoRead));
    });
  });

  test('子代理不参与变更类工具（计划模式下也不会被当成写入口）', () {
    const policy = SessionModePolicy(mode: SessionMode.plan);
    expect(policy.denyReason(LocalToolNames.subagent), isNull);
  });
}
