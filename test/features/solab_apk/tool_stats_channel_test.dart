import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/apk_toolchain_service.dart';

/// toolStats 出口回归（2026-09-20 定位的"永远空表"缺陷）。
///
/// 原生回 `{ok, stats:{tools,slowestTools,totalCalls…}}`；Dart 侧若把整个信封
/// 原样返回，`toolStats.tools` 这类读法会全部落空（调用方按空表处理 → C 批/D4
/// 想读数却永远是空）。这里钉住"剥掉外层只回 stats"，以及失败出口的
/// available:false 标记（引擎故障与"没有统计"必须可区分，R5）。
/// 另一半根因在 Kotlin：snapshot() 是 org.json.JSONObject、
/// StandardMethodCodec 编不了，通道会抛异常被 Dart catch 成空表
/// （修法见 SolabChannel 的 toolStats 分支，经 jsonToMap 转换）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('toolStats 剥掉原生信封，只回 stats 内容', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'toolStats');
          return <String, Object?>{
            'ok': true,
            'stats': <String, Object?>{
              'tools': <Object?>[
                <String, Object?>{'tool': 'blutter.index.build', 'calls': 1, 'avgMs': 52492},
              ],
              'totalCalls': 1,
            },
          };
        });

    final stats = await ApkToolchainService.toolStats();
    expect(stats['totalCalls'], 1);
    expect(stats.containsKey('ok'), isFalse, reason: '外层信封必须剥掉');
    expect(stats['tools'], isA<List<Object?>>());
  });

  test('原生失败（ok=false）时标记 available:false 并带上结构化错误', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return <String, Object?>{
            'ok': false,
            'error': <String, Object?>{
              'code': 'ENGINE_NOT_READY',
              'message': 'engine warming up',
            },
          };
        });

    final stats = await ApkToolchainService.toolStats();
    expect(stats['available'], isFalse);
    expect(stats['error'], 'ENGINE_NOT_READY');
    expect(stats['message'], 'engine warming up');
    expect(
      stats.containsKey('tools'),
      isFalse,
      reason: '引擎故障不得伪装成"没有统计"',
    );
  });

  test('原生失败但没有结构化错误时，至少留下 available:false', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return <String, Object?>{'ok': false};
        });

    final stats = await ApkToolchainService.toolStats();
    expect(stats['available'], isFalse);
    expect(stats.containsKey('error'), isFalse);
    expect(stats.containsKey('tools'), isFalse);
  });

  test('通道抛异常（编码问题等）时不崩调用方，且如实标记不可用', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'error', message: 'encoding failed');
        });

    final stats = await ApkToolchainService.toolStats();
    expect(stats['available'], isFalse);
    expect(stats.containsKey('tools'), isFalse);
  });
}
