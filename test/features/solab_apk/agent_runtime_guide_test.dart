import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/models/agent_skill.dart';
import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/models/world_book.dart';
import 'package:solab/core/providers/agent_skill_provider.dart';
import 'package:solab/core/providers/instruction_injection_provider.dart';
import 'package:solab/core/providers/world_book_provider.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

void main() {
  test(
    'runtime guide exposes active agent capabilities without prompt text',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final preferences = BusinessPreferences(BusinessRepository(database));
      final worldBooks = WorldBookProvider(preferences: preferences);
      final skills = AgentSkillProvider(preferences: preferences);
      final injections = InstructionInjectionProvider(preferences: preferences);
      final memory = MemoryRepository(preferences);

      await worldBooks.addBook(
        const WorldBook(id: 'guide-book', name: 'APK 说明书'),
      );
      await worldBooks.setActiveBookIds(const [
        'guide-book',
      ], assistantId: 'builtin-apk-mod');
      await skills.initialize();
      await skills.save(
        const AgentSkill(id: 'guide-skill', name: '流程 Skill', enabled: true),
      );
      const assistant = Assistant(
        id: 'builtin-apk-mod',
        name: 'APK Mod',
        enableMemory: true,
        autoOrganizeMemory: true,
        localToolIds: [LocalToolNames.agentRuntimeGuide],
      );

      final raw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.agentRuntimeGuide,
        const <String, dynamic>{},
        assistant,
        worldBookProvider: worldBooks,
        agentSkillProvider: skills,
        instructionInjectionProvider: injections,
        memoryRepository: memory,
      );

      final payload = jsonDecode(raw!) as Map<String, dynamic>;
      expect(payload['automatic']['memory']['enabled'], isTrue);
      expect(payload['onDemand']['worldBooks']['active'], contains('APK 说明书'));
      expect(payload['onDemand']['installedSkills']['enabledCount'], 1);
      expect(
        payload['automatic']['instructionInjections']['active'],
        isNotEmpty,
      );
      expect(payload['availableLocalToolCount'], greaterThanOrEqualTo(1));
      expect(
        payload['availableLocalTools'],
        contains(LocalToolNames.agentRuntimeGuide),
      );
      expect(jsonEncode(payload), isNot(contains('APK Mod 修改纪律：')));
      expect(payload['contextReadiness']['worldBooks']['loaded'], isTrue);
      expect(
        payload['contextReadiness']['instructionInjections']['promptChars'],
        greaterThan(0),
      );
      expect(
        payload['contextReadiness']['memory']['repositoryAvailable'],
        isTrue,
      );
      expect(
        payload['automatic']['memory']['memoryContentAutoInjected'],
        isFalse,
      );
    },
  );

  // 2026-11-24（v111）：以下两项（MCP 路由推荐 + Agent 路由激活内置技能）
  // 随路由工具整体删除——两者断言的都是路由载荷字段（modeCapabilities /
  // recommendedTools / activeBuiltInSkills / prefetchedKnowledge），
  // 无现存 API 可改写；agent_runtime_guide 本身的断言见上。
}
