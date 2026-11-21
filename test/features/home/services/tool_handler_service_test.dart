import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/features/home/services/tool_handler_service.dart';

/// ToolHandlerService 静态 schema 清洗的回归测试。
///
/// 该文件补回 CI（.github/workflows/ci.yml）引用的缺失测试文件。
/// 只覆盖纯函数 [ToolHandlerService.sanitizeToolParametersForProvider]，
/// 不依赖 BuildContext / Provider 树。
void main() {
  group('sanitizeToolParametersForProvider', () {
    test('const 字符串转 enum 并补 type', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{'const': 'fast'},
        ProviderKind.openai,
      );
      expect(result, <String, dynamic>{
        'type': 'string',
        'enum': <String>['fast'],
      });
    });

    test('const 布尔值转 enum 并补 boolean', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{'const': true},
        ProviderKind.openai,
      );
      expect(result, <String, dynamic>{
        'type': 'boolean',
        'enum': <bool>[true],
      });
    });

    test('const 整数转 enum 并补 integer', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{'const': 42},
        ProviderKind.openai,
      );
      expect(result, <String, dynamic>{
        'type': 'integer',
        'enum': <int>[42],
      });
    });

    test('移除 \$schema 并保留其余字段', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{
          r'$schema': 'http://json-schema.org/draft-07/schema#',
          'type': 'object',
          'description': 'x',
        },
        ProviderKind.openai,
      );
      expect(result.containsKey(r'$schema'), isFalse);
      expect(result['type'], 'object');
      expect(result['description'], 'x');
    });

    test('type 数组取第一个', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{
          'type': <String>['string', 'null'],
        },
        ProviderKind.openai,
      );
      expect(result['type'], 'string');
    });

    test('anyOf 展平为第一个分支', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{
          'anyOf': <Map<String, dynamic>>[
            <String, dynamic>{'type': 'string'},
            <String, dynamic>{'type': 'integer'},
          ],
        },
        ProviderKind.openai,
      );
      expect(result, <String, dynamic>{'type': 'string'});
    });

    test('Google 丢弃 additionalProperties，OpenAI 保留', () {
      final schema = <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
        'additionalProperties': <String, dynamic>{'type': 'string'},
      };
      final google = ToolHandlerService.sanitizeToolParametersForProvider(
        schema,
        ProviderKind.google,
      );
      expect(google.containsKey('additionalProperties'), isFalse);
      final openai = ToolHandlerService.sanitizeToolParametersForProvider(
        schema,
        ProviderKind.openai,
      );
      expect(
        openai['additionalProperties'],
        <String, dynamic>{'type': 'string'},
      );
    });

    test('递归清洗 properties 内的 const', () {
      final result = ToolHandlerService.sanitizeToolParametersForProvider(
        <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'mode': <String, dynamic>{'const': 'fast'},
          },
        },
        ProviderKind.openai,
      );
      final properties = result['properties'] as Map<String, dynamic>;
      expect(properties['mode'], <String, dynamic>{
        'type': 'string',
        'enum': <String>['fast'],
      });
    });

    test('不修改入参', () {
      final schema = <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'mode': <String, dynamic>{'const': 'fast'},
        },
      };
      final before = Map<String, dynamic>.from(schema);
      ToolHandlerService.sanitizeToolParametersForProvider(
        schema,
        ProviderKind.openai,
      );
      expect(schema['properties']['mode'], <String, dynamic>{'const': 'fast'});
      expect(before['properties']['mode'], <String, dynamic>{'const': 'fast'});
    });
  });
}
