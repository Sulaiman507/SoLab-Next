import 'dart:convert';
import 'dart:io';

import 'package:solab/core/services/logging/context_log_models.dart';
import 'package:solab/core/services/logging/context_logger.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('kelivo_context_logs_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    await ContextLogger.setEnabled(false);
  });

  tearDown(() async {
    await ContextLogger.setEnabled(false);
    PathProviderPlatform.instance = previousPathProvider;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('disabled logger writes nothing', () async {
    ContextLogger.logPrepared(
      apiMessages: [
        {'role': 'user', 'content': 'hi'},
      ],
      conversationId: 'c1',
      assistantName: 'A',
      provider: 'p',
      model: 'm',
    );
    await ContextLogger.setEnabled(false);
    final logFile = File(
      '${tempDir.path}/logs/${ContextLogger.activeFileName}',
    );
    expect(await logFile.exists(), isFalse);
  });

  test('enabled logger writes one jsonl snapshot', () async {
    await ContextLogger.setEnabled(true);
    ContextLogger.logPrepared(
      apiMessages: [
        {
          'role': 'system',
          'content': 'sys\n\nrules',
          kelivoContextSegmentsKey: [
            ContextSegmentTags.item(
              source: ContextSource.systemPrompt,
              length: 3,
            ),
            ContextSegmentTags.item(
              source: ContextSource.memoryRules,
              length: 7,
            ),
          ],
        },
        {'role': 'user', 'content': 'hello'},
      ],
      conversationId: 'c1',
      assistantName: 'Kelivo',
      provider: 'openai',
      model: 'gpt-4.1',
    );
    await ContextLogger.setEnabled(false);

    final logFile = File(
      '${tempDir.path}/logs/${ContextLogger.activeFileName}',
    );
    expect(await logFile.exists(), isTrue);
    final lines = (await logFile.readAsString())
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    expect(lines, hasLength(1));
    final snapshot = ContextLogSnapshot.fromJson(
      jsonDecode(lines.single) as Map<String, dynamic>,
    );
    expect(snapshot.conversationId, 'c1');
    expect(snapshot.model, 'gpt-4.1');
    expect(snapshot.messages, hasLength(2));
    expect(
      snapshot.messages.first.segments.first.source,
      ContextSource.systemPrompt,
    );
    expect(
      snapshot.messages.first.segments.last.source,
      ContextSource.memoryRules,
    );
    expect(snapshot.totalTokens, greaterThan(0));
  });

  test('snapshot is redacted and capped before writing (B1)', () async {
    await ContextLogger.setEnabled(true);
    const skSecret = 'sk-liveSECRETvalue1234567890';
    const bareSecret = 'bareToolSecretValue987654321';
    final huge = 'A' * (2 * 1024 * 1024);
    ContextLogger.logPrepared(
      apiMessages: [
        {'role': 'user', 'content': 'my key is $skSecret please'},
        {'role': 'tool', 'content': '{"apiKey": "$bareSecret", "note": "ok"}'},
        {'role': 'assistant', 'content': huge},
        {
          'role': 'user',
          'content': 'Authorization: Bearer bearerSECRETtoken123456',
        },
      ],
      conversationId: 'c-secret',
      assistantName: 'A',
      provider: 'p',
      model: 'm',
    );
    await ContextLogger.setEnabled(false);

    final logFile = File(
      '${tempDir.path}/logs/${ContextLogger.activeFileName}',
    );
    final content = await logFile.readAsString();
    expect(content, isNot(contains(skSecret)));
    expect(content, isNot(contains(bareSecret)));
    expect(content, isNot(contains('bearerSECRETtoken123456')));
    expect(content.length, lessThan(1024 * 1024));
    final line = content.split('\n').firstWhere((l) => l.trim().isNotEmpty);
    // Still valid JSONL the tail reader can parse.
    final snapshot = ContextLogSnapshot.fromJson(
      jsonDecode(line) as Map<String, dynamic>,
    );
    expect(snapshot.messages, hasLength(4));
    expect(snapshot.messages[2].segments.first.text, contains('truncated'));
  });

  test('many large messages stay under the snapshot cap (B1)', () {
    final snapshot = ContextLogger.buildSnapshot(
      apiMessages: [
        for (var i = 0; i < 300; i++)
          {'role': 'user', 'content': 'msg-$i ${'B' * 20000}'},
      ],
      conversationId: 'c-many',
      assistantName: 'A',
      provider: 'p',
      model: 'm',
    );
    final line = ContextLogger.encodeSnapshotForLog(snapshot);
    expect(line.length, lessThanOrEqualTo(ContextLogger.maxLineChars));
    final decoded = ContextLogSnapshot.fromJson(
      jsonDecode(line) as Map<String, dynamic>,
    );
    expect(decoded.messages, isNotEmpty);
  });

  test('secret straddling the segment cap does not leak its head', () {
    final filler = 'x' * (ContextLogger.maxSegmentChars - 10);
    final snapshot = ContextLogger.buildSnapshot(
      apiMessages: [
        {
          'role': 'tool',
          'content': '$filler {"apiKey": "straddleSECRETvalue123456789"}',
        },
      ],
      conversationId: 'c-straddle',
      assistantName: 'A',
      provider: 'p',
      model: 'm',
    );
    final line = ContextLogger.encodeSnapshotForLog(snapshot);
    expect(line, isNot(contains('straddleSECRET')));
  });

  test('segment meta is redacted and capped (B1)', () {
    final snapshot = ContextLogSnapshot(
      timestamp: DateTime(2026, 1, 1),
      conversationId: 'c-meta',
      assistantName: 'A',
      provider: 'p',
      model: 'm',
      totalTokens: 1,
      messages: [
        ContextLogMessage(
          role: 'tool',
          segments: [
            ContextSegment(
              source: ContextSource.toolResult,
              text: 'ok',
              tokens: 1,
              meta: {
                'apiKey': 'metaSECRETvalue123456',
                'nested': {'authorization': 'Bearer metaBearerSECRET123'},
                'count': 3,
              },
            ),
          ],
        ),
      ],
    );
    final line = ContextLogger.encodeSnapshotForLog(snapshot);
    expect(line, isNot(contains('metaSECRETvalue123456')));
    expect(line, isNot(contains('metaBearerSECRET123')));
    expect(jsonDecode(line), isA<Map<String, dynamic>>());
  });
}
