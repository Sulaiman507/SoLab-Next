import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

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
    final actual = sha256
        .convert(
          utf8.encode(
            _normalizeTimezoneHint(jsonEncode(_canonical(definitions))),
          ),
        )
        .toString();
    final expected = File(
      'test/features/home/services/__goldens/tool_schemas.sha256',
    ).readAsStringSync().trim();

    expect(actual, expected, reason: '工具 schema 变更必须显式更新黄金快照');
  });
}

// schema 描述里嵌了本机实时区时提示（_deviceTimezoneHint），不同机器/时区算出的
// 哈希必然不同；先把提示归一化为固定占位再算哈希，真正的 schema 变更仍会
// 改变哈希，只有时区不再影响结果。
String _normalizeTimezoneHint(String json) => json.replaceAll(
  RegExp(r"The device timezone is '[^']*' \(UTC offset [+-]\d{2}:\d{2}\)"),
  "The device timezone is '<TZ>' (UTC offset <OFF>)",
);

dynamic _canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, dynamic>{
      for (final key in keys) key: _canonical(value[key]),
    };
  }
  if (value is Iterable) return value.map(_canonical).toList(growable: false);
  return value;
}
