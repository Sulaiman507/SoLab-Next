import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../../../utils/app_directories.dart';

/// Shared bounded file writer for the app loggers (B3 + B4).
///
/// One component owns the three policies every logger used to re-implement
/// badly:
///  * rotation by size as well as by day, so the active file cannot grow
///    without bound inside a single day, and only a fixed number of
///    rotated files is kept (retention cleanup trims further);
///  * a bounded in-memory queue — a burst drops the oldest entries and
///    leaves a marker line with the dropped count instead of growing
///    memory until the process dies;
///  * batched flushing (every [flushEveryEntries] entries or
///    [flushInterval], whichever comes first, plus explicit [flush] /
///    [close]) instead of an fsync-class flush per line. The trade-off
///    is explicit: a hard crash can lose the last fraction of a second
///    of log lines.
///
/// Write failures are counted and surfaced through [isHealthy] /
/// [writeErrorCount]; when a later write succeeds a recovery marker is
/// written into the log itself, so the failure is visible in the log
/// viewer instead of only on stderr once per session. Marker lines are
/// plain text; JSONL readers (context log tail reader) skip non-JSON
/// lines by design.
class BoundedLogWriter {
  BoundedLogWriter({
    required this.label,
    required this.activeFileName,
    required this.rotatedFilePrefix,
    this.maxFileBytes = 10 * 1024 * 1024,
    this.maxQueueEntries = 512,
    this.maxQueueBytes = 8 * 1024 * 1024,
    this.maxRotatedFiles = 3,
    this.flushEveryEntries = 32,
    this.flushInterval = const Duration(milliseconds: 500),
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? now,
  }) : _directoryProvider = directoryProvider ?? _defaultLogsDirectory,
       _now = now ?? DateTime.now;

  final String label;
  final String activeFileName;
  final String rotatedFilePrefix;
  final int maxFileBytes;
  final int maxQueueEntries;
  final int maxQueueBytes;
  final int maxRotatedFiles;
  final int flushEveryEntries;
  final Duration flushInterval;
  final Future<Directory> Function() _directoryProvider;
  final DateTime Function() _now;

  static Future<Directory> _defaultLogsDirectory() async {
    final dir = await AppDirectories.getAppDataDirectory();
    return Directory('${dir.path}/logs');
  }

  final ListQueue<({String text, int bytes})> _queue = ListQueue();
  int _queuedBytes = 0;
  int _droppedCount = 0;
  int _droppedSinceMarker = 0;
  int _writeErrorCount = 0;
  int _writeErrorsSinceMarker = 0;
  bool _healthy = true;

  IOSink? _sink;
  DateTime? _sinkDate;
  int _currentFileBytes = 0;
  Directory? _logsDir;
  Future<void>? _pumpFuture;
  Timer? _flushTimer;
  bool _flushPending = false;
  bool _lastPumpFailed = false;

  int get queuedEntries => _queue.length;
  int get queuedBytes => _queuedBytes;
  int get droppedCount => _droppedCount;
  int get writeErrorCount => _writeErrorCount;

  /// False after a write failure until a later write succeeds.
  bool get isHealthy => _healthy;

  void enqueue(String text) {
    var entry = text;
    var bytes = utf8.encode(entry).length;
    if (bytes > maxQueueBytes) {
      // A single entry must never exceed the whole queue budget.
      var keep = maxQueueBytes;
      entry = entry.substring(0, keep.clamp(0, entry.length));
      while (utf8.encode(entry).length > maxQueueBytes && entry.isNotEmpty) {
        keep ~/= 2;
        entry = entry.substring(0, keep.clamp(0, entry.length));
      }
      entry = '$entry\n[$label] entry truncated to queue budget\n';
      bytes = utf8.encode(entry).length;
    }
    while (_queue.isNotEmpty &&
        (_queue.length >= maxQueueEntries ||
            _queuedBytes + bytes > maxQueueBytes)) {
      final dropped = _queue.removeFirst();
      _queuedBytes -= dropped.bytes;
      _droppedCount++;
      _droppedSinceMarker++;
    }
    _queue.add((text: entry, bytes: bytes));
    _queuedBytes += bytes;
    // A fresh entry is the retry trigger after a write failure.
    _lastPumpFailed = false;
    _schedulePump();
  }

  void _schedulePump() {
    if (_pumpFuture != null) return;
    // Microtask, not synchronous: a synchronous burst fills (and caps)
    // the queue before the pump starts consuming it.
    _pumpFuture = Future<void>.microtask(_pump).whenComplete(() {
      _pumpFuture = null;
      if (_queue.isNotEmpty && !_lastPumpFailed) _schedulePump();
    });
  }

  Future<void> _pump() async {
    while (_queue.isNotEmpty) {
      final batch = <({String text, int bytes})>[];
      while (_queue.isNotEmpty && batch.length < flushEveryEntries) {
        final entry = _queue.removeFirst();
        _queuedBytes -= entry.bytes;
        batch.add(entry);
      }
      try {
        await _writeBatch(batch);
        _healthy = true;
      } catch (_) {
        _healthy = false;
        _lastPumpFailed = true;
        _writeErrorCount++;
        _writeErrorsSinceMarker++;
        _droppedCount += batch.length;
        _droppedSinceMarker += batch.length;
        await _closeSinkQuietly();
        // Do not spin on a dead disk: remaining entries stay queued
        // (bounded, drop-oldest) until the next enqueue/flush retries.
        return;
      }
      if (_queue.isEmpty) {
        _scheduleFlushTimer();
      } else {
        await _flushSink();
      }
    }
  }

  Future<void> _writeBatch(List<({String text, int bytes})> batch) async {
    await _ensureSink();
    if (_droppedSinceMarker > 0 || _writeErrorsSinceMarker > 0) {
      final marker = StringBuffer();
      if (_writeErrorsSinceMarker > 0) {
        marker.writeln(
          '[$label] recovered after $_writeErrorsSinceMarker write error(s)',
        );
      }
      if (_droppedSinceMarker > 0) {
        marker.writeln(
          '[$label] dropped $_droppedSinceMarker log '
          '${_droppedSinceMarker == 1 ? 'entry' : 'entries'} '
          '(queue full or write error)',
        );
      }
      final text = marker.toString();
      await _writeEntry(text, utf8.encode(text).length);
      _droppedSinceMarker = 0;
      _writeErrorsSinceMarker = 0;
    }
    for (final entry in batch) {
      await _writeEntry(entry.text, entry.bytes);
    }
  }

  Future<void> _writeEntry(String text, int bytes) async {
    if (_currentFileBytes > 0 && _currentFileBytes + bytes > maxFileBytes) {
      await _rotate(_sinkDate ?? _dayOf(_now()));
      await _openSink();
    }
    _sink!.write(text);
    _currentFileBytes += bytes;
    _flushPending = true;
  }

  void _scheduleFlushTimer() {
    if (!_flushPending || _flushTimer != null) return;
    _flushTimer = Timer(flushInterval, () {
      _flushTimer = null;
      unawaited(_flushSink());
    });
  }

  Future<void> _flushSink() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_sink == null || !_flushPending) return;
    try {
      await _sink!.flush();
      _flushPending = false;
      _healthy = true;
    } catch (_) {
      _healthy = false;
      _writeErrorCount++;
      _writeErrorsSinceMarker++;
      await _closeSinkQuietly();
    }
  }

  /// Drain the queue and flush to disk.
  Future<void> flush() async {
    // Explicit flush retries once even after a failure, but never
    // spins batch-by-batch against a dead disk.
    _lastPumpFailed = false;
    if (_queue.isNotEmpty) _schedulePump();
    while (_pumpFuture != null) {
      await _pumpFuture;
      if (_queue.isNotEmpty && !_lastPumpFailed) _schedulePump();
    }
    await _flushSink();
  }

  /// Drain, flush, and close the file. Later [enqueue] reopens it, so
  /// loggers can toggle off/on and log clearing can delete the file.
  Future<void> close() async {
    await flush();
    await _closeSinkQuietly();
  }

  Future<void> _closeSinkQuietly() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    final sink = _sink;
    _sink = null;
    _sinkDate = null;
    _currentFileBytes = 0;
    _flushPending = false;
    if (sink == null) return;
    try {
      await sink.flush();
    } catch (_) {}
    try {
      await sink.close();
    } catch (_) {}
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
  static DateTime _dayOf(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
  static String _formatDate(DateTime dt) =>
      '${dt.year}-${_two(dt.month)}-${_two(dt.day)}';

  File get _activeFile => File('${_logsDir!.path}/$activeFileName');

  Future<void> _ensureSink() async {
    final today = _dayOf(_now());
    if (_sink != null && _sinkDate == today) {
      // The file may have been deleted under us (clear logs): writing
      // to the unlinked inode would silently vanish, so reopen.
      if (await _activeFile.exists()) return;
      await _closeSinkQuietly();
    } else if (_sink != null) {
      await _rotate(_sinkDate ?? today);
    }

    _logsDir = await _directoryProvider();
    if (!await _logsDir!.exists()) {
      await _logsDir!.create(recursive: true);
    }
    final active = _activeFile;
    if (await active.exists()) {
      final stat = await active.stat();
      final fileDay = _dayOf(stat.modified.toLocal());
      if (fileDay != today || stat.size > maxFileBytes) {
        // Previous day's file, or a legacy active file already past
        // the size cap: rotate before appending anything new.
        await _renameToRotated(active, fileDay != today ? fileDay : today);
      }
    }
    await _openSink();
    await _pruneRotated();
  }

  Future<void> _openSink() async {
    final active = _activeFile;
    _currentFileBytes = await active.exists() ? await active.length() : 0;
    _sinkDate = _dayOf(_now());
    _sink = active.openWrite(mode: FileMode.append);
  }

  Future<void> _rotate(DateTime suffixDay) async {
    final sink = _sink;
    _sink = null;
    _sinkDate = null;
    _currentFileBytes = 0;
    _flushPending = false;
    if (sink != null) {
      await sink.flush();
      await sink.close();
    }
    if (_logsDir == null) return;
    final active = _activeFile;
    if (await active.exists()) {
      await _renameToRotated(active, suffixDay);
    }
    await _pruneRotated();
  }

  Future<void> _renameToRotated(File active, DateTime suffixDay) async {
    final suffix = _formatDate(suffixDay);
    var rotated = File('${_logsDir!.path}/$rotatedFilePrefix$suffix.txt');
    var i = 1;
    while (await rotated.exists()) {
      rotated = File('${_logsDir!.path}/$rotatedFilePrefix${suffix}_$i.txt');
      i++;
    }
    await active.rename(rotated.path);
  }

  static int _rotatedIndex(String path) {
    final match = RegExp(r'_(\d+)\.txt$').firstMatch(path);
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  Future<void> _pruneRotated() async {
    if (_logsDir == null || maxRotatedFiles < 0) return;
    try {
      final rotated = <File>[];
      await for (final entity in _logsDir!.list()) {
        if (entity is! File) continue;
        final name = entity.path.replaceAll('\\', '/').split('/').last;
        if (name.startsWith(rotatedFilePrefix) &&
            name.toLowerCase().endsWith('.txt') &&
            name != activeFileName) {
          rotated.add(entity);
        }
      }
      if (rotated.length <= maxRotatedFiles) return;
      final stats = <File, DateTime>{};
      for (final f in rotated) {
        try {
          stats[f] = (await f.stat()).modified;
        } catch (_) {
          stats[f] = DateTime.fromMillisecondsSinceEpoch(0);
        }
      }
      rotated.sort((a, b) {
        final byTime = stats[a]!.compareTo(stats[b]!);
        if (byTime != 0) return byTime;
        return _rotatedIndex(a.path).compareTo(_rotatedIndex(b.path));
      });
      for (final f in rotated.take(rotated.length - maxRotatedFiles)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }
}
