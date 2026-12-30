import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solab/core/database/business_migration_engine.dart';
import 'package:solab/core/database/business_startup_gate.dart';
import 'package:solab/core/database/chat_database_gateway.dart';
import 'package:solab/core/providers/agent_skill_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/main.dart';

// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';

import 'support/fake_audioplayers_platform.dart';

/// Startup smoke test: a fresh install (empty database, empty preferences)
/// must build the full MyApp widget tree without a first-frame exception.
///
/// Regression guard for the 2.6.0 grey screen: WorkspaceProvider read
/// ExtensionEntityStore before it was registered in the provider list, so
/// the root build threw ProviderNotFoundException and release builds showed
/// Flutter's default grey error box. No earlier test built MyApp whole, so
/// CI stayed green while the app could not start.
void main() {
  testWidgets('fresh install builds MyApp without first-frame exception', (
    tester,
  ) async {
    // No platform audio backend exists in the test environment; the fake
    // keeps audioplayers channel calls from failing as MissingPlugin.
    AudioplayersPlatformInterface.instance = FakeAudioplayersPlatform();
    SharedPreferences.setMockInitialValues({});

    late Directory dir;
    late ChatDatabaseLease lease;
    late dynamic prefs;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('startup_smoke');
      lease = await ChatDatabaseGateway.instance.acquire(
        File('${dir.path}/app.db'),
      );
      final legacy = await SharedPreferencesLegacyBusinessPreferences.open();
      prefs = await BusinessStartupGate.migrateAndLoad(
        repository: lease.businessRepository,
        legacyPreferences: legacy,
      );
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
    });

    sharedAgentSkillProvider = AgentSkillProvider(preferences: prefs);
    final chat = ChatService(existingRepository: lease.chatRepository);
    await tester.pumpWidget(
      MyApp(
        databaseLease: lease,
        businessPreferences: prefs,
        chatService: chat,
        memoryRepository: MemoryRepository(prefs),
        appDataDirectory: dir,
      ),
    );
    await tester.pump();

    expect(
      tester.takeException(),
      isNull,
      reason: 'first frame of a fresh install must not throw',
    );
    expect(find.byType(MyApp), findsOneWidget);
  });
}
