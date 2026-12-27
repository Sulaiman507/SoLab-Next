import 'dart:convert';

import 'bounded_log_writer.dart';
import 'context_log_models.dart';
import 'log_redactor.dart';

class ContextLogger {
  ContextLogger._();

  static const String activeFileName = 'context_logs.txt';
  static const String rotatedFilePrefix = 'context_logs_';

  /// B1 caps: a single segment, the total segment text per snapshot,
  /// and the final serialized line. The line cap matches
  /// RequestLogger.maxLineChars so the viewer can always open the file.
  static const int maxSegmentChars = 32 * 1024;
  static const int maxSnapshotTextChars = 256 * 1024;
  static const int maxLineChars = 1024 * 1024;

  static bool _enabled = false;
  static bool get enabled => _enabled;

  static final BoundedLogWriter _writer = BoundedLogWriter(
    label: 'ContextLogger',
    activeFileName: activeFileName,
    rotatedFilePrefix: rotatedFilePrefix,
  );

  static int get droppedCount => _writer.droppedCount;
  static bool get writerHealthy => _writer.isHealthy;

  static Future<void> setEnabled(bool v) async {
    if (_enabled == v) return;
    if (!v) {
      // Drain writes queued while still enabled before flipping the
      // flag, matching the previous queue behaviour.
      await _writer.close();
    }
    _enabled = v;
  }

  static ContextLogSnapshot buildSnapshot({
    required List<Map<String, dynamic>> apiMessages,
    required String conversationId,
    required String assistantName,
    required String provider,
    required String model,
    DateTime? timestamp,
  }) {
    final messages = <ContextLogMessage>[
      for (final message in apiMessages)
        ContextLogMessage(
          role: (message['role'] ?? '').toString(),
          segments: segmentsFromTaggedMessage(message),
        ),
    ];
    return ContextLogSnapshot(
      timestamp: timestamp ?? DateTime.now(),
      conversationId: conversationId,
      assistantName: assistantName,
      provider: provider,
      model: model,
      messages: messages,
      totalTokens: messages.fold(0, (sum, m) => sum + m.tokens),
    );
  }

  // Unterminated sensitive assignment left by truncating a segment in
  // the middle of a secret value: the closing quote the body redactor
  // needs is past the cap, so mask the value here as a final guard.
  // Also catches plain `apiKey=...` assignments in prose (B1).
  static final RegExp _assignmentGuardRe = RegExp(
    r'''((?:api[_-]?key|access[_-]?token|auth[_-]?token|secret|password|authorization|credential|token)["']?\s*[:=]\s*["']?)([^\s"',}\]]{4,})''',
    caseSensitive: false,
  );

  static String _guardAssignments(String text) {
    return text.replaceAllMapped(_assignmentGuardRe, (match) {
      final value = match.group(2)!;
      if (value.startsWith('***')) return match.group(0)!;
      return '${match.group(1)}***(len=${value.length})';
    });
  }

  static String _truncate(String text, int cap, int originalLength) {
    if (text.length <= cap && originalLength <= cap) return text;
    final dropped = originalLength - cap;
    final marker = '\n…<truncated ${dropped > 0 ? dropped : 0} chars>';
    final keep = (cap - marker.length).clamp(0, text.length);
    return '${text.substring(0, keep)}$marker';
  }

  /// Redact, then cap. Redaction runs on a window past the cap so a
  /// secret straddling the cap boundary is seen whole (closing quote
  /// included) and masked before truncation can expose its head.
  // Single-scan trigger check: most context segments contain nothing
  // redactable, and running the full redactor over every segment of
  // every turn would tax generation start (prep B1 risk). The trigger
  // set covers every pattern LogRedactor and the assignment guard act
  // on; a segment with no trigger is unchanged by redaction.
  static final RegExp _redactionTriggerRe = RegExp(
    r'(sk-|bearer|basic|token|api[_-]?key|"key"|secret|password|'
    r'authorization|credential|signature|session|cookie|auth|://|'
    r'[?&][^=\s]{1,40}=|AIza|xai-|gsk_|hf_|AKIA|ASIA|ghp_|gho_|ghu_|'
    r'ghs_|ghr_|github_pat_|glpat-|xox[baprs]-)',
    caseSensitive: false,
  );

  static String _redactAndCap(String text, int cap) {
    final windowEnd = cap + 8192;
    final window = text.length > windowEnd
        ? text.substring(0, windowEnd)
        : text;
    if (!_redactionTriggerRe.hasMatch(window)) {
      return _truncate(window, cap, text.length);
    }
    var redacted = LogRedactor.redactText(LogRedactor.redactBody(window));
    redacted = _guardAssignments(redacted);
    return _truncate(redacted, cap, text.length);
  }

  // Meta values are bare strings: the key is the only signal that a
  // value is a secret (a bare token has no known prefix to match).
  static final RegExp _sensitiveMetaKeyRe = RegExp(
    r'(key|token|secret|password|auth|credential|signature|session|cookie)',
    caseSensitive: false,
  );

  static bool _isSensitiveMetaKey(String key) =>
      _sensitiveMetaKeyRe.hasMatch(key);

  static String _maskMetaValue(Object? value) =>
      '***(len=${value.toString().length})';

  static Object? _redactMetaValue(Object? value, int depth) {
    if (value == null || value is num || value is bool) return value;
    if (value is String) return _redactAndCap(value, 512);
    if (depth >= 4) return _redactAndCap(value.toString(), 512);
    if (value is List) {
      return [
        for (final item in value.take(16)) _redactMetaValue(item, depth + 1),
      ];
    }
    if (value is Map) {
      return {
        for (final entry in value.entries.take(16))
          _redactAndCap(
            entry.key.toString(),
            128,
          ): _isSensitiveMetaKey(entry.key.toString())
              ? _maskMetaValue(entry.value)
              : _redactMetaValue(entry.value, depth + 1),
      };
    }
    return _redactAndCap(value.toString(), 512);
  }

  /// Serialize a snapshot for the log file: every segment redacted
  /// (B1 — previously the full context, secrets included, was written
  /// verbatim) and capped before serialization, so the result is
  /// always one valid JSON line the tail reader can parse.
  static String encodeSnapshotForLog(ContextLogSnapshot snapshot) {
    final messages = <_LogMessage>[
      for (final message in snapshot.messages)
        _LogMessage(
          role: _redactAndCap(message.role, 64),
          segments: [
            for (final segment in message.segments)
              _LogSegment(
                source: segment.source,
                text: _redactAndCap(segment.text, maxSegmentChars),
                tokens: segment.tokens,
                meta: segment.meta == null
                    ? null
                    : _redactMetaValue(segment.meta, 0) as Map<String, dynamic>,
              ),
          ],
        ),
    ];

    int totalText() => messages.fold(
      0,
      (sum, m) => sum + m.segments.fold(0, (s, seg) => s + seg.text.length),
    );

    // Total budget: drop oldest messages after the first (system
    // prompt) before squeezing the survivors, and say so in the log.
    var droppedMessages = 0;
    while (totalText() > maxSnapshotTextChars && messages.length > 2) {
      messages.removeAt(1);
      droppedMessages++;
    }
    if (droppedMessages > 0) {
      messages.insert(
        1,
        _LogMessage(
          role: 'system',
          segments: [
            _LogSegment(
              source: ContextSource.chatHistory,
              text:
                  '[context log truncated: $droppedMessages older '
                  'message(s) dropped to fit the snapshot cap]',
              tokens: 0,
            ),
          ],
        ),
      );
    }
    final total = totalText();
    if (total > maxSnapshotTextChars) {
      for (final message in messages) {
        for (final segment in message.segments) {
          final allocation =
              (maxSnapshotTextChars * segment.text.length ~/ total).clamp(
                256,
                segment.text.length,
              );
          segment.text = _truncate(
            segment.text,
            allocation,
            segment.text.length,
          );
        }
      }
    }

    Map<String, dynamic> snapshotJson(List<_LogMessage> msgs) => {
      'timestamp': snapshot.timestamp.toIso8601String(),
      'conversationId': _redactAndCap(snapshot.conversationId, 256),
      'assistantName': _redactAndCap(snapshot.assistantName, 256),
      'provider': _redactAndCap(snapshot.provider, 256),
      'model': _redactAndCap(snapshot.model, 256),
      'totalTokens': snapshot.totalTokens,
      'messages': [
        for (final m in msgs)
          {
            'role': m.role,
            'segments': [
              for (final s in m.segments)
                {
                  'source': s.source.wireName,
                  'text': s.text,
                  'tokens': s.tokens,
                  if (s.meta != null && s.meta!.isNotEmpty) 'meta': s.meta,
                },
            ],
          },
      ],
    };

    final line = jsonEncode(snapshotJson(messages));
    if (line.length <= maxLineChars) return line;
    // Escape expansion / meta pushed it past the line cap: fall back
    // to a valid marker-only snapshot rather than a broken JSON line.
    return jsonEncode(
      snapshotJson([
        _LogMessage(
          role: 'system',
          segments: [
            _LogSegment(
              source: ContextSource.chatHistory,
              text:
                  '[context log snapshot omitted: serialized form '
                  'exceeded the $maxLineChars-char line cap]',
              tokens: 0,
            ),
          ],
        ),
      ]),
    );
  }

  static void logSnapshot(ContextLogSnapshot snapshot) {
    if (!_enabled) return;
    _writer.enqueue('${encodeSnapshotForLog(snapshot)}\n');
  }

  static void logPrepared({
    required List<Map<String, dynamic>> apiMessages,
    required String conversationId,
    required String assistantName,
    required String provider,
    required String model,
  }) {
    if (!_enabled) return;
    logSnapshot(
      buildSnapshot(
        apiMessages: apiMessages,
        conversationId: conversationId,
        assistantName: assistantName,
        provider: provider,
        model: model,
      ),
    );
  }
}

class _LogMessage {
  _LogMessage({required this.role, required this.segments});

  final String role;
  final List<_LogSegment> segments;
}

class _LogSegment {
  _LogSegment({
    required this.source,
    required this.text,
    required this.tokens,
    this.meta,
  });

  final ContextSource source;
  String text;
  final int tokens;
  final Map<String, dynamic>? meta;
}
