import 'dart:io';

import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/extension_entity_store.dart';
import 'package:solab/core/models/workspace.dart';
import 'package:solab/core/models/workspace_binding.dart';
import 'package:solab/core/providers/agent_skill_provider.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/mcp_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/workspace_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/mcp/mcp_tool_service.dart';
import 'package:solab/core/services/skills/skills_service.dart';
import 'package:solab/core/services/workspace/tool_run_registry.dart';
import 'package:solab/core/services/workspace/workspace_paths.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/features/home/services/tool_handler_service.dart';
import 'package:solab/features/workspace/widgets/skills/conversation_skills_sheet.dart';
import 'package:solab/features/workspace/widgets/skills/skills_pane.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/utils/mcp_structured_image.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';
import '../../../support/fake_workspace_runtime.dart';
import '../../workspace/skills/skills_test_fakes.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

class _InstallingRuntime extends FakeWorkspaceRuntime {
  Future<void> Function()? action;

  @override
  Stream<CommandEvent> run(CommandRequest request) async* {
    await action?.call();
    yield const CommandExited(
      exitCode: 0,
      timedOut: false,
      cancelled: false,
      interrupted: false,
      duration: Duration.zero,
    );
  }
}

void main() {
  late Directory tmp;
  late AppDatabase database;
  late WorkspaceProvider workspaces;
  late Workspace workspace;
  late SkillsService skills;
  late Directory workspaceDir;
  late Directory sessionDir;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('kelivo_agent_skills_');
    workspaceDir = Directory(p.join(tmp.path, 'workspace'))..createSync();
    sessionDir = Directory(p.join(tmp.path, 'session'))..createSync();
    Directory(p.join(sessionDir.path, 'outputs')).createSync();
    database = AppDatabase(NativeDatabase.memory());
    final store = ExtensionEntityStore(database);
    workspaces = WorkspaceProvider(store: store);
    workspace = await workspaces.create(
      name: 'Test',
      kind: WorkspaceKind.linked,
      hostPath: workspaceDir.path,
    );
    skills = SkillsService(
      store: store,
      skillsDirectory: Directory(p.join(tmp.path, 'skills')),
    );
    await skills.loaded;
    await skills.importFromText(
      '---\nname: existing\ndescription: Keep choices\n---\n',
    );
    await skills.setEnabled('existing', false);
    await skills.incrementUseCount('existing');
  });

  tearDown(() async {
    skills.dispose();
    workspaces.dispose();
    await database.close();
    await tmp.delete(recursive: true);
  });

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  ]) {
    testWidgets(
      'agent changes refresh visible skill lists on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(600, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late SettingsProvider settings;
        late AssistantProvider assistants;
        late McpProvider mcp;
        late McpToolService toolService;
        late AgentSkillProvider agentSkills;
        late FakeChatService chat;
        late WorkspaceRuntimeProvider runtimes;
        late _InstallingRuntime runtime;
        late ToolRunRegistry registry;
        // Providers are constructed inside runAsync so their platform-channel
        // loads (flutter_secure_storage) complete outside the FakeAsync zone
        // and the platform variants never share provider state.
        await tester.runAsync(() async {
          settings = SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          mcp = McpProvider(preferences: createBusinessTestPreferences());
          toolService = McpToolService();
          // SkillsPane 需要 AgentSkillProvider（上游同步后新增的依赖）；测试树
          // 此前没有提供，4 个平台变体全挂在 ProviderNotFoundException。
          agentSkills = AgentSkillProvider(
            preferences: createBusinessTestPreferences(),
          );
          chat = FakeChatService();
          runtime = _InstallingRuntime();
          runtimes = WorkspaceRuntimeProvider()..register(runtime);
          registry = ToolRunRegistry();
          await Future.wait([settings.loaded, assistants.loaded]);
        });
        addTearDown(settings.dispose);
        addTearDown(assistants.dispose);
        addTearDown(mcp.dispose);
        addTearDown(toolService.dispose);
        addTearDown(chat.dispose);
        addTearDown(runtimes.dispose);
        addTearDown(registry.dispose);
        addTearDown(agentSkills.dispose);
        late BuildContext context;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<AssistantProvider>.value(
                value: assistants,
              ),
              ChangeNotifierProvider<McpProvider>.value(value: mcp),
              ChangeNotifierProvider<McpToolService>.value(value: toolService),
              ChangeNotifierProvider<ChatService>.value(value: chat),
              ChangeNotifierProvider<WorkspaceProvider>.value(
                value: workspaces,
              ),
              ChangeNotifierProvider<WorkspaceRuntimeProvider>.value(
                value: runtimes,
              ),
              ChangeNotifierProvider<ToolRunRegistry>.value(value: registry),
              ChangeNotifierProvider<SkillsService>.value(value: skills),
              ChangeNotifierProvider<AgentSkillProvider>.value(
                value: agentSkills,
              ),
            ],
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    context = ctx;
                    return const Column(
                      children: [
                        Expanded(child: SkillsPane()),
                        ConversationSkillsPanel(
                          conversationId: 'chat',
                          assistant: null,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final sandboxed = platform != TargetPlatform.macOS;
        final handler = ToolHandlerService(contextProvider: context)
            .buildToolCallHandler(
              settings,
              null,
              workspaceContext: WorkspaceToolContext(
                workspace: workspace,
                binding: WorkspaceBinding(
                  workspaceId: workspace.id,
                  allowAll: true,
                ),
                paths: sandboxed
                    ? WorkspacePaths.sandboxed(
                        workspaceHostRoot: workspaceDir.path,
                        sessionHostDir: sessionDir.path,
                        skillsHostDir: skills.skillsDirectory.path,
                      )
                    : WorkspacePaths.native(
                        workspaceHostRoot: workspaceDir.path,
                        sessionHostDir: sessionDir.path,
                        skillsHostDir: skills.skillsDirectory.path,
                      ),
                sessionDir: sessionDir,
                outputsDir: Directory(p.join(sessionDir.path, 'outputs')),
                runtimeStatus: RuntimeStatus(
                  ready: true,
                  engine: 'test',
                  sandboxed: sandboxed,
                ),
              ),
            )!;
        final installed = Directory(
          p.join(skills.skillsDirectory.path, 'agent-installed'),
        );
        Future<void> run(Future<void> Function() action) async {
          runtime.action = action;
          await tester.runAsync(() async {
            final result = await handler('shell', {
              'command': 'install or update a skill',
            }, toolCallId: 'run');
            expect(
              WorkspaceToolMetadata.fromJson(
                ClientToolResult.fromHandler(result).metadata!,
              ).status,
              'ok',
            );
          });
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        expect(find.text('Agent skill'), findsNothing);
        await run(() async {
          await installed.create();
          await File(p.join(installed.path, 'SKILL.md')).writeAsString(
            '---\nname: Agent skill\ndescription: Installed by a command\n---\n',
          );
        });
        expect(find.text('Agent skill'), findsNWidgets(2));
        expect(
          skills.resolveForAssistant(null).single.record.id,
          'agent-installed',
        );
        expect(
          skills.skills
              .firstWhere((s) => s.record.id == 'existing')
              .record
              .enabled,
          isFalse,
        );
        expect(
          skills.skills
              .firstWhere((s) => s.record.id == 'existing')
              .record
              .useCount,
          1,
        );

        await run(
          () => File(p.join(installed.path, 'SKILL.md')).writeAsString(
            '---\nname: Renamed skill\ndescription: Updated by a command\n---\n',
          ),
        );
        expect(find.text('Agent skill'), findsNothing);
        expect(find.text('Renamed skill'), findsNWidgets(2));
        await run(() => installed.delete(recursive: true));
        expect(find.text('Renamed skill'), findsNothing);
        expect(skills.resolveForAssistant(null), isEmpty);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
