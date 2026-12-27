import 'dart:convert';
import 'dart:io';

import '../../../utils/app_directories.dart';
import '../logging/bounded_log_writer.dart';
import '../logging/log_payload_elider.dart';

class RequestLogger {
  RequestLogger._();

  static const String activeFileName = 'logs.txt';
  static const String rotatedFilePrefix = 'logs_';

  /// B3 retention defaults: applied only when the user has never set
  /// the preference; an explicit 0 (disabled/unlimited) is preserved.
  static const int defaultAutoDeleteDays = 30;
  static const int defaultMaxSizeMB = 50;

  static bool _enabled = false;
  static bool get enabled => _enabled;

  static bool saveOutput = false;

  /// Replace inline base64 images/files with a placeholder before writing.
  static bool elideLargePayloads = true;

  /// Backstop for anything the elider misses; a single log line never grows
  /// past this, so the viewer can always open the file.
  static const int maxLineChars = 1024 * 1024;

  static int _nextRequestId = 0;
  static int nextRequestId() => ++_nextRequestId;

  static final BoundedLogWriter _writer = BoundedLogWriter(
    label: 'RequestLogger',
    activeFileName: activeFileName,
    rotatedFilePrefix: rotatedFilePrefix,
  );

  static int get droppedCount => _writer.droppedCount;
  static bool get writerHealthy => _writer.isHealthy;

  static Future<void> setEnabled(bool v) async {
    if (_enabled == v) return;
    if (!v) {
      await _writer.close();
    }
    _enabled = v;
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
  static String _formatTs(DateTime dt) {
    return '${dt.year}-${_two(dt.month)}-${_two(dt.day)} '
        '${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}.'
        '${dt.millisecond.toString().padLeft(3, '0')}';
  }

  /// Strips inline base64 payloads when [elideLargePayloads] is on.
  static String elidePayloads(String text) {
    if (!elideLargePayloads) return text;
    return LogPayloadElider.elide(text);
  }

  static String capLine(String line) {
    if (line.length <= maxLineChars) return line;
    final dropped = line.length - maxLineChars;
    return '${line.substring(0, maxLineChars)}…<truncated $dropped chars>';
  }

  static void logLine(String line) {
    if (!_enabled) return;
    _writer.enqueue('[${_formatTs(DateTime.now())}] ${capLine(line)}\n');
  }

  static String encodeObject(Object? obj) {
    try {
      return const JsonEncoder.withIndent('  ').convert(obj);
    } catch (_) {
      return obj?.toString() ?? '';
    }
  }

  static String safeDecodeUtf8(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  static String escape(String input) {
    return input
        .replaceAll('\\', r'\\')
        .replaceAll('\r', r'\r')
        .replaceAll('\n', r'\n')
        .replaceAll('\t', r'\t');
  }

  /// Active files of RequestLogger / FlutterLogger / ContextLogger.
  /// Cleanup never deletes them: each is size-capped by its writer's
  /// rotation (B3), and deleting an open file unlinks the inode on
  /// Unix (writes vanish) or fails on Windows. The uncaught-error
  /// ring (uncaught_errors.txt) is deliberately absent so retention
  /// applies to it.
  static const Set<String> activeLogFileNames = {
    'logs.txt',
    'flutter_logs.txt',
    'context_logs.txt',
  };

  static String _logFileName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final name = slash < 0 ? normalized : normalized.substring(slash + 1);
    return name.toLowerCase();
  }

  static Future<void> cleanupLogs({
    required int autoDeleteDays,
    required int maxSizeMB,
  }) async {
    try {
      final dir = await AppDirectories.getAppDataDirectory();
      final logsDir = Directory('${dir.path}/logs');
      if (!await logsDir.exists()) return;

      final files = await logsDir
          .list()
          .where(
            (e) =>
                e is File &&
                e.path.toLowerCase().endsWith('.txt') &&
                !activeLogFileNames.contains(_logFileName(e.path)),
          )
          .cast<File>()
          .toList();
      if (files.isEmpty) return;

      // Auto-delete old files
      if (autoDeleteDays > 0) {
        final cutoff = DateTime.now().subtract(Duration(days: autoDeleteDays));
        for (final f in List<File>.from(files)) {
          try {
            final stat = await f.stat();
            if (stat.modified.isBefore(cutoff)) {
              await f.delete();
              files.remove(f);
            }
          } catch (_) {}
        }
      }

      // Enforce max size
      if (maxSizeMB > 0 && files.isNotEmpty) {
        final maxBytes = maxSizeMB * 1024 * 1024;
        final statMap = <File, FileStat>{};
        int totalSize = 0;
        for (final f in files) {
          try {
            final s = await f.stat();
            statMap[f] = s;
            totalSize += s.size;
          } catch (_) {}
        }
        if (totalSize > maxBytes) {
          // Sort oldest first
          final sorted = statMap.entries.toList()
            ..sort((a, b) => a.value.modified.compareTo(b.value.modified));
          for (final entry in sorted) {
            if (totalSize <= maxBytes) break;
            try {
              totalSize -= entry.value.size;
              await entry.key.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }
}
