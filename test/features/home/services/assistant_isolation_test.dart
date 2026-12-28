import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/agent_capability_policy.dart';
import 'package:solab/features/home/services/assistant_core_prompt.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';

import '../../../support/business_test_harness.dart';

/// 第 69 项（2026-09-29 用户：「还有不同智能体助手，能力，功能都不一致，记得隔离，
/// 或者对接好，不要串提示词任务」）证据：
///   1) 闲聊轮（ToolLoadPolicy.none）核心提示按助手解析，自建助手不再被伪装成 SoLab；
///   2) 两个内置助手各自声明自己的精简核心（版本 bump 触发迁移），老数据有回落链；
///   3) 调用点确实接在 AssistantCorePrompt 上（源码守卫，见文末注释）；
///   4) 参数守卫 schema 缓存键含能力开关签名 —— 开关变化后不重启进程也重建。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    createBusinessTestPreferences();
  });

  test('闲聊轮核心提示：APK 助手=自己的、开发助手=自己的，两者不互换', () {
    final apkCore = AssistantCorePrompt.forCasualRound(
      BuiltinApkMod.definition(),
    );
    expect(apkCore, BuiltinApkMod.systemPromptCore);
    expect(apkCore, isNotNull);
    expect(apkCore, contains('SoLab'));

    final devCore = AssistantCorePrompt.forCasualRound(
      BuiltinDevAssistant.definition(),
    );
    expect(devCore, BuiltinDevAssistant.systemPromptCore);
    expect(devCore, isNotNull);
    expect(devCore, contains('مساعد التطوير'));
    expect(
      devCore,
      isNot(apkCore),
      reason: '开发助手在「你好」轮次不能拿到 SoLab 的核心提示',
    );
  });

  test('自建助手拿自己的 systemPrompt；没有提示就不给别人的核心提示', () {
    const custom = Assistant(
      id: 'iso-custom',
      name: '财务助手',
      systemPrompt: '你是财务助手，只做记账与对账。',
    );
    expect(
      AssistantCorePrompt.forCasualRound(custom),
      '你是财务助手，只做记账与对账。',
    );

    const blank = Assistant(id: 'iso-blank', name: 'blank');
    expect(
      AssistantCorePrompt.forCasualRound(blank),
      isNull,
      reason: '没有自己的提示时不能用内置 APK 助手的身份填坑',
    );
    expect(AssistantCorePrompt.forCasualRound(null), isNull);
  });

  test('老数据（无 systemPromptCore 键）：APK 助手仍回落 APK 核心，别家回落到自身提示', () {
    final legacyApkJson =
        jsonDecode(jsonEncode(BuiltinApkMod.definition().toJson()))
            as Map<String, dynamic>
          ..remove('systemPromptCore');
    final legacyApk = Assistant.fromJson(legacyApkJson);
    expect(legacyApk.systemPromptCore, '');
    expect(
      AssistantCorePrompt.forCasualRound(legacyApk),
      BuiltinApkMod.systemPromptCore,
      reason: '未迁移完的老 APK 助手仍按 APK 核心回落到自己的身份',
    );

    final legacyDevJson =
        jsonDecode(jsonEncode(BuiltinDevAssistant.definition().toJson()))
            as Map<String, dynamic>
          ..remove('systemPromptCore')
          ..remove('id')
          ..['id'] = 'legacy-dev-without-core';
    final legacyDev = Assistant.fromJson(legacyDevJson).copyWith(
      systemPrompt: '你是开发助手，写代码。',
    );
    expect(
      AssistantCorePrompt.forCasualRound(legacyDev),
      '你是开发助手，写代码。',
      reason: '非内置 APK 助手绝不回落到 APK 核心提示',
    );
  });

  test('systemPromptCore 序列化往返 + copyWith', () {
    const base = Assistant(
      id: 'iso-json',
      name: 'json',
      systemPromptCore: '你是测试助手。',
    );
    final restored = Assistant.fromJson(
      jsonDecode(jsonEncode(base.toJson())) as Map<String, dynamic>,
    );
    expect(restored.systemPromptCore, '你是测试助手。');
    expect(restored.copyWith(systemPromptCore: '新核心').systemPromptCore, '新核心');
    expect(restored.copyWith().systemPromptCore, '你是测试助手。');

    final noKey =
        jsonDecode(jsonEncode(base.toJson())) as Map<String, dynamic>
          ..remove('systemPromptCore');
    expect(Assistant.fromJson(noKey).systemPromptCore, '');
  });

  test('内置助手定义自带精简核心提示（否则迁移后闲聊轮没有身份）', () {
    expect(BuiltinApkMod.definition().systemPromptCore, BuiltinApkMod.systemPromptCore);
    expect(
      BuiltinDevAssistant.definition().systemPromptCore,
      BuiltinDevAssistant.systemPromptCore,
    );
    expect(
      BuiltinApkMod.definition().systemPromptCore,
      isNot(BuiltinDevAssistant.definition().systemPromptCore),
    );
  });

  test('调用点守卫：闲聊轮 override 走 AssistantCorePrompt，不再硬编码 APK 核心', () async {
    // 真实生成链路（prepareGeneration）没有测试夹具，这里用源码守卫锁住调用点，
    // 与第 63 项 model_visible_call_name_guard_test 同一套路：负向断言删掉。
    final text = await File(
      'lib/features/home/services/message_generation_service.dart',
    ).readAsString();
    expect(text, contains('AssistantCorePrompt.forCasualRound(assistant)'));
    expect(
      text,
      isNot(contains('apkModSystemPromptCore')),
      reason: '闲聊轮不能再对所有助手注入内置 APK 助手的核心提示',
    );
  });

  test('能力开关变化后，参数守卫 schema 缓存立即失效（不需要重启进程）', () async {
    const off = Assistant(
      id: 'iso-guard',
      name: 'guard',
      localToolIds: [LocalToolNames.todoWrite, LocalToolNames.todoRead],
      agentCapabilities: <String, bool>{'todo': false},
    );
    final on = off.copyWith(
      agentCapabilities: const <String, bool>{'todo': true},
    );
    expect(
      AgentCapabilityPolicy.signatureOf(on),
      isNot(AgentCapabilityPolicy.signatureOf(off)),
      reason: '签名必须随开关变化，缓存键才可能不同',
    );

    // 第一次调用用「关着」的助手建表：这张表里没有 todo_write 的 schema。
    await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoRead,
      <String, dynamic>{},
      off,
      conversationId: 'iso-guard-off',
    );
    // 翻开开关后同一进程内再调 todo_write（缺必填 todos）：必须被守卫拦下，
    // 而不是因为陈旧表里没有该工具的 schema 而被静默放行到 handler。
    final raw = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.todoWrite,
      <String, dynamic>{},
      on,
      conversationId: 'iso-guard-on',
    );
    final body = jsonDecode(raw!) as Map<String, dynamic>;
    final actions = (body['nextActions'] as List).cast<Map>();
    expect(
      actions.first['action'],
      'fix_argument',
      reason: '守卫应重建 schema 并按缺参拒绝：$body',
    );
    expect((body['error'] as Map)['code'], 'missing_argument');
  });
}
