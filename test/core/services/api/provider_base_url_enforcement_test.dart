import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/api/embedding/embedding_api_service.dart';
import 'package:solab/core/services/api/kimi_formula_search.dart';
import 'package:solab/core/services/api/providers/claude_official.dart';
import 'package:solab/core/services/api/providers/google_common.dart';
import 'package:solab/core/services/api/providers/google_vertex.dart';
import 'package:solab/core/services/api/providers/openai_images.dart';
import 'package:solab/core/services/api/providers/zhipu_layout_parsing.dart';
import 'package:solab/core/services/provider_balance_service.dart';

/// 审计 C-6：每个发请求的地方都必须先过 resolveProviderBaseUrl——已落盘的
/// http baseUrl 绝不能带着 Bearer 明文发出去。每个测试都用一个会记数的
/// MockClient，断言两点：抛 StateError（拒绝），且零请求发出。
const _httpBase = 'http://192.168.1.1:8080/v1';

ProviderConfig _cfg(
  String baseUrl,
  ProviderKind kind, {
  String id = 'C6Test',
  bool balanceEnabled = false,
}) {
  return ProviderConfig(
    id: id,
    enabled: true,
    name: id,
    apiKey: 'sk-test-c6',
    baseUrl: baseUrl,
    providerType: kind,
    balanceEnabled: balanceEnabled ? true : null,
    balanceApiPath: '/credits',
    balanceResultPath: 'data.total_credits',
    models: const ['embed-model'],
    modelOverrides: const {
      'embed-model': {'type': 'embedding'},
    },
  );
}

void main() {
  group('C-6: insecure provider base URL is refused before any request', () {
    test('Claude chat refuses http baseUrl (stream and non-stream)', () async {
      for (final stream in [true, false]) {
        var requests = 0;
        final client = MockClient((_) async {
          requests++;
          return http.Response('{}', 200);
        });
        addTearDown(client.close);
        await expectLater(
          sendClaudeStream(
            client,
            _cfg(_httpBase, ProviderKind.claude),
            'claude-sonnet-4-5',
            const [
              {'role': 'user', 'content': 'hi'},
            ],
            stream: stream,
          ).toList(),
          throwsStateError,
          reason: 'stream=$stream',
        );
        expect(requests, 0, reason: 'stream=$stream');
      }
    });

    test('Google chat refuses http baseUrl (stream and non-stream)', () async {
      for (final stream in [true, false]) {
        var requests = 0;
        final client = MockClient((_) async {
          requests++;
          return http.Response('{}', 200);
        });
        addTearDown(client.close);
        await expectLater(
          sendGoogleStream(
            client,
            _cfg(_httpBase, ProviderKind.google),
            'gemini-2.5-flash',
            const [
              {'role': 'user', 'content': 'hi'},
            ],
            stream: stream,
          ).toList(),
          throwsStateError,
          reason: 'stream=$stream',
        );
        expect(requests, 0, reason: 'stream=$stream');
      }
    });

    test('OpenAI Images refuses http baseUrl', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      addTearDown(client.close);
      await expectLater(
        sendOpenAIImagesStream(
          client,
          _cfg(_httpBase, ProviderKind.openai),
          'gpt-image-2',
          const [
            {'role': 'user', 'content': 'draw a cat'},
          ],
        ).toList(),
        throwsStateError,
      );
      expect(requests, 0);
    });

    test('Zhipu layout parsing refuses http baseUrl', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      addTearDown(client.close);
      await expectLater(
        sendZhipuLayoutParsingStream(
          client,
          _cfg(_httpBase, ProviderKind.openai),
          'glm-ocr',
          const [
            {
              'role': 'user',
              'content': 'data:image/png;base64,iVBORw0KGgo=',
            },
          ],
        ).toList(),
        throwsStateError,
      );
      expect(requests, 0);
    });

    test('Kimi Formula refuses http baseUrl', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      addTearDown(client.close);
      await expectLater(
        KimiFormulaSearch.fetchTools(
          client: client,
          config: _cfg(_httpBase, ProviderKind.openai),
        ),
        throwsStateError,
      );
      expect(requests, 0);
    });

    test('balance query refuses http baseUrl', () async {
      await expectLater(
        ProviderBalanceService.fetchBalance(
          _cfg(_httpBase, ProviderKind.openai, balanceEnabled: true),
        ),
        throwsStateError,
      );
    });

    test('embedding refuses http baseUrl', () async {
      await expectLater(
        EmbeddingApiService.embed(
          config: _cfg(_httpBase, ProviderKind.openai),
          modelId: 'embed-model',
          inputs: const ['hi'],
        ),
        throwsStateError,
      );
    });

    test('Vertex custom origin refuses http, accepts https', () {
      expect(
        () => vertexOrigin(
          _cfg(_httpBase, ProviderKind.google),
          'us-central1',
        ),
        throwsStateError,
      );
      expect(
        vertexOrigin(
          _cfg('https://gateway.example.com/v1/', ProviderKind.google),
          'us-central1',
        ),
        'https://gateway.example.com/v1',
      );
    });
  });
}
