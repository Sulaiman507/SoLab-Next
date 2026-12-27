import 'dart:io';

import 'package:solab/core/services/logging/bounded_log_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late Directory logsDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bounded_log_writer_');
    logsDir = Directory('${tempDir.path}/logs');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  BoundedLogWriter writer({
    int maxFileBytes = 1024,
    int maxQueueEntries = 8,
    int maxRotatedFiles = 2,
    Future<Directory> Function()? directoryProvider,
  }) {
    return BoundedLogWriter(
      label: 'TestLogger',
      activeFileName: 'test_logs.txt',
      rotatedFilePrefix: 'test_logs_',
      maxFileBytes: maxFileBytes,
      maxQueueEntries: maxQueueEntries,
      maxQueueBytes: 64 * 1024,
      maxRotatedFiles: maxRotatedFiles,
      flushEveryEntries: 4,
      flushInterval: const Duration(milliseconds: 50),
      directoryProvider: directoryProvider ?? () async => logsDir,
    );
  }

  Future<List<File>> logFiles() async {
    if (!await logsDir.exists()) return const [];
    final files = await logsDir
        .list()
        .where((e) => e is File)
        .cast<File>()
        .toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  test('queue is bounded: burst drops oldest and leaves a marker', () async {
    final w = writer(maxQueueEntries: 8);
    for (var i = 0; i < 100; i++) {
      w.enqueue('line-$i\n');
    }
    expect(w.queuedEntries, lessThanOrEqualTo(8));
    expect(w.droppedCount, greaterThanOrEqualTo(92));
    await w.flush();
    final content = await File('${logsDir.path}/test_logs.txt').readAsString();
    expect(content, contains('dropped'));
    expect(content, contains('line-99'));
    expect(content, isNot(contains('line-0\n')));
    await w.close();
  });

  test('active file rotates by size within a day, order preserved', () async {
    final w = writer(maxFileBytes: 200, maxQueueEntries: 1000);
    for (var i = 0; i < 30; i++) {
      w.enqueue('entry-${i.toString().padLeft(2, '0')}-${'x' * 20}\n');
    }
    await w.flush();
    await w.close();
    final files = await logFiles();
    expect(files.length, greaterThan(1));
    final active = File('${logsDir.path}/test_logs.txt');
    expect(await active.length(), lessThanOrEqualTo(200 + 40));
    // Rotated pruning bounds the total on disk.
    expect(files.length, lessThanOrEqualTo(3));
    final joined = StringBuffer();
    final rotated = files.where((f) => f.path != active.path).toList()
      ..sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
    for (final f in rotated) {
      joined.write(await f.readAsString());
    }
    joined.write(await active.readAsString());
    final text = joined.toString();
    expect(text, contains('entry-29'));
    final firstKept = text.indexOf('entry-');
    expect(firstKept, greaterThanOrEqualTo(0));
    // Kept entries are in ascending order.
    final ids = RegExp(
      r'entry-(\d+)',
    ).allMatches(text).map((m) => int.parse(m.group(1)!)).toList();
    expect(ids, orderedEquals([...ids]..sort()));
  });

  test('legacy oversized active file is rotated on first write', () async {
    await logsDir.create(recursive: true);
    await File(
      '${logsDir.path}/test_logs.txt',
    ).writeAsString('old-${'y' * 5000}\n');
    final w = writer(maxFileBytes: 200);
    w.enqueue('fresh-line\n');
    await w.flush();
    await w.close();
    final active = await File('${logsDir.path}/test_logs.txt').readAsString();
    expect(active, contains('fresh-line'));
    expect(active, isNot(contains('old-')));
    final files = await logFiles();
    expect(files.length, greaterThan(1));
  });

  test('write failure is counted, then recovery leaves a marker', () async {
    // A regular file where the logs directory should be: create() fails.
    final blocker = File('${tempDir.path}/blocker');
    await blocker.writeAsString('x');
    var useBlocker = true;
    final w = writer(
      directoryProvider: () async =>
          useBlocker ? Directory(blocker.path) : logsDir,
    );
    w.enqueue('lost-line\n');
    await w.flush();
    expect(w.writeErrorCount, greaterThan(0));
    expect(w.isHealthy, isFalse);

    useBlocker = false;
    w.enqueue('recovered-line\n');
    await w.flush();
    await w.close();
    expect(w.isHealthy, isTrue);
    final content = await File('${logsDir.path}/test_logs.txt').readAsString();
    expect(content, contains('recovered-line'));
    expect(content, contains('write error'));
  });

  test('single oversized entry is truncated, not queued whole', () async {
    final w = BoundedLogWriter(
      label: 'TestLogger',
      activeFileName: 'test_logs.txt',
      rotatedFilePrefix: 'test_logs_',
      maxQueueEntries: 4,
      maxQueueBytes: 1024,
      directoryProvider: () async => logsDir,
    );
    w.enqueue('${'z' * 100000}\n');
    expect(w.queuedBytes, lessThanOrEqualTo(1024 + 64));
    await w.flush();
    await w.close();
    final content = await File('${logsDir.path}/test_logs.txt').readAsString();
    expect(content.length, lessThan(2048));
    expect(content, contains('truncated'));
  });
}
