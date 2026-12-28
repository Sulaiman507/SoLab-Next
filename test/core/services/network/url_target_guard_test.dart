import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/network/url_target_guard.dart';

void main() {
  group('UrlTargetGuard.isPublicAddress', () {
    test('rejects loopback, private, link-local and reserved IPv4', () {
      for (final ip in <String>[
        '127.0.0.1',
        '10.0.0.1',
        '172.16.0.1',
        '172.31.255.255',
        '192.168.1.1',
        '169.254.169.254',
        '100.64.0.1',
        '192.0.0.1',
        '192.0.2.1',
        '198.18.0.1',
        '198.51.100.1',
        '203.0.113.1',
        '224.0.0.1',
        '240.0.0.1',
        '0.0.0.0',
      ]) {
        expect(
          UrlTargetGuard.isPublicAddress(InternetAddress(ip)),
          isFalse,
          reason: ip,
        );
      }
    });

    test('accepts public IPv4', () {
      for (final ip in <String>['8.8.8.8', '1.1.1.1', '93.184.216.34']) {
        expect(
          UrlTargetGuard.isPublicAddress(InternetAddress(ip)),
          isTrue,
          reason: ip,
        );
      }
    });

    test('rejects private and reserved IPv6', () {
      for (final ip in <String>[
        '::1',
        'fe80::1',
        'fc00::1',
        'fd00::1',
        '::',
      ]) {
        expect(
          UrlTargetGuard.isPublicAddress(InternetAddress(ip)),
          isFalse,
          reason: ip,
        );
      }
    });

    test('accepts public IPv6', () {
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('2001:4860:4860::8888'),
        ),
        isTrue,
      );
    });

    test('unwraps IPv4 embedded in IPv6 before judging', () {
      // ::ffff:127.0.0.1 must not pass as "IPv6" — it connects to 127.0.0.1.
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('::ffff:127.0.0.1'),
        ),
        isFalse,
      );
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('::ffff:8.8.8.8'),
        ),
        isTrue,
      );
      // 6to4 with a private embedded IPv4.
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('2002:7f00:1::'),
        ),
        isFalse,
      );
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('2002:0808:0808::'),
        ),
        isTrue,
      );
      // NAT64 with a private embedded IPv4.
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('64:ff9b::7f00:1'),
        ),
        isFalse,
      );
      expect(
        UrlTargetGuard.isPublicAddress(
          InternetAddress('64:ff9b::808:808'),
        ),
        isTrue,
      );
    });
  });

  group('UrlTargetGuard.assertPublicHttpTarget', () {
    Future<List<InternetAddress>> publicResolver(String host) async =>
        <InternetAddress>[InternetAddress('93.184.216.34')];

    test('rejects loopback and private literal IPs without DNS', () async {
      for (final url in <String>[
        'http://127.0.0.1:8080/x',
        'http://192.168.1.10/',
        'http://[::1]/',
        'http://[::ffff:127.0.0.1]/',
      ]) {
        await expectLater(
          UrlTargetGuard.assertPublicHttpTarget(Uri.parse(url)),
          throwsA(isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('blocked'),
          )),
          reason: url,
        );
      }
    });

    test('rejects blocked hostnames and suffixes', () async {
      for (final url in <String>[
        'http://localhost/x',
        'http://foo.local/x',
        'http://foo.internal/x',
        'http://metadata.google.internal/x',
      ]) {
        await expectLater(
          UrlTargetGuard.assertPublicHttpTarget(
            Uri.parse(url),
            hostResolver: publicResolver,
          ),
          throwsA(isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('blocked'),
          )),
          reason: url,
        );
      }
    });

    test('rejects a hostname that resolves to a private address', () async {
      await expectLater(
        UrlTargetGuard.assertPublicHttpTarget(
          Uri.parse('http://example.com/x'),
          hostResolver: (_) async =>
              <InternetAddress>[InternetAddress('10.0.0.1')],
        ),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('blocked'),
        )),
      );
    });

    test('rejects mixed public+private resolutions', () async {
      await expectLater(
        UrlTargetGuard.assertPublicHttpTarget(
          Uri.parse('http://example.com/x'),
          hostResolver: (_) async => <InternetAddress>[
            InternetAddress('93.184.216.34'),
            InternetAddress('192.168.0.5'),
          ],
        ),
        throwsStateError,
      );
    });

    test('accepts a hostname that resolves entirely to public addresses',
        () async {
      await UrlTargetGuard.assertPublicHttpTarget(
        Uri.parse('https://example.com/x'),
        hostResolver: publicResolver,
      );
    });

    test('rejects non-http(s) schemes', () async {
      await expectLater(
        UrlTargetGuard.assertPublicHttpTarget(
          Uri.parse('ftp://example.com/x'),
          hostResolver: publicResolver,
        ),
        throwsStateError,
      );
    });
  });

  group('UrlTargetGuard.redirectDowngradeReason (M-13)', () {
    test('rejects https -> http in every spelling', () {
      final from = Uri.parse('https://93.184.216.34/a');
      for (final location in <String>[
        'http://93.184.216.34/a',
        'http://8.8.8.8/a',
        'HTTP://93.184.216.34:8080/a',
      ]) {
        final reason = UrlTargetGuard.redirectDowngradeReason(
          from,
          from.resolve(location),
        );
        expect(reason, isNotNull, reason: location);
        expect(reason, contains('downgrade'), reason: location);
      }
      expect(
        UrlTargetGuard.redirectDowngradeReason(
          Uri.parse('HTTPS://93.184.216.34/a'),
          Uri.parse('http://93.184.216.34/a'),
        ),
        isNotNull,
      );
    });

    test('allows https->https, scheme-relative, relative, and upgrades', () {
      final https = Uri.parse('https://93.184.216.34/a');
      for (final location in <String>[
        'https://8.8.8.8/b',
        '//8.8.8.8/b',
        '/b',
        'b',
      ]) {
        expect(
          UrlTargetGuard.redirectDowngradeReason(https, https.resolve(location)),
          isNull,
          reason: location,
        );
      }
      final http = Uri.parse('http://93.184.216.34/a');
      expect(
        UrlTargetGuard.redirectDowngradeReason(
          http,
          http.resolve('https://93.184.216.34/a'),
        ),
        isNull,
      );
      // Initial http is the caller's explicit choice; target range is
      // still judged per hop by assertPublicHttpTarget.
      expect(
        UrlTargetGuard.redirectDowngradeReason(
          http,
          http.resolve('http://8.8.8.8/b'),
        ),
        isNull,
      );
    });
  });
}
