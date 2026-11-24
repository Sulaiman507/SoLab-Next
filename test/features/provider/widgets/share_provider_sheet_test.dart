import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/models/api_keys.dart';
import 'package:solab/core/models/provider_oauth.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/provider/widgets/share_provider_sheet.dart';

// 回归测试（M5）：分享编码默认仍携带密钥（旧行为不变），但无密钥分享必须
// 不含任何活凭证——base64 只是编码不是加密，密钥原文绝不能出现在分享串里。
void main() {
  Map<String, dynamic> decode(String code) {
    expect(code.startsWith('ai-provider:v1:'), isTrue);
    return jsonDecode(
          utf8.decode(
            base64Decode(code.substring('ai-provider:v1:'.length)),
          ),
        )
        as Map<String, dynamic>;
  }

  ProviderConfig apiKeyConfig() => ProviderConfig(
    id: 'my-openai',
    enabled: true,
    name: 'My OpenAI',
    apiKey: 'sk-live-123',
    baseUrl: 'https://api.example.com/v1',
    providerType: ProviderKind.openai,
  );

  ProviderConfig oauthConfig() => ProviderConfig(
    id: 'account',
    enabled: true,
    name: 'Kimi',
    apiKey: 'sk-oauth-api-key',
    baseUrl: OAuthProvider.kimi.baseUrl,
    providerType: ProviderKind.openai,
    oauthProvider: OAuthProvider.kimi,
    oauthCredentials: ProviderOAuthCredentials(
      accessToken: 'access-token-secret',
      refreshToken: 'refresh-token-secret',
      expiresAt: DateTime.utc(2030, 1, 1),
      sessionId: 'session-secret',
      accountId: 'workspace',
      deviceId: 'device',
    ),
    serviceAccountJson: '{"secret":"service-account-secret"}',
    proxyPassword: 'proxy-password-secret',
    apiKeys: const [
      ApiKeyConfig(
        id: 'k1',
        key: 'multi-key-secret',
        createdAt: 1,
        updatedAt: 1,
      ),
    ],
  );

  group('encodeProviderConfig with-key path', () {
    test('default encoding is unchanged and carries the apiKey', () {
      final cfg = apiKeyConfig();
      final code = encodeProviderConfig(cfg);
      expect(code, encodeProviderConfig(cfg, includeApiKey: true));
      expect(decode(code), {
        'type': 'openai',
        'name': 'My OpenAI',
        'apiKey': 'sk-live-123',
        'baseUrl': 'https://api.example.com/v1',
      });
    });

    test('google shares omit baseUrl but keep the apiKey', () {
      final cfg = ProviderConfig(
        id: 'my-google',
        enabled: true,
        name: 'My Google',
        apiKey: 'google-live-key',
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        providerType: ProviderKind.google,
      );
      expect(decode(encodeProviderConfig(cfg)), {
        'type': 'google',
        'name': 'My Google',
        'apiKey': 'google-live-key',
      });
    });

    test('OAuth shares keep credentials by default', () {
      final decoded = decode(encodeProviderConfig(oauthConfig()));
      expect(decoded['type'], 'oauth');
      final config = decoded['config'] as Map<String, dynamic>;
      expect(
        (config['oauthCredentials'] as Map)['refreshToken'],
        'refresh-token-secret',
      );
      expect(config['apiKey'], 'sk-oauth-api-key');
    });
  });

  group('encodeProviderConfig keyless path', () {
    test('keyless share omits apiKey and leaks no key material', () {
      final cfg = apiKeyConfig();
      final code = encodeProviderConfig(cfg, includeApiKey: false);
      expect(code, isNot(encodeProviderConfig(cfg)));
      final decoded = decode(code);
      expect(decoded.containsKey('apiKey'), isFalse);
      expect(decoded, {
        'type': 'openai',
        'name': 'My OpenAI',
        'baseUrl': 'https://api.example.com/v1',
      });
      // 分享串整体（不只是解码后的 JSON）也不得出现密钥原文。
      expect(code.contains('sk-live-123'), isFalse);
    });

    test('keyless google share keeps name and type only', () {
      final cfg = ProviderConfig(
        id: 'my-google',
        enabled: true,
        name: 'My Google',
        apiKey: 'google-live-key',
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        providerType: ProviderKind.google,
      );
      final code = encodeProviderConfig(cfg, includeApiKey: false);
      expect(decode(code), {'type': 'google', 'name': 'My Google'});
      expect(code.contains('google-live-key'), isFalse);
    });

    test('keyless OAuth share strips all credentials', () {
      final code = encodeProviderConfig(oauthConfig(), includeApiKey: false);
      final decoded = decode(code);
      expect(decoded['type'], 'oauth');
      final config = decoded['config'] as Map<String, dynamic>;
      expect(config['oauthCredentials'], isNull);
      expect(config['apiKey'], isEmpty);
      expect(config['serviceAccountJson'], isEmpty);
      expect(config['proxyPassword'], isEmpty);
      expect(config['apiKeys'], isNull);
      // 分享串整体不得出现任何一项凭证原文。
      for (final secret in [
        'sk-oauth-api-key',
        'access-token-secret',
        'refresh-token-secret',
        'session-secret',
        'service-account-secret',
        'proxy-password-secret',
        'multi-key-secret',
      ]) {
        expect(code.contains(secret), isFalse, reason: secret);
      }
      // 非凭证字段仍在，接收方能认出这是什么配置。
      expect(config['oauthProvider'], 'kimi');
      expect(config['name'], 'Kimi');
    });
  });
}
