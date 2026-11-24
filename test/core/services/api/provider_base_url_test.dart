import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/api/provider_base_url.dart';

void main() {
  group('isSafeProviderBaseUrl', () {
    test('accepts https base URLs', () {
      expect(isSafeProviderBaseUrl('https://api.openai.com/v1'), isTrue);
      expect(isSafeProviderBaseUrl('https://example.com:8443/v1/'), isTrue);
      expect(isSafeProviderBaseUrl('HTTPS://API.EXAMPLE.COM/v1'), isTrue);
    });

    test('rejects plain http on non-loopback hosts', () {
      expect(isSafeProviderBaseUrl('http://example.com/v1'), isFalse);
      expect(isSafeProviderBaseUrl('http://192.168.1.2:8080/v1'), isFalse);
      expect(isSafeProviderBaseUrl('http://10.0.0.5/v1'), isFalse);
      // 看似本地、实则不是回环：子域名不算 localhost。
      expect(isSafeProviderBaseUrl('http://localhost.evil.com/v1'), isFalse);
      expect(isSafeProviderBaseUrl('http://127.0.0.1.evil.com/v1'), isFalse);
    });

    test('allows http on loopback hosts (local gateways)', () {
      expect(isSafeProviderBaseUrl('http://localhost:8080/v1'), isTrue);
      expect(isSafeProviderBaseUrl('http://localhost/v1'), isTrue);
      expect(isSafeProviderBaseUrl('http://LOCALHOST:8080/v1'), isTrue);
      expect(isSafeProviderBaseUrl('http://127.0.0.1:8080/v1'), isTrue);
      expect(isSafeProviderBaseUrl('http://127.0.0.1/v1'), isTrue);
    });

    test('rejects malformed or non-http(s) URLs', () {
      expect(isSafeProviderBaseUrl(''), isFalse);
      expect(isSafeProviderBaseUrl('   '), isFalse);
      expect(isSafeProviderBaseUrl('api.openai.com/v1'), isFalse);
      expect(isSafeProviderBaseUrl('/v1'), isFalse);
      expect(isSafeProviderBaseUrl('ftp://example.com/v1'), isFalse);
      expect(isSafeProviderBaseUrl('https://'), isFalse);
      expect(isSafeProviderBaseUrl('http://'), isFalse);
    });
  });

  group('sanitizeProviderBaseUrl', () {
    test('keeps valid https URLs unchanged', () {
      expect(
        sanitizeProviderBaseUrl('https://api.openai.com/v1'),
        'https://api.openai.com/v1',
      );
      expect(
        sanitizeProviderBaseUrl('https://api.openai.com/v1/'),
        'https://api.openai.com/v1/',
      );
    });

    test('keeps loopback http URLs unchanged', () {
      expect(
        sanitizeProviderBaseUrl('http://127.0.0.1:8080/v1'),
        'http://127.0.0.1:8080/v1',
      );
    });

    test('strips userinfo before use', () {
      expect(
        sanitizeProviderBaseUrl('https://user:secret@api.example.com/v1'),
        'https://api.example.com/v1',
      );
      expect(
        sanitizeProviderBaseUrl('http://user@127.0.0.1:8080/v1'),
        'http://127.0.0.1:8080/v1',
      );
    });

    test('returns null for unsafe URLs, even with userinfo tricks', () {
      // userinfo 里的 127.0.0.1 不是 host：真正 host 是 evil.com。
      expect(
        sanitizeProviderBaseUrl('http://127.0.0.1@evil.com/v1'),
        isNull,
      );
      expect(sanitizeProviderBaseUrl('http://example.com/v1'), isNull);
      expect(sanitizeProviderBaseUrl(''), isNull);
    });
  });

  group('resolveProviderBaseUrl', () {
    test('returns the sanitized URL when safe', () {
      expect(
        resolveProviderBaseUrl('https://user:secret@api.example.com/v1'),
        'https://api.example.com/v1',
      );
      expect(
        resolveProviderBaseUrl('http://localhost:8080/v1'),
        'http://localhost:8080/v1',
      );
    });

    test('throws StateError instead of returning an unsafe URL', () {
      expect(
        () => resolveProviderBaseUrl('http://example.com/v1'),
        throwsStateError,
      );
      expect(() => resolveProviderBaseUrl(''), throwsStateError);
    });
  });
}
