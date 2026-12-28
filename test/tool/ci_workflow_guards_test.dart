import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Static guards for the Stage 8 CI fixes (C-8/MJ-1/MJ-3/MN-16). These are
/// cheap YAML text checks so the fixes cannot silently regress: unbounded
/// analyze/android jobs, superseded runs burning minutes, an unpinned
/// third-party action, or dead-platform build jobs defaulting back on
/// (iOS/macOS/Windows/Linux have no platform folders in this repo, so a
/// default-on dispatch only wastes runner minutes — macOS ones especially).
void main() {
  final ci = File('.github/workflows/ci.yml').readAsStringSync();

  test('ci.yml: analyze and android jobs have timeout-minutes (C-8)', () {
    expect(
      RegExp(r'  analyze:\n(?:.*\n)*?    timeout-minutes: 20').hasMatch(ci),
      isTrue,
    );
    expect(
      RegExp(r'  android:\n(?:.*\n)*?    timeout-minutes: 60').hasMatch(ci),
      isTrue,
    );
  });

  test('ci.yml: superseded runs are cancelled (C-8/MJ-3)', () {
    expect(ci, contains('concurrency:'));
    expect(ci, contains('cancel-in-progress: true'));
  });

  test('ci.yml: shard step timeout stays 45 and comment says 16 (MJ-3)', () {
    // Billing is parked: the 45-minute shard timeout must not be raised.
    expect(ci, contains('timeout-minutes: 45'));
    expect(ci, isNot(contains('Split across 8')));
    expect(ci, contains('Split across 16'));
  });

  test('ci.yml: free-disk-space is pinned to a SHA, not @main (MN-16)', () {
    expect(ci, isNot(contains('free-disk-space@main')));
    expect(RegExp(r'free-disk-space@[0-9a-f]{40}').hasMatch(ci), isTrue);
  });

  test('build workflows: only Android defaults on (MJ-1)', () {
    final workflows = Directory(
      '.github/workflows',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.yml'));
    var checked = 0;
    for (final file in workflows) {
      final text = file.readAsStringSync();
      if (!text.contains('build_android:')) continue;
      checked++;
      expect(
        _inputDefault(text, 'build_android'),
        'true',
        reason: '${file.path}: Android must stay the default build',
      );
      for (final input in const [
        'build_ios',
        'build_mac',
        'build_windows',
        'build_linux',
      ]) {
        if (!text.contains('$input:')) continue;
        expect(
          _inputDefault(text, input),
          'false',
          reason:
              '${file.path}: $input has no platform folder in this repo; '
              'defaulting it on only wastes runner minutes',
        );
      }
    }
    expect(checked, greaterThan(0));
  });
  test('pubspec: compileSdk-37 majors stay blocked (MJ-10)', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // permission_handler 13.x / flutter_local_notifications 23.x require
    // compileSdk 37; the app builds at Flutter's default 36. Raising either
    // constraint must be a deliberate toolchain change, not a drive-by bump.
    expect(pubspec, contains('permission_handler: ^12.'));
    expect(pubspec, contains('flutter_local_notifications: ^22.'));
  });

  test('pubspec: no `any` dev-dependency constraints (MJ-11/MN-5)', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final devDeps = pubspec.split('dev_dependencies:').last;
    expect(
      RegExp(r'^  \w+: any$', multiLine: true).hasMatch(devDeps),
      isFalse,
      reason: 'pin test-only deps to the resolved lock version instead',
    );
  });

  test('pubspec: vendored gpt_markdown stays documented (MJ-12)', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('Vendored 1.1.7 (MJ-12)'));
    expect(pubspec, contains('path: ./dependencies/gpt_markdown'));
  });

  test('no .loaded awaited directly in a testWidgets body (MJ-16)', () {
    // Awaiting a provider load future directly in a testWidgets body stalls
    // the FakeAsync zone when the load touches a platform channel (the
    // 10-minute shard kills). Use awaitLoadedInRunAsync instead. Plain
    // test() bodies and setUp (real zone) are safe and excluded; helper
    // functions are classified by their nearest opener, so a helper called
    // from a testWidgets body must still use awaitLoadedInRunAsync — the
    // four known such helpers were converted in Stage 8.
    final offenders = <String>[];
    final awaitLoaded = RegExp(r'await\s+[\w.]+\.loaded\b');
    for (final entity in Directory('test').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      if (!lines.any((l) => l.contains('testWidgets'))) continue;
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (!awaitLoaded.hasMatch(line) ||
            line.contains('runAsync') ||
            line.contains('awaitLoaded')) {
          continue;
        }
        final context = lines
            .sublist(i > 25 ? i - 25 : 0, i)
            .join('\n');
        var nearest = '';
        var nearestAt = -1;
        for (final marker in const [
          'testWidgets(',
          'test(',
          'setUp(',
          'runAsync',
          'awaitLoadedInRunAsync',
          'Future<',
          'void ',
          'group(',
        ]) {
          final at = context.lastIndexOf(marker);
          if (at > nearestAt) {
            nearestAt = at;
            nearest = marker;
          }
        }
        if (nearest == 'testWidgets(') {
          offenders.add('${entity.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('F10: no workflow injects a SiliconFlow fallback key', () {
    for (final entity in Directory('.github/workflows').listSync()) {
      if (entity is! File || !entity.path.endsWith('.yml')) continue;
      final text = entity.readAsStringSync();
      expect(text, isNot(contains('SILICONFLOW')), reason: entity.path);
      expect(text, isNot(contains('secrets/fallback')), reason: entity.path);
    }
    expect(File('lib/secrets/fallback.dart').existsSync(), isFalse);
  });

  test('MN-6: vendored flutter_tts is 4.2.5 with upstream namespace', () {
    final pubspec = File(
      'dependencies/flutter_tts/pubspec.yaml',
    ).readAsStringSync();
    expect(pubspec, contains('version: 4.2.5'));
    expect(pubspec, contains('package: com.eyedeadevelopment.fluttertts'));
    expect(
      File(
        'dependencies/flutter_tts/android/src/main/kotlin/com/'
        'eyedeadevelopment/fluttertts/FlutterTtsPlugin.kt',
      ).existsSync(),
      isTrue,
    );
  });
}

String? _inputDefault(String yaml, String input) {
  final match = RegExp(
    '      $input:\\n(?:.*\\n)*?        default: (\\w+)',
  ).firstMatch(yaml);
  return match?.group(1);
}
