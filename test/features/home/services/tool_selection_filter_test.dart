import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/tool_handler_service.dart';

/// SoLab 工具声明过滤（`docs/上游对接进度.md` §12.5-C）：
/// `null`=全量；空集=不声明；非空集=只声明选中项且保持原顺序。
void main() {
  List<Map<String, dynamic>> defs(List<String> names) => <Map<String, dynamic>>[
    for (final name in names)
      <String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{'name': name, 'parameters': <String, dynamic>{}},
      },
  ];

  List<String> namesOf(List<Map<String, dynamic>> out) => out
      .map((d) => ((d['function'] as Map)['name'] ?? '').toString())
      .toList(growable: false);

  test('null：全量，保持上游行为', () {
    final out = ToolHandlerService.applyToolSelection(defs(['a', 'b']), null);
    expect(namesOf(out), ['a', 'b']);
  });

  test('空集：纯闲聊轮不声明任何工具', () {
    final out = ToolHandlerService.applyToolSelection(
      defs(['a', 'b']),
      const <String>{},
    );
    expect(out, isEmpty);
  });

  test('非空集：只保留选中项，且保持原声明顺序', () {
    final out = ToolHandlerService.applyToolSelection(defs(['a', 'b', 'c']), {
      'c',
      'a',
    });
    expect(namesOf(out), ['a', 'c']);
  });

  test('畸形定义（缺 function / 缺 name）不崩且被过滤掉', () {
    final out = ToolHandlerService.applyToolSelection(
      <Map<String, dynamic>>[
        <String, dynamic>{'foo': 1},
        <String, dynamic>{'function': <String, dynamic>{}},
        <String, dynamic>{
          'function': <String, dynamic>{'name': 'a'},
        },
      ],
      {'a'},
    );
    expect(namesOf(out), ['a']);
  });
}
