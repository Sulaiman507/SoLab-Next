import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'bounded_log_writer.dart';
import 'log_redactor.dart';

class FlutterLogger {
  FlutterLogger._();

  static const String activeFileName = 'flutter_logs.txt';
  static const String rotatedFilePrefix = 'flutter_logs_';

  /// B7: bounded ring file for uncaught errors, written even when the
  /// file logger is disabled (the default), so an uncaught error
  /// always leaves a durable, redacted trace the log viewer can show
  /// (it lands in the app-log tab) instead of only stderr/logcat.
  /// Retention cleanup treats it as a rotated file (age/size caps
  /// apply); its own size cap + rotated pruning bound it between
  /// cleanups.
  static const String uncaughtErrorFileName = 'uncaught_errors.txt';
  static const String _uncaughtErrorPrefix = 'uncaught_errors_';
  static const int _uncaughtErrorMaxFileBytes = 256 * 1024;
  static const int _uncaughtEntryMaxChars = 8 * 1024;
  static const Duration _uncaughtSuppressWindow = Duration(seconds: 60);

  /// Per-call cap so one giant print/error cannot fill the queue.
  static const int maxMessageChars = 64 * 1024;

  static bool _enabled = false;
  static bool get enabled => _enabled;

  static final BoundedLogWriter _writer = BoundedLogWriter(
    label: 'FlutterLogger',
    activeFileName: activeFileName,
    rotatedFilePrefix: rotatedFilePrefix,
  );
  static final BoundedLogWriter _errorWriter = BoundedLogWriter(
    label: 'UncaughtErrors',
    activeFileName: uncaughtErrorFileName,
    rotatedFilePrefix: _uncaughtErrorPrefix,
    maxFileBytes: _uncaughtErrorMaxFileBytes,
    maxQueueEntries: 64,
    maxQueueBytes: 1024 * 1024,
    maxRotatedFiles: 2,
    flushEveryEntries: 1,
    flushInterval: const Duration(milliseconds: 100),
  );

  static int get droppedCount => _writer.droppedCount;
  static bool get writerHealthy => _writer.isHealthy;

  static int _uncaughtErrorCount = 0;

  /// Total uncaught errors seen this session, suppressed repeats
  /// included. Surfaced for diagnostics; the ring file is the record.
  static int get uncaughtErrorCount => _uncaughtErrorCount;
  static String? _lastUncaughtSignature;
  static DateTime? _lastUncaughtAt;
  static int _suppressedRepeats = 0;

  static Future<void> setEnabled(bool v) async {
    if (_enabled == v) return;
    if (!v) {
      await _writer.close();
    }
    _enabled = v;
  }

  static FlutterExceptionHandler? _originalFlutterOnError;
  static FlutterExceptionHandler? _installedFlutterHandler;
  static ui.ErrorCallback? _installedPlatformHandler;

  static void installGlobalHandlers() {
    // Identity check instead of a one-shot flag: if something restored
    // the previous handlers (tests, embedding), reinstall rather than
    // silently leaving uncaught errors unrecorded.
    if (_installedFlutterHandler == null ||
        !identical(FlutterError.onError, _installedFlutterHandler)) {
      _originalFlutterOnError = FlutterError.onError;
      _installedFlutterHandler = (FlutterErrorDetails details) {
        try {
          log(
            '${details.exceptionAsString()}\n${details.stack ?? ''}'
                .trimRight(),
            tag: 'FlutterError',
          );
          recordUncaughtError(
            details.exception,
            details.stack,
            source: 'FlutterError',
          );
        } catch (_) {}

        final original = _originalFlutterOnError;
        if (original != null) {
          original(details);
        } else {
          FlutterError.dumpErrorToConsole(details);
        }
      };
      FlutterError.onError = _installedFlutterHandler;
    }

    if (_installedPlatformHandler == null ||
        !identical(
          ui.PlatformDispatcher.instance.onError,
          _installedPlatformHandler,
        )) {
      _installedPlatformHandler = (Object error, StackTrace stack) {
        try {
          log('$error\n$stack', tag: 'Uncaught');
          recordUncaughtError(error, stack, source: 'Uncaught');
        } catch (_) {}
        // Always return true: the uncaught async error is recorded
        // (ring file, forced) and must not kill the process — a chat
        // app would rather drop one error than crash. stderr remains
        // as the logcat-visible fallback.
        try {
          stderr.writeln('[Uncaught] $error\n$stack');
        } catch (_) {}
        return true;
      };
      ui.PlatformDispatcher.instance.onError = _installedPlatformHandler;
    }
  }

  /// Record an uncaught error in the bounded ring file regardless of
  /// the file-logger toggle (B7). Identical repeats inside
  /// [_uncaughtSuppressWindow] are counted and summarized on the next
  /// distinct entry instead of filling the ring.
  static void recordUncaughtError(
    Object error,
    StackTrace? stack, {
    required String source,
  }) {
    _uncaughtErrorCount++;
    final now = DateTime.now();
    var text = LogRedactor.redactText('$error\n${stack ?? ''}'.trimRight());
    final firstLine = text.split('\n').first;
    final signature = '$source|$firstLine';
    final lastAt = _lastUncaughtAt;
    if (signature == _lastUncaughtSignature &&
        lastAt != null &&
        now.difference(lastAt) < _uncaughtSuppressWindow) {
      _suppressedRepeats++;
      return;
    }
    _lastUncaughtSignature = signature;
    _lastUncaughtAt = now;
    if (text.length > _uncaughtEntryMaxChars) {
      text =
          '${text.substring(0, _uncaughtEntryMaxChars)}\n'
          '…<truncated ${text.length - _uncaughtEntryMaxChars} chars>';
    }
    final buffer = StringBuffer();
    if (_suppressedRepeats > 0) {
      buffer.writeln(
        '[${_formatTs(now)}] [UncaughtErrors] suppressed '
        '$_suppressedRepeats repeat(s) of the previous error',
      );
      _suppressedRepeats = 0;
    }
    for (final line in text.split('\n')) {
      buffer.writeln('[${_formatTs(now)}] [$source] $line');
    }
    _errorWriter.enqueue(buffer.toString());
  }

  @visibleForTesting
  static Future<void> debugFlushUncaughtErrorLog() => _errorWriter.flush();

  @visibleForTesting
  static Future<void> debugResetUncaughtErrorLog() async {
    await _errorWriter.close();
    _uncaughtErrorCount = 0;
    _lastUncaughtSignature = null;
    _lastUncaughtAt = null;
    _suppressedRepeats = 0;
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
  static String _formatTs(DateTime dt) {
    return '${dt.year}-${_two(dt.month)}-${_two(dt.day)} '
        '${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}.'
        '${dt.millisecond.toString().padLeft(3, '0')}';
  }

  static void log(String message, {String? tag}) {
    if (!_enabled) return;
    message = LogRedactor.redactText(message);
    if (message.length > maxMessageChars) {
      message =
          '${message.substring(0, maxMessageChars)}\n'
          '…<truncated ${message.length - maxMessageChars} chars>';
    }
    final now = DateTime.now();
    final prefix = '[${_formatTs(now)}]${tag == null ? '' : ' [$tag]'} ';
    final normalized = message.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final buffer = StringBuffer();
    for (final line in normalized.split('\n')) {
      buffer.writeln('$prefix$line');
    }
    _writer.enqueue(buffer.toString());
  }

  static void logPrint(String line) {
    log(line, tag: 'print');
  }
}
