import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/services/sandbox/rootfs_checksum_refresh.dart';

void main() {
  const fileName = 'ArchLinuxARM-aarch64-latest.tar.gz';
  const md5 = '23eec86365b24f7913c403e8f4e8719b';

  group('parseMd5Sidecar', () {
    test('parses the upstream sidecar format', () {
      expect(parseMd5Sidecar('$md5  $fileName\n', fileName: fileName), md5);
      expect(parseMd5Sidecar('$md5 *$fileName', fileName: fileName), md5);
      expect(
        parseMd5Sidecar(
          '${md5.toUpperCase()}  os/$fileName',
          fileName: fileName,
        ),
        md5,
      );
    });

    test('a hash naming another file corroborates nothing', () {
      expect(
        parseMd5Sidecar(
          '$md5  ArchLinuxARM-armv7-latest.tar.gz\n',
          fileName: fileName,
        ),
        isNull,
      );
      expect(parseMd5Sidecar('not a sidecar', fileName: fileName), isNull);
      expect(parseMd5Sidecar('', fileName: fileName), isNull);
    });
  });

  group('corroborateArchiveMd5', () {
    final sidecars = [
      Uri.parse(
        'https://mirrors.tuna.tsinghua.edu.cn/archlinuxarm/os/$fileName.md5',
      ),
      Uri.parse('https://mirrors.ustc.edu.cn/archlinuxarm/os/$fileName.md5'),
      Uri.parse('https://mirrors.aliyun.com/archlinuxarm/os/$fileName.md5'),
    ];

    test('two agreeing independent mirrors corroborate', () async {
      final result = await corroborateArchiveMd5(
        sidecarUris: sidecars,
        fileName: fileName,
        archiveMd5: md5,
        fetch: (uri) async =>
            uri.host.contains('aliyun') ? null : '$md5  $fileName\n',
      );
      expect(result.corroborated, isTrue);
      expect(result.agreeingHosts, hasLength(2));
    });

    test('one agreeing mirror is not enough', () async {
      final result = await corroborateArchiveMd5(
        sidecarUris: sidecars,
        fileName: fileName,
        archiveMd5: md5,
        fetch: (uri) async => uri.host.contains('tuna')
            ? '$md5  $fileName\n'
            : '${'0' * 32}  $fileName\n',
      );
      expect(result.corroborated, isFalse);
      expect(result.agreeingHosts, hasLength(1));
    });

    test('the same host twice counts once', () async {
      final result = await corroborateArchiveMd5(
        sidecarUris: [sidecars.first, sidecars.first],
        fileName: fileName,
        archiveMd5: md5,
        fetch: (_) async => '$md5  $fileName\n',
      );
      expect(result.corroborated, isFalse);
    });

    test('fetch failures never corroborate', () async {
      final result = await corroborateArchiveMd5(
        sidecarUris: sidecars,
        fileName: fileName,
        archiveMd5: md5,
        fetch: (_) async => throw const SocketException('down'),
      );
      expect(result.corroborated, isFalse);
      expect(result.fetched.values, everyElement(isNull));
    });
  });

  group('RootfsChecksumStore', () {
    late Directory dir;
    late RootfsChecksumStore store;

    RootfsChecksumRefresh refresh() => RootfsChecksumRefresh(
      imageId: 'archlinux',
      arch: 'arm64',
      expectedSha256: 'a' * 64,
      actualSha256: 'b' * 64,
      md5: md5,
      mirrors: const ['mirrors.tuna.tsinghua.edu.cn', 'mirrors.ustc.edu.cn'],
      recordedAt: DateTime.utc(2026, 12, 28),
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('checksum_store_');
      store = RootfsChecksumStore(File(p.join(dir.path, 'refresh.json')));
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('pending promotes to accepted only via acceptPending', () async {
      expect(await store.acceptedSha256('archlinux', 'arm64'), isNull);
      await store.writePending(refresh());
      // Pending alone changes nothing an install verifies against.
      expect(await store.acceptedSha256('archlinux', 'arm64'), isNull);
      final accepted = await store.acceptPending();
      expect(accepted?.actualSha256, 'b' * 64);
      expect(await store.acceptedSha256('archlinux', 'arm64'), 'b' * 64);
      expect(await store.pending(), isNull);
      // A second accept with nothing pending is a no-op.
      expect(await store.acceptPending(), isNull);
      expect(await store.acceptedSha256('archlinux', 'arm64'), 'b' * 64);
    });

    test('corrupt store falls back to no acceptance', () async {
      await store.file.writeAsString('{{{not json');
      expect(await store.acceptedSha256('archlinux', 'arm64'), isNull);
      expect(await store.pending(), isNull);
      expect(await store.acceptPending(), isNull);
    });

    test('hand-edited malformed records are rejected', () async {
      await store.file.writeAsString(
        jsonEncode({
          'accepted': {
            'archlinux/arm64': {'sha256': 'not-a-hash'},
          },
          'pending': {
            'imageId': 'archlinux',
            'arch': 'arm64',
            'expectedSha256': 'a' * 64,
            'actualSha256': 'b' * 64,
            'md5': md5,
            // Only one mirror: never corroborated, never acceptable.
            'mirrors': ['mirrors.tuna.tsinghua.edu.cn'],
            'recordedAt': '2026-12-28T00:00:00Z',
          },
        }),
      );
      expect(await store.acceptedSha256('archlinux', 'arm64'), isNull);
      expect(await store.pending(), isNull);
      expect(await store.acceptPending(), isNull);
    });

    test('clearPending drops the pending record only', () async {
      await store.writePending(refresh());
      await store.clearPending();
      expect(await store.pending(), isNull);
      expect(await store.acceptPending(), isNull);
    });
  });
}
