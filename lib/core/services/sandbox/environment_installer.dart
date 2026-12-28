import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/providers/environment_provider.dart';
import 'package:solab/core/services/sandbox/environment_manager.dart';
import 'package:solab/core/services/sandbox/mirror_speed_test.dart';
import 'package:solab/core/services/sandbox/rootfs_checksum_refresh.dart';
import 'package:solab/core/services/sandbox/rootfs_disk_usage.dart';
import 'package:solab/core/services/sandbox/rootfs_source.dart';
import 'package:solab/core/services/sandbox/workspace_channel.dart';
import 'package:solab/utils/app_directories.dart';

/// Machine-readable [EnvironmentState.errorMessage] codes for UI localization.
abstract final class EnvironmentError {
  static const unsupportedAbi = 'unsupported_abi';
  static const architectureMismatch = 'architecture_mismatch';
  static const prootMissing = 'proot_missing';
  static const insufficientDisk = 'insufficient_disk';
  static const network = 'network';
  static const checksumMismatch = 'checksum_mismatch';

  /// E-M10: the rolling Arch tarball no longer matches the pinned
  /// SHA-256, but its MD5 is corroborated by at least two independent
  /// HTTPS mirrors — upstream almost certainly rolled. The install
  /// still fails; only explicit user confirmation of the new checksum
  /// (acceptChecksumRefresh) lets a retry proceed. Never auto-accepted.
  static const checksumRefreshAvailable = 'checksum_refresh_available';
  static const extractFailed = 'extract_failed';
  static const patchFailed = 'patch_failed';
  static const cancelled = 'cancelled';
  static const invalidRootfs = 'invalid_rootfs';
  static const recoveryFailed = 'recovery_failed';
}

/// Android grants the app network via GID 3003 (inet) and 9997 (everybody).
/// [WorkspaceChannel.probe] does not currently expose the app uid, so we send
/// these two groups and let the native patcher also inject `/proc/self`
/// supplementary groups.
const List<int> kAndroidNetworkGids = <int>[3003, 9997];

const int kMinFreeBytes = 600 * 1024 * 1024;
const String kKelivoVersionFile = '.kelivo-version';

/// m8: تنزيل بلا مهلة إجمالية يبقى حيًا إلى الأبد على تقاطر بطيء
/// (مهلة الدفق 30 ثانية تُصفَّر مع كل قطعة). حدّان: بلا بيانات جديدة
/// لمدة 30 ثانية يُعدّ التنزيل متوقفًا، ومهلة إجمالية 120 دقيقة
/// للتنزيل كله مهما كان بطيئًا.
const Duration kDownloadStallTimeout = Duration(seconds: 30);
const Duration kDownloadOverallDeadline = Duration(minutes: 120);

/// APK ABI changes preserve app data, including the previous guest system.
/// Reject an incompatible install without deleting it or changing its metadata.
Future<bool> validateInstalledRootfsArchitecture({
  required EnvironmentProvider env,
  required Directory rootfsDir,
  required String abi,
}) async {
  var installedArch = env.state.arch;
  final marker = File(p.join(rootfsDir.path, kKelivoVersionFile));
  try {
    if (await marker.exists()) {
      final parts = (await marker.readAsString()).trim().split(RegExp(r'\s+'));
      if (parts.length >= 3) installedArch = parts[2];
    }
  } catch (_) {
    // E-M13: a corrupt/unreadable marker must not throw out of startup
    // recovery (or install/repair); fall back to the recorded arch.
  }
  if (installedArch == null) return true;
  final arch = RootfsSource.archForAbi(abi);
  if (installedArch == arch) return true;
  final error = arch == null
      ? EnvironmentError.unsupportedAbi
      : EnvironmentError.architectureMismatch;
  if (env.state.phase != EnvironmentPhase.error ||
      env.state.errorMessage != error) {
    await env.setState(
      env.state.copyWith(
        phase: EnvironmentPhase.error,
        errorMessage: error,
        clearProgress: true,
      ),
    );
  }
  return false;
}

class EnvironmentInstaller implements EnvironmentManager {
  EnvironmentInstaller({
    required this.channel,
    required this.env,
    required this.source,
    required this.speedTest,
    http.Client? client,
    this.environmentDir,
    this.patchGids = kAndroidNetworkGids,
  }) : _ownsClient = client == null,
       _client = client ?? http.Client();

  final WorkspaceChannel channel;

  @override
  final EnvironmentProvider env;

  @override
  Set<MirrorCategory> get mirrorCategories => {
    if (env.state.distro == 'alpine')
      MirrorCategory.apk
    else if (env.state.distro == 'arch' || env.state.distro == 'archarm')
      MirrorCategory.pacman
    else if (env.state.distro == 'ubuntu' ||
        env.state.distro == 'debian' ||
        env.state.distro == null)
      MirrorCategory.apt,
    MirrorCategory.pip,
    MirrorCategory.npm,
  };
  final RootfsSource source;
  EnvironmentState? _previousState;
  int _minFreeBytes = kMinFreeBytes;
  final MirrorSpeedTest speedTest;
  final http.Client _client;
  final bool _ownsClient;
  bool _disposed = false;

  /// A-m13: close the owned HTTP client (injected clients stay the
  /// caller's responsibility). Safe to call more than once.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_ownsClient) _client.close();
  }

  final List<int> patchGids;
  final Directory? environmentDir;
  Directory? _resolvedEnvDir;

  bool _cancelled = false;
  bool _installing = false;
  Completer<void>? _abortDownload;
  Completer<void>? _downloadDone;
  StreamSubscription<List<int>>? _downloadSub;
  void Function(EnvironmentState)? _onProgress;

  Directory get rootfsDir => Directory(p.join(_requireEnvDir().path, 'rootfs'));

  Directory get tmpDir => Directory(p.join(_requireEnvDir().path, 'tmp'));

  Directory get stagingRootfsDir =>
      Directory(p.join(_requireEnvDir().path, 'staging', 'rootfs'));

  Directory get downloadsDir =>
      Directory(p.join(_requireEnvDir().path, 'downloads'));

  /// m5: يعيد true عندما بدأ هذا الاستدعاء التثبيت فعلًا، وfalse عندما
  /// كان تثبيت/إصلاح آخر يعمل أصلًا فلم يفعل شيئًا — بدل العودة الصامتة.
  /// النجاح/الفشل يُقرأ من [env].state كالمعتاد، لا من القيمة المرجَعة.
  @override
  Future<bool> install({void Function(EnvironmentState)? onProgress}) async {
    if (_installing) return false;
    _installing = true;
    _cancelled = false;
    _abortDownload = Completer<void>();
    _onProgress = onProgress;
    try {
      await env.loaded;
      await _resolveEnvDir();
      await _validateInstalledArchitecture();
      _previousState =
          await File(p.join(rootfsDir.path, kKelivoVersionFile)).exists()
          ? env.state
          : null;
      await channel.setEnvironmentBusy(true);
      await channel.keepScreenOn(true);
      await _installBody();
    } on _InstallStopped {
      // State already persisted by [_fail] or [_throwIfCancelled].
    } catch (e) {
      // M8: 不再把未预期的失败吞成光秃的 extract_failed——附上异常本身，
      // 否则环境目录解析、setEnvironmentBusy 等失败都无法诊断。
      await _fail(
        EnvironmentError.extractFailed,
        details: 'خطأ غير متوقع: ${e.runtimeType}: $e',
      );
    } finally {
      _onProgress = null;
      _downloadSub = null;
      if (_abortDownload?.isCompleted == false) _abortDownload!.complete();
      _abortDownload = null;
      _downloadDone = null;
      if (_resolvedEnvDir != null) {
        // Keep resumable downloads, but never retain a half-extracted image.
        try {
          await _deleteIfExists(stagingRootfsDir);
        } catch (_) {}
      }
      _previousState = null;
      try {
        await channel.setEnvironmentBusy(false);
        await channel.keepScreenOn(false);
      } catch (_) {}
      _installing = false;
    }
    return true;
  }

  @override
  Future<void> cancel() async {
    _cancelled = true;
    if (_abortDownload?.isCompleted == false) _abortDownload!.complete();
    if (_downloadDone?.isCompleted == false) _downloadDone!.complete();
    await _downloadSub?.cancel();
    _downloadSub = null;
  }

  /// m5: يعيد true عندما بدأ هذا الاستدعاء الإصلاح فعلًا، وfalse عندما
  /// كان تثبيت/إصلاح آخر يعمل أصلًا أو عندما رفض فحص المعمارية الإصلاح.
  @override
  Future<bool> repair() async {
    // E-M11: claim the shared busy guard synchronously, exactly like
    // install(), before any await — checking _installing without setting
    // it let repair+repair, install-during-repair and reset-during-repair
    // all run concurrently over the live rootfs, and the unconditional
    // _cancelled reset could un-cancel an install already in flight.
    if (_installing) return false;
    _installing = true;
    _cancelled = false;
    try {
      await env.loaded;
      await _resolveEnvDir();
      // Patching writes /etc/hosts, /etc/group, resolv.conf and the apt sources of
      // the *installed* rootfs; without the busy flag a concurrent exec or pty open
      // could read a half-patched guest.
      await channel.setEnvironmentBusy(true);
      try {
        if (!await _validateInstalledArchitecture()) return false;
        await _setPhase(
          env.state.copyWith(
            phase: EnvironmentPhase.patching,
            clearErrorMessage: true,
          ),
        );
        await channel.patchRootfs(
          rootfsDir: rootfsDir.path,
          aptMirrorBaseUrl: _aptMirrorBaseUrlFor(env.state.distro ?? ''),
          arch: env.state.arch ?? 'arm64',
          gids: patchGids,
          ubuntuCodename: env.state.codename ?? '',
        );
        await _setPhase(
          env.state.copyWith(
            phase: EnvironmentPhase.ready,
            installedAt: DateTime.now().toUtc(),
            rootfsDir: rootfsDir.path,
            clearErrorMessage: true,
            clearLastFailureCode: true,
            clearErrorDetails: true,
            clearProgress: true,
          ),
        );
      } on WorkspaceChannelException catch (e) {
        // M8: 附上通道错误原文，而不是光秃的 patchFailed。
        await _fail(
          EnvironmentError.patchFailed,
          details: 'الخطأ: ${_channelMessage(e)}',
        );
      } catch (e) {
        await _fail(EnvironmentError.patchFailed, details: 'الخطأ: $e');
      }
    } finally {
      try {
        await channel.setEnvironmentBusy(false);
      } catch (_) {}
      _installing = false;
    }
    return true;
  }

  @override
  Future<void> reset() async {
    // E-M11: same shared guard as install/repair, claimed synchronously
    // before any await. Checking after _resolveEnvDir without setting it
    // let reset delete the rootfs under a running repair (and let a
    // repair/install start over a running reset).
    if (_installing) return;
    _installing = true;
    try {
      await _resolveEnvDir();
      await channel.setEnvironmentBusy(true);
      // E-m07: failures below are recorded as error state, not thrown
      // into the pane's catch-less handler.
      try {
        // Remove recovery data first so a later startup cannot resurrect it
        // after the current rootfs has been deleted.
        await _deleteIfExists(
          Directory(p.join(_requireEnvDir().path, 'previous-rootfs')),
        );
        await _deleteIfExists(rootfsDir);
        await _deleteIfExists(
          Directory(p.join(_requireEnvDir().path, 'staging')),
        );
        await _deleteIfExists(downloadsDir);
        await _setPhase(const EnvironmentState());
      } finally {
        try {
          await channel.setEnvironmentBusy(false);
        } catch (_) {}
      }
    } catch (e) {
      // E-m07: record, never throw into the pane.
      try {
        await _fail(
          EnvironmentError.recoveryFailed,
          details: 'الخطأ: ${_channelMessage(e)}',
        );
      } catch (_) {}
    } finally {
      _installing = false;
    }
  }

  RootfsChecksumStore get _checksumStore => RootfsChecksumStore(
    File(p.join(_requireEnvDir().path, 'rootfs-checksum-refresh.json')),
  );

  /// E-M10: promotes a corroborated pending checksum refresh to the
  /// accepted pin. This is the ONLY path that ever changes which
  /// SHA-256 an install verifies against, and it requires both the
  /// earlier mirror corroboration (recorded as pending) and this
  /// explicit call from a user confirmation. Returns false when there
  /// is no well-formed pending record or an install is running.
  @override
  Future<bool> acceptChecksumRefresh() async {
    if (_installing) return false;
    await _resolveEnvDir();
    final accepted = await _checksumStore.acceptPending();
    return accepted != null;
  }

  /// The SHA-256 this install must match: a previously user-accepted
  /// refresh pin wins over the catalog pin; verification itself is
  /// never skipped.
  Future<String> _expectedChecksum(RootfsSource source, String arch) async {
    if (source.image.distro == 'arch') {
      final accepted = await _checksumStore.acceptedSha256(
        source.image.id,
        arch,
      );
      if (accepted != null) return accepted;
    }
    return source.checksums[arch]!.toLowerCase();
  }

  /// E-M10 corroboration for a rolling-Arch checksum mismatch: MD5 of
  /// the downloaded archive against the `.md5` sidecars on independent
  /// HTTPS mirrors. Returns the pending refresh record when at least
  /// two mirrors agree with the archive, else null (corruption or
  /// tampering — no override is offered).
  Future<RootfsChecksumRefresh?> _corroborateArchRefresh({
    required RootfsSource source,
    required String arch,
    required File archive,
    required String expectedSha256,
    required String actualSha256,
  }) async {
    final archiveMd5 = (await crypto.md5.bind(archive.openRead()).first)
        .toString();
    final result = await corroborateArchiveMd5(
      sidecarUris: source.archMd5SidecarUris(arch),
      fileName: source.image.fileName(arch),
      archiveMd5: archiveMd5,
      fetch: (uri) async {
        final response = await _client
            .get(uri)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200 || response.body.length > 4096) {
          return null;
        }
        return response.body;
      },
    );
    if (!result.corroborated) return null;
    return RootfsChecksumRefresh(
      imageId: source.image.id,
      arch: arch,
      expectedSha256: expectedSha256,
      actualSha256: actualSha256,
      md5: archiveMd5,
      mirrors: result.agreeingHosts,
      recordedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<bool> checkForUpdate() async {
    // E-m07: never throw into unawaited UI callers.
    try {
      return await _checkForUpdate();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _checkForUpdate() async {
    await _resolveEnvDir();
    final installed = await _readVersionFile();
    if (installed == null) return false;
    // RootfsCatalog.forDistro normalizes the installed id ('archarm' ->
    // 'arch'), so an Arch install detected from os-release still finds
    // its catalog entry here.
    final versions = RootfsCatalog.forDistro(installed.distro);
    if (versions.isEmpty) return false;
    final latest = versions.first;
    // E-m04: rolling releases (Arch) have no comparable version; the
    // only update signal is a corroborated pending checksum refresh.
    // Without one the answer is "unknown", never a false "up to date"
    // (the pane keys its message off the rolling version).
    if (latest.version == 'rolling' || installed.version == 'rolling') {
      final pending = await _checksumStore.pending();
      if (pending != null && pending.imageId == latest.id) {
        await _setPhase(env.state.copyWith(availableVersion: latest.version));
        return true;
      }
      if (env.state.availableVersion != null) {
        await _setPhase(env.state.copyWith(clearAvailableVersion: true));
      }
      return false;
    }
    if (!_newerVersion(latest.version, installed.version)) {
      if (env.state.availableVersion != null) {
        await _setPhase(env.state.copyWith(clearAvailableVersion: true));
      }
      return false;
    }
    await _setPhase(env.state.copyWith(availableVersion: latest.version));
    return true;
  }

  @override
  Future<void> ensureInstalled() async {
    await env.loaded;
    await _resolveEnvDir();
    if (await File(p.join(rootfsDir.path, kKelivoVersionFile)).exists()) {
      if (!await _validateInstalledArchitecture()) return;
      final parsed = await _readVersionFile();
      // M3: 版本文件只能证明曾经安装过，不能证明根文件系统仍然完好——
      // 用户（或一次失败的修改）删掉 /bin/sh 或 /etc/os-release 后标记
      // 文件仍在。安装时已在 staging 上做过同样的检查，这里对已安装
      // 的根目录再检查一次；检查失败不报 ready，改为 error/invalid_rootfs。
      try {
        await channel.inspectRootfs(
          rootfsDir.path,
          parsed?.arch ?? env.state.arch ?? 'arm64',
        );
      } catch (e) {
        await _fail(
          EnvironmentError.invalidRootfs,
          details: 'الخطأ: ${_channelMessage(e)}',
        );
        return;
      }
      if (env.state.phase != EnvironmentPhase.ready) {
        await _setPhase(
          EnvironmentState(
            phase: EnvironmentPhase.ready,
            distro: parsed?.distro ?? 'custom',
            version: parsed?.version ?? 'local',
            arch: parsed?.arch ?? 'arm64',
            codename: parsed?.codename,
            installedAt: DateTime.now().toUtc(),
            rootfsDir: rootfsDir.path,
            lastMirrorBase: env.state.lastMirrorBase,
          ),
        );
      }
      return;
    }
    await install();
  }

  static bool _newerVersion(String candidate, String installed) {
    final a = candidate.split('.').map(int.tryParse).toList();
    final b = installed.split('.').map(int.tryParse).toList();
    if (a.contains(null) || b.contains(null)) return false;
    for (var i = 0; i < max(a.length, b.length); i++) {
      final comparison = (i < a.length ? a[i]! : 0).compareTo(
        i < b.length ? b[i]! : 0,
      );
      if (comparison != 0) return comparison > 0;
    }
    return false;
  }

  Future<void> _installBody() async {
    final selectedSource = env.downloadSource;
    final source = this.source.forImage(env.rootfsImage);
    final image = source.image;
    final local = selectedSource == RootfsDownloadSource.local;
    final customUrl = env.downloadUrl;
    final localPath = env.localArchivePath;
    final probe = await _safeProbe();
    if (!probe.supported) {
      await _fail(EnvironmentError.prootMissing);
      return;
    }
    final arch = RootfsSource.archForAbi(probe.abi);
    if (arch == null) {
      await _fail(EnvironmentError.unsupportedAbi);
      return;
    }
    await _setPhase(
      EnvironmentState(
        phase: local
            ? EnvironmentPhase.verifying
            : EnvironmentPhase.downloading,
        distro: local ? 'custom' : image.distro,
        version: local ? null : image.version,
        codename: local ? null : image.codename,
        arch: arch,
        rootfsDir: rootfsDir.path,
      ),
    );
    final space = await _safeFreeSpace(_requireEnvDir().path);
    // 替换安装会保留旧根目录直到新根目录完全就绪，故峰值 =
    // 归档 + 解压后 + 已安装根目录；安装前就要按峰值拦截，不足则直接失败。
    final measuredExisting = await _existingRootfsBytes();
    if (measuredExisting == null) {
      // E-m05: a failed size walk must not read as 0 existing bytes;
      // that underestimates peak space and re-opens ENOSPC mid-extract.
      await _fail(EnvironmentError.insufficientDisk);
      return;
    }
    final existingRootfsBytes = measuredExisting;
    _minFreeBytes = local
        ? 64 * 1024 * 1024
        : image.peakFreeBytesForInstall(
            existingRootfsBytes: existingRootfsBytes,
          );
    if (space.freeBytes < _minFreeBytes) {
      await _fail(EnvironmentError.insufficientDisk);
      return;
    }

    late File archive;
    final String format;
    if (local) {
      archive = File(localPath);
      final detected = RootfsSource.archiveFormat(localPath);
      if (detected == null && localPath.toLowerCase().endsWith('.zst')) {
        // E-m03: say so explicitly instead of a generic invalid_rootfs.
        await _fail(
          EnvironmentError.invalidRootfs,
          details:
              'أرشيف .tar.zst غير مدعوم بعد — حوّله إلى .tar.gz أو '
              '.tar.xz ثم أعد الاستيراد.',
        );
        return;
      }
      if (detected == null ||
          !await archive.exists() ||
          await archive.length() == 0) {
        await _fail(EnvironmentError.invalidRootfs);
        return;
      }
      format = detected;
      final archiveBytes = await archive.length();
      if (space.freeBytes <
          max(
            _minFreeBytes,
            image.peakFreeBytesRequired(
              archiveBytes: archiveBytes,
              existingRootfsBytes: existingRootfsBytes,
            ),
          )) {
        await _fail(EnvironmentError.insufficientDisk);
        return;
      }
    } else {
      format = image.format;
      // m1: الكتالوج لم يعد يعرض Arch على amd64 (حزمة .tar.zst بلا
      // دعم فك ضغط) — ارفض قبل أي تنزيل بدل تنزيل 800 م.ب ثم الفشل
      // عند الاستخراج؛ urls[arch] اللاحقة تفترض وجود المدخل.
      if (!image.urls.containsKey(arch)) {
        await _fail(
          EnvironmentError.invalidRootfs,
          details:
              'أرشيف ${image.label} غير متاح لمعمارية $arch في الكتالوج '
              '(حزمة .tar.zst غير مدعومة) — اختر توزيعة أخرى.',
        );
        return;
      }
      final basePart = File(
        p.join(downloadsDir.path, '${source.tarballFileName(arch)}.part'),
      );
      late final List<Uri> downloadUris;
      try {
        downloadUris = await _downloadUris(
          source,
          selectedSource,
          customUrl,
          arch,
        );
      } catch (e) {
        // M8: 下载源解析失败（如自定义 URL 非法）也附上原因，
        // 而不是光秃的 network。
        await _fail(
          EnvironmentError.network,
          details: _downloadErrorDetails(e, null),
        );
        return;
      }
      // 逐个尝试候选源：校验失败时保留已下载的归档并换下一个源，
      // 全部耗尽才报错；下载失败同样换源重试。
      // E-M10: the expected SHA-256 is the catalog pin or a previously
      // user-accepted refresh pin; verification is mandatory either way.
      final expectedChecksum = await _expectedChecksum(source, arch);
      var verified = false;
      var sawMismatch = false;
      RootfsChecksumRefresh? pendingRefresh;
      final retainedArchives = <String>[];
      var attempts = 0;
      Object? lastDownloadError;
      Uri? lastDownloadUri;
      for (var attempt = 0; attempt < downloadUris.length; attempt++) {
        final downloadUri = downloadUris[attempt];
        attempts++;
        archive = attempt == 0
            ? basePart
            : File('${basePart.path}.mirror$attempt');
        final origin = File('${archive.path}.url');
        if (await archive.exists() &&
            (!await origin.exists() ||
                await origin.readAsString() != downloadUri.toString())) {
          // 来自另一来源的旧分片：移走保留，不直接删除，
          // 否则一次换源就会丢掉已下载的完整归档。
          final retained = await _retainMismatchedArchive(archive);
          if (retained != null) retainedArchives.add(retained);
        }
        await origin.parent.create(recursive: true);
        await origin.writeAsString(downloadUri.toString(), flush: true);
        await _throwIfCancelled();
        await _setPhase(
          env.state.copyWith(
            lastMirrorBase: downloadUri.toString(),
            progress: 0,
            bytesDownloaded: 0,
          ),
        );
        try {
          await _download(
            uri: downloadUri,
            partFile: archive,
            image: image,
            existingRootfsBytes: existingRootfsBytes,
          );
        } on _InstallStopped {
          rethrow;
        } catch (e) {
          if (_cancelled) {
            await _fail(EnvironmentError.cancelled);
            return;
          }
          // M8: 记下最后一次下载失败的底层原因，全部候选源耗尽后
          // 附在 network 错误上，而不是把状态码/DNS/超时都丢掉。
          lastDownloadError = e;
          lastDownloadUri = downloadUri;
          continue;
        }
        await _throwIfCancelled();
        await _setPhase(
          env.state.copyWith(phase: EnvironmentPhase.verifying, progress: 1),
        );
        final digest = (await channel.sha256File(archive.path)).toLowerCase();
        if (digest == expectedChecksum) {
          verified = true;
          break;
        }
        // 校验失败：保留归档（不删除），供下次重试直接复用、
        // 也供排查；再换下一个源继续尝试。
        sawMismatch = true;
        retainedArchives.add(archive.path);
        if (image.distro == 'arch') {
          // E-M10: a rolling tarball that two independent HTTPS
          // mirrors corroborate by MD5 has almost certainly rolled
          // upstream. Stop here — every other mirror serves the same
          // bytes, so downloading ~800MB again proves nothing — record
          // the pending refresh, and fail for explicit user
          // confirmation. Uncorroborated bytes get no such path: fall
          // through to the next mirror, which may serve intact bytes
          // matching the pin.
          pendingRefresh = await _corroborateArchRefresh(
            source: source,
            arch: arch,
            archive: archive,
            expectedSha256: expectedChecksum,
            actualSha256: digest,
          );
          if (pendingRefresh != null) break;
        }
      }
      if (!verified) {
        if (pendingRefresh != null) {
          await _checksumStore.writePending(pendingRefresh);
          final details =
              'تغيّرت حزمة Arch Linux ARM في المنبع: بصمة SHA-256 للأرشيف المنزّل لا تطابق البصمة المثبّتة، لكن بصمة MD5 الخاصة به أكّدتها مرايا HTTPS مستقلة (${pendingRefresh.mirrors.join('، ')})، فالأرجح أن المنبع نشر حزمة أحدث.'
              '\nالبصمة المثبّتة: ${pendingRefresh.expectedSha256}'
              '\nبصمة الأرشيف المنزّل: ${pendingRefresh.actualSha256}'
              '\nMD5 المؤكدة من المرايا: ${pendingRefresh.md5}'
              '\nلم يُقبل شيء تلقائيًا. راجع البصمات ثم أكّد قبول البصمة الجديدة لمتابعة التثبيت من الأرشيف المحتفَظ به دون إعادة تنزيله.';
          await _fail(
            EnvironmentError.checksumRefreshAvailable,
            details: details,
          );
          return;
        }
        if (!sawMismatch) {
          await _fail(
            EnvironmentError.network,
            details: lastDownloadError == null
                ? null
                : _downloadErrorDetails(lastDownloadError, lastDownloadUri),
          );
          return;
        }
        final details = image.distro == 'arch'
            ? 'بصمة SHA-256 للأرشيف المنزّل لا تطابق البصمة المثبّتة، ولم تؤكّد مرايا HTTPS بصمة MD5 الخاصة به — قد يكون الأرشيف تالفًا أو معدّلًا، فلم يُعرض أي تجاوز للتحقق.'
                  '\nالأرشيف المحتفَظ به (لم يُحذف): ${retainedArchives.join('، ')}'
                  '\nأُعيدت المحاولة على $attempts ${attempts == 1 ? 'مصدر' : 'مصادر'} ولم يتطابق أي منها.'
            : 'بصمة SHA-256 للأرشيف المنزّل لا تطابق البصمة المثبّتة في الكتالوج — قد يكون التنزيل تالفًا.'
                  '\nالأرشيف المحتفَظ به (لم يُحذف): ${retainedArchives.join('، ')}'
                  '\nأُعيدت المحاولة على $attempts ${attempts == 1 ? 'مصدر' : 'مصادر'} ولم يتطابق أي منها؛ إعادة المحاولة لاحقًا ستعيد التحقق من الأرشيف المحتفَظ به دون إعادة تنزيله كاملًا.';
        await _fail(EnvironmentError.checksumMismatch, details: details);
        return;
      }
      // Verified against the pin: any older pending refresh is moot.
      if (image.distro == 'arch') {
        await _checksumStore.clearPending();
      }
    }

    await _throwIfCancelled();
    final staging = stagingRootfsDir;
    await _deleteIfExists(staging);
    await staging.create(recursive: true);
    await tmpDir.create(recursive: true);
    // m8: فحص المساحة عند بدء التنزيل قديم الآن (ومعدوم أصلًا عندما
    // كان الحجم الكلي مجهولًا) — أعد الفحص بحجم الأرشيف الفعلي
    // مباشرة قبل الاستخراج، وإلا فشل منتصف فك الحزمة بانعدام مساحة.
    final archiveBytes = await archive.length();
    final neededBeforeExtract = max(
      _minFreeBytes,
      image.peakFreeBytesRequired(
        archiveBytes: archiveBytes,
        existingRootfsBytes: existingRootfsBytes,
      ),
    );
    final spaceBeforeExtract = await _safeFreeSpace(_requireEnvDir().path);
    if (spaceBeforeExtract.freeBytes < neededBeforeExtract) {
      await _fail(EnvironmentError.insufficientDisk);
      return;
    }
    await _setPhase(
      env.state.copyWith(
        phase: EnvironmentPhase.extracting,
        clearProgress: true,
        clearBytesDownloaded: true,
        clearBytesTotal: true,
      ),
    );
    String? lastExtractEntry;
    int? lastExtractBytes;
    int? lastExtractEntries;
    final extractSub = channel.events.listen((event) {
      if (event['type'] != 'extract' ||
          event['destDir']?.toString() != staging.path) {
        return;
      }
      final bytes = _asInt(event['bytes']);
      final entry = event['currentEntry']?.toString();
      if (entry != null && entry.isNotEmpty) lastExtractEntry = entry;
      final entries = _asInt(event['entries']);
      if (entries != null) lastExtractEntries = entries;
      if (bytes != null) {
        lastExtractBytes = bytes;
        unawaited(_setPhase(env.state.copyWith(bytesDownloaded: bytes)));
      }
    });
    try {
      await channel.extractRootfs(
        archivePath: archive.path,
        destDir: staging.path,
        format: format,
      );
    } catch (e) {
      final archiveSize = await archive.length();
      final details =
          'الخطأ: ${_channelMessage(e)}'
          '\nآخر ملف: ${lastExtractEntry ?? '—'}'
          '\nالمُستخرج: ${lastExtractBytes ?? 0} بايت'
          ' (${lastExtractEntries ?? 0} عنصر)'
          ' | حجم الأرشيف: $archiveSize بايت'
          ' | المساحة الحرة عند البدء: ${space.freeBytes} بايت';
      await _fail(EnvironmentError.extractFailed, details: details);
      return;
    } finally {
      await extractSub.cancel();
    }
    await _throwIfCancelled();
    Map<String, Object?> info;
    try {
      info = await channel.inspectRootfs(staging.path, arch);
      // os-release 的 ID 是原始值（Arch Linux ARM 为 'archarm'），
      // 而目录项用 'arch'：比较前先归一化。
      if (!local &&
          RootfsCatalog.normalizeDistro(info['distro']! as String) !=
              image.distro) {
        throw const FormatException('Image distribution mismatch');
      }
    } catch (e) {
      await _fail(
        EnvironmentError.invalidRootfs,
        details: 'الخطأ: ${_channelMessage(e)}',
      );
      return;
    }
    final distro = RootfsCatalog.normalizeDistro(info['distro']! as String);
    final version = local ? info['version']! as String : image.version;
    final codename = info['codename'] as String? ?? '';
    await _setPhase(env.state.copyWith(phase: EnvironmentPhase.patching));
    try {
      await channel.patchRootfs(
        rootfsDir: staging.path,
        aptMirrorBaseUrl: _aptMirrorBaseUrlFor(distro),
        arch: arch,
        gids: patchGids,
        ubuntuCodename: codename,
      );
    } catch (e) {
      await _fail(
        EnvironmentError.patchFailed,
        details: 'الخطأ: ${_channelMessage(e)}',
      );
      return;
    }
    await _throwIfCancelled();
    final versionPath = p.join(staging.path, kKelivoVersionFile);
    // Imported archives can contain guest-absolute links. Remove the link
    // itself, including a dangling one, before writing this app-owned marker.
    final versionLink = Link(versionPath);
    if (await versionLink.exists()) await versionLink.delete();
    await File(
      versionPath,
    ).writeAsString('$distro $version $arch $codename\n', flush: true);
    // Keep the previous rootfs until the new one has been fully prepared.
    final previous = Directory(
      p.join(_requireEnvDir().path, 'previous-rootfs'),
    );
    await _deleteIfExists(previous);
    final hadPrevious = await rootfsDir.exists();
    if (hadPrevious) await rootfsDir.rename(previous.path);
    try {
      await staging.rename(rootfsDir.path);
    } catch (_) {
      if (hadPrevious) await previous.rename(rootfsDir.path);
      rethrow;
    }
    await _setPhase(
      EnvironmentState(
        phase: EnvironmentPhase.ready,
        distro: distro,
        version: version,
        codename: codename,
        arch: arch,
        installedAt: DateTime.now().toUtc(),
        rootfsDir: rootfsDir.path,
        lastMirrorBase: env.state.lastMirrorBase,
      ),
    );
    _previousState = null;
    await env.clearCachedDiskUsage();
    await _deleteIfExists(previous);
    if (!local) await _deleteIfExists(downloadsDir);
  }

  Future<ProbeResult> _safeProbe() async {
    try {
      return await channel.probe();
    } on WorkspaceChannelException {
      await _fail(EnvironmentError.prootMissing);
      throw const _InstallStopped();
    }
  }

  Future<FreeSpace> _safeFreeSpace(String path) async {
    try {
      return await channel.freeSpace(path);
    } on WorkspaceChannelException {
      await _fail(EnvironmentError.insufficientDisk);
      throw const _InstallStopped();
    }
  }

  /// Ordered download URIs: an explicit source resolves to its single
  /// URI; automatic mode probes every candidate and orders fastest-first
  /// (official preferred when within 20% of the fastest, as before).
  Future<List<Uri>> _downloadUris(
    RootfsSource source,
    RootfsDownloadSource selected,
    String customUrl,
    String arch,
  ) async {
    final explicit = source.selectedUri(selected, customUrl, arch);
    if (explicit != null) return [explicit];
    final candidates = source.tarballCandidates(arch);
    final official = source.officialTarballUri(arch);
    // E-M10: for Arch the official URI is plain HTTP, so the ordering
    // preference anchor is the first HTTPS mirror instead; the HTTP
    // official URI remains in the list as the last fallback.
    final preferred = source.image.distro == 'arch' && candidates.isNotEmpty
        ? candidates.first
        : official;
    try {
      final probes = await speedTest.probe(candidates);
      final ordered = orderMirrorCandidates(probes, official: preferred);
      if (source.image.distro == 'arch' && ordered.length > 1) {
        // The HTTP official URI is a fallback only, never the first
        // choice while an HTTPS mirror is reachable.
        ordered
          ..remove(official)
          ..add(official);
      }
      return ordered;
    } catch (_) {
      return candidates.isEmpty ? [official] : candidates;
    }
  }

  /// Fastest-first ordering of probed mirrors, keeping the official
  /// source first when it is within 20% of the fastest (same preference
  /// as [MirrorSpeedTest.pickFastest]); failed probes go last so they are
  /// still tried instead of failing outright.
  static List<Uri> orderMirrorCandidates(
    List<MirrorProbe> probes, {
    required Uri official,
  }) {
    if (probes.isEmpty) return [official];
    final ok = probes.where((probe) => probe.ok).toList()
      ..sort((a, b) => a.latency!.compareTo(b.latency!));
    final failed = probes.where((probe) => !probe.ok).toList();
    if (ok.isEmpty) return [official, ...failed.map((probe) => probe.uri)];
    final fastest = ok.first;
    final cap = Duration(
      microseconds: (fastest.latency!.inMicroseconds * 1.2).round(),
    );
    MirrorProbe? officialHit;
    for (final probe in ok) {
      if (probe.uri == official) officialHit = probe;
    }
    final ordered = <Uri>[];
    if (officialHit != null && officialHit.latency! <= cap) {
      ordered.add(official);
    }
    for (final probe in ok) {
      if (!ordered.contains(probe.uri)) ordered.add(probe.uri);
    }
    if (officialHit == null && !ordered.contains(official)) {
      // Official was not among the probed candidates; keep it reachable
      // after the probed mirrors.
      ordered.add(official);
    }
    for (final probe in failed) {
      if (!ordered.contains(probe.uri)) ordered.add(probe.uri);
    }
    return ordered;
  }

  /// Move a downloaded archive aside instead of deleting it, so a
  /// checksum mismatch (or a source switch) never forces a full
  /// re-download of the same bytes. Returns the retained path, or null
  /// when there was nothing to keep.
  Future<String?> _retainMismatchedArchive(File partFile) async {
    if (!await partFile.exists()) return null;
    var candidate = File('${partFile.path}.checksum-mismatch');
    var suffix = 1;
    while (await candidate.exists()) {
      candidate = File('${partFile.path}.checksum-mismatch-$suffix');
      suffix++;
    }
    try {
      await partFile.rename(candidate.path);
      return candidate.path;
    } catch (_) {
      return null;
    }
  }

  /// Null when the walk failed (E-m05: fail closed, never 0). A
  /// missing rootfs directory measures a true 0.
  Future<int?> _existingRootfsBytes() async {
    try {
      if (!await rootfsDir.exists()) return 0;
      return await measureDirectorySize(rootfsDir);
    } catch (_) {
      return null;
    }
  }

  Future<void> _download({
    required Uri uri,
    required File partFile,
    required RootfsImage image,
    required int existingRootfsBytes,
  }) async {
    var existing = 0;
    if (await partFile.exists()) {
      existing = await partFile.length();
    }

    final request = http.AbortableRequest(
      'GET',
      uri,
      abortTrigger: _abortDownload?.future,
    );
    if (existing > 0) {
      request.headers['range'] = 'bytes=$existing-';
      request.headers['Range'] = 'bytes=$existing-';
    }

    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    await _throwIfCancelled();

    if (existing > 0 &&
        response.statusCode == 416 &&
        _totalFromResponse(response, 0) == existing) {
      await response.stream.drain<void>();
      return; // A complete cached archive still goes through SHA-256 verification.
    }
    if (existing > 0 && response.statusCode == 200) {
      await partFile.writeAsBytes(const <int>[], flush: true);
      existing = 0;
    } else if (existing > 0 && response.statusCode != 206) {
      throw HttpException('resume HTTP ${response.statusCode}', uri: uri);
    } else if (existing == 0 &&
        response.statusCode != 200 &&
        response.statusCode != 206) {
      throw HttpException('download HTTP ${response.statusCode}', uri: uri);
    }

    final total = _totalFromResponse(response, existing);
    if (total != null) {
      // 在下载开始前按峰值拦截：归档 + 解压后 + 被替换的旧根目录。
      final needed = max(
        image.peakFreeBytesRequired(
          archiveBytes: total,
          existingRootfsBytes: existingRootfsBytes,
        ),
        _minFreeBytes,
      );
      final space = await channel.freeSpace(_requireEnvDir().path);
      if (space.freeBytes < needed) {
        await _fail(EnvironmentError.insufficientDisk);
        throw const _InstallStopped();
      }
    }

    final sink = partFile.openWrite(mode: FileMode.append);
    var downloaded = existing;
    // m8: مهلة الدفق (30 ثانية) تُصفَّر مع كل قطعة، فتقاطر بايت واحد
    // كل 29 ثانية يبقي تنزيلًا ميتًا حيًا إلى الأبد. مؤقت دوري يراقب
    // التقدم الفعلي: بلا بايتات جديدة لـ kDownloadStallTimeout يُعدّ
    // التنزيل متوقفًا، وتجاوز kDownloadOverallDeadline ينهيه مهما كان
    // بطيئًا؛ كلاهما يرمي TimeoutException يلتقطها المثبّت ويعيد
    // المحاولة على المصدر التالي.
    Timer? stallTimer;
    try {
      final completer = _downloadDone = Completer<void>();
      final downloadStartedAt = DateTime.now();
      var lastProgressAt = downloadStartedAt;
      var lastDownloaded = downloaded;
      stallTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        final now = DateTime.now();
        if (downloaded != lastDownloaded) {
          lastDownloaded = downloaded;
          lastProgressAt = now;
        }
        final stalled = now.difference(lastProgressAt) > kDownloadStallTimeout;
        final expired =
            now.difference(downloadStartedAt) > kDownloadOverallDeadline;
        if (!stalled && !expired) return;
        if (!completer.isCompleted) {
          completer.completeError(
            TimeoutException(expired ? 'deadline' : 'stalled'),
          );
        }
        unawaited(_downloadSub?.cancel());
      });
      _downloadSub = response.stream
          .timeout(const Duration(seconds: 30))
          .listen(
            (chunk) {
              if (_cancelled) {
                if (!completer.isCompleted) completer.complete();
                return;
              }
              sink.add(chunk);
              downloaded += chunk.length;
              unawaited(
                _setPhase(
                  env.state.copyWith(
                    phase: EnvironmentPhase.downloading,
                    bytesDownloaded: downloaded,
                    bytesTotal: total,
                    progress: total == null || total == 0
                        ? null
                        : (downloaded / total).clamp(0.0, 1.0),
                  ),
                ),
              );
            },
            onError: (Object error, StackTrace stack) {
              if (!completer.isCompleted) completer.completeError(error, stack);
            },
            onDone: () {
              if (!completer.isCompleted) completer.complete();
            },
            cancelOnError: true,
          );
      await completer.future;
      await sink.flush();
    } finally {
      stallTimer?.cancel();
      await sink.close();
      await _downloadSub?.cancel();
      _downloadSub = null;
    }
    if (_cancelled) {
      await _fail(EnvironmentError.cancelled);
      throw const _InstallStopped();
    }
  }

  static int? _totalFromResponse(http.StreamedResponse response, int existing) {
    final range = response.headers['content-range'];
    if (range != null) {
      final slash = range.lastIndexOf('/');
      if (slash != -1) {
        final total = int.tryParse(range.substring(slash + 1));
        if (total != null && total > 0) return total;
      }
    }
    final length = response.contentLength;
    if (length == null) return null;
    if (response.statusCode == 206) return existing + length;
    return length;
  }

  Future<void> _throwIfCancelled() async {
    if (!_cancelled) return;
    await _fail(EnvironmentError.cancelled);
    throw const _InstallStopped();
  }

  /// m11: مرآة apt التي اختارها المستخدم (إن وجدت) تُمرَّر إلى
  /// patchRootfs وقت التثبيت/الإصلاح، فيُعاد كتابة مصادر apt في
  /// الجذر الجديد مباشرة بدل انتظار سكربت الضيف لاحقًا. تعيد null
  /// عندما لا توجد مرآة مختارة، أو عندما تكون التوزيعة بلا apt
  /// (Alpine/Arch) — فيُحذف المعامل من استدعاء القناة.
  String? _aptMirrorBaseUrlFor(String distro) {
    if (distro != 'ubuntu' && distro != 'debian') return null;
    final selection = env.mirrors[MirrorCategory.apt];
    if (selection == null || !selection.useMirror) return null;
    final url = selection.selectedBaseUrl?.trim();
    return url == null || url.isEmpty ? null : url;
  }

  Future<void> _fail(String code, {String? details}) async {
    final keptReady = _previousState?.phase == EnvironmentPhase.ready;
    await _setPhase(
      (_previousState ?? env.state).copyWith(
        phase: keptReady ? EnvironmentPhase.ready : EnvironmentPhase.error,
        // E-m01: a kept-ready environment records the failed attempt in
        // lastFailureCode (the pane surfaces it once, and the checksum
        // accept flow keys off it); errorMessage stays reserved for
        // the error phase.
        errorMessage: keptReady ? null : code,
        clearErrorMessage: keptReady,
        lastFailureCode: code,
        errorDetails: details,
        clearErrorDetails: details == null,
        clearProgress: true,
      ),
    );
  }

  /// M8: 把下载失败的底层原因写进 errorDetails，而不是把所有失败
  /// 都压成光秃的 `network`：至少区分 HTTP 状态码、DNS/连接失败、
  /// 超时，以及带类型与原文的未预期异常。不含任何凭证——这里的
  /// URL 只是公开的镜像地址。
  static String _downloadErrorDetails(Object error, Uri? uri) {
    final where = uri == null ? '' : '\nالمصدر: $uri';
    if (error is TimeoutException) {
      // m8: مهلتا مؤقت التنزيل تحملان علامة داخلية ('stalled' /
      // 'deadline') بدل رسالة TimeoutException الافتراضية.
      if (error.message == 'stalled') {
        return 'توقف التنزيل: لم تصل أي بيانات لمدة 30 ثانية — يبدو أن الخادم أو الشبكة متوقفة.$where';
      }
      if (error.message == 'deadline') {
        return 'تجاوز التنزيل المهلة الإجمالية (120 دقيقة).$where';
      }
      return 'انتهت مهلة التنزيل (30 ثانية) دون اكتمال الاستجابة — قد تكون الشبكة بطيئة أو الخادم لا يستجيب.$where';
    }
    if (error is SocketException) {
      return 'تعذّر الوصول إلى خادم التنزيل (${error.message}) — تحقّق من اتصال الشبكة وإعدادات DNS.$where';
    }
    if (error is HttpException) {
      final status = RegExp(
        r'HTTP (\d{3})',
      ).firstMatch(error.message)?.group(1);
      if (status != null) {
        return 'فشل التنزيل: ردّ الخادم بالحالة HTTP $status.$where';
      }
      return 'فشل التنزيل: ${error.message}$where';
    }
    if (error is http.ClientException) {
      return 'فشل الاتصال بخادم التنزيل: ${error.message}$where';
    }
    return 'فشل التنزيل: ${error.runtimeType}: $error$where';
  }

  /// Readable message for a channel/platform failure (the Kotlin error
  /// text when present, otherwise the exception itself).
  static String _channelMessage(Object e) {
    if (e is WorkspaceChannelException) {
      final message = e.message;
      if (message != null && message.isNotEmpty) return message;
      return 'channel error (${e.code})';
    }
    return e.toString();
  }

  Future<void> _setPhase(EnvironmentState state) async {
    await env.setState(state);
    _onProgress?.call(state);
  }

  Future<bool> _validateInstalledArchitecture() async {
    if (!await rootfsDir.exists()) return true;
    return validateInstalledRootfsArchitecture(
      env: env,
      rootfsDir: rootfsDir,
      abi: (await channel.probe()).abi,
    );
  }

  /// Recover a process exit between the two directory renames on replacement.
  ///
  /// E-M13: this runs on the startup path before the workspace stack is
  /// built, so it must never throw — a corrupt version file or a failing
  /// channel probe used to propagate up and silently leave the whole
  /// stack (runtime/manager/mirrors/dependencies) null for the session.
  /// Any failure degrades to a recorded error state instead, which the
  /// environment UI already surfaces and repair/reinstall can recover.
  Future<void> recoverInterruptedInstall() async {
    try {
      await env.loaded;
      await _resolveEnvDir();
      if ({
        EnvironmentPhase.downloading,
        EnvironmentPhase.verifying,
        EnvironmentPhase.extracting,
        EnvironmentPhase.patching,
      }.contains(env.state.phase)) {
        final installed = await _readVersionFile();
        await env.setState(
          installed == null
              ? const EnvironmentState()
              : EnvironmentState(
                  phase: EnvironmentPhase.ready,
                  distro: installed.distro,
                  version: installed.version,
                  arch: installed.arch,
                  codename: installed.codename,
                  rootfsDir: rootfsDir.path,
                ),
        );
        // M4: 只有这个阶段才说明上一次安装是被杀掉的（不是用户主动取消
        // 或已失败的安装）——此时 install() 的 finally 清理没机会运行，
        // 删掉它留下的 staging 和过期 .part；其他阶段的 .part 是特意
        // 保留下来供断点续传/复用的（见 M7），不动。
        await _deleteInterruptedInstallLeftovers();
      }
      // E-m06: killed after ready was persisted but before the
      // previous-rootfs cleanup: reclaim the orphan (only when the
      // current rootfs is present; _resolveEnvDir already restored
      // previous as rootfs when rootfs was missing).
      if (env.state.phase == EnvironmentPhase.ready &&
          await rootfsDir.exists()) {
        try {
          await _deleteIfExists(
            Directory(p.join(_requireEnvDir().path, 'previous-rootfs')),
          );
        } catch (_) {}
      }
      await _validateInstalledArchitecture();
    } catch (e) {
      try {
        await env.setState(
          env.state.copyWith(
            phase: EnvironmentPhase.error,
            errorMessage: EnvironmentError.recoveryFailed,
            errorDetails: 'الخطأ: ${_channelMessage(e)}',
            clearProgress: true,
          ),
        );
      } catch (_) {
        // Even recording the failure failed (e.g. prefs write); startup
        // still continues and builds the stack.
      }
    }
  }

  /// M4: install() 的 finally 清理只在进程活着时运行；进程被杀时
  /// staging/ 和 .part 下载会一直留在磁盘（一次中断的 Arch 安装
  /// 可达 ~3.8 GiB），且没有任何清理会再碰它们。启动恢复是唯一
  /// 能删它们的地方：只删安装器自己的 staging 目录和本环境
  /// downloads 目录下的过期 .part 文件——绝不碰环境目录之外的
  /// 任何文件；M7 保留的 `.checksum-mismatch` 归档是特意留待复用
  /// 的，不删。
  Future<void> _deleteInterruptedInstallLeftovers() async {
    try {
      await _deleteIfExists(
        Directory(p.join(_requireEnvDir().path, 'staging')),
      );
    } catch (_) {}
    try {
      final downloads = downloadsDir;
      if (await downloads.exists()) {
        await for (final entity in downloads.list()) {
          if (entity is! File) continue;
          final name = p.basename(entity.path);
          if (!name.contains('.part') || name.contains('.checksum-mismatch')) {
            continue;
          }
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<Directory> _resolveEnvDir() async {
    if (_resolvedEnvDir != null) return _resolvedEnvDir!;
    final dir =
        environmentDir ?? await AppDirectories.getEnvironmentDirectory();
    final root = Directory(p.join(dir.path, 'rootfs'));
    final previous = Directory(p.join(dir.path, 'previous-rootfs'));
    if (!await root.exists() && await previous.exists()) {
      await previous.rename(root.path);
    }
    return _resolvedEnvDir = dir;
  }

  Directory _requireEnvDir() {
    final dir = _resolvedEnvDir ?? environmentDir;
    if (dir == null) {
      throw StateError(
        'environment directory not resolved; call install or ensureInstalled first',
      );
    }
    return dir;
  }

  Future<({String distro, String version, String arch, String? codename})?>
  _readVersionFile() async {
    // E-M13: any read failure (corrupt UTF-8, unreadable, deleted between
    // the exists check and the read) reads as "no version recorded"
    // instead of throwing into startup recovery / update checks.
    try {
      final file = File(p.join(rootfsDir.path, kKelivoVersionFile));
      if (!await file.exists()) return null;
      final parts = (await file.readAsString()).trim().split(RegExp(r'\s+'));
      if (parts.length < 3) return null;
      return (
        distro: parts[0],
        version: parts[1],
        arch: parts[2],
        codename: parts.length > 3 ? parts[3] : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteIfExists(FileSystemEntity entity) async {
    if (await entity.exists()) {
      await entity.delete(recursive: true);
    }
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }
}

class _InstallStopped implements Exception {
  const _InstallStopped();
}
