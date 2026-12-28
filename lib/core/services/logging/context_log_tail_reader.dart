import 'dart:convert';
import 'dart:isolate';
import 'dart:io';
import 'dart:typed_data';

import 'context_log_models.dart';

/// Resume point for backward JSONL reads.
class ContextLogTailCursor {
  const ContextLogTailCursor({this.position, this.pending = const <int>[]});

  /// Next unread byte offset from the start of the file.
  /// `null` means "start from the current end of the file".
  final int? position;
  final List<int> pending;

  bool get isExhausted => position != null && position! <= 0 && pending.isEmpty;
}

class ContextLogTailPage {
  const ContextLogTailPage({
    required this.snapshots,
    required this.cursor,
    this.skippedOversizedLines = 0,
    this.skippedCorruptLines = 0,
  });

  final List<ContextLogSnapshot> snapshots;
  final ContextLogTailCursor cursor;

  /// B10: lines skipped in this page because they exceeded
  /// [ContextLogTailReader.maxLineBytes] / failed to parse. Previously
  /// both vanished silently (a crash-truncated final line looked like
  /// it never existed).
  final int skippedOversizedLines;
  final int skippedCorruptLines;

  bool get hasMore => !cursor.isExhausted;
}

/// Reads context-log JSONL from the tail without loading the whole file.
class ContextLogTailReader {
  static const int defaultPageSize = 50;
  static const int defaultChunkSize = 128 * 1024;

  /// B10: hard cap on bytes scanned for one line. A multi-MB single-line
  /// snapshot previously accumulated whole (O(n^2) concat copies) and
  /// jsonDecoded on the main isolate. Oversized lines are skipped and
  /// counted; the cap also bounds the concat cost.
  static const int maxLineBytes = 2 * 1024 * 1024;

  /// Lines larger than this are parsed on a worker isolate.
  static const int isolateParseThresholdBytes = 64 * 1024;

  static Future<ContextLogTailPage> readPage({
    required File file,
    ContextLogTailCursor cursor = const ContextLogTailCursor(),
    int limit = defaultPageSize,
    int chunkSize = defaultChunkSize,
  }) async {
    if (limit <= 0) {
      return ContextLogTailPage(snapshots: const [], cursor: cursor);
    }
    if (!await file.exists()) {
      return const ContextLogTailPage(
        snapshots: [],
        cursor: ContextLogTailCursor(position: 0),
      );
    }

    final raf = await file.open();
    try {
      final length = await raf.length();
      var pos = (cursor.position ?? length).clamp(0, length);
      var buffer = Uint8List.fromList(cursor.pending);
      final snapshots = <ContextLogSnapshot>[];
      var skippedOversized = 0;
      var skippedCorrupt = 0;
      var discardingOversized = false;

      while (snapshots.length < limit) {
        final extracted = _takeCompleteLinesFromEnd(
          buffer,
          limit - snapshots.length,
        );
        skippedOversized += extracted.oversized;
        skippedCorrupt += extracted.corrupt;
        for (final raw in extracted.rawLines) {
          final parsed = await _parseLine(raw);
          if (parsed != null) {
            snapshots.add(parsed);
          } else if (raw.isNotEmpty) {
            skippedCorrupt++;
          }
        }
        buffer = extracted.remaining;

        if (snapshots.length >= limit) break;

        if (pos <= 0) {
          if (discardingOversized) {
            // Already counted when the cap was first exceeded.
          } else if (buffer.length > maxLineBytes) {
            skippedOversized++;
          } else {
            final first = await _parseLine(buffer);
            if (first != null) {
              snapshots.add(first);
            } else if (buffer.isNotEmpty) {
              skippedCorrupt++;
            }
          }
          buffer = Uint8List(0);
          break;
        }

        // B10: the pending partial line alone already exceeds the cap:
        // drop it (counted once) instead of accumulating without bound,
        // then keep discarding backward until its starting newline.
        if (discardingOversized) {
          final nl = buffer.lastIndexOf(10);
          if (nl < 0) {
            buffer = Uint8List(0);
          } else {
            buffer = buffer.sublist(0, nl);
            discardingOversized = false;
            continue;
          }
        } else if (buffer.length > maxLineBytes && !buffer.contains(10)) {
          skippedOversized++;
          discardingOversized = true;
          buffer = Uint8List(0);
        }

        final readSize = pos < chunkSize ? pos : chunkSize;
        pos -= readSize;
        await raf.setPosition(pos);
        final chunk = await raf.read(readSize);
        if (chunk.isEmpty) {
          pos = 0;
          continue;
        }
        buffer = _concat(chunk, buffer);
      }

      return ContextLogTailPage(
        snapshots: snapshots,
        cursor: ContextLogTailCursor(position: pos, pending: buffer),
        skippedOversizedLines: skippedOversized,
        skippedCorruptLines: skippedCorrupt,
      );
    } finally {
      await raf.close();
    }
  }

  static ({
    List<Uint8List> rawLines,
    Uint8List remaining,
    int oversized,
    int corrupt,
  })
  _takeCompleteLinesFromEnd(Uint8List buffer, int maxLines) {
    if (maxLines <= 0 || buffer.isEmpty) {
      return (
        rawLines: const <Uint8List>[],
        remaining: buffer,
        oversized: 0,
        corrupt: 0,
      );
    }

    final rawLines = <Uint8List>[];
    var oversized = 0;
    var end = buffer.length;

    while (rawLines.length < maxLines) {
      var nl = -1;
      // Scan the whole leftover, including newlines carried in `pending`.
      for (var i = end - 1; i >= 0; i--) {
        if (buffer[i] == 10) {
          nl = i;
          break;
        }
      }
      if (nl < 0) break;

      final lineLength = end - (nl + 1);
      if (lineLength > maxLineBytes) {
        oversized++;
      } else if (lineLength > 0) {
        rawLines.add(buffer.sublist(nl + 1, end));
      }
      end = nl;
    }

    return (
      rawLines: rawLines,
      remaining: end == buffer.length ? buffer : buffer.sublist(0, end),
      oversized: oversized,
      corrupt: 0,
    );
  }

  static Future<ContextLogSnapshot?> _parseLine(List<int> lineBytes) async {
    if (lineBytes.isEmpty) return null;
    try {
      final Map<String, dynamic>? decoded;
      if (lineBytes.length > isolateParseThresholdBytes) {
        // B10: keep multi-hundred-KB jsonDecode off the main isolate.
        final bytes = Uint8List.fromList(lineBytes);
        decoded = await Isolate.run(() {
          final line = utf8.decode(bytes, allowMalformed: true).trim();
          if (line.isEmpty) return null;
          final value = jsonDecode(line);
          return value is Map ? Map<String, dynamic>.from(value) : null;
        });
      } else {
        final line = utf8.decode(lineBytes, allowMalformed: true).trim();
        if (line.isEmpty) return null;
        final value = jsonDecode(line);
        decoded = value is Map ? Map<String, dynamic>.from(value) : null;
      }
      if (decoded == null) return null;
      return ContextLogSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  static Uint8List _concat(Uint8List head, Uint8List tail) {
    if (head.isEmpty) return tail;
    if (tail.isEmpty) return head;
    final out = Uint8List(head.length + tail.length);
    out.setRange(0, head.length, head);
    out.setRange(head.length, out.length, tail);
    return out;
  }
}
