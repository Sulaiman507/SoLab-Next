import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/shared/widgets/mermaid_image_cache.dart';

void main() {
  setUp(MermaidImageCache.clear);

  test('裸 CR / CRLF / LF 与首尾空白归一到同一图表源码', () {
    const lf = 'graph TD\nA-->B';
    expect(normalizeDiagramSource('graph TD\rA-->B'), lf);
    expect(normalizeDiagramSource('graph TD\r\nA-->B'), lf);
    expect(normalizeDiagramSource(lf), lf);
    expect(normalizeDiagramSource('  \r\n$lf\r\n  '), lf);
  });

  test('裸 CR 写入的位图必须能被 CRLF 写法读到（修复前两族键不一致）', () {
    final bytes = Uint8List.fromList(const <int>[1, 2, 3]);
    MermaidImageCache.put('graph TD\rA-->B', bytes);
    expect(
      MermaidImageCache.get('graph TD\r\nA-->B'),
      isNotNull,
      reason: 'CRLF 写法必须命中裸 CR 写入的条目，否则同一张图会被重复光栅化',
    );
    expect(MermaidImageCache.get('graph TD\nA-->B'), isNotNull);
    expect(MermaidImageCache.get('graph TD\nA-->C'), isNull);
  });

  test('主题键的源码段与缓存归一化口径一致，主题变量顺序无关', () {
    const cr = 'graph TD\rA-->B';
    expect(
      diagramImageCacheKey(cr, false, const <String, String>{}),
      endsWith(normalizeDiagramSource(cr)),
    );
    expect(
      diagramImageCacheKey(cr, false, const <String, String>{'a': '1', 'b': '2'}),
      diagramImageCacheKey(cr, false, const <String, String>{'b': '2', 'a': '1'}),
    );
    expect(
      diagramImageCacheKey(cr, true, const <String, String>{}),
      isNot(diagramImageCacheKey(cr, false, const <String, String>{})),
    );
    expect(
      diagramImageCacheKey(cr, false, const <String, String>{}, isSvg: true),
      isNot(diagramImageCacheKey(cr, false, const <String, String>{})),
    );
  });

  test('同一段代码经两族键写入只占一份位图内存', () {
    final bytes = Uint8List(64);
    MermaidImageCache.put('graph TD\rA-->B', bytes);
    final afterFirst = MermaidImageCache.bytes;
    expect(afterFirst, greaterThan(0));
    MermaidImageCache.put('graph TD\r\nA-->B', bytes);
    expect(
      MermaidImageCache.bytes,
      afterFirst,
      reason: '同一代码的两种换行写法不应生成第二份位图',
    );
    expect(MermaidImageCache.get('graph TD\nA-->B'), isNotNull);
  });
}
