import 'package:solab/features/chat/utils/prompt_injection_selection.dart';
import 'package:solab/features/home/widgets/world_book_sheet.dart';
import 'package:solab/features/home/services/message_generation_service.dart';
import 'package:solab/features/home/services/context_usage_service.dart';
import 'package:solab/features/home/controllers/generation_controller.dart';
import 'package:solab/features/home/controllers/stream_controller.dart'
    as stream_ctrl;
import 'package:solab/core/services/mcp/mcp_tool_service.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/core/services/logging/context_logger.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/home/widgets/conversation_system_prompt_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/core/models/conversation_prompt_settings.dart';
import 'package:solab/core/models/instruction_injection.dart';
import 'package:solab/core/models/world_book.dart';
import 'package:solab/core/providers/instruction_injection_provider.dart';
import 'package:solab/core/providers/user_provider.dart';
import 'package:solab/core/providers/world_book_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/world_book_activation.dart';
import 'package:solab/features/home/services/message_builder_service.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

class _Chat extends ChatService {
  _Chat(this.repository);
  final ChatDatabaseRepository repository;
  final conversations = <String, Conversation>{};
  final revisions = <String, int>{};
  int historyReads = 0;
  int extrasWrites = 0;

  @override
  bool get initialized => true;
  @override
  Conversation? getConversation(String id) => conversations[id];
  @override
  int contextRevision(String conversationId) => revisions[conversationId] ?? 0;

  @override
  Future<void> updateConversationExtras(
    String id,
    Map<String, dynamic> Function(Map<String, dynamic>) update,
  ) async {
    extrasWrites++;
    await repository.updateConversationExtras(id, update);
    conversations[id] = (await repository.getConversation(id))!;
    revisions[id] = contextRevision(id) + 1;
    notifyListeners();
  }

  @override
  Future<int> resolveMessageCount(String id) async =>
      (await repository.getConversation(id))!.messageIds.length;

  @override
  Future<List<ChatMessage>> loadSelectedContextMessages(
    String id, {
    required int truncateIndex,
    required int limit,
    String? throughRevisionId,
    bool includeFollowingAssistant = false,
  }) {
    historyReads++;
    return repository.getSelectedContextMessages(
      id,
      truncateIndex: truncateIndex,
      limit: limit,
      throughRevisionId: throughRevisionId,
      includeFollowingAssistant: includeFollowingAssistant,
    );
  }
}

class _Routes extends Fake implements McpToolRouteSnapshot {}

class _Stream extends Fake implements stream_ctrl.StreamController {}

class _Generation extends Fake implements GenerationController {
  @override
  Map<String, String>? buildCustomHeaders(Assistant? assistant) => null;
  @override
  Map<String, dynamic>? buildCustomBody(Assistant? assistant) => null;
  @override
  McpToolRouteSnapshot captureMcpToolRoutes(Assistant? assistant) => _Routes();
  @override
  bool isToolModel(String providerKey, String modelId) => false;
  @override
  List<Map<String, dynamic>> buildToolDefinitions(
    SettingsProvider settings,
    Assistant? assistant,
    String providerKey,
    String modelId,
    bool hasBuiltInSearch, {
    McpToolRouteSnapshot? mcpRouteSnapshot,
    Set<String>? includeToolNames,
    bool includeExternalMcpTools = false,
    WorkspaceToolContext? workspaceContext,
    String? conversationId,
  }) => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BusinessTestHarness harness;
  late ChatDatabaseRepository repository;
  late _Chat chat;
  late WorldBookProvider books;
  late InstructionInjectionProvider injections;
  late UserProvider user;
  late SettingsProvider settings;
  late BuildContext context;
  late MessageBuilderService builder;

  setUp(() async {
    harness = await createBusinessTestHarness();
    repository = ChatDatabaseRepository(harness.database);
    await repository.ensureReady();
    chat = _Chat(repository);
    books = WorldBookProvider(preferences: harness.preferences);
    injections = InstructionInjectionProvider(preferences: harness.preferences);
    user = UserProvider(preferences: harness.preferences);
    settings = SettingsProvider(harness.preferences, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
    await settings.loaded;
    await ContextLogger.setEnabled(false);
    await books.initialize();
    await injections.initialize();
    for (final id in ['one', 'two']) {
      final conversation = Conversation(
        id: id,
        title: id,
        assistantId: 'assistant',
        extras: const {'keep': true},
      );
      await repository.putConversation(conversation);
      chat.conversations[id] = conversation;
    }
  });

  Future<void> mount(
    WidgetTester tester, {
    Widget child = const SizedBox(),
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<WorldBookProvider>.value(value: books),
          ChangeNotifierProvider<InstructionInjectionProvider>.value(
            value: injections,
          ),
          ChangeNotifierProvider<UserProvider>.value(value: user),
        ],
        child: MaterialApp(
          theme: ThemeData(platform: platform),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              context = ctx;
              return Scaffold(body: child);
            },
          ),
        ),
      ),
    );
    builder = MessageBuilderService(
      chatService: chat,
      contextProvider: context,
    );
  }

  testWidgets(
    'prepared request carries its original configuration into generation',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        const assistant = Assistant(
          id: 'assistant',
          name: 'A',
          enableMemory: true,
        );
        await settings.setMemoryRulesPromptEn('ORIGINAL_RULES');
        await settings.setMemoryPromptLang('en');
        await injections.add(
          const InstructionInjection(
            id: 'instruction',
            title: 'Instruction',
            prompt: 'ORIGINAL_INSTRUCTION',
          ),
        );
        await injections.setActiveIds([
          'instruction',
        ], assistantId: assistant.id);
        final generation = MessageGenerationService(
          chatService: chat,
          messageBuilderService: builder,
          generationController: _Generation(),
          streamController: _Stream(),
          contextProvider: context,
        );
        final prepared = await generation.prepareApiMessagesWithInjections(
          messages: [],
          versionSelections: {},
          currentConversation: chat.getConversation('one'),
          settings: settings,
          assistant: assistant,
          assistantId: assistant.id,
          providerKey: 'test',
          modelId: 'model',
        );
        expect(
          prepared.apiMessages.first['content'],
          contains('ORIGINAL_RULES'),
        );
        expect(
          prepared.apiMessages.first['content'],
          contains('ORIGINAL_INSTRUCTION'),
        );
        expect(prepared.contextUsageRevision, chat.contextRevision('one'));
        expect(
          prepared.contextUsageConfiguration,
          contextUsageConfiguration(
            settings: settings,
            config: settings.getProviderConfig('test'),
            providerKey: 'test',
            modelId: 'model',
            assistant: assistant,
            instructions: injections,
            worldBooks: books,
            conversation: chat.getConversation('one'),
          ),
        );
        await chat.updateConversationExtras(
          'one',
          (extras) => {...extras, 'changed': true},
        );
        await settings.setMemoryRulesPromptEn('CHANGED_RULES');
        final ctx = generation.buildGenerationContext(
          assistantMessage: ChatMessage(
            role: 'assistant',
            content: '',
            conversationId: 'one',
          ),
          prepared: prepared,
          userImagePaths: [],
          allowImagesApiRouting: false,
          providerKey: 'test',
          modelId: 'model',
          assistant: assistant,
          settings: settings,
          supportsReasoning: false,
          enableReasoning: false,
          generateTitleOnFinish: false,
        );
        expect(
          ctx.contextUsageConfiguration,
          prepared.contextUsageConfiguration,
        );
        expect(ctx.contextUsageRevision, prepared.contextUsageRevision);
        expect(ctx.contextUsageRevision, isNot(chat.contextRevision('one')));
        expect(
          ctx.contextUsageConfiguration,
          isNot(
            contextUsageConfiguration(
              settings: settings,
              config: settings.getProviderConfig('test'),
              providerKey: 'test',
              modelId: 'model',
              assistant: assistant,
              instructions: injections,
              worldBooks: books,
              conversation: chat.getConversation('one'),
            ),
          ),
        );
      });
    },
  );

  testWidgets(
    'context previews inject timed lore without persisting activation',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await books.addBook(
          const WorldBook(
            id: 'timed',
            entries: [
              WorldBookEntry(
                id: 'entry',
                content: 'TIMED_LORE',
                constantActive: true,
                sticky: 2,
              ),
            ],
          ),
        );
        await books.setActiveBookIds(['timed'], assistantId: 'assistant');
        final generation = MessageGenerationService(
          chatService: chat,
          messageBuilderService: builder,
          generationController: _Generation(),
          streamController: _Stream(),
          contextProvider: context,
        );
        Future<void> preview() async {
          final result = await generation.previewContextAssembly(
            conversationId: 'one',
            providerKey: 'Test',
            modelId: 'model',
            assistantId: 'assistant',
          );
          expect(result.worldBookText, contains('TIMED_LORE'));
          expect(result.injectionsText, isNot(contains('TIMED_LORE')));
        }

        for (var i = 0; i < 3; i++) {
          await preview();
        }
        expect(chat.extrasWrites, 0);
        expect((await repository.getConversation('one'))!.extras, {
          'keep': true,
        });

        // A real request still records activation; later previews leave it alone.
        await generation.assembleUnprocessedRequestContext(
          messages: [],
          versionSelections: {},
          currentConversation: chat.getConversation('one'),
          settings: settings,
          assistant: null,
          assistantId: 'assistant',
          providerKey: 'Test',
          modelId: 'model',
        );
        expect(chat.extrasWrites, 1);
        expect(
          (await repository.getConversation('one'))!.extras,
          contains(WorldBookActivation.extrasKey),
        );
        await preview();
        expect(chat.extrasWrites, 1);
      });
    },
  );

  testWidgets(
    'preparation uses saved conversation prompts even when the controller snapshot is stale',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        final stale = chat.getConversation('one')!;
        await injections.add(
          const InstructionInjection(
            id: 'local',
            title: 'Local',
            prompt: 'LOCAL_INJECTION',
          ),
        );
        await books.addBook(
          const WorldBook(
            id: 'local',
            entries: [
              WorldBookEntry(
                id: 'entry',
                content: 'LOCAL_BOOK',
                constantActive: true,
              ),
            ],
          ),
        );
        await chat.updateConversationExtras(
          'one',
          (extras) => const ConversationPromptSettings(
            systemPrompt: 'SAVED',
            instructionIds: ['local'],
            worldBookIds: ['local'],
          ).applyTo(extras),
        );
        final generation = MessageGenerationService(
          chatService: chat,
          messageBuilderService: builder,
          generationController: _Generation(),
          streamController: _Stream(),
          contextProvider: context,
        );
        final prepared = await generation.prepareApiMessagesWithInjections(
          messages: [
            ChatMessage(
              id: 'user',
              role: 'user',
              content: 'hello',
              conversationId: 'one',
            ),
          ],
          versionSelections: {},
          currentConversation: stale,
          settings: settings,
          assistant: const Assistant(
            id: 'assistant',
            name: 'Assistant',
            systemPrompt: 'OLD',
            allowConversationSystemPrompt: true,
            allowConversationPromptInjection: true,
          ),
          assistantId: 'assistant',
          providerKey: 'test',
          modelId: 'model',
        );
        expect(prepared.apiMessages.first['content'], contains('SAVED'));
        expect(
          prepared.apiMessages.first['content'],
          contains('LOCAL_INJECTION'),
        );
        expect(prepared.apiMessages.first['content'], contains('LOCAL_BOOK'));
        expect(prepared.apiMessages.first['content'], isNot(contains('OLD')));
      });
    },
  );

  testWidgets(
    'rapid conversation selection changes are atomic and preserve assistant defaults',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await books.setActiveBookIds(['shared'], assistantId: 'assistant');
        await Future.wait([
          togglePromptSelection(
            context,
            'first',
            kind: PromptSelectionKind.worldBook,
            conversationId: 'one',
          ),
          togglePromptSelection(
            context,
            'second',
            kind: PromptSelectionKind.worldBook,
            conversationId: 'one',
          ),
        ]);
        expect(
          ConversationPromptSettings.fromExtras(
            chat.getConversation('one')!.extras,
          ).worldBookIds.toSet(),
          {'first', 'second'},
        );
        await setPromptSelection(
          context,
          [],
          kind: PromptSelectionKind.worldBook,
          conversationId: 'one',
        );
        expect(
          ConversationPromptSettings.fromExtras(
            chat.getConversation('one')!.extras,
          ).worldBookIds,
          isEmpty,
        );
        expect(books.activeBookIdsFor('assistant'), ['shared']);
      });
    },
  );

  testWidgets(
    'world book picker saves only the selected conversation and displays enabled counts',
    (tester) async {
      await tester.runAsync(() async {
        await books.addBook(
          const WorldBook(
            id: 'pick',
            name: 'Pick me',
            entries: [
              WorldBookEntry(id: 'a', content: 'A', constantActive: true),
              WorldBookEntry(
                id: 'b',
                content: 'B',
                constantActive: true,
                enabled: false,
              ),
            ],
          ),
        );
      });
      await mount(
        tester,
        child: const WorldBookSheet(
          assistantId: 'assistant',
          conversationId: 'one',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1/2 enabled'), findsOneWidget);
      // 面板头部显示「已选/总数」：测试环境里除了本用例加的书，还有内置知识书
      // （harness 初始化时会种下），所以按实际总数断言——要验的是「本会话未选
      // → 点选后变 1」，不是书的总本数。
      final bookTotal = books.books.length;
      expect(find.text('World Book (0/$bookTotal)'), findsOneWidget);
      await tester.tap(find.text('Pick me'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pumpAndSettle();
      expect(find.text('World Book (1/$bookTotal)'), findsOneWidget);
      expect(
        ConversationPromptSettings.fromExtras(
          chat.getConversation('one')!.extras,
        ).worldBookIds,
        ['pick'],
      );
      expect(
        ConversationPromptSettings.fromExtras(
          chat.getConversation('two')!.extras,
        ).worldBookIds,
        isEmpty,
      );
      expect(books.activeBookIdsFor('assistant'), isEmpty);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets(
      '${platform.name} conversation prompt editor saves and clears only its own conversation',
      (tester) async {
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await mount(
          tester,
          platform: platform,
          child: const ConversationSystemPromptButton(
            assistantId: 'assistant',
            conversationId: 'one',
          ),
        );
        await tester.tap(
          find.byKey(const ValueKey('conversation-system-prompt-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(Dialog),
          platform == TargetPlatform.macOS ? findsOneWidget : findsNothing,
        );
        await tester.enterText(
          find.byType(TextField),
          'Only this conversation',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          // Wait for the save transaction before reading its result.
          final saved = await repository.getConversation('one');
          expect(
            saved!.extras[ConversationPromptSettings.systemPromptKey],
            'Only this conversation',
          );
          expect(
            chat
                .getConversation('two')!
                .extras
                .containsKey(ConversationPromptSettings.systemPromptKey),
            isFalse,
          );
        });
        await tester.tap(
          find.byKey(const ValueKey('conversation-system-prompt-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use assistant prompt'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final saved = await repository.getConversation('one');
          expect(
            saved!.extras.containsKey(
              ConversationPromptSettings.systemPromptKey,
            ),
            isFalse,
          );
          expect(saved.extras['keep'], true);
        });
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'conversation system prompt overrides only when allowed; empty restores assistant',
    (tester) async {
      await mount(tester);
      const assistant = Assistant(
        id: 'assistant',
        name: 'Assistant',
        systemPrompt: 'BASE',
        allowConversationSystemPrompt: true,
      );
      final conversation = chat
          .getConversation('one')!
          .copyWith(
            extras: const {
              ConversationPromptSettings.systemPromptKey: 'CUSTOM {model_id}',
            },
          );
      for (final scenario in [
        (assistant, conversation, 'CUSTOM model'),
        (
          assistant.copyWith(allowConversationSystemPrompt: false),
          conversation,
          'BASE',
        ),
        (assistant, chat.getConversation('two')!, 'BASE'),
      ]) {
        final messages = <Map<String, dynamic>>[
          {'role': 'user', 'content': 'hello'},
        ];
        builder.injectSystemPrompt(
          messages,
          scenario.$1,
          'model',
          conversation: scenario.$2,
        );
        builder.stripInternalRevisionIds(messages);
        // The override is the FIRST part of the system message; the
        // standard injections (language rule, goal-mode marker) are
        // appended after it.
        expect(messages.first['role'], 'system');
        expect(
          (messages.first['content'] as String).startsWith(scenario.$3),
          isTrue,
          reason: 'system prompt should start with ${scenario.$3}',
        );
        expect(messages, hasLength(2));
      }
      final decoded = Assistant.fromJson(
        assistant.copyWith(allowConversationPromptInjection: true).toJson(),
      );
      expect(decoded.allowConversationSystemPrompt, isTrue);
      expect(decoded.allowConversationPromptInjection, isTrue);
    },
  );

  testWidgets(
    'conversation selections, including empty, replace assistant selections',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        for (final id in ['shared', 'local']) {
          await books.addBook(
            WorldBook(
              id: id,
              entries: [
                WorldBookEntry(
                  id: id,
                  content: 'BOOK_$id',
                  constantActive: true,
                ),
              ],
            ),
          );
          await injections.add(
            InstructionInjection(id: id, title: id, prompt: 'PROMPT_$id'),
          );
        }
        await books.setActiveBookIds(['shared'], assistantId: 'assistant');
        await injections.setActiveIds(['shared'], assistantId: 'assistant');
        await chat.updateConversationExtras(
          'one',
          (extras) => const ConversationPromptSettings(
            instructionIds: ['local'],
            worldBookIds: ['local'],
          ).applyTo(extras),
        );
        for (final scenario in [
          ('one', true, 'local'),
          ('two', true, ''),
          ('one', false, 'shared'),
        ]) {
          final messages = <Map<String, dynamic>>[
            {'role': 'user', 'content': 'hello'},
          ];
          final conversation = chat.getConversation(scenario.$1);
          await builder.injectInstructionPrompts(
            messages,
            'assistant',
            conversation: conversation,
            conversationScoped: scenario.$2,
          );
          await builder.injectWorldBookPrompts(
            messages,
            'assistant',
            conversation: conversation,
            conversationScoped: scenario.$2,
          );
          if (scenario.$3.isEmpty) {
            expect(messages, hasLength(1));
          } else {
            expect(messages.first['content'], contains('BOOK_${scenario.$3}'));
            expect(
              messages.first['content'],
              contains('PROMPT_${scenario.$3}'),
            );
            expect(
              messages.first['content'],
              isNot(contains(scenario.$3 == 'local' ? 'shared' : 'local')),
            );
          }
        }
        expect(chat.getConversation('one')!.extras['keep'], true);
        expect(books.activeBookIdsFor('assistant'), ['shared']);
        expect(injections.activeIdsFor('assistant'), ['shared']);
      });
    },
  );

  testWidgets(
    'timers use full selected history despite a bounded request and survive reloading',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await books.addBook(
          const WorldBook(
            id: 'timed',
            entries: [
              WorldBookEntry(
                id: 'entry',
                content: 'TIMED',
                keywords: ['dragon'],
                scanDepth: 1,
                sticky: 2,
                cooldown: 2,
                delay: 3,
              ),
            ],
          ),
        );
        await books.setActiveBookIds(['timed'], assistantId: 'assistant');
        final history = <ChatMessage>[];
        Future<ChatMessage> add(String role, String content) async {
          final message = ChatMessage(
            id: 'm${history.length}',
            conversationId: 'one',
            role: role,
            content: content,
          );
          history.add(message);
          await repository.putMessage(message);
          chat.conversations['one'] = (await repository.getConversation(
            'one',
          ))!;
          return message;
        }

        Future<List<Map<String, dynamic>>> inject(
          List<ChatMessage> source,
        ) async {
          final messages = builder.buildApiMessages(
            messages: source,
            versionSelections: {},
            currentConversation: chat.getConversation('one'),
          );
          await builder.injectWorldBookPrompts(
            messages,
            'assistant',
            conversation: chat.getConversation('one'),
            sourceMessages: source,
          );
          return messages;
        }

        await add('user', 'hello');
        // A completed empty reply still counts; the new streaming placeholder does not.
        await add('assistant', '');
        final trigger = await add('user', 'dragon');
        final placeholder = ChatMessage(
          id: 'pending',
          role: 'assistant',
          content: '',
          conversationId: 'one',
          isStreaming: true,
        );
        final triggered = await inject([trigger, placeholder]);
        expect(triggered.first['content'], contains('TIMED'));
        final persisted = (await repository.getConversation('one'))!;
        expect(
          (persisted.extras[WorldBookActivation.extrasKey]
              as Map)['messageCount'],
          3,
        );
        expect(chat.historyReads, 1);
        // Simulate reloading the serialized conversation and constructing a fresh builder.
        chat.conversations['one'] = Conversation.fromJson(persisted.toJson());
        builder = MessageBuilderService(
          chatService: chat,
          contextProvider: context,
        );
        expect(
          (await inject([trigger, placeholder])).first['content'],
          contains('TIMED'),
        );
        await add('assistant', 'away');
        final next = await add('user', 'away');
        expect((await inject([next])).first['content'], contains('TIMED'));
        await add('assistant', 'away');
        final cooling = await add('user', 'dragon');
        expect(await inject([cooling]), hasLength(1));
        // Regenerating before the trigger must not count later conversation messages.
        expect(await inject([history.first]), hasLength(1));
        expect(chat.getConversation('one')!.extras['keep'], isTrue);
      });
    },
  );

  testWidgets(
    'world book injection keeps position, role and priority ordering',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await books.addBook(
          const WorldBook(
            id: 'positions',
            entries: [
              WorldBookEntry(
                id: 'after',
                content: 'AFTER',
                constantActive: true,
              ),
              WorldBookEntry(
                id: 'before',
                content: 'BEFORE',
                constantActive: true,
                position: WorldBookInjectionPosition.beforeSystemPrompt,
              ),
              WorldBookEntry(
                id: 'top',
                content: 'TOP',
                constantActive: true,
                position: WorldBookInjectionPosition.topOfChat,
                role: WorldBookInjectionRole.assistant,
              ),
              WorldBookEntry(
                id: 'bottom',
                content: 'BOTTOM',
                constantActive: true,
                position: WorldBookInjectionPosition.bottomOfChat,
              ),
            ],
          ),
        );
        await books.setActiveBookIds(['positions'], assistantId: 'assistant');
        final messages = <Map<String, dynamic>>[
          {'role': 'system', 'content': 'BASE'},
          {'role': 'user', 'content': 'hello'},
        ];
        await builder.injectWorldBookPrompts(messages, 'assistant');
        expect(messages.first['content'], 'BEFORE\nBASE\nAFTER');
        builder.stripInternalRevisionIds(messages);
        expect(messages[1], {'role': 'assistant', 'content': 'TOP'});
        expect(messages[messages.length - 2]['content'], contains('BOTTOM'));
        expect(messages.last, {'role': 'user', 'content': 'hello'});
      });
    },
  );
}
