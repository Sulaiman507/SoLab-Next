import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/apk_toolchain_service.dart';

/// apk_archive 的**参数转发白名单**回归（2026-09-21 复测 D1）。
///
/// 这个桥是逐键白名单转发的：schema 声明了参数、原生也支持，但只要这里漏写一个
/// 键，调用方看到的就是"参数被静默忽略"——D1（`entryPrefix` 恒回全量条目）与
/// 更早的 `id`/`withReferences` 是同一个坑。这里把已修复的键钉在通道层。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('apk_archive 把 entryPrefix / id / withReferences 逐键带到原生', () async {
    Map<Object?, Object?>? payload;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'apkArchive');
          payload = (call.arguments as Map).cast<Object?, Object?>();
          return <String, Object?>{'ok': true, 'data': <String, Object?>{}};
        });

    await ApkToolchainService.apkArchive(
      path: '/storage/emulated/0/Ai/x.apk',
      action: 'list',
      entryPrefix: 'lib/',
      id: '0x7f010000',
      withReferences: true,
    );

    expect(payload, isNotNull, reason: '通道必须被调用');
    expect(payload!['entryPrefix'], 'lib/', reason: 'D1：漏传等于静默返回全量条目');
    expect(payload!['id'], '0x7f010000');
    expect(payload!['withReferences'], isTrue);
  });

  test('空 entryPrefix 不下发（避免把空串当过滤条件）', () async {
    Map<Object?, Object?>? payload;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          payload = (call.arguments as Map).cast<Object?, Object?>();
          return <String, Object?>{'ok': true, 'data': <String, Object?>{}};
        });

    await ApkToolchainService.apkArchive(
      path: '/storage/emulated/0/Ai/x.apk',
      action: 'list',
      entryPrefix: '',
    );

    expect(payload!.containsKey('entryPrefix'), isFalse);
  });
}
