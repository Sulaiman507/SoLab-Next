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
}

String? _inputDefault(String yaml, String input) {
  final match = RegExp(
    '      $input:\\n(?:.*\\n)*?        default: (\\w+)',
  ).firstMatch(yaml);
  return match?.group(1);
}
