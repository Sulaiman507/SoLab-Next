import 'dart:io';

/// Machine-readable SSRF refusal codes (Stage 7, U-2). The UI translates
/// the code via l10n; [UrlTargetGuardException.message] stays English for
/// the model and logs. Never put localized prose in the guard itself:
/// it is also called from contexts with no l10n (MCP fetch, tool path).
enum UrlTargetGuardErrorCode {
  unsupportedScheme,
  missingHost,
  blockedHost,
  unresolvableHost,
  nonPublicAddress,
  redirectDowngrade,
  tooManyRedirects,
}

/// Coded SSRF refusal. Extends [StateError] so existing callers/tests
/// that catch StateError keep working.
class UrlTargetGuardException extends StateError {
  UrlTargetGuardException(this.code, super.message, {this.host, this.count});

  final UrlTargetGuardErrorCode code;

  /// Host or address involved, when the code has one.
  final String? host;

  /// Redirect limit, for [UrlTargetGuardErrorCode.tooManyRedirects].
  final int? count;
}

/// SSRF guard for outbound HTTP targets (Dart side).
///
/// Single source of truth for the Dart-side rules, mirroring the Kotlin
/// `UrlTargetGuard`: only http/https, blocked hostnames/suffixes, and every
/// resolved address must be public — including IPv4 embedded in IPv6
/// (mapped / 6to4 / NAT64) and IPv4-compatible forms. Redirects must
/// re-validate each hop through [assertPublicHttpTarget] and must not
/// downgrade https to http ([redirectDowngradeReason]).
///
/// M-12 residual risk (DNS rebinding TOCTOU, NOT closed): this guard
/// resolves the host and checks every address, then the HTTP client
/// resolves the same name again when connecting. An attacker-controlled
/// name with TTL=0 can answer public for the check and private for the
/// connection, and the request still reaches the internal service. IP
/// pinning (connect to the validated address with manual SNI and
/// hostname verification) is the only full fix; it bypasses system
/// proxies and connection handling and is too easy to break HTTPS with
/// untested, so the risk is documented instead of papered over. A
/// post-connect re-check would not close the window either: the request
/// has already been sent. IP-literal URLs have no such window.
class UrlTargetGuard {
  UrlTargetGuard._();

  static const Set<String> blockedHosts = <String>{
    'localhost',
    'localhost.localdomain',
    'ip6-localhost',
    'ip6-loopback',
    'metadata',
    'metadata.google.internal',
    'instance-data',
  };

  static const List<String> blockedSuffixes = <String>[
    '.localhost',
    '.local',
    '.internal',
    '.home.arpa',
  ];

  /// Throws [StateError] unless [uri] is an http/https URL whose host
  /// resolves entirely to public addresses.
  ///
  /// [hostResolver] is injectable for tests (the workflow engine passes its
  /// own); otherwise the system resolver is used. Literal IP hosts are
  /// checked directly and never go through the resolver.
  static Future<void> assertPublicHttpTarget(
    Uri uri, {
    Future<List<InternetAddress>> Function(String host)? hostResolver,
  }) async {
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw UrlTargetGuardException(
        UrlTargetGuardErrorCode.unsupportedScheme,
        'Only http/https URLs are allowed: $uri',
      );
    }
    var host = uri.host.trim().toLowerCase();
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    if (host.isEmpty) {
      throw UrlTargetGuardException(
        UrlTargetGuardErrorCode.missingHost,
        'URL has no host name',
      );
    }
    if (blockedHosts.contains(host) ||
        blockedSuffixes.any((suffix) => host.endsWith(suffix))) {
      throw UrlTargetGuardException(
        UrlTargetGuardErrorCode.blockedHost,
        'Access to local/internal host is blocked: $host',
        host: host,
      );
    }
    final literal = InternetAddress.tryParse(host);
    final List<InternetAddress> addresses;
    if (literal != null) {
      addresses = <InternetAddress>[literal];
    } else {
      try {
        addresses = await (hostResolver ?? InternetAddress.lookup)(host);
      } on SocketException {
        throw UrlTargetGuardException(
          UrlTargetGuardErrorCode.unresolvableHost,
          'Could not resolve host: $host',
          host: host,
        );
      }
    }
    if (addresses.isEmpty) {
      throw UrlTargetGuardException(
        UrlTargetGuardErrorCode.unresolvableHost,
        'Could not resolve host: $host',
        host: host,
      );
    }
    for (final address in addresses) {
      if (!isPublicAddress(address)) {
        throw UrlTargetGuardException(
          UrlTargetGuardErrorCode.nonPublicAddress,
          'Access to a non-public address is blocked: ${address.address} '
          '(loopback/private/reserved range)',
          host: address.address,
        );
      }
    }
  }

  /// M-13: reason to refuse following a redirect from [from] to [to], or
  /// null to allow it. Only https -> http is refused: after that hop the
  /// transport encryption and server identity check are gone, and any
  /// headers/body the caller attached would travel in cleartext. An
  /// initial http URL is the caller's explicit choice and is not judged
  /// here. Callers must check this before resolving [to] so a downgrade
  /// target is not even DNS-queried.
  static String? redirectDowngradeReason(Uri from, Uri to) =>
      redirectDowngradeError(from, to)?.message;

  /// Coded form of [redirectDowngradeReason] for display translation.
  static UrlTargetGuardException? redirectDowngradeError(Uri from, Uri to) {
    // Uri.parse normalizes the scheme to lowercase, so HTTPS cannot slip by.
    if (from.scheme == 'https' && to.scheme == 'http') {
      return UrlTargetGuardException(
        UrlTargetGuardErrorCode.redirectDowngrade,
        'Redirect downgrade from https to http is blocked: $from -> $to',
        host: to.host,
      );
    }
    return null;
  }

  /// Coded too-many-redirects refusal shared by workflow/fetch callers.
  static UrlTargetGuardException tooManyRedirects(int limit) =>
      UrlTargetGuardException(
        UrlTargetGuardErrorCode.tooManyRedirects,
        'HTTP redirects exceeded the limit of $limit',
        count: limit,
      );

  /// Public-reachability check (same rules as Kotlin UrlTargetGuard):
  /// excludes loopback, private, link-local, multicast and reserved ranges,
  /// plus IPv4 embedded in IPv6 (mapped / 6to4 / NAT64).
  static bool isPublicAddress(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    final bytes = address.rawAddress;
    if (bytes.length == 4) return isPublicIpv4(bytes);
    if (bytes.length != 16) return false;
    if (bytes.every((b) => b == 0)) return false; // ::
    if ((bytes[0] & 0xfe) == 0xfc) return false; // fc00::/7
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) {
      return false; // fe80::/10
    }
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0xc0) {
      return false; // fec0::/10
    }
    final zerosPrefix = bytes.sublist(0, 10).every((b) => b == 0);
    if (zerosPrefix && bytes[10] == 0xff && bytes[11] == 0xff) {
      return isPublicIpv4(bytes.sublist(12, 16)); // ::ffff:a.b.c.d
    }
    if (zerosPrefix && bytes[10] == 0 && bytes[11] == 0) {
      return false; // ::a.b.c.d（IPv4 兼容，已弃用）
    }
    if (bytes[0] == 0x20 && bytes[1] == 0x02) {
      return isPublicIpv4(bytes.sublist(2, 6)); // 2002::/16 6to4
    }
    if (bytes[0] == 0x00 &&
        bytes[1] == 0x64 &&
        bytes[2] == 0xff &&
        bytes[3] == 0x9b &&
        bytes.sublist(4, 12).every((b) => b == 0)) {
      return isPublicIpv4(bytes.sublist(12, 16)); // 64:ff9b::/96 NAT64
    }
    // F14: local-use NAT64 64:ff9b:1::/48 embeds the IPv4 in the last
    // 32 bits, same as the well-known prefix above.
    if (bytes[0] == 0x00 &&
        bytes[1] == 0x64 &&
        bytes[2] == 0xff &&
        bytes[3] == 0x9b &&
        bytes[4] == 0x00 &&
        bytes[5] == 0x01) {
      return isPublicIpv4(bytes.sublist(12, 16));
    }
    // F14: Teredo 2001::/32 embeds the client IPv4 XOR-obfuscated in the
    // last 32 bits. Unwrap and judge the embedded address; a Teredo
    // address whose embedded client is private/loopback is not public.
    if (bytes[0] == 0x20 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00) {
      return isPublicIpv4([
        bytes[12] ^ 0xff,
        bytes[13] ^ 0xff,
        bytes[14] ^ 0xff,
        bytes[15] ^ 0xff,
      ]);
    }
    return true;
  }

  static bool isPublicIpv4(List<int> b) {
    final a = b[0], c = b[1], d = b[2];
    if (a == 0 || a == 10 || a == 127) return false;
    if (a == 100 && c >= 64 && c <= 127) return false; // CGNAT
    if (a == 169 && c == 254) return false;
    if (a == 172 && c >= 16 && c <= 31) return false;
    if (a == 192 && c == 168) return false;
    if (a == 192 && c == 0 && (d == 0 || d == 2)) return false;
    if (a == 192 && c == 88 && d == 99) return false;
    if (a == 198 && (c == 18 || c == 19)) return false;
    if (a == 198 && c == 51 && d == 100) return false;
    if (a == 203 && c == 0 && d == 113) return false;
    if (a >= 224) return false; // 组播 + 保留
    return true;
  }
}
