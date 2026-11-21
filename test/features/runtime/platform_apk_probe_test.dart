import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/features/runtime/verification.dart';

/// §15.1 工程验证的真实性回归：
/// 1) 平台验签可用时必须给出签名/可安装两项结论（此前两个探针恒返回 null，
///    导致 engineeringStatus 永远是 NOT VERIFIED，signed→verified 交付闭环
///    不可达）；
/// 2) 平台不可用时必须如实返回 null → NOT VERIFIED，不许把「没报错」当通过。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void mockPlatform(Map<String, Object?>? payload) {
    messenger.setMockMethodCallHandler(
      channel,
      payload == null ? null : (call) async => payload,
    );
  }

  tearDown(() => mockPlatform(null));

  const probe = PlatformApkProbe();

  test('没有平台通道时签名与可安装都返回 null（NOT VERIFIED）', () async {
    mockPlatform(null);
    expect(await probe.signatureValid('/tmp/none.apk'), isNull);
    expect(await probe.installable('/tmp/none.apk'), isNull);
  });

  test('平台验签通过时给出 true', () async {
    mockPlatform(<String, Object?>{'ok': true, 'verified': true});
    expect(await probe.signatureValid('/tmp/ok.apk'), isTrue);
    expect(await probe.installable('/tmp/ok.apk'), isTrue);
  });

  test('平台验签失败时给出 false', () async {
    mockPlatform(<String, Object?>{'ok': true, 'verified': false});
    expect(await probe.signatureValid('/tmp/bad.apk'), isFalse);
    expect(await probe.installable('/tmp/bad.apk'), isFalse);
  });

  test('业务错误（ok=false）按无法判定处理', () async {
    mockPlatform(<String, Object?>{
      'ok': false,
      'error': <String, Object?>{'code': 'CERTIFICATE_READ_FAILED'},
    });
    expect(await probe.signatureValid('/tmp/x.apk'), isNull);
  });

  test('工程验证：签名与可安装通过时 engineeringStatus = pass', () async {
    final dir = await Directory.systemTemp.createTemp('solab_verify');
    addTearDown(() => dir.delete(recursive: true));
    final apk = File('${dir.path}/out.apk');
    final archive = Archive()
      ..addFile(ArchiveFile.bytes(
          'AndroidManifest.xml', utf8.encode('manifest-bytes')))
      ..addFile(ArchiveFile.bytes('classes.dex', utf8.encode('dex0')));
    await apk.writeAsBytes(ZipEncoder().encode(archive));

    mockPlatform(<String, Object?>{'ok': true, 'verified': true});
    final result = await Verifier().verifyEngineering(
      taskId: 't1',
      apkPath: apk.path,
    );
    expect(result.engineeringStatus, CheckStatus.passed);
    expect(
      result.checks.firstWhere((c) => c.name == 'signature_valid').status,
      CheckStatus.passed,
    );
    expect(
      result.checks.firstWhere((c) => c.name == 'installable').status,
      CheckStatus.passed,
    );
    expect(result.notVerified, isEmpty);
  });

  test('工程验证：平台不可用时如实记 NOT VERIFIED', () async {
    final dir = await Directory.systemTemp.createTemp('solab_verify');
    addTearDown(() => dir.delete(recursive: true));
    final apk = File('${dir.path}/out.apk');
    final archive = Archive()
      ..addFile(ArchiveFile.bytes(
          'AndroidManifest.xml', utf8.encode('manifest-bytes')))
      ..addFile(ArchiveFile.bytes('classes.dex', utf8.encode('dex0')));
    await apk.writeAsBytes(ZipEncoder().encode(archive));

    mockPlatform(null);
    final result = await Verifier().verifyEngineering(
      taskId: 't2',
      apkPath: apk.path,
    );
    expect(result.engineeringStatus, CheckStatus.notVerified);
    expect(result.notVerified, contains('signature_valid'));
    expect(result.notVerified, contains('installable'));
  });
}