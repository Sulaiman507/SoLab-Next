import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/apk_channel_invoke.dart';

/// Perf M3：原生通道调用的超时分档 + 超时回执 + 超时后打断原生任务。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall call) handler;

  setUp(() {
    calls = <MethodCall>[];
    handler = (call) async => <String, Object?>{'ok': true};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return handler(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('超时分档：重工具 15min / 安装 6min / 文件读 15s / 默认 45s', () {
    expect(
      ApkToolTimeouts.forMethod('jadxDecompile', <String, Object?>{}),
      const Duration(minutes: 15),
    );
    expect(
      ApkToolTimeouts.forMethod('apkRebuild', <String, Object?>{}),
      const Duration(minutes: 15),
    );
    expect(
      ApkToolTimeouts.forMethod('soAnalyze', <String, Object?>{}),
      const Duration(minutes: 15),
    );
    expect(
      ApkToolTimeouts.forMethod('patchDexMethods', <String, Object?>{}),
      const Duration(minutes: 15),
    );
    expect(
      ApkToolTimeouts.forMethod('buildApk', <String, Object?>{}),
      const Duration(minutes: 15),
    );
    // installApk 单独一档：原生侧等用户确认最长 5 分钟，Dart 必须比它长。
    expect(
      ApkToolTimeouts.forMethod('installApk', <String, Object?>{}),
      const Duration(minutes: 6),
    );
    expect(
      ApkToolTimeouts.forMethod(
        'fileOps',
        <String, Object?>{'action': 'read'},
      ),
      const Duration(seconds: 15),
    );
    expect(
      ApkToolTimeouts.forMethod(
        'fileOps',
        <String, Object?>{'action': 'grep'},
      ),
      const Duration(seconds: 45),
    );
    expect(
      ApkToolTimeouts.forMethod(
        'fridaGadget',
        <String, Object?>{'action': 'install_gadget'},
      ),
      const Duration(minutes: 15),
    );
    expect(
      ApkToolTimeouts.forMethod('dexSearch', <String, Object?>{}),
      const Duration(seconds: 45),
    );
    expect(
      ApkToolTimeouts.forMethod('unknownMethod', <String, Object?>{}),
      const Duration(seconds: 45),
    );
  });

  test('挂住的原生调用回 tool_timeout，并向同一通道发 cancelTask', () async {
    handler = (call) async {
      if (call.method == 'cancelTask') {
        return <String, Object?>{'ok': true, 'cancelled': true};
      }
      return Completer<Object?>().future; // 永不回包，模拟挂住的原生任务
    };
    final result = await invokeApkChannel(
      channel,
      'dexSearch',
      <String, Object?>{'path': '/tmp/a.apk'},
      timeout: const Duration(milliseconds: 50),
    );
    expect(result.ok, isFalse);
    expect(result.error, 'tool_timeout');
    expect(result.message, contains('dexSearch'));
    expect(result.message, contains('50ms'));
    expect(
      calls.map((call) => call.method).toList(),
      <String>['dexSearch', 'cancelTask'],
    );
  });

  test('正常调用不受影响，不发 cancelTask', () async {
    final result = await invokeApkChannel(
      channel,
      'listLibEntries',
      <String, Object?>{'path': '/tmp/a.apk'},
    );
    expect(result.ok, isTrue);
    expect(result.error, isNull);
    expect(
      calls.map((call) => call.method).toList(),
      <String>['listLibEntries'],
    );
  });

  test('业务错误归一化不变（结构化 error 对象）', () async {
    handler = (call) async => <String, Object?>{
      'ok': false,
      'error': <String, Object?>{
        'code': 'NOT_FOUND',
        'message': 'nope',
      },
    };
    final result = await invokeApkChannel(
      channel,
      'smaliRead',
      <String, Object?>{'path': '/tmp/a.apk', 'qualifiedId': 'x'},
    );
    expect(result.ok, isFalse);
    expect(result.error, 'NOT_FOUND');
    expect(result.message, 'nope');
  });

  test('PlatformException 映射不变', () async {
    handler = (call) async =>
        throw PlatformException(code: 'boom', message: 'bad');
    final result = await invokeApkChannel(
      channel,
      'smaliRead',
      <String, Object?>{'path': '/tmp/a.apk', 'qualifiedId': 'x'},
    );
    expect(result.ok, isFalse);
    expect(result.error, 'boom');
    expect(result.message, 'bad');
  });

  test('formatToolTimeout：不足 1s 显示毫秒', () {
    expect(formatToolTimeout(const Duration(milliseconds: 50)), '50ms');
    expect(formatToolTimeout(const Duration(seconds: 45)), '45s');
    expect(formatToolTimeout(const Duration(minutes: 5)), '300s');
  });
}
