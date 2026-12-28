import 'dart:convert';
import 'dart:io';

/// E-M10: rolling-rootfs checksum refresh.
///
/// Arch Linux ARM replaces its "latest" tarball in place, so the SHA-256
/// pinned in the catalog eventually goes stale and every install fails
/// with checksum_mismatch forever (the old dead-end: one HTTP URI, one
/// pinned hash, retry re-verifies the same retained archive).
///
/// The refresh path never accepts new bytes silently:
/// 1. SHA-256 verification stays mandatory against the pinned (or a
///    previously user-accepted) checksum.
/// 2. On mismatch for the rolling Arch image only, the archive's MD5 is
///    corroborated against the `.md5` sidecars published beside the
///    tarball on at least two independent HTTPS mirrors. The official
///    Arch Linux ARM hosts are HTTP-only, so a sidecar fetched from the
///    same unauthenticated channel as the tarball would prove nothing
///    against a network attacker; two independent HTTPS mirrors agreeing
///    with the downloaded bytes is the evidence that upstream rolled.
/// 3. Corroboration alone still does not accept anything: it records a
///    *pending* refresh and fails the install with
///    `checksum_refresh_available`. Only an explicit user confirmation
///    (see EnvironmentInstaller.acceptChecksumRefresh) promotes the
///    pending checksum to the accepted pin used by later installs.
/// 4. Without corroboration there is no override path at all: a mismatch
///    whose MD5 no two mirrors confirm is treated as corruption or
///    tampering and stays a hard checksum_mismatch failure.
class RootfsChecksumRefresh {
  const RootfsChecksumRefresh({
    required this.imageId,
    required this.arch,
    required this.expectedSha256,
    required this.actualSha256,
    required this.md5,
    required this.mirrors,
    required this.recordedAt,
  });

  final String imageId;
  final String arch;

  /// The pin the archive failed against (catalog or previously accepted).
  final String expectedSha256;

  /// SHA-256 of the downloaded archive, as computed on device.
  final String actualSha256;

  /// MD5 of the downloaded archive, corroborated by [mirrors].
  final String md5;

  /// Hosts of the HTTPS mirrors whose `.md5` sidecar matched [md5].
  final List<String> mirrors;

  final DateTime recordedAt;

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _md5Pattern = RegExp(r'^[0-9a-f]{32}$');

  bool get isWellFormed =>
      imageId.isNotEmpty &&
      arch.isNotEmpty &&
      _sha256Pattern.hasMatch(expectedSha256) &&
      _sha256Pattern.hasMatch(actualSha256) &&
      expectedSha256 != actualSha256 &&
      _md5Pattern.hasMatch(md5) &&
      mirrors.toSet().length >= 2;

  Map<String, Object?> toJson() => {
    'imageId': imageId,
    'arch': arch,
    'expectedSha256': expectedSha256,
    'actualSha256': actualSha256,
    'md5': md5,
    'mirrors': mirrors,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
  };

  /// Strict parse: anything malformed returns null so a corrupt or
  /// hand-edited store file can never smuggle in an accepted checksum.
  static RootfsChecksumRefresh? fromJson(Object? value) {
    if (value is! Map) return null;
    final imageId = value['imageId'];
    final arch = value['arch'];
    final expected = value['expectedSha256'];
    final actual = value['actualSha256'];
    final md5 = value['md5'];
    final mirrors = value['mirrors'];
    final recordedAt = value['recordedAt'];
    if (imageId is! String ||
        arch is! String ||
        expected is! String ||
        actual is! String ||
        md5 is! String ||
        mirrors is! List ||
        recordedAt is! String) {
      return null;
    }
    final parsedAt = DateTime.tryParse(recordedAt);
    if (parsedAt == null) return null;
    final refresh = RootfsChecksumRefresh(
      imageId: imageId,
      arch: arch,
      expectedSha256: expected.toLowerCase(),
      actualSha256: actual.toLowerCase(),
      md5: md5.toLowerCase(),
      mirrors: [
        for (final mirror in mirrors)
          if (mirror is String && mirror.isNotEmpty) mirror,
      ],
      recordedAt: parsedAt,
    );
    return refresh.isWellFormed ? refresh : null;
  }
}

/// Parses one upstream `.md5` sidecar body. The sidecar must name the
/// exact tarball file; a hash for some other file corroborates nothing.
String? parseMd5Sidecar(String body, {required String fileName}) {
  for (final line in body.split('\n')) {
    final match = RegExp(
      r'^([0-9a-fA-F]{32})[ \t]+\*?(\S+)\s*$',
    ).firstMatch(line.trim());
    if (match == null) continue;
    final named = match.group(2)!;
    if (named == fileName || named.endsWith('/$fileName')) {
      return match.group(1)!.toLowerCase();
    }
  }
  return null;
}

class Md5Corroboration {
  const Md5Corroboration({required this.agreeingHosts, required this.fetched});

  /// Distinct mirror hosts whose sidecar MD5 equals the archive MD5.
  final List<String> agreeingHosts;

  /// Host -> parsed sidecar MD5 (null when unreachable or unparseable).
  final Map<String, String?> fetched;

  /// Two independent mirrors must agree; one mirror (possibly the one
  /// that served the tarball) is not evidence of an upstream roll.
  bool get corroborated => agreeingHosts.length >= 2;
}

Future<Md5Corroboration> corroborateArchiveMd5({
  required List<Uri> sidecarUris,
  required String fileName,
  required String archiveMd5,
  required Future<String?> Function(Uri uri) fetch,
}) async {
  final fetched = <String, String?>{};
  final agreeing = <String>[];
  final seenHosts = <String>{};
  for (final uri in sidecarUris) {
    if (!seenHosts.add(uri.host)) continue;
    String? parsed;
    try {
      final body = await fetch(uri);
      if (body != null) parsed = parseMd5Sidecar(body, fileName: fileName);
    } catch (_) {
      parsed = null;
    }
    fetched[uri.host] = parsed;
    if (parsed != null && parsed == archiveMd5.toLowerCase()) {
      agreeing.add(uri.host);
    }
  }
  return Md5Corroboration(agreeingHosts: agreeing, fetched: fetched);
}

/// Persists pending/accepted checksum refreshes in one JSON file inside
/// the app-private environment directory. Every read validates strictly;
/// a corrupt file behaves as "nothing accepted, nothing pending", which
/// falls back to the catalog pin — never to accepting new bytes.
class RootfsChecksumStore {
  RootfsChecksumStore(this.file);

  final File file;

  Future<Map<String, Object?>> _read() async {
    try {
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) return decoded;
      if (decoded is Map) return decoded.cast<String, Object?>();
    } catch (_) {
      // Corrupt store: fall through to empty (catalog pin applies).
    }
    return {};
  }

  Future<void> _write(Map<String, Object?> data) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(file.path);
  }

  static String _key(String imageId, String arch) => '$imageId/$arch';

  /// The user-accepted SHA-256 pin for this image/arch, if any.
  Future<String?> acceptedSha256(String imageId, String arch) async {
    final data = await _read();
    final accepted = data['accepted'];
    if (accepted is! Map) return null;
    final entry = accepted[_key(imageId, arch)];
    if (entry is! Map) return null;
    final sha = entry['sha256'];
    if (sha is! String) return null;
    final normalized = sha.toLowerCase();
    return RootfsChecksumRefresh._sha256Pattern.hasMatch(normalized)
        ? normalized
        : null;
  }

  Future<RootfsChecksumRefresh?> pending() async {
    final data = await _read();
    return RootfsChecksumRefresh.fromJson(data['pending']);
  }

  Future<void> writePending(RootfsChecksumRefresh refresh) async {
    if (!refresh.isWellFormed) return;
    final data = await _read();
    data['pending'] = refresh.toJson();
    await _write(data);
  }

  Future<void> clearPending() async {
    final data = await _read();
    if (!data.containsKey('pending')) return;
    data.remove('pending');
    await _write(data);
  }

  /// Promotes the pending refresh to the accepted pin. Returns the
  /// accepted refresh, or null when there is no well-formed pending
  /// record (nothing to accept — the caller must not proceed).
  Future<RootfsChecksumRefresh?> acceptPending() async {
    final data = await _read();
    final refresh = RootfsChecksumRefresh.fromJson(data['pending']);
    if (refresh == null) return null;
    final accepted = <String, Object?>{};
    final existing = data['accepted'];
    if (existing is Map) {
      for (final entry in existing.entries) {
        if (entry.key is String) accepted[entry.key as String] = entry.value;
      }
    }
    accepted[_key(refresh.imageId, refresh.arch)] = {
      'sha256': refresh.actualSha256,
      'md5': refresh.md5,
      'mirrors': refresh.mirrors,
      'acceptedAt': DateTime.now().toUtc().toIso8601String(),
    };
    data['accepted'] = accepted;
    data.remove('pending');
    await _write(data);
    return refresh;
  }
}
