/// 签名产物文件名口径（UI M1，2026-11-25 审计）：唯一事实来源。
///
/// 新签名产物统一用 [signedApkSuffix]（`_signed.apk`）；旧版 `_成品.apk`
/// 只作遗留识别——已落盘的旧成品仍被认作签名产物，绝不重命名用户文件。
/// Dart 签名链路（local_tool_handlers）与 Kotlin 结构签名链路
/// （SolabChannel.buildApk，sign=true）都以这里为准。
library;

/// 新签名产物的后缀。
const String signedApkSuffix = '_signed.apk';

/// 旧版签名产物的后缀（遗留识别用，不再产生新文件）。
const String legacySignedApkSuffix = '_成品.apk';

/// [fileName]（文件名或路径）是否像签名产物：新后缀或旧后缀均可。
bool isSignedApkFileName(String fileName) {
  final name = fileName.toLowerCase();
  return name.endsWith(signedApkSuffix) ||
      name.endsWith(legacySignedApkSuffix);
}

/// 由 [stem]（无扩展名的基名）拼出新签名产物的文件名。
String signedApkFileName(String stem) {
  return '${stem.isEmpty ? 'app' : stem}$signedApkSuffix';
}
