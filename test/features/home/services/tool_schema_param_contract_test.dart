import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 契约守护：schema 声明的参数必须**真的有人读**。
///
/// 死参数（声明了、处理器从不读）是最难发现的一类缺陷：模型认真传了值，工具
/// 收下就扔，行为与默认值一样，调用方只会以为「这个参数没用」。
///
/// 审计口径：把 `local_tool_schemas.dart` / `device_local_tool_schemas.dart` 的
/// `properties` 键全抓出来，在 lib + android 全量源码里找下标读取 / opt* 读取；
/// 一个都找不到的就是死参数。
///
/// 已知平台专用例外（工具本身在别的平台被 `isAvailableOnThisPlatform` 裁掉，
/// 参数由 iOS 侧读取）：见 [_platformOnlyParams]。
void main() {
  /// 仅在 iOS 实现（Android 侧整条工具被 schema 裁剪），参数在 Swift 侧读取。
  const platformOnlyParams = <String>{'latitude', 'longitude'};

  Set<String> declaredParams() {
    final names = <String>{};
    for (final path in <String>[
      'lib/features/home/services/local_tool_schemas.dart',
      'lib/features/home/services/device_local_tool_schemas.dart',
    ]) {
      final source = File(path).readAsStringSync();
      var searchFrom = 0;
      while (true) {
        final marker = source.indexOf("'properties':", searchFrom);
        if (marker < 0) break;
        final open = source.indexOf('{', marker);
        var depth = 0;
        var index = open;
        for (; index < source.length; index++) {
          if (source[index] == '{') depth++;
          if (source[index] == '}') {
            depth--;
            if (depth == 0) break;
          }
        }
        final block = source.substring(open + 1, index);
        // 只取该块顶层的 'xxx': { 键
        depth = 0;
        final pattern = RegExp(r"[{}]|'([a-zA-Z_][a-zA-Z0-9_]*)':\s*\{");
        for (final match in pattern.allMatches(block)) {
          final token = match.group(0)!;
          if (token == '{') {
            depth++;
          } else if (token == '}') {
            depth--;
          } else if (depth == 0) {
            final name = match.group(1)!;
            if (name != 'properties') names.add(name);
          }
        }
        searchFrom = index;
      }
    }
    return names;
  }

  Set<String> readParams() {
    final names = <String>{};
    final patterns = <RegExp>[
      RegExp(r"""\[\s*['"]([a-zA-Z_][a-zA-Z0-9_]*)['"]\s*\]"""),
      RegExp(r"""opt\w*\(\s*['"]([a-zA-Z_][a-zA-Z0-9_]*)['"]"""),
    ];
    for (final root in <String>['lib', 'android']) {
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File) continue;
        if (!entity.path.endsWith('.dart') && !entity.path.endsWith('.kt')) {
          continue;
        }
        if (entity.path.contains('local_tool_schemas')) continue;
        final text = entity.readAsStringSync();
        for (final pattern in patterns) {
          for (final match in pattern.allMatches(text)) {
            names.add(match.group(1)!);
          }
        }
      }
    }
    return names;
  }

  test('没有死参数：声明过的参数都有人读（平台专用参数除外）', () {
    final declared = declaredParams();
    expect(declared, isNotEmpty, reason: '参数抽取逻辑失效，先修审计再谈结论');
    final read = readParams();
    final dead = declared
        .where((name) => !read.contains(name))
        .where((name) => !platformOnlyParams.contains(name))
        .toList()
      ..sort();
    expect(
      dead,
      isEmpty,
      reason: '这些参数被声明但全仓没人读（模型传了等于没传）：$dead',
    );
  });

  test('审计覆盖了两份 schema（不是空跑）', () {
    final declared = declaredParams();
    // 抽查几个跨模块参数，确保抽取没有漏掉整份文件。
    expect(
      declared,
      containsAll(<String>['path', 'topics', 'command', 'begin']),
    );
    expect(declared.length, greaterThan(25));
    // 抽取本身不该把 'properties' 这种结构键算成参数。
    expect(declared, isNot(contains('properties')));
  });
}
