import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/apk_toolchain_service.dart';

/// Stage 2 batch 1 (C-1/F1 + C-3): the two TaskCancel channel calls the
/// stop button and the generation start must make.
///
/// * `cancelTask` — the stop path signals the native layer so a running
///   jadx/apktool/so_analyze job stops at its next checkpoint.
/// * `beginTask` — a new agent round advances the cancel generation so the
///   new round's tools are not born cancelled (the C-3 dead code, now wired).
///
/// Only the Dart-side channel invocation is tested here (the Kotlin side
/// cannot compile in this container, same as the U1 owner-scope tests).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  late List<String> invokedMethods;
  late Map<String, Object?> Function(String method) replyFor;

  setUp(() {
    invokedMethods = <String>[];
    replyFor = (_) => <String, Object?>{'ok': true};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          invokedMethods.add(call.method);
          expect(
            call.arguments,
            <String, Object?>{},
            reason: '${call.method} takes no arguments',
          );
          return replyFor(call.method);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('ApkToolchainService.beginTask (C-3)', () {
    test('invokes beginTask on solab/workspace and reports ok', () async {
      replyFor = (_) => <String, Object?>{'ok': true};

      expect(await ApkToolchainService.beginTask(), isTrue);
      expect(invokedMethods, <String>['beginTask']);
    });

    test('returns false when the channel reports not-ok', () async {
      replyFor = (_) => <String, Object?>{'ok': false};

      expect(await ApkToolchainService.beginTask(), isFalse);
      expect(invokedMethods, <String>['beginTask']);
    });

    test('returns false instead of throwing when the channel dies', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            invokedMethods.add(call.method);
            throw PlatformException(code: 'channel-error');
          });

      expect(await ApkToolchainService.beginTask(), isFalse);
    });
  });

  group('ApkToolchainService.cancelTask (C-1/F1)', () {
    test('invokes cancelTask on solab/workspace and reports cancelled',
        () async {
      replyFor = (_) => <String, Object?>{'cancelled': true};

      expect(await ApkToolchainService.cancelTask(), isTrue);
      expect(invokedMethods, <String>['cancelTask']);
    });

    test('returns false when nothing was cancelled', () async {
      replyFor = (_) => <String, Object?>{'cancelled': false};

      expect(await ApkToolchainService.cancelTask(), isFalse);
    });

    test('returns false instead of throwing when the channel dies', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            invokedMethods.add(call.method);
            throw PlatformException(code: 'channel-error');
          });

      expect(await ApkToolchainService.cancelTask(), isFalse);
    });
  });
}
