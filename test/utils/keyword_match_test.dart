import 'package:flutter_test/flutter_test.dart';

import 'package:solab/utils/keyword_match.dart';

void main() {
  group('containsKeyword', () {
    test('short ASCII keywords need word boundaries', () {
      expect(containsKeyword('帮我把这个apk去广告', 'apk'), isTrue);
      expect(containsKeyword('open the apk', 'apk'), isTrue);
      expect(containsKeyword('apk', 'apk'), isTrue);
      // 子串不算命中：这几个都是曾经被误判的真实形状。
      expect(containsKeyword('flapkapk archive', 'apk'), isFalse);
      expect(containsKeyword('apks bundle', 'apk'), isFalse);
      expect(containsKeyword('viptools module', 'vip'), isFalse);
      expect(containsKeyword('solar panel', 'so'), isFalse);
      expect(containsKeyword('also known', 'so'), isFalse);
    });

    test('matches case-insensitively', () {
      expect(containsKeyword('UNLOCK VIP', 'vip'), isTrue);
      expect(containsKeyword('分析 APK', 'apk'), isTrue);
    });

    test('keywords with symbols or length still match as substrings', () {
      expect(containsKeyword('libfoo.so', '.so'), isTrue);
      expect(containsKeyword('libapp.so 分析', 'libapp'), isTrue);
      expect(containsKeyword('has manifest permission', 'manifest'), isTrue);
      expect(containsKeyword('so文件 出了问题', 'so文件'), isTrue);
    });

    test('CJK keywords match as substrings', () {
      expect(containsKeyword('解锁这个包的会员', '会员'), isTrue);
      expect(containsKeyword('给加固包脱壳', '脱壳'), isTrue);
      expect(containsKeyword('把工作目录打包成 zip', '工作目录'), isTrue);
    });

    test('empty keyword never matches', () {
      expect(containsKeyword('anything', ''), isFalse);
    });
  });

  group('containsAnyKeyword', () {
    test('matches when any keyword hits', () {
      expect(
        containsAnyKeyword('分析这个 native 库的加密函数交叉引用', const [
          '.so',
          'so文件',
          'native',
        ]),
        isTrue,
      );
      // 裸 'so'（不带点、不含文件后缀）不算命中：免得 also / solar 误触。
      expect(
        containsAnyKeyword('分析这个 so 的加密函数交叉引用', const [
          '.so',
          'so文件',
          'native',
        ]),
        isFalse,
      );
      expect(
        containsAnyKeyword('今天天气怎么样', const ['apk', '会员']),
        isFalse,
      );
      expect(containsAnyKeyword('随便聊聊', const <String>[]), isFalse);
    });
  });
}
