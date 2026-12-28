import 'app_localizations.dart';

/// Hand-written getters for the Stage 7 display-error strings.
///
/// The same keys exist in app_ar/app_en/app_zh*.arb, but gen-l10n is
/// deliberately NOT run for this batch: regenerating rewrites the whole
/// zh file (the known zh-rewrite problem). When gen-l10n is next run for
/// another reason, delete this extension and the generated getters take
/// over with identical names/signatures.
extension AppLocalizationsDisplayErrors on AppLocalizations {
  bool get _isAr => localeName.startsWith('ar');
  bool get _isZh => localeName.startsWith('zh');

  String _pick(String ar, String en, String zh) =>
      _isAr ? ar : (_isZh ? zh : en);

  // --- SSRF guard (U-2) ---
  String get urlGuardUnsupportedScheme => _pick(
    'يُسمح فقط بروابط http و https',
    'Only http/https URLs are allowed',
    '只支持 http/https',
  );
  String get urlGuardMissingHost => _pick(
    'الرابط لا يحتوي على اسم مضيف',
    'The URL has no host name',
    'URL 缺少主机名',
  );
  String urlGuardBlockedHost(String host) => _pick(
    'الوصول إلى المضيف المحلي أو الداخلي محظور: $host',
    'Access to local/internal host is blocked: $host',
    '禁止访问本机/内网主机：$host',
  );
  String urlGuardUnresolvableHost(String host) => _pick(
    'تعذّرت ترجمة اسم المضيف: $host',
    'Could not resolve host: $host',
    '无法解析主机：$host',
  );
  String urlGuardNonPublicAddress(String address) => _pick(
    'الوصول إلى عنوان غير عام محظور: $address',
    'Access to a non-public address is blocked: $address',
    '禁止访问非公网地址：$address',
  );
  String get urlGuardRedirectDowngrade => _pick(
    'إعادة التوجيه من https إلى http محظورة',
    'Redirect downgrade from https to http is blocked',
    '禁止 https 重定向降级到 http',
  );
  String workflowHttpTooManyRedirects(int count) => _pick(
    'تجاوزت إعادة توجيه HTTP الحد الأقصى ($count)',
    'HTTP redirects exceeded the limit of $count',
    'HTTP 重定向超过 $count 次',
  );

  // --- Central user-facing error policy (U-4) ---
  String get userErrorUnexpected =>
      _pick('حدث خطأ غير متوقع', 'An unexpected error occurred', '发生了意外错误');
  String get userErrorNetwork =>
      _pick('تعذّر الاتصال بالشبكة', 'Network connection failed', '网络连接失败');
  String get userErrorTimeout =>
      _pick('انتهت مهلة العملية', 'The operation timed out', '操作超时');
  String get userErrorFileAccess =>
      _pick('تعذّر الوصول إلى الملف', 'Could not access the file', '无法访问文件');
  String get userErrorInvalidData => _pick(
    'البيانات غير صالحة أو تالفة',
    'The data is invalid or corrupted',
    '数据无效或已损坏',
  );
  String get userErrorDetails => _pick('التفاصيل', 'Details', '详情');

  // --- Tool-step display messages (U-3); model message stays English ---
  String get toolDisplayDenied =>
      _pick('رفضتَ تنفيذ هذه الأداة', 'You denied this tool call', '你已拒绝此工具调用');
  String get toolDisplayApprovalUnavailable => _pick(
    'لا توجد قناة موافقة متاحة لهذا الطلب',
    'No approval channel is available for this request',
    '此请求没有可用的批准通道',
  );
  String get toolDisplayAskCancelled => _pick(
    'أُلغي طلب السؤال',
    'The question request was cancelled',
    '提问请求已取消',
  );
  String get toolDisplaySubagentAborted => _pick(
    'أوقفتَ تشغيل الوكيل الفرعي',
    'You stopped the subagent run',
    '你已停止子代理运行',
  );
  String get toolDisplayMemoryEmpty => _pick(
    'محتوى الذاكرة لا يمكن أن يكون فارغًا',
    'Memory content must not be empty',
    '记忆内容不能为空',
  );
  String get toolDisplayCancelled =>
      _pick('أُلغيت العملية', 'The operation was cancelled', '操作已取消');
  String get toolDisplayFailed =>
      _pick('فشلت الأداة', 'The tool failed', '工具执行失败');
}
