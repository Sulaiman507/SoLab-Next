import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/features/solab_apk/services/apk_analysis_service.dart';

/// M-04: analyzeModule/analyzeFull were raw invokeMethod calls with no
/// timeout — a hung native analysis hung the caller forever.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return Completer<Object?>().future; // native side never replies
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('analyzeModule returns tool_timeout instead of hanging', () async {
    final result = await ApkAnalysisService.analyzeModule(
      path: '/tmp/a.apk',
      module: 'dex',
      useCache: false,
      timeout: const Duration(milliseconds: 50),
    );
    expect(result['ok'], isFalse);
    expect(result['error'], 'tool_timeout');
    expect(result['message'], contains('analyzeModule'));
  });

  test('analyzeFull returns tool_timeout instead of hanging', () async {
    final result = await ApkAnalysisService.analyzeFull(
      '/tmp/a.apk',
      timeout: const Duration(milliseconds: 50),
    );
    expect(result?['ok'], isFalse);
    expect(result?['error'], 'tool_timeout');
    expect(result?['message'], contains('analyzeApk'));
  });
}
