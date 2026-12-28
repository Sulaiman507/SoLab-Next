import 'app_localizations.dart';

/// Hand-written getters for the Stage 7 accessibility strings (A-4/A-8):
/// common action labels for icon-button semantics and the export/distill
/// cancellation messages.
///
/// The same keys exist in app_ar/app_en/app_zh*.arb, but gen-l10n is
/// deliberately NOT run for this batch (same reason as
/// app_localizations_display_errors.dart: regenerating rewrites the whole
/// zh file). CI regenerates from ARB, and the generated members shadow
/// this extension; when gen-l10n is next run locally, delete this file.
extension AppLocalizationsCommonActions on AppLocalizations {
  bool get _isAr => localeName.startsWith('ar');
  bool get _isZh => localeName.startsWith('zh');

  String _pick(String ar, String en, String zh) =>
      _isAr ? ar : (_isZh ? zh : en);

  String get commonBack => _pick('رجوع', 'Back', '返回');

  String get commonAdd => _pick('إضافة', 'Add', '添加');

  String get commonDelete => _pick('حذف', 'Delete', '删除');

  String get commonEdit => _pick('تحرير', 'Edit', '编辑');

  String get commonSave => _pick('حفظ', 'Save', '保存');

  String get commonSettings => _pick('الإعدادات', 'Settings', '设置');

  String get commonCopy => _pick('نسخ', 'Copy', '复制');

  String get commonCancel => _pick('إلغاء', 'Cancel', '取消');

  String get messageExportSheetExportCancelled =>
      _pick('أُلغي التصدير', 'Export cancelled', '已取消导出');

  String get messageExportSheetExportCancelNote => _pick(
    'يمكنك الإلغاء الآن؛ ستُهمَل النتيجة عند اكتمالها',
    'You can cancel now; the result will be discarded when it finishes',
    '现在可以取消；完成后结果将被丢弃',
  );

  String get apkDistillCancelled =>
      _pick('أُلغي إنشاء مسودة الدمج', 'Merge draft cancelled', '已取消生成合并草稿');
}
