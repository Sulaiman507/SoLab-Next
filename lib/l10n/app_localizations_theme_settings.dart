import 'app_localizations.dart';

/// Hand-written getters for the Stage 7 theme-settings strings (S-3).
///
/// The same keys exist in app_ar/app_en/app_zh*.arb, but gen-l10n is
/// deliberately NOT run for this batch (same reason as
/// app_localizations_display_errors.dart: regenerating rewrites the whole
/// zh file). CI regenerates from ARB, and the generated members shadow
/// this extension; when gen-l10n is next run locally, delete this file.
extension AppLocalizationsThemeSettings on AppLocalizations {
  bool get _isAr => localeName.startsWith('ar');
  bool get _isZh => localeName.startsWith('zh');

  String _pick(String ar, String en, String zh) =>
      _isAr ? ar : (_isZh ? zh : en);

  String get themeSettingsPageImmersiveModeTitle =>
      _pick('وضع ملء الشاشة', 'Full-screen mode', '全屏模式');

  String get themeSettingsPageImmersiveModeSubtitle => _pick(
    'إخفاء شريطي الحالة والتنقّل؛ اسحب من الحافة لإظهارهما مؤقتًا',
    'Hide the status and navigation bars; swipe from an edge to reveal them briefly',
    '隐藏状态栏与导航栏；从边缘滑动可临时显示',
  );
}
