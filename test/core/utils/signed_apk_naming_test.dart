import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/utils/signed_apk_naming.dart';

/// UI M1：签名产物统一 `_signed.apk`，旧 `_成品.apk` 只作遗留识别。
void main() {
  test('新签名产物名以 _signed.apk 结尾', () {
    expect(signedApkFileName('myapp'), 'myapp_signed.apk');
    expect(signedApkFileName('myapp_dexpatch'), 'myapp_dexpatch_signed.apk');
    expect(signedApkFileName(''), 'app_signed.apk');
    expect(signedApkFileName('myapp'), isNot(contains('成品')));
  });

  test('遗留成品仍被识别为签名产物', () {
    expect(isSignedApkFileName('myapp_signed.apk'), isTrue);
    expect(isSignedApkFileName('myapp_成品.apk'), isTrue);
    expect(
      isSignedApkFileName('/w/myapp_成品.apk'),
      isTrue,
      reason: '识别应对完整路径也成立',
    );
    expect(isSignedApkFileName('MYAPP_SIGNED.APK'), isTrue);
  });

  test('普通 APK 不是签名产物', () {
    expect(isSignedApkFileName('myapp.apk'), isFalse);
    expect(isSignedApkFileName('myapp_dexpatch.apk'), isFalse);
    expect(isSignedApkFileName('myapp_signed.zip'), isFalse);
  });
}
