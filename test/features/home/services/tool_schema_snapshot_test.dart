import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

import '../../../support/schema_golden_helpers.dart';

void main() {
  test('local tool schemas match the approved snapshot', () {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: Assistant(
        id: 'schema-snapshot',
        name: 'Schema snapshot',
        localToolIds: kLocalToolUiMetadata.keys.toList(growable: false),
      ),
      supportsTools: true,
    );
    final actual = schemaGoldenHash(definitions);
    final expected = File(
      'test/features/home/services/__goldens/tool_schemas.sha256',
    ).readAsStringSync().trim();

    expect(actual, expected, reason: '工具 schema 变更必须显式更新黄金快照');
  });
}
