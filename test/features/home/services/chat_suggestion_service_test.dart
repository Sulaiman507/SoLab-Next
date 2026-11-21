import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/chat_message.dart';
import 'package:solab/features/home/services/chat_suggestion_service.dart';

void main() {
  group('ChatSuggestionService.parseSuggestions', () {
    // 契约（2026-09-17 上游同步后）：只接受单个 JSON 对象
    // {"suggestions": [...]}（可被一层 ```json 围栏包裹），不再解析散文/列表。
    // 旧用例喂的是纯文本，所以整组变红——这里按新契约重写，断言点不变。
    test('keeps up to three suggestions and drops the extras', () {
      final suggestions = ChatSuggestionService.parseSuggestions(
        '{"suggestions":["继续解释","给个例子","换种说法","总结一下"]}',
      );

      expect(suggestions, ['继续解释', '给个例子', '换种说法']);
    });

    test('accepts a fenced JSON object (real model output shape)', () {
      final suggestions = ChatSuggestionService.parseSuggestions('''
```json
{"suggestions":["继续解释","给个例子"]}
```
''');

      expect(suggestions, ['继续解释', '给个例子']);
    });

    test('drops empty/duplicate/over-long suggestions, keeps normal length', () {
      final suggestions = ChatSuggestionService.parseSuggestions(
        '{"suggestions":["","继续","  继续  ",'
        '"这是一个明显太长而不适合作为气泡的问题文本，不过现在应该还能保留",'
        '"${'长' * 301}","下一步"]}',
      );

      expect(suggestions, [
        '继续',
        '这是一个明显太长而不适合作为气泡的问题文本，不过现在应该还能保留',
        '下一步',
      ]);
    });

    test('keeps three natural long Chinese questions from model output', () {
      final suggestions = ChatSuggestionService.parseSuggestions(
        '{"suggestions":['
        '"你觉得未来AI会取代人类的工作吗？比如程序员或医生这种职业。",'
        '"如果AI真的变得很聪明，我们该怎么确保它不会做出有害的决定呢？",'
        '"你提到多模态学习，现在有没有什么具体的应用例子让我感受一下？"]}',
      );

      expect(suggestions, [
        '你觉得未来AI会取代人类的工作吗？比如程序员或医生这种职业。',
        '如果AI真的变得很聪明，我们该怎么确保它不会做出有害的决定呢？',
        '你提到多模态学习，现在有没有什么具体的应用例子让我感受一下？',
      ]);
    });

    test('非 JSON 输出被拒绝（旧散文行为已废弃，抛 FormatException）', () {
      // 契约是「只接受 JSON 对象」：散文/列表不再被当建议解析。实现直接抛
      // FormatException（上游同步后的行为），由调用方决定降级方式。
      expect(
        () => ChatSuggestionService.parseSuggestions('1. 继续解释\n- 给个例子'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('ChatSuggestionService.buildContent', () {
    test('全量历史使用持久化截断点排除清上下文之前的消息', () {
      final messages = List.generate(
        100,
        (index) => _suggestionMessage(index, 'message $index'),
      );

      final content = ChatSuggestionService.buildContent(
        messages,
        truncateIndex: 90,
        maxMessages: 100,
      );

      expect(content, isNot(contains('message 89')));
      expect(content, contains('message 90'));
      expect(content, contains('message 99'));
    });

    test('局部窗口索引不能用于全量历史的清上下文边界', () {
      final messages = List.generate(
        100,
        (index) => _suggestionMessage(index, 'message $index'),
      );

      final content = ChatSuggestionService.buildContent(
        messages,
        truncateIndex: 10,
        maxMessages: 100,
      );

      expect(content, contains('message 89'));
      expect(content, contains('message 99'));
    });
  });
}

ChatMessage _suggestionMessage(int index, String content) {
  return ChatMessage(
    id: 'message-$index',
    role: index.isEven ? 'user' : 'assistant',
    content: content,
    conversationId: 'conversation-1',
  );
}
