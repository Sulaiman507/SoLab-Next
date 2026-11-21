import 'package:flutter_test/flutter_test.dart';
import 'package:solab/shared/widgets/markdown_with_highlight.dart';

void main() {
  group('markdown 正则预编译（渲染热路径不再每次访问新建 RegExp）', () {
    test('同一类的不同实例共用同一份 RegExp', () {
      expect(
        identical(
          FencedCodeBlockMd(streaming: false).exp,
          FencedCodeBlockMd(streaming: true).exp,
        ),
        isTrue,
      );
      expect(identical(EscapeAwareBoldMd().exp, EscapeAwareBoldMd().exp), isTrue);
      expect(identical(LineSafeLinkMd().exp, LineSafeLinkMd().exp), isTrue);
      expect(identical(AllowedHtmlTagsMd().exp, AllowedHtmlTagsMd().exp), isTrue);
      expect(identical(ModernBlockQuote().exp, ModernBlockQuote().exp), isTrue);
      expect(identical(BackslashEscapeMd().exp, BackslashEscapeMd().exp), isTrue);
      expect(identical(AtxHeadingMd().exp, AtxHeadingMd().exp), isTrue);
      expect(identical(EscapeAwareItalicMd().exp, EscapeAwareItalicMd().exp), isTrue);
      expect(identical(HtmlAnchorMd().exp, HtmlAnchorMd().exp), isTrue);
    });

    test('预编译不改变匹配语义', () {
      expect(EscapeAwareBoldMd().exp.firstMatch('**粗体**')?.group(1), '粗体');
      expect(BackslashEscapeMd().exp.firstMatch(r'\*')?.group(1), '*');
      expect(BackslashEscapeMd().exp.firstMatch('**x**'), isNull);
      expect(
        FencedCodeBlockMd(streaming: false).exp.hasMatch('```dart\nint a;\n```'),
        isTrue,
      );
      expect(LineSafeLinkMd().exp.hasMatch(r'[a](b)'), isTrue);
      expect(LineSafeLinkMd().exp.hasMatch('[a](\nb)'), isFalse);
      expect(ModernBlockQuote().exp.hasMatch('> 引用'), isTrue);
      expect(AtxHeadingMd().exp.hasMatch('## 标题'), isTrue);
      expect(AtxHeadingMd().exp.hasMatch('####### 七级'), isFalse);
      expect(AllowedHtmlTagsMd().exp.hasMatch('<br/>'), isTrue);
      expect(EscapeAwareItalicMd().exp.firstMatch('*斜体*')?.group(1), '斜体');
    });
  });
}
