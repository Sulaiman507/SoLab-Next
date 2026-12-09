import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/api/chat_api_service.dart';
import 'package:solab/core/services/api/providers/openai/openai_request_shaping.dart';
import 'package:solab/core/services/api/reasoning/reasoning_dialects.dart';
import 'package:solab/core/services/model_spec/model_spec_resolver.dart';
import 'support/legacy_reasoning.dart';

ProviderConfig _openAIConfig(String baseUrl) {
  return ProviderConfig(
    id: 'EncodingCompatTest',
    enabled: true,
    name: 'EncodingCompatTest',
    apiKey: 'test-key',
    baseUrl: baseUrl,
    providerType: ProviderKind.openai,
  );
}

ProviderConfig _googleConfig(String baseUrl) {
  return ProviderConfig(
    id: 'GoogleEncodingCompatTest',
    enabled: true,
    name: 'GoogleEncodingCompatTest',
    apiKey: 'test-key',
    baseUrl: baseUrl,
    providerType: ProviderKind.google,
  );
}

ProviderConfig _openAIReasoningConfig({
  required String id,
  required String baseUrl,
  required String modelId,
}) {
  return ProviderConfig(
    id: id,
    enabled: true,
    name: id,
    apiKey: 'test-key',
    baseUrl: baseUrl,
    providerType: ProviderKind.openai,
    models: [modelId],
    modelOverrides: {
      modelId: {
        'type': 'chat',
        'input': ['text'],
        'output': ['text'],
        'abilities': ['reasoning'],
      },
    },
  );
}

class _ProxyHttpOverrides extends HttpOverrides {
  _ProxyHttpOverrides(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (_) => 'PROXY 127.0.0.1:$port';
    return client;
  }
}

Future<Map<String, dynamic>> _captureGenerateTextBody({
  required String providerId,
  required String modelId,
  required int thinkingBudget,
  String? configBaseUrl,
}) async {
  late Map<String, dynamic> requestBody;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() async {
    await server.close(force: true);
  });

  server.listen((request) async {
    requestBody = (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
        .cast<String, dynamic>();

    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({
        'choices': [
          {
            'message': {'content': '标题'},
          },
        ],
      }),
    );
    await request.response.close();
  });

  final localBaseUrl = 'http://${server.address.address}:${server.port}/v1';
  final effectiveBaseUrl = configBaseUrl ?? localBaseUrl;
  Future<String> generate() {
    return ChatApiService.generateText(
      config: _openAIReasoningConfig(
        id: providerId,
        baseUrl: effectiveBaseUrl,
        modelId: modelId,
      ),
      modelId: modelId,
      prompt: 'summarize',
      reasoning: legacyBudget(thinkingBudget),
    );
  }

  final title = configBaseUrl == null
      ? await generate()
      : await HttpOverrides.runZoned(
          generate,
          createHttpClient: (context) {
            return _ProxyHttpOverrides(server.port).createHttpClient(context);
          },
        );

  expect(title, '标题');
  return requestBody;
}

/// The M3 base-URL guard (provider_base_url.dart) refuses http on
/// non-loopback hosts, so a request-level capture can no longer carry a fake
/// vendor host like http://dashscope.aliyuncs.com. The vendor reasoning-knob
/// mapping is decided by the resolved spec + applyOpenAIResolvedRequest, so
/// assert it at that layer with an https config (offline, no network).
Map<String, dynamic> _dashScopeReasoningBody(String modelId, int budget) {
  final config = _openAIReasoningConfig(
    id: 'DashScopeCompatTest',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    modelId: modelId,
  );
  final spec = ModelSpecResolver.instance.resolve(config, modelId).spec;
  final body = <String, dynamic>{};
  applyOpenAIResolvedRequest(
    body,
    spec: spec,
    reasoning: legacyBudget(budget),
    transport: ReasoningTransport.chatCompletions,
  );
  return body;
}

void main() {
  group('ChatApiService.generateText encoding compatibility', () {
    test(
      'decodes OpenAI compatible JSON as UTF-8 when content type lacks charset',
      () async {
        late Map<String, dynamic> requestBody;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async {
          await server.close(force: true);
        });

        server.listen((request) async {
          requestBody =
              (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
                  .cast<String, dynamic>();

          request.response.statusCode = HttpStatus.ok;
          request.response.headers.set(
            HttpHeaders.contentTypeHeader,
            'text/plain',
          );
          request.response.add(
            utf8.encode('{"choices":[{"message":{"content":"问候交流"}}]}'),
          );
          await request.response.close();
        });

        final baseUrl = 'http://${server.address.address}:${server.port}/v1';
        final title = await ChatApiService.generateText(
          config: _openAIConfig(baseUrl),
          modelId: 'title-model',
          prompt: 'summarize',
        );

        expect(title, '问候交流');
        expect(requestBody['stream'], isFalse);
        expect(requestBody.containsKey('temperature'), isFalse);
      },
    );

    test('requests non-streaming JSON from the Responses API', () async {
      late Map<String, dynamic> requestBody;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
      });

      server.listen((request) async {
        requestBody =
            (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
                .cast<String, dynamic>();
        request.response.statusCode = HttpStatus.ok;
        if (requestBody['stream'] == false) {
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'id': 'resp-title',
              'object': 'response',
              'status': 'completed',
              'output_text': '标题',
              'output': const [],
            }),
          );
        } else {
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          request.response.write(
            'event:response.created\n'
            'data: {"type":"response.created"}\n\n',
          );
        }
        await request.response.close();
      });

      final baseUrl = 'http://${server.address.address}:${server.port}/v1';
      final title = await ChatApiService.generateText(
        config: _openAIConfig(baseUrl).copyWith(useResponseApi: true),
        modelId: 'deepseek-v4-flash',
        prompt: 'summarize',
      );

      expect(title, '标题');
      expect(requestBody['stream'], isFalse);
    });

    test('omits temperature from Google utility requests', () async {
      late Map<String, dynamic> requestBody;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
      });

      server.listen((request) async {
        requestBody =
            (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
                .cast<String, dynamic>();
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '标题'},
                  ],
                },
              },
            ],
          }),
        );
        await request.response.close();
      });

      final baseUrl = 'http://${server.address.address}:${server.port}/v1beta';
      final title = await ChatApiService.generateText(
        config: _googleConfig(baseUrl),
        modelId: 'gemini-test',
        prompt: 'summarize',
      );

      expect(title, '标题');
      expect(requestBody.containsKey('temperature'), isFalse);
      final generationConfig = requestBody['generationConfig'];
      if (generationConfig != null) {
        expect(generationConfig, isA<Map>());
        expect((generationConfig as Map).containsKey('temperature'), isFalse);
      }
    });

    test(
      'omits fixed Kimi K2.7 Code params from OpenAI compatible JSON',
      () async {
        late Map<String, dynamic> requestBody;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async {
          await server.close(force: true);
        });

        server.listen((request) async {
          requestBody =
              (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
                  .cast<String, dynamic>();

          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '标题'},
                },
              ],
            }),
          );
          await request.response.close();
        });

        final baseUrl = 'http://${server.address.address}:${server.port}/v1';
        final title = await ChatApiService.generateText(
          config: _openAIConfig(baseUrl),
          modelId: 'kimi-k2.7-code',
          prompt: 'summarize',
          reasoning: legacyBudget(0),
        );

        expect(title, '标题');
        expect(requestBody['model'], 'kimi-k2.7-code');
        expect(requestBody['thinking'], {'type': 'enabled'});
        expect(requestBody.containsKey('reasoning_effort'), isFalse);
        expect(requestBody.containsKey('temperature'), isFalse);
        expect(requestBody.containsKey('top_p'), isFalse);
        expect(requestBody.containsKey('n'), isFalse);
        expect(requestBody.containsKey('presence_penalty'), isFalse);
        expect(requestBody.containsKey('frequency_penalty'), isFalse);
      },
    );

    test('maps Kimi K3 effort and omits fixed request parameters', () async {
      final maxBody = await _captureGenerateTextBody(
        providerId: 'MoonshotCompatTest',
        modelId: 'kimi-k3',
        thinkingBudget: 128000,
      );
      final minimumBody = await _captureGenerateTextBody(
        providerId: 'MoonshotCompatTest',
        modelId: 'kimi-k3',
        thinkingBudget: 0,
      );

      expect(maxBody['reasoning_effort'], 'max');
      expect(minimumBody['reasoning_effort'], 'low');
      for (final body in [maxBody, minimumBody]) {
        expect(body.containsKey('thinking'), isFalse);
        expect(body.containsKey('temperature'), isFalse);
        expect(body.containsKey('top_p'), isFalse);
        expect(body.containsKey('n'), isFalse);
        expect(body.containsKey('presence_penalty'), isFalse);
        expect(body.containsKey('frequency_penalty'), isFalse);
      }
    });

    test(
      'maps DeepSeek reasoning knobs for non-streaming text generation',
      () async {
        final enabledBody = await _captureGenerateTextBody(
          providerId: 'DeepSeekCompatTest',
          modelId: 'deepseek-v4-pro',
          thinkingBudget: 64000,
        );
        final disabledBody = await _captureGenerateTextBody(
          providerId: 'DeepSeekCompatTest',
          modelId: 'deepseek-v4-pro',
          thinkingBudget: 0,
        );

        expect(enabledBody['thinking'], {'type': 'enabled'});
        expect(enabledBody['reasoning_effort'], 'high');
        expect(disabledBody['thinking'], {'type': 'disabled'});
        expect(disabledBody.containsKey('reasoning_effort'), isFalse);
      },
    );

    test(
      'maps Poolside Laguna thinking knobs for non-streaming text generation',
      () async {
        final enabledBody = await _captureGenerateTextBody(
          providerId: 'PoolsideCompatTest',
          modelId: 'poolside/laguna-s-2.1',
          thinkingBudget: 128000,
        );
        final disabledBody = await _captureGenerateTextBody(
          providerId: 'PoolsideCompatTest',
          modelId: 'poolside/laguna-xs-2.1',
          thinkingBudget: 0,
        );

        expect(enabledBody['chat_template_kwargs'], {'enable_thinking': true});
        expect(enabledBody.containsKey('reasoning_effort'), isFalse);
        expect(disabledBody['chat_template_kwargs'], {
          'enable_thinking': false,
        });
        expect(disabledBody.containsKey('reasoning_effort'), isFalse);
      },
    );

    test(
      'maps DashScope reasoning knobs for non-streaming text generation',
      () async {
        final enabledBody = _dashScopeReasoningBody('qwen3-plus', 2048);
        final disabledBody = _dashScopeReasoningBody('qwen3-plus', 0);

        expect(enabledBody['enable_thinking'], isTrue);
        expect(enabledBody['thinking_budget'], 2048);
        expect(enabledBody.containsKey('reasoning_effort'), isFalse);
        expect(disabledBody['enable_thinking'], isFalse);
        expect(disabledBody.containsKey('thinking_budget'), isFalse);
        expect(disabledBody.containsKey('reasoning_effort'), isFalse);
      },
    );

    test(
      'DashScope thinking-only models stay enabled even when budget is off',
      () async {
        final enabledBody =
            _dashScopeReasoningBody('qwen3.7-max-preview', 2048);
        final disabledBody =
            _dashScopeReasoningBody('qwen3-235b-a22b-thinking-2507', 0);

        expect(enabledBody.containsKey('enable_thinking'), isFalse);
        expect(enabledBody['thinking_budget'], 2048);
        expect(disabledBody.containsKey('enable_thinking'), isFalse);
        expect(disabledBody['thinking_budget'], isA<int>());
      },
    );

    test(
      'maps SiliconFlow reasoning knobs for non-streaming text generation',
      () async {
        final enabledBody = await _captureGenerateTextBody(
          providerId: 'SiliconFlow',
          modelId: 'Qwen/Qwen3-8B',
          thinkingBudget: 1024,
        );
        final disabledBody = await _captureGenerateTextBody(
          providerId: 'SiliconFlow',
          modelId: 'Qwen/Qwen3-8B',
          thinkingBudget: 0,
        );

        expect(enabledBody['thinking_budget'], 1024);
        expect(enabledBody.containsKey('enable_thinking'), isFalse);
        expect(enabledBody.containsKey('reasoning_effort'), isFalse);
        expect(disabledBody['enable_thinking'], isFalse);
        expect(disabledBody.containsKey('thinking_budget'), isFalse);
        expect(disabledBody.containsKey('reasoning_effort'), isFalse);
      },
    );
  });
}
