import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/sandbox/rootfs_source.dart';

void main() {
  const source = RootfsSource();
  test(
    'Ubuntu 24.04.3 stays the default while newer releases are available',
    () {
      expect(source.image.id, 'ubuntu-24.04.3');
      expect(RootfsCatalog.defaultForDistro('ubuntu').id, 'ubuntu-24.04.3');
      expect(RootfsCatalog.forDistro('ubuntu').map((image) => image.version), [
        '24.04.4',
        '24.04.3',
        '22.04.5',
      ]);
    },
  );
  test(
    'catalog keeps ABI-specific verified images and distro-specific mirrors',
    () {
      for (final image in RootfsCatalog.images) {
        final source = RootfsSource(image: image);
        for (final arch in ['armhf', 'arm64', 'amd64']) {
          // m1: Arch بلا مدخل amd64 في الكتالوج — حزمة .tar.zst
          // بلا دعم فك ضغط، فأُزيل المدخل بدل عرضه ثم الفشل عند الاستخراج.
          if (image.distro == 'arch' && arch == 'amd64') continue;
          expect(image.checksums[arch], matches(RegExp(r'^[a-f0-9]{64}$')));
          // Arch Linux ARM serves its rootfs over plain HTTP upstream
          // (os.archlinuxarm.org has no HTTPS); every other image is HTTPS.
          final expectedScheme = image.distro == 'arch' && arch != 'amd64'
              ? 'http'
              : 'https';
          expect(source.officialTarballUri(arch).scheme, expectedScheme);
          expect(image.cacheName(arch), contains(image.id));
          expect(source.officialTarballUri(arch).path, endsWith(image.format));
        }
        if (image.distro == 'debian') {
          expect(
            source.availableSources,
            isNot(contains(RootfsDownloadSource.tuna)),
          );
        } else if (image.distro == 'alpine') {
          expect(
            source.selectedUri(RootfsDownloadSource.tuna, '', 'arm64')!.path,
            '/alpine/${image.codename}/releases/aarch64/alpine-minirootfs-${image.version}-aarch64.tar.gz',
          );
        }
      }
      expect(RootfsSource.archiveFormat('LOCAL.TAR.XZ'), 'tar.xz');
      expect(RootfsSource.archiveFormat('image.iso'), isNull);
    },
  );
  test('ABI map and pinned hashes match the official 24.04.3 manifest', () {
    expect(RootfsSource.archForAbi('arm64-v8a'), 'arm64');
    expect(RootfsSource.archForAbi('x86_64'), 'amd64');
    expect(RootfsSource.archForAbi('armeabi-v7a'), 'armhf');
    expect(RootfsSource.archForAbi('armhf'), 'armhf');
    expect(RootfsSource.archForAbi('armeabi'), isNull);
    expect(RootfsSource.archForAbi('x86'), isNull);
    expect(
      source.checksums['armhf'],
      '747909a2f81d816fc6252f076757fcf6bd75a55f848a1c049ee79c0e88c0b9a0',
    );
    expect(
      source.checksums['arm64'],
      '7b2dced6dd56ad5e4a813fa25c8de307b655fdabc6ea9213175a92c48dabb048',
    );
    expect(
      source.checksums['amd64'],
      '6bc2cde3930ad088b3bb46fa45279e96d25bc3810f209850ecbe4722711874f9',
    );
  });
  test('archarm normalizes to arch for catalog lookups', () {
    expect(RootfsCatalog.normalizeDistro('archarm'), 'arch');
    expect(RootfsCatalog.normalizeDistro('ubuntu'), 'ubuntu');
    expect(RootfsCatalog.forDistro('archarm').map((image) => image.id), [
      'archlinux',
    ]);
    expect(RootfsCatalog.forDistro('arch').map((image) => image.id), [
      'archlinux',
    ]);
    expect(RootfsImage.distroName('archarm'), 'Arch Linux');
  });
  test('Arch peak covers archive + extracted + replaced root', () {
    const mib = 1024 * 1024;
    final arch = RootfsCatalog.archlinux;
    // E-M10: the rolling tarball is ~800 MiB now (mirror sizes verified
    // 2026-12-28), expanding ~5x to the ~3.8 GiB extracted system.
    expect(arch.expansionFactor, 5);
    expect(arch.estimatedArchiveBytes, 800 * mib);
    // Fresh install: 800 MiB archive + ~3.9 GiB extracted.
    expect(arch.peakFreeBytesRequired(archiveBytes: 800 * mib), 800 * mib * 6);
    // Upgrade: the old ~3.8 GiB root is kept until the new one is ready.
    expect(
      arch.peakFreeBytesRequired(
        archiveBytes: 800 * mib,
        existingRootfsBytes: 3800 * mib,
      ),
      8600 * mib,
    );
    expect(arch.minFreeBytes, greaterThanOrEqualTo(8600 * mib));
    expect(arch.peakFreeBytesForInstall(), 800 * mib * 6);
    expect(
      arch.peakFreeBytesForInstall(existingRootfsBytes: 3800 * mib),
      8600 * mib,
    );
    final ubuntu = RootfsCatalog.defaultImage;
    expect(ubuntu.expansionFactor, 4);
    expect(ubuntu.peakFreeBytesRequired(archiveBytes: 100 * mib), 500 * mib);
    expect(ubuntu.peakFreeBytesForInstall(), ubuntu.minFreeBytes);
  });
  test('automatic probes, explicit sources resolve without choosing again', () {
    expect(
      source.selectedUri(RootfsDownloadSource.automatic, '', 'arm64'),
      isNull,
    );
    expect(
      source.selectedUri(RootfsDownloadSource.official, '', 'arm64'),
      source.officialTarballUri('arm64'),
    );
    expect(
      source.selectedUri(RootfsDownloadSource.tuna, '', 'amd64').toString(),
      'https://mirrors.tuna.tsinghua.edu.cn/ubuntu-cdimage/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-amd64.tar.gz',
    );
    expect(
      source.selectedUri(RootfsDownloadSource.huawei, '', 'arm64').toString(),
      'https://repo.huaweicloud.com/ubuntu-cdimage/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-arm64.tar.gz',
    );
  });
  test('custom directory follows ABI, full URLs preserve query parameters', () {
    expect(
      RootfsSource.customTarballUri(
        'https://mirror.test/release/',
        'armhf',
      ).toString(),
      'https://mirror.test/release/ubuntu-base-24.04.3-base-armhf.tar.gz',
    );
    expect(
      RootfsSource.customTarballUri(
        ' https://mirror.test/release/ ',
        'amd64',
      ).toString(),
      'https://mirror.test/release/ubuntu-base-24.04.3-base-amd64.tar.gz',
    );
    expect(
      RootfsSource.customTarballUri(
        'https://mirror.test/image.tar.gz?token=x%2Fy',
        'arm64',
      ).toString(),
      'https://mirror.test/image.tar.gz?token=x%2Fy',
    );
  });

  test('ARMv7 Alpine mirrors use armv7 archives', () {
    const alpine = RootfsSource(image: RootfsCatalog.alpine324);
    expect(
      alpine.selectedUri(RootfsDownloadSource.tuna, '', 'armhf').toString(),
      'https://mirrors.tuna.tsinghua.edu.cn/alpine/v3.24/releases/armv7/alpine-minirootfs-3.24.1-armv7.tar.gz',
    );
  });
  test('E-M10: Arch automatic candidates are HTTPS mirrors, HTTP last', () {
    const arch = RootfsSource(image: RootfsCatalog.archlinux);
    final candidates = arch.tarballCandidates('arm64');
    // No longer a single URI: three independent HTTPS mirrors first,
    // the HTTP-only official host only as the final fallback.
    expect(candidates, hasLength(4));
    expect(candidates.take(3).map((uri) => uri.scheme), everyElement('https'));
    expect(candidates.take(3).map((uri) => uri.host).toSet(), hasLength(3));
    for (final uri in candidates.take(3)) {
      expect(uri.path, '/archlinuxarm/os/ArchLinuxARM-aarch64-latest.tar.gz');
    }
    expect(candidates.last, arch.officialTarballUri('arm64'));
    expect(candidates.last.scheme, 'http');
    // MD5 sidecars live beside the tarball on the HTTPS mirrors only.
    final sidecars = arch.archMd5SidecarUris('arm64');
    expect(sidecars, hasLength(3));
    expect(sidecars.map((uri) => uri.scheme), everyElement('https'));
    expect(
      sidecars.first.path,
      '/archlinuxarm/os/ArchLinuxARM-aarch64-latest.tar.gz.md5',
    );
    // Explicit official stays the single official URI (user's choice).
    expect(
      arch.selectedUri(RootfsDownloadSource.official, '', 'arm64'),
      arch.officialTarballUri('arm64'),
    );
  });
  test('reject malformed, credential-bearing and non-HTTP custom sources', () {
    for (final url in [
      '',
      'file:///tmp/a.tar.gz',
      'ftp://mirror.test/',
      'https://user:pass@mirror.test/',
      'https://mirror.test/with space',
      'https://mirror.test/#part',
      'https://mirror.test/release?token=x',
    ]) {
      expect(
        () => RootfsSource.customTarballUri(url, 'arm64'),
        throwsFormatException,
        reason: url,
      );
    }
  });
}
