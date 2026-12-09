import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';
import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/models/message_part.dart';
import 'package:solab/core/models/token_usage.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/tts_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/features/chat/widgets/chat_message_widget.dart';
import 'package:solab/features/chat/widgets/timeline_projection.dart';
import 'package:solab/features/chat/widgets/token_display_widget.dart';
import 'package:solab/features/home/controllers/stream_controller.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/features/chat/pages/image_viewer_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../support/loaded_async.dart';

Widget _buildHarness({
  required Widget child,
  Brightness brightness = Brightness.light,
  SettingsProvider? settings,
}) {
  SharedPreferences.setMockInitialValues(const {});
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) =>
            settings ?? SettingsProvider(
      createBusinessTestPreferences(),
      // Hang root cause (proven by local repro): the default secrets backend
      // hits the unmocked flutter_secure_storage channel, whose reply never
      // arrives in tests, so settings.loaded never completes.
      secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()),
    ),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            TtsProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(create: (_) => ToolApprovalService()),
      ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
    ],
    child: MaterialApp(
      theme: ThemeData(brightness: brightness),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

void expectAbove(WidgetTester tester, Finder upper, Finder lower) {
  expect(upper, findsWidgets);
  expect(lower, findsWidgets);
  expect(
    tester.getTopLeft(upper.first).dy,
    lessThan(tester.getTopLeft(lower.first).dy),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('token footer switches between finish and total usage', (
    tester,
  ) async {
    final settings = SettingsProvider(
      createBusinessTestPreferences(),
      // Hang root cause (proven by local repro): the default secrets backend
      // hits the unmocked flutter_secure_storage channel, whose reply never
      // arrives in tests, so settings.loaded never completes.
      secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()),
    );
    await awaitLoadedInRunAsync(settings.loaded);
    final message = ChatMessage(
      role: 'assistant',
      conversationId: 'c',
      content: 'done',
      totalTokens: 350,
      promptTokens: 300,
      completionTokens: 50,
      cachedTokens: 70,
      cacheWriteTokens: 30,
      reasoningTokens: 5,
      durationMs: 5000,
      firstTokenMs: 250,
      finishUsage: const TokenUsage(
        promptTokens: 200,
        completionTokens: 30,
        cachedTokens: 60,
      ),
    );
    await tester.pumpWidget(
      _buildHarness(
        settings: settings,
        child: ChatMessageWidget(message: message, showModelIcon: false),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (final enabled in [false, true, false]) {
      await settings.setShowTotalTokens(enabled);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final display = tester.widget<TokenDisplayWidget>(
        find.byType(TokenDisplayWidget),
      );
      expect(display.totalTokens, enabled ? 350 : 230);
      expect(display.promptTokens, enabled ? 300 : 200);
      expect(display.completionTokens, enabled ? 50 : 30);
      expect(display.cachedTokens, enabled ? 70 : 60);
      expect(display.cacheWriteTokens, enabled ? 30 : 0);
      expect(display.reasoningTokens, enabled ? 5 : 0);
      expect(display.durationMs, 5000);
      expect(display.firstTokenMs, 250);
      expect(display.totalCompletionTokens, 50);
      expect(message.totalTokens, 350);
    }
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'second thought starts collapsed and toggles independently in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        late StateSetter rebuild;
        var firstExpanded = false;
        var reply = 'FINAL_REPLY';
        await tester.pumpWidget(
          _buildHarness(
            brightness: brightness,
            child: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return SingleChildScrollView(
                  child: ChatMessageWidget(
                    message: ChatMessage(
                      id: 'background-tool-reasoning',
                      role: 'assistant',
                      conversationId: 'c1',
                      parts: [
                        const ReasoningPart('FIRST_THOUGHT'),
                        const ToolCallPart(
                          '{"id":"search-1","name":"search","arguments":{},"content":"Found it"}',
                        ),
                        const ReasoningPart('SECOND_THOUGHT'),
                        TextPart(reply),
                      ],
                    ),
                    showModelIcon: false,
                    reasoningSegments: [
                      ReasoningSegment(
                        text: 'FIRST_THOUGHT',
                        expanded: firstExpanded,
                        loading: false,
                        onToggle: () =>
                            setState(() => firstExpanded = !firstExpanded),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('FIRST_THOUGHT'), findsNothing);
        expect(find.text('SECOND_THOUGHT'), findsNothing);
        final thoughts = find.text('Deep Thinking');
        expect(thoughts, findsNWidgets(2));
        final before = tester.getTopLeft(find.text('FINAL_REPLY')).dy;
        // The chain is wrapped in nested AnimatedSize containers: the inner
        // one finishes within one pump cycle, but the outer only re-targets
        // the child's new size on the next frame, so layout needs a second
        // cycle to settle.
        await tester.tap(thoughts.last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('SECOND_THOUGHT'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('FINAL_REPLY')).dy,
          greaterThan(before),
        );
        // A parent update must not undo the second segment's local toggle.
        rebuild(() => reply = 'UPDATED_REPLY');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('SECOND_THOUGHT'), findsOneWidget);
        await tester.tap(thoughts.last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('SECOND_THOUGHT'), findsNothing);
        expect(tester.getTopLeft(find.text('UPDATED_REPLY')).dy, before);
        await tester.tap(thoughts.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('FIRST_THOUGHT'), findsOneWidget);
        expect(find.text('SECOND_THOUGHT'), findsNothing);
        await tester.tap(thoughts.last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('SECOND_THOUGHT'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    timeout: const Timeout(Duration(minutes: 2)),
    );
  }

  testWidgets('historical contentSplits still render reasoning then text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'legacy-splits',
            role: 'assistant',
            content: 'hello',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [0],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    expectAbove(
      tester,
      find.textContaining('plan'),
      find.textContaining('hello'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('historical interleaved splits keep text around thinking', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'legacy-interleave',
            role: 'assistant',
            content: 'beforeAFTER',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [6],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    expectAbove(
      tester,
      find.textContaining('before'),
      find.textContaining('plan'),
    );
    expectAbove(
      tester,
      find.textContaining('plan'),
      find.textContaining('AFTER'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'empty timeline with ToolCallPart falls back to parts when splits exist',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'empty-timeline-tools',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ToolCallPart(
                  '{"id":"c1","name":"lookup","arguments":{},"content":"ok"}',
                ),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [0],
          ),
        ),
      );
      await tester.pump();

      expectAbove(
        tester,
        find.textContaining('lookup'),
        find.textContaining('BODY_HELLO'),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets(
    'empty timeline with ImagePart keeps image ordinal above the body',
    (tester) async {
      const imageUrl = 'https://example.com/empty-timeline.png';
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'empty-timeline-image',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ImagePart(uri: imageUrl),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [0],
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(
          const ValueKey('assistant-message-attachments:empty-timeline-image'),
        ),
        findsNothing,
      );
      expectAbove(
        tester,
        find.byType(Image),
        find.textContaining('BODY_HELLO'),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets('structured parts render reasoning, text, and tool in order', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'structured-parts',
            role: 'assistant',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('plan'),
              TextPart('hello'),
              ToolCallPart(
                '{"id":"c1","name":"lookup","arguments":{},"content":"ok"}',
              ),
              TextPart('done'),
            ],
          ),
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('plan'), findsNothing);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expectAbove(
      tester,
      find.textContaining('plan'),
      find.textContaining('hello'),
    );
    expectAbove(
      tester,
      find.textContaining('hello'),
      find.textContaining('lookup'),
    );
    expectAbove(
      tester,
      find.textContaining('lookup'),
      find.textContaining('done'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'empty contentSplits without structured parts keep thinking above body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'legacy-empty-splits',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            contentSplitOffsets: const [],
            reasoningCountAtSplit: const [],
            toolCountAtSplit: const [],
          ),
        ),
      );
      await tester.pump();

      expectAbove(
        tester,
        find.textContaining('THINK_PLAN'),
        find.textContaining('BODY_HELLO'),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets('empty contentSplits keep reasoning above body', (tester) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'empty-splits',
            role: 'assistant',
            content: 'BODY_HELLO',
            conversationId: 'c1',
            parts: const [ReasoningPart('THINK_PLAN'), TextPart('BODY_HELLO')],
          ),
          showModelIcon: false,
          contentSplitOffsets: const [],
          reasoningCountAtSplit: const [],
          toolCountAtSplit: const [],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('THINK_PLAN'), findsNothing);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expectAbove(
      tester,
      find.textContaining('THINK_PLAN'),
      find.textContaining('BODY_HELLO'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  String toolNameAt(int index, int count) {
    if (index == 1) return 'alpha_search';
    if (index == count) return 'omega_search';
    return 'mid_search_$index';
  }

  List<ToolUIPart> tools(int count) => [
    for (var i = 1; i <= count; i++)
      ToolUIPart(
        id: 'tool-$i',
        toolName: toolNameAt(i, count),
        arguments: const {},
        content: 'ok',
      ),
  ];

  List<MessagePart> toolPartsThenBody(int count) => [
    const ReasoningPart('THINK_PLAN'),
    for (var i = 1; i <= count; i++)
      ToolCallPart(
        '{"id":"tool-$i","name":"${toolNameAt(i, count)}","arguments":{},"content":"ok"}',
      ),
    const TextPart('BODY_HELLO'),
  ];

  testWidgets('incomplete 17-tool splits keep leftover cards above the body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: SingleChildScrollView(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'incomplete-splits-17',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            toolParts: tools(17),
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [7],
          ),
        ),
      ),
    );
    await tester.pump();
    expectAbove(
      tester,
      find.textContaining('omega_search'),
      find.textContaining('BODY_HELLO'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('incomplete 24-tool splits keep leftover cards above the body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: SingleChildScrollView(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'incomplete-splits-24',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            toolParts: tools(24),
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [18],
          ),
        ),
      ),
    );
    await tester.pump();
    expectAbove(
      tester,
      find.textContaining('omega_search'),
      find.textContaining('BODY_HELLO'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'incomplete splits with structured parts keep leftover cards above the body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: SingleChildScrollView(
            child: ChatMessageWidget(
              message: ChatMessage(
                id: 'incomplete-splits-parts',
                role: 'assistant',
                conversationId: 'c1',
                parts: toolPartsThenBody(17),
              ),
              showModelIcon: false,
              reasoningSegments: const [
                ReasoningSegment(
                  text: 'THINK_PLAN',
                  expanded: true,
                  loading: false,
                ),
              ],
              toolParts: tools(17),
              contentSplitOffsets: const [0],
              reasoningCountAtSplit: const [1],
              toolCountAtSplit: const [7],
            ),
          ),
        ),
      );
      await tester.pump();
      expectAbove(
        tester,
        find.textContaining('omega_search'),
        find.textContaining('BODY_HELLO'),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets('overflowing split offsets fall back to thinking above body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'overflow-offset',
            role: 'assistant',
            content: 'hello',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [11],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();
    expectAbove(
      tester,
      find.textContaining('plan'),
      find.textContaining('hello'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'complete historical tool splits keep leftover cards interleaved',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'complete-tools',
              role: 'assistant',
              content: 'beforeAFTER',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(text: 'plan', expanded: true, loading: false),
            ],
            toolParts: tools(2),
            contentSplitOffsets: const [6],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [2],
          ),
        ),
      );
      await tester.pump();
      expectAbove(
        tester,
        find.textContaining('before'),
        find.textContaining('plan'),
      );
      expectAbove(
        tester,
        find.textContaining('omega_search'),
        find.textContaining('AFTER'),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets('illegal contentSplits fall back to parts order', (tester) async {
    Future<void> pumpIllegal({
      required List<int> offsets,
      required List<int> reasoning,
      required List<int> tools,
    }) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'illegal-splits',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('THINK_PLAN'),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: offsets,
            reasoningCountAtSplit: reasoning,
            toolCountAtSplit: tools,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('THINK_PLAN'), findsNothing);
      await tester.tap(find.text('Deep Thinking'));
      await tester.pumpAndSettle();
      expectAbove(
        tester,
        find.textContaining('THINK_PLAN'),
        find.textContaining('BODY_HELLO'),
      );
    }

    await pumpIllegal(
      offsets: const [0],
      reasoning: const [1, 2],
      tools: const [0],
    );
    await pumpIllegal(
      offsets: const [-1],
      reasoning: const [1],
      tools: const [0],
    );
    await pumpIllegal(
      offsets: const [0, 3],
      reasoning: const [2, 1],
      tools: const [0, 0],
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('OpenRouter Claude persist-reload keeps thinking above the body', (
    tester,
  ) async {
    final settings = SettingsProvider(
      createBusinessTestPreferences(),
      // Hang root cause (proven by local repro): the default secrets backend
      // hits the unmocked flutter_secure_storage channel, whose reply never
      // arrives in tests, so settings.loaded never completes.
      secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()),
    );
    final writer = StreamController(
      chatService: ChatService(),
      onStateChanged: () {},
      getSettingsProvider: () => settings,
      getCurrentConversationId: () => 'c1',
    );
    final segment = ReasoningSegmentData()
      ..text = 'THINK_PLAN'
      ..expanded = true
      ..toolStartIndex = 0;
    final persisted = writer.serializeReasoningSegmentsWithSplits(
      [segment],
      reasoningDetails: const [
        {
          'id': 'rd_1',
          'type': 'reasoning.encrypted',
          'data': 'sig',
          'format': 'anthropic-claude-v1',
        },
      ],
    );

    const staleEmptySplits =
        '{"v":2,"segments":[{"text":"THINK_PLAN","expanded":true,"toolStartIndex":0}],"contentSplits":{"offsets":[],"reasoningCounts":[],"toolCounts":[]},"reasoningDetails":[{"id":"rd_1","type":"reasoning.encrypted","data":"sig","format":"anthropic-claude-v1"}]}';

    for (final json in [persisted, staleEmptySplits]) {
      final reader = StreamController(
        chatService: ChatService(),
        onStateChanged: () {},
        getSettingsProvider: () => settings,
        getCurrentConversationId: () => 'c1',
      );
      final message = ChatMessage(
        id: 'or-claude',
        role: 'assistant',
        content: 'BODY_HELLO',
        conversationId: 'c1',
        reasoningSegmentsJson: json,
        parts: const [ReasoningPart('THINK_PLAN'), TextPart('BODY_HELLO')],
      );
      reader.restoreMessageUiState(
        message,
        getToolEventsFromDb: (_) => const [],
        getGeminiThoughtSigFromDb: (_) => null,
      );
      expect(reader.getContentSplitData(message.id), isNull);

      final splits = reader.getContentSplitData(message.id);
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: message,
            showModelIcon: false,
            reasoningSegments: reader
                .getReasoningSegments(message.id)
                ?.map(
                  (s) => ReasoningSegment(
                    text: s.text,
                    expanded: true,
                    loading: false,
                  ),
                )
                .toList(),
            contentSplitOffsets: splits?.offsets,
            reasoningCountAtSplit: splits?.reasoningCounts,
            toolCountAtSplit: splits?.toolCounts,
          ),
        ),
      );
      await tester.pump();
      expectAbove(
        tester,
        find.textContaining('THINK_PLAN'),
        find.textContaining('BODY_HELLO'),
      );
      reader.dispose();
    }
    writer.dispose();
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('ChatBox imported reasoning-then-text parts render both blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'chatbox-reasoning',
            role: 'assistant',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('first thought\nsecond thought'),
              TextPart('Because.'),
            ],
          ),
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('first thought'), findsNothing);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expect(find.textContaining('first thought'), findsWidgets);
    expect(find.textContaining('second thought'), findsWidgets);
    expect(find.textContaining('Because.'), findsWidgets);
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'ChatBox imported text-reasoning-text loads as thinking then body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'chatbox-split',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('think'),
                TextPart('before'),
                TextPart('\nafter'),
              ],
            ),
            showModelIcon: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('think'), findsNothing);
      await tester.tap(find.text('Deep Thinking'));
      await tester.pumpAndSettle();

      expect(find.textContaining('think'), findsWidgets);
      expect(find.textContaining('before'), findsWidgets);
      expect(find.textContaining('after'), findsWidgets);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets(
    'structured image restores viewer, aspect, bubble, and ResizeImage',
    (tester) async {
      const png =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD5N/qhAAAAEklEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'structured-image',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('plan'),
                ImagePart(uri: png),
                TextPart('caption'),
              ],
            ),
            showModelIcon: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // data: URI 的解码要走真实事件循环；测试默认的 FakeAsync 永远等不到
      // 首帧，内联图高度恒为 0，后面的 tap 会落在退化矩形上。
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(
          const ValueKey('assistant-message-attachments:structured-image'),
        ),
        findsNothing,
      );
      final image = tester.widget<Image>(find.byType(Image).first);
      expect(image.height, isNot(kTimelineImageBlockHeight));
      expect(image.image, isA<ResizeImage>());
      expect(find.byType(ImageViewerPage), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('assistant-inline-image:image-ordinal:0')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ImageViewerPage), findsOneWidget);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  
  );

  testWidgets('structured image plus valid splits keeps arrival order', (
    tester,
  ) async {
    const imageUrl = 'https://example.com/inline.png';
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'structured-image-splits',
            role: 'assistant',
            content: 'caption',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('plan'),
              ImagePart(uri: imageUrl),
              TextPart('caption'),
            ],
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [0],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    final attachmentsFinder = find.byKey(
      const ValueKey('assistant-message-attachments:structured-image-splits'),
    );
    expect(attachmentsFinder, findsOneWidget);
    expect(
      find.descendant(of: attachmentsFinder, matching: find.byType(Image)),
      findsOneWidget,
    );
    expectAbove(
      tester,
      find.textContaining('plan'),
      find.textContaining('caption'),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('standalone builtin_search historical message stays visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'chatbox-search',
            role: 'tool',
            conversationId: 'c1',
            content: '{"tool":"builtin_search","arguments":{},"result":"hits"}',
          ),
          showToolCards: true,
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Built-in Search'), findsOneWidget);
    expect(
      tester.getSize(find.byType(ChatMessageWidget)).height,
      greaterThan(20),
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('共享气泡下：只有思考没有工具时，左侧串联线仍显示（2026-10-02 修复）', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final settings = SettingsProvider(
      createBusinessTestPreferences(),
      // Hang root cause (proven by local repro): the default secrets backend
      // hits the unmocked flutter_secure_storage channel, whose reply never
      // arrives in tests, so settings.loaded never completes.
      secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()),
    );
    await awaitLoadedInRunAsync(settings.loaded);
    // 走上游共享气泡路由，并让思考卡片默认展开（否则内容不可见，本来也不该画线）。
    await settings.setChatStepsSharedBubble(true);
    await settings.setAutoCollapseThinking(false);
    await settings.setCollapseThinkingSteps(false);

    await tester.pumpWidget(
      _buildHarness(
        settings: settings,
        child: SingleChildScrollView(
          child: ChatMessageWidget(
            showModelIcon: false,
            message: ChatMessage(
              id: 'reasoning-only',
              role: 'assistant',
              conversationId: 'c-reasoning-only',
              parts: const [
                ReasoningPart('LONG_THINKING_WITHOUT_TOOLS'),
                TextPart('FINAL'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 思考卡片默认折叠：先展开（真机上也是这个动作），再检查串联线。
    final header = find
        .byKey(const ValueKey('chatMessageTimelineStepShell:true:true'))
        .first;
    expect(header, findsOneWidget, reason: '上游共享气泡壳应在用');
    await tester.tap(header);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('chatMessageTimelineContentLine')),
      findsOneWidget,
      reason: '最后一步（也是唯一一步）展开内容后必须画左侧串联线；'
          '修复前这里是 0（线只在 !isLast 时画）',
    );
  },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
