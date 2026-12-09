import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/logging/context_log_models.dart';
import 'package:solab/core/services/logging/context_logger.dart';
import 'package:solab/core/services/search/search_tool_service.dart';
import 'package:solab/features/home/services/message_builder_service.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

class _FakeBuildContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatService extends ChatService {
  _FakeChatService(this._toolEventsByMessageId);

  final Map<String, List<Map<String, dynamic>>> _toolEventsByMessageId;

  @override
  List<Map<String, dynamic>> getToolEvents(String assistantMessageId) {
    return List<Map<String, dynamic>>.of(
      _toolEventsByMessageId[assistantMessageId] ?? const [],
    );
  }
}

ChatMessage _message({
  required String id,
  required String role,
  required String content,
}) {
  return ChatMessage(
    id: id,
    role: role,
    content: content,
    conversationId: 'conversation-1',
  );
}

MessageBuilderService _service({
  Map<String, List<Map<String, dynamic>>> toolEvents = const {},
}) {
  return MessageBuilderService(
    chatService: _FakeChatService(toolEvents),
    contextProvider: _FakeBuildContext(),
  );
}

bool _hasSegmentsKey(List<Map<String, dynamic>> messages) {
  return messages.any(
    (message) => message.containsKey(kelivoContextSegmentsKey),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ContextLogger.setEnabled(false);
  });

  tearDown(() async {
    await ContextLogger.setEnabled(false);
  });

  test(
    'source attribution works with logging disabled and is stripped before sending',
    () {
      final service = _service();
      final apiMessages = service.buildApiMessages(
        messages: [
          _message(id: 'u1', role: 'user', content: 'hello'),
          _message(id: 'a1', role: 'assistant', content: 'hi'),
        ],
        versionSelections: const {},
        currentConversation: Conversation(title: 'test'),
      );

      service.injectSearchPrompt(
        apiMessages,
        SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        const Assistant(id: 'a1', name: 'A', searchEnabled: true),
        false,
      );

      expect(_hasSegmentsKey(apiMessages), isTrue);
      expect(
        segmentsFromTaggedMessage(apiMessages.first).single.source,
        ContextSource.searchPrompt,
      );
      service.stripInternalRevisionIds(apiMessages);
      expect(_hasSegmentsKey(apiMessages), isFalse);
    },
  );

  test('原地压缩：截断后的会话把摘要注入系统提示（模型保留纲）', () async {
    final service = _service();
    final apiMessages = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'base'},
      {'role': 'user', 'content': '你好'},
    ];
    final conversation = Conversation(
      title: 'test',
      truncateIndex: 2,
      summary: '早前讨论了登录改造。',
      lastSummarizedMessageCount: 2,
    );
    await service.injectConversationSummary(apiMessages, conversation);
    expect(
      apiMessages.first['content'].toString(),
      contains('早前讨论了登录改造。'),
      reason: '截断掉的旧消息必须由摘要顶上（发送链路注入）',
    );
    // 无摘要/未截断且未覆盖全部：不注入。
    final untouched = <Map<String, dynamic>>[
      {'role': 'system', 'content': 'base'},
    ];
    await service.injectConversationSummary(
      untouched,
      Conversation(
        title: 't2',
        truncateIndex: -1,
        summary: '旧摘要',
        lastSummarizedMessageCount: 5,
      ),
    );
    expect(untouched.first['content'], 'base');
  });

  test(
    'enabled buildApiMessages tags chatHistory, toolCall, and toolResult',
    () async {
      // 复核（第 6 轮，原被 skip）：旧理由「toolEvents 未触发 toolMessages
      // 分支」不成立——分支正常触发（下方 source 断言通过）。真实差异只有一处：
      // 合成 assistant tool_calls 消息的 content 是空串
      // （lib/features/home/services/message_builder_service.dart:376），
      // 而旧断言按 '\n\n'（2 字符）记账，属陈旧期望。
      await ContextLogger.setEnabled(true);
      final service = _service(
        toolEvents: {
          'a1': [
            {
              'id': 'call_1',
              'name': 'get_weather',
              'arguments': {'location': 'Hangzhou'},
              'content': 'Cloudy 7~13°C',
            },
          ],
        },
      );

      final apiMessages = service.buildApiMessages(
        messages: [
          _message(id: 'u1', role: 'user', content: '杭州天气'),
          _message(id: 'a1', role: 'assistant', content: '明天多云。'),
        ],
        versionSelections: const {},
        currentConversation: Conversation(title: 'test'),
        includeToolMessages: true,
      );

      final user = apiMessages.firstWhere((m) => m['role'] == 'user');
      final toolCall = apiMessages.firstWhere(
        (m) => m['role'] == 'assistant' && m['tool_calls'] is List,
      );
      final toolResult = apiMessages.firstWhere((m) => m['role'] == 'tool');
      final finalAssistant = apiMessages.lastWhere(
        (m) => m['role'] == 'assistant' && m['tool_calls'] == null,
      );

      expect(
        ContextSegmentTags.read(user).single['source'],
        ContextSource.chatHistory.wireName,
      );
      expect(ContextSegmentTags.read(user).single['length'], '杭州天气'.length);

      expect(
        ContextSegmentTags.read(toolCall).single['source'],
        ContextSource.toolCall.wireName,
      );
      // 记账长度必须等于真正发出去的 content：provider 侧只补 tool_calls /
      // reasoning 回声，不会给空 content 补换行（lib/core/services/api/providers/
      // openai/chat_completions_api.dart:38-57）。
      expect(toolCall['content'], '');
      expect(ContextSegmentTags.read(toolCall).single['length'], 0);

      expect(
        ContextSegmentTags.read(toolResult).single['source'],
        ContextSource.toolResult.wireName,
      );
      expect(
        ContextSegmentTags.read(toolResult).single['length'],
        'Cloudy 7~13°C'.length,
      );

      expect(
        ContextSegmentTags.read(finalAssistant).single['source'],
        ContextSource.chatHistory.wireName,
      );
      expect(
        ContextSegmentTags.read(finalAssistant).single['length'],
        '明天多云。'.length,
      );
    },
  );

  test(
    'injectSearchPrompt appends a second segment and keeps \\n\\n',
    () async {
      await ContextLogger.setEnabled(true);
      final service = _service();
      final apiMessages = <Map<String, dynamic>>[
        {'role': 'system', 'content': 'sys'},
      ];
      ContextSegmentTags.replaceWithSingle(
        apiMessages.first,
        source: ContextSource.systemPrompt,
        length: 3,
      );

      service.injectSearchPrompt(
        apiMessages,
        SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        const Assistant(id: 'a1', name: 'A', searchEnabled: true),
        false,
      );

      final content = apiMessages.first['content'] as String;
      final prompt = SearchToolService.getSystemPrompt();
      expect(content, 'sys\n\n$prompt');

      final tags = ContextSegmentTags.read(apiMessages.first);
      expect(tags, hasLength(2));
      expect(tags[0]['source'], ContextSource.systemPrompt.wireName);
      expect(tags[0]['length'], 3);
      expect(tags[1]['source'], ContextSource.searchPrompt.wireName);
      expect(tags[1]['length'], 2 + prompt.length);
    },
  );

  test('stripInternalRevisionIds removes the segments key', () async {
    await ContextLogger.setEnabled(true);
    final service = _service();
    final apiMessages = service.buildApiMessages(
      messages: [
        _message(id: 'u1', role: 'user', content: 'hello'),
        _message(id: 'a1', role: 'assistant', content: 'hi'),
      ],
      versionSelections: const {},
      currentConversation: Conversation(title: 'test'),
    );

    expect(apiMessages.first.containsKey(kelivoContextSegmentsKey), isTrue);
    expect(
      apiMessages.first[MessageBuilderService.internalRevisionIdKey],
      'u1',
    );

    service.stripInternalRevisionIds(apiMessages);

    expect(_hasSegmentsKey(apiMessages), isFalse);
    expect(
      apiMessages.any(
        (message) =>
            message.containsKey(MessageBuilderService.internalRevisionIdKey),
      ),
      isFalse,
    );
  });
}
