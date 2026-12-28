// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get todoPanelTitle => 'قائمة المهام';

  @override
  String todoPanelProgressDone(int count) {
    return '$count مكتملة';
  }

  @override
  String todoPanelProgressActive(int count) {
    return '$count نشطة';
  }

  @override
  String todoPanelProgressPending(int count) {
    return '$count معلقة';
  }

  @override
  String get settingsSearchHint => 'ابحث في الإعدادات';

  @override
  String get settingsSearchCancel => 'إلغاء';

  @override
  String get settingsSearchClear => 'مسح البحث';

  @override
  String get settingsSearchSuggestions => 'وصول سريع';

  @override
  String get settingsSearchNoResults => 'لم يتم العثور على إعدادات';

  @override
  String get settingsSearchNoResultsHint =>
      'جرّب اسمًا آخر أو كلمة مفتاحية أقصر.';

  @override
  String settingsSearchResultCount(int count) {
    return 'تم العثور على $count من الإعدادات';
  }

  @override
  String get helloWorld => 'مرحبًا بالعالم!';

  @override
  String get settingsPageBackButton => 'رجوع';

  @override
  String get settingsPageTitle => 'الإعدادات';

  @override
  String get settingsPageDarkMode => 'داكن';

  @override
  String get settingsPageLightMode => 'فاتح';

  @override
  String get settingsPageSystemMode => 'النظام';

  @override
  String get settingsPageWarningMessage =>
      'بعض الخدمات غير مُعدّة؛ قد تكون بعض الميزات محدودة.';

  @override
  String get settingsPageGeneralSection => 'عام';

  @override
  String get settingsPageColorMode => 'وضع الألوان';

  @override
  String get settingsPageDisplay => 'التفضيلات';

  @override
  String get settingsPageDisplaySubtitle => 'تفضيلات المظهر والسلوك والتفاعل';

  @override
  String get settingsPageAssistant => 'المساعد';

  @override
  String get settingsPageAssistantSubtitle =>
      'المساعد الافتراضي وأسلوب المحادثة';

  @override
  String get settingsPageModelsServicesSection => 'النماذج والخدمات';

  @override
  String get settingsPageDefaultModel => 'النموذج الافتراضي';

  @override
  String get settingsPageProviders => 'المزودون';

  @override
  String get settingsPageHotkeys => 'اختصارات لوحة المفاتيح';

  @override
  String get settingsPageSearch => 'بحث';

  @override
  String get settingsPageTts => 'TTS';

  @override
  String get settingsPageMcp => 'MCP';

  @override
  String get settingsPageQuickPhrase => 'العبارة السريعة';

  @override
  String get settingsPageInstructionInjection => 'حقن التعليمات';

  @override
  String get settingsPageDataSection => 'البيانات';

  @override
  String get settingsPageBackup => 'النسخ الاحتياطي';

  @override
  String get settingsPageChatStorage => 'تخزين المحادثات';

  @override
  String get settingsPageCalculating => 'جارٍ الحساب…';

  @override
  String get storageSpacePageTitle => 'مساحة التخزين';

  @override
  String get storageSpaceRefreshTooltip => 'تحديث';

  @override
  String get storageSpaceLoadFailed => 'فشل تحميل استخدام التخزين';

  @override
  String get storageSpaceTotalLabel => 'المستخدم';

  @override
  String storageSpaceClearableLabel(String size) {
    return 'قابل للتنظيف: $size';
  }

  @override
  String storageSpaceClearableHint(String size) {
    return 'آمن للتنظيف: $size';
  }

  @override
  String get storageSpaceCategoryImages => 'الصور';

  @override
  String get storageSpaceCategoryFiles => 'الملفات';

  @override
  String get storageSpaceCategoryFonts => 'الخطوط';

  @override
  String get storageSpaceCategoryLocalModels => 'النماذج المحلية';

  @override
  String get storageSpaceOtherHint =>
      'الخطوط والنماذج المحلية المنزلة وملفات التطبيق الأخرى.';

  @override
  String get storageSpaceSubOtherApp => 'ملفات التطبيق';

  @override
  String get storageSpaceCategoryChatData => 'سجلات المحادثة';

  @override
  String get storageSpaceCategoryLegacyChatData => 'سجلات المحادثة (القديمة)';

  @override
  String get storageSpaceCategoryRestoreTraces => 'آثار الاستعادة';

  @override
  String get storageSpaceCategoryDisplacedDatabases =>
      'قواعد بيانات محفوظة جانبًا';

  @override
  String get storageSpaceSubDisplacedDatabases =>
      'محفوظة قبل إعادة بناء تلقائية';

  @override
  String get storageSpaceClearDisplacedDatabasesConfirmMessage =>
      'حذف قواعد البيانات المحفوظة جانبًا؟ احتفظ بها SoLab عند إعادة بناء قاعدة بياناته، وقد تكون النسخة الوحيدة الباقية من تلك المحادثات والإعدادات. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get storageSpaceRestoreTracesHint =>
      'لقطات بيانات سابقة محفوظة بعد عمليات استعادة مكتملة. تنظيفها لا يؤثر على بيانات التطبيق الحالية.';

  @override
  String get storageSpaceClearRestoreTracesButton => 'تنظيف آثار الاستعادة';

  @override
  String get storageSpaceClearDisplacedDatabasesButton =>
      'حذف قواعد البيانات المحفوظة جانبًا';

  @override
  String get storageSpaceClearRestoreTracesConfirmMessage =>
      'تنظيف لقطات الاستعادة المكتملة؟ لن تتأثر قاعدة بياناتك الحالية أو إعداداتك أو ملفاتك.';

  @override
  String get storageSpaceSubCompletedRestoreRuns => 'لقطات استعادة مكتملة';

  @override
  String get storageSpaceCategoryAssistantData => 'المساعدون';

  @override
  String get storageSpaceCategoryCache => 'ذاكرة التخزين المؤقت';

  @override
  String get storageSpaceCategoryLogs => 'السجلات';

  @override
  String get storageSpaceCategoryOther => 'أخرى';

  @override
  String get storageSpaceSafeToClearHint =>
      'آمن للتنظيف. لن يؤثر على سجل محادثاتك.';

  @override
  String get storageSpaceLegacyChatDataHint =>
      'هذه ملفات Hive محفوظة من قبل الترحيل إلى SQLite. تنظيفها لا يحذف سجلات محادثاتك الحالية.';

  @override
  String get storageSpaceNotSafeToClearHint =>
      'قد يؤثر على سجل محادثاتك. احذف بحذر.';

  @override
  String get storageSpaceBreakdownTitle => 'التفصيل';

  @override
  String get storageSpaceSubChatMessages => 'الرسائل';

  @override
  String get storageSpaceSubChatConversations => 'المحادثات';

  @override
  String get storageSpaceSubChatToolEvents => 'أحداث الأدوات';

  @override
  String get storageSpaceSubChatDatabase => 'قاعدة بيانات المحادثة';

  @override
  String get storageSpaceSubChatWriteAheadLog => 'سجل الكتابة المسبقة';

  @override
  String get storageSpaceSubChatSharedMemory => 'فهرس الذاكرة المشتركة';

  @override
  String get storageSpaceSubAssistantAvatars => 'الصور الرمزية';

  @override
  String get storageSpaceSubAssistantImages => 'الصور';

  @override
  String get storageSpaceSubCacheAvatars => 'ذاكرة الصور الرمزية المؤقتة';

  @override
  String get storageSpaceSubCacheOther => 'ذاكرة مؤقتة أخرى';

  @override
  String get storageSpaceSubCacheSystem => 'ذاكرة النظام المؤقتة';

  @override
  String get storageSpaceSubLogsContext => 'سجلات السياق';

  @override
  String get storageSpaceSubLogsFlutter => 'سجلات Flutter';

  @override
  String get storageSpaceSubLogsRequests => 'سجلات الشبكة';

  @override
  String get storageSpaceSubLogsOther => 'سجلات أخرى';

  @override
  String get storageSpaceClearConfirmTitle => 'تأكيد التنظيف';

  @override
  String storageSpaceClearConfirmMessage(String targetName) {
    return 'تنظيف $targetName؟';
  }

  @override
  String get storageSpaceClearButton => 'مسح';

  @override
  String storageSpaceClearDone(String targetName) {
    return 'تم تنظيف $targetName';
  }

  @override
  String storageSpaceClearFailed(String error) {
    return 'فشل التنظيف: $error';
  }

  @override
  String get storageSpaceClearAvatarCacheButton =>
      'تنظيف ذاكرة الصور الرمزية المؤقتة';

  @override
  String get storageSpaceClearCacheButton => 'تنظيف ذاكرة التخزين المؤقت';

  @override
  String get storageSpaceClearLogsButton => 'تنظيف السجلات';

  @override
  String get storageSpaceClearLegacyChatDataButton =>
      'تنظيف سجلات المحادثة القديمة';

  @override
  String get storageSpaceExportLegacyChatFileButton => 'تصدير';

  @override
  String storageSpaceExportDone(Object fileName) {
    return 'تم تصدير $fileName';
  }

  @override
  String storageSpaceExportFailed(Object error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get storageSpaceClearLegacyChatDataConfirmMessage =>
      'تنظيف ملفات المحادثة القديمة المحفوظة؟ ستبقى سجلات محادثاتك الحالية في SQLite متاحة.';

  @override
  String get storageSpaceViewLogsButton => 'عرض السجلات';

  @override
  String get storageSpaceDeleteConfirmTitle => 'تأكيد الحذف';

  @override
  String storageSpaceDeleteUploadsConfirmMessage(int count) {
    return 'حذف $count عناصر ونسخ مرفقات المحادثة المرتبطة بها؟ لن تكون هذه المرفقات متاحة بعد ذلك في سجل المحادثة.';
  }

  @override
  String storageSpaceDeletedUploadsDone(int count) {
    return 'تم حذف $count عناصر';
  }

  @override
  String get storageSpaceNoUploads => 'لا توجد عناصر';

  @override
  String get storageSpaceSelectAll => 'تحديد الكل';

  @override
  String get storageSpaceClearSelection => 'مسح التحديد';

  @override
  String storageSpaceSelectedCount(int count) {
    return 'تم تحديد $count';
  }

  @override
  String storageSpaceUploadsCount(int count) {
    return '$count عناصر';
  }

  @override
  String get storageSpaceSourceLabel => 'المصدر';

  @override
  String get storageSpaceSourceAll => 'الكل';

  @override
  String get storageSpaceSourceUserUpload => 'رفع المستخدم';

  @override
  String get storageSpaceSourceAssistant => 'المساعد';

  @override
  String get storageSpaceSortLabel => 'الترتيب';

  @override
  String get storageSpaceSortNewest => 'الأحدث';

  @override
  String get storageSpaceSortOldest => 'الأقدم';

  @override
  String get storageSpaceSortLargest => 'الأكبر';

  @override
  String get storageSpaceSortSmallest => 'الأصغر';

  @override
  String get settingsPageAboutSection => 'حول';

  @override
  String get settingsPageAbout => 'حول';

  @override
  String get settingsPageStatistics => 'الإحصائيات';

  @override
  String get settingsPageDocs => 'المستندات';

  @override
  String get settingsPageLogs => 'السجلات';

  @override
  String get settingsPageSponsor => 'الرعاية';

  @override
  String get settingsPageShare => 'مشاركة';

  @override
  String get statsPageTitle => 'الإحصائيات';

  @override
  String get statsPageRangeAllTime => 'كل الأوقات';

  @override
  String get statsPageRangeLast30Days => 'آخر 30 يومًا';

  @override
  String get statsPageRangePreviousMonth => 'الشهر الماضي';

  @override
  String get statsPageRangePreviousQuarter => 'الربع الماضي';

  @override
  String get statsPageRangeCustom => 'مخصص';

  @override
  String get statsPageHeatmapTitle => 'الخريطة الحرارية للمحادثات';

  @override
  String get statsPageHeatmapLess => 'أقل';

  @override
  String get statsPageHeatmapMore => 'أكثر';

  @override
  String get statsPageSummaryTitle => 'نظرة عامة';

  @override
  String get statsPageTotalConversations => 'إجمالي المحادثات';

  @override
  String get statsPageTotalMessages => 'إجمالي الرسائل';

  @override
  String get statsPageInputTokens => 'رموز الإدخال';

  @override
  String get statsPageOutputTokens => 'رموز الإخراج';

  @override
  String get statsPageCachedTokens => 'الرموز المخزنة مؤقتًا';

  @override
  String get statsPageLaunchCount => 'مرات تشغيل التطبيق';

  @override
  String statsPageCost(String currency) {
    return 'التكلفة ($currency)';
  }

  @override
  String statsPageModelsWithoutPricing(int count) {
    return '$count من النماذج بلا تسعير';
  }

  @override
  String get statsPageUsageTrendTitle => 'اتجاه الاستخدام';

  @override
  String get statsPageModelUsageTitle => 'استخدام النماذج';

  @override
  String get statsPageAssistantUsageTitle => 'استخدام المساعدين';

  @override
  String get statsPageTopicVolumeTitle => 'حجم المواضيع';

  @override
  String get statsPageModelColumn => 'النموذج';

  @override
  String get statsPageAssistantColumn => 'المساعد';

  @override
  String get statsPageTopicColumn => 'الموضوع';

  @override
  String get statsPageMessagesColumn => 'الرسائل';

  @override
  String get statsPageTopicsColumn => 'المواضيع';

  @override
  String get statsPageEmptyTitle => 'لا توجد إحصائيات بعد';

  @override
  String get statsPageShowAllTooltip => 'عرض الكل';

  @override
  String get statsPageClose => 'إغلاق';

  @override
  String get statsPageUnknownProvider => 'مزود غير معروف';

  @override
  String get statsPageUnknownAssistant => 'المساعد الافتراضي';

  @override
  String get statsPageUnknownModel => 'نموذج غير معروف';

  @override
  String get statsPageUnknownTopic => 'موضوع بلا عنوان';

  @override
  String get statsPageCustomRangeTitle => 'نطاق مخصص';

  @override
  String get statsPageCustomRangeStart => 'البداية';

  @override
  String get statsPageCustomRangeEnd => 'النهاية';

  @override
  String get statsPageCustomRangeCancel => 'إلغاء';

  @override
  String get statsPageCustomRangeApply => 'تطبيق';

  @override
  String get sponsorPageMethodsSectionTitle => 'طرق الرعاية';

  @override
  String get sponsorPageSponsorsSectionTitle => 'الرعاة';

  @override
  String get sponsorPageEmpty => 'لا يوجد رعاة بعد';

  @override
  String get sponsorPageAfdianTitle => 'Afdian';

  @override
  String get sponsorPageAfdianSubtitle => 'afdian.com/a/kelivo';

  @override
  String get sponsorPageWeChatTitle => 'رعاية WeChat';

  @override
  String get sponsorPageWeChatSubtitle => 'رمز رعاية WeChat';

  @override
  String get sponsorPageScanQrHint => 'امسح رمز QR للرعاية';

  @override
  String get languageDisplaySimplifiedChinese => 'الصينية المبسطة';

  @override
  String get languageDisplayEnglish => 'الإنجليزية';

  @override
  String get languageDisplayTraditionalChinese => 'الصينية التقليدية';

  @override
  String get languageDisplayJapanese => 'اليابانية';

  @override
  String get languageDisplayKorean => 'الكورية';

  @override
  String get languageDisplayFrench => 'الفرنسية';

  @override
  String get languageDisplayGerman => 'الألمانية';

  @override
  String get languageDisplayItalian => 'الإيطالية';

  @override
  String get languageDisplaySpanish => 'الإسبانية';

  @override
  String get languageSelectSheetTitle => 'اختيار لغة الترجمة';

  @override
  String get languageSelectSheetClearButton => 'مسح الترجمة';

  @override
  String get homePageClearContext => 'مسح السياق';

  @override
  String contextMessageCount(int count) {
    return '$count رسائل';
  }

  @override
  String contextMessageCountLimited(int actual, int configured) {
    return '$actual/$configured رسائل';
  }

  @override
  String get homePageDefaultAssistant => 'المساعد الافتراضي';

  @override
  String get mermaidExportPng => 'تصدير PNG';

  @override
  String get mermaidExportFailed => 'فشل التصدير';

  @override
  String get mermaidImageTab => 'صورة';

  @override
  String get mermaidCodeTab => 'الكود';

  @override
  String get mermaidFullScreen => 'ملء الشاشة';

  @override
  String get mermaidGeneratingImage => 'جارٍ إنشاء الصورة';

  @override
  String get mermaidGenerationFailedHint => 'فشل الإنشاء. جرّب صياغة أخرى.';

  @override
  String get mermaidPreviewOpen => 'فتح المعاينة';

  @override
  String get mermaidPreviewOpenFailed => 'تعذّر فتح المعاينة';

  @override
  String get assistantProviderDefaultAssistantName => 'المساعد الافتراضي';

  @override
  String get assistantProviderSampleAssistantName => 'مساعد تجريبي';

  @override
  String get assistantProviderNewAssistantName => 'مساعد جديد';

  @override
  String assistantProviderSampleAssistantSystemPrompt(String model_name) {
    return 'أنت $model_name، مساعد AI مفيد. أجب بدقة وإيجاز، وصرّح عندما تكون غير متأكد. فضّل البنية الواضحة (فقرات قصيرة أو قوائم) عندما يساعد ذلك. ردّ بلغة المستخدم افتراضيًا.';
  }

  @override
  String get displaySettingsPageLanguageTitle => 'لغة التطبيق';

  @override
  String get displaySettingsPageLanguageSubtitle => 'اختر لغة الواجهة';

  @override
  String get assistantTagsManageTitle => 'إدارة الوسوم';

  @override
  String get assistantTagsCreateButton => 'إنشاء';

  @override
  String get assistantTagsCreateDialogTitle => 'إنشاء وسم';

  @override
  String get assistantTagsCreateDialogOk => 'إنشاء';

  @override
  String get assistantTagsCreateDialogCancel => 'إلغاء';

  @override
  String get assistantTagsNameHint => 'اسم الوسم';

  @override
  String get assistantTagsRenameButton => 'إعادة تسمية';

  @override
  String get assistantTagsRenameDialogTitle => 'إعادة تسمية الوسم';

  @override
  String get assistantTagsRenameDialogOk => 'إعادة تسمية';

  @override
  String get assistantTagsDeleteButton => 'حذف';

  @override
  String get assistantTagsDeleteConfirmTitle => 'حذف الوسم';

  @override
  String get assistantTagsDeleteConfirmContent =>
      'هل أنت متأكد من حذف هذا الوسم؟';

  @override
  String get assistantTagsDeleteConfirmOk => 'حذف';

  @override
  String get assistantTagsDeleteConfirmCancel => 'إلغاء';

  @override
  String get assistantTagsContextMenuEditAssistant => 'تحرير المساعد';

  @override
  String get assistantTagsContextMenuManageTags => 'إدارة الوسوم';

  @override
  String get mcpTransportOptionStdio => 'STDIO';

  @override
  String get mcpTransportTagStdio => 'STDIO';

  @override
  String get mcpTransportTagInmemory => 'مدمج';

  @override
  String get mcpTransportTagSse => 'SSE';

  @override
  String get mcpTransportTagHttp => 'HTTP';

  @override
  String get mcpServerEditSheetStdioCommandLabel => 'الأمر';

  @override
  String get mcpServerEditSheetStdioArgumentsLabel => 'الوسائط';

  @override
  String get mcpServerEditSheetStdioWorkingDirectoryLabel =>
      'مجلد العمل (اختياري)';

  @override
  String get mcpWorkspaceBindingLabel => 'ربط مساحة العمل (اختياري)';

  @override
  String get mcpWorkspaceBindingHint =>
      'يمكن للخادم الوصول إلى مساحة العمل هذه عبر /workspace. اترك مجلد العمل فارغًا للبدء من هناك. يبقى الربط ثابتًا عند تبديل المحادثات.';

  @override
  String get mcpWorkspaceBindingMobileOnly =>
      'ربط مساحة العمل متاح في بيئة Linux على الهاتف. ألغِ الربط لتشغيل هذا الخادم على سطح المكتب.';

  @override
  String get mcpServerEditSheetStdioEnvironmentTitle => 'متغيرات البيئة';

  @override
  String get mcpServerEditSheetStdioEnvNameLabel => 'الاسم';

  @override
  String get mcpServerEditSheetStdioEnvValueLabel => 'القيمة';

  @override
  String get mcpServerEditSheetStdioAddEnv => 'إضافة متغير بيئة';

  @override
  String get mcpServerEditSheetStdioCommandRequired => 'الأمر مطلوب لـ STDIO';

  @override
  String get assistantTagsContextMenuDeleteAssistant => 'حذف المساعد';

  @override
  String get assistantTagsClearTag => 'مسح الوسم';

  @override
  String get displaySettingsPageLanguageChineseLabel => 'الصينية المبسطة';

  @override
  String get displaySettingsPageLanguageEnglishLabel => 'الإنجليزية';

  @override
  String get displaySettingsPageLanguageArabicLabel => 'العربية';

  @override
  String get homePagePleaseSelectModel => 'يرجى اختيار نموذج أولًا';

  @override
  String get homePagePleaseSetupTranslateModel =>
      'يرجى إعداد نموذج الترجمة أولًا';

  @override
  String get homePageTranslating => 'جارٍ الترجمة...';

  @override
  String homePageTranslateFailed(String error) {
    return 'فشلت الترجمة: $error';
  }

  @override
  String get chatServiceDefaultConversationTitle => 'محادثة جديدة';

  @override
  String get userProviderDefaultUserName => 'المستخدم';

  @override
  String get homePageDeleteMessage => 'حذف هذه النسخة';

  @override
  String get homePageDeleteMessageConfirm =>
      'هل أنت متأكد من حذف هذه النسخة؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get homePageDeleteAllVersions => 'حذف جميع النسخ';

  @override
  String get homePageDeleteAllVersionsConfirm =>
      'هل أنت متأكد من حذف جميع نسخ هذه الرسالة؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get homePageCancel => 'إلغاء';

  @override
  String get homePageDelete => 'حذف';

  @override
  String get homePageSelectMessagesToShare =>
      'يرجى اختيار الرسائل المراد مشاركتها';

  @override
  String get homePageDone => 'تم';

  @override
  String get homePageDropToUpload => 'أسقط الملفات هنا للرفع';

  @override
  String get assistantEditPageTitle => 'المساعد';

  @override
  String get assistantEditPageNotFound => 'المساعد غير موجود';

  @override
  String get assistantEditPageBasicTab => 'أساسي';

  @override
  String get assistantEditPagePromptsTab => 'الموجّهات';

  @override
  String get assistantEditPageWorldBookTab => 'كتاب العالم';

  @override
  String get assistantEditPageInstructionTab => 'حقن التعليمات';

  @override
  String get assistantEditAssistantScopeHint =>
      'يسري على هذا المساعد فقط؛ ويحتفظ المساعدون الآخرون باختياراتهم الخاصة.';

  @override
  String get assistantEditManage => 'إدارة';

  @override
  String get assistantEditPageMcpTab => 'MCP';

  @override
  String get assistantEditPageQuickPhraseTab => 'عبارة سريعة';

  @override
  String get assistantEditPageCustomTab => 'طلب مخصص';

  @override
  String get assistantEditPageRegexTab => 'استبدال Regex';

  @override
  String get assistantEditPageLocalToolsTab => 'الأدوات المحلية';

  @override
  String get assistantEditTabLayoutTooltip => 'تخصيص التبويبات';

  @override
  String get assistantEditTabLayoutTitle => 'تخصيص التبويبات';

  @override
  String get assistantEditTabLayoutSubtitle =>
      'اسحب التبويبات لإعادة ترتيبها. أوقف التبويبات التي لا تحتاج إليها.';

  @override
  String get assistantEditOutlineModeTitle => 'نمط قائمة الأقسام';

  @override
  String get assistantEditOutlineModeSubtitle =>
      'اعرض نظرة عامة على المساعد أولًا، ثم افتح كل قسم من الإعدادات من القائمة.';

  @override
  String get assistantEditTabLayoutResetTooltip =>
      'إعادة تعيين تخطيط التبويبات';

  @override
  String get assistantEditTabLayoutAtLeastOneVisible =>
      'أبقِ تبويبًا واحدًا ظاهرًا على الأقل';

  @override
  String assistantEditTabLayoutDragHandle(String tab) {
    return 'اسحب لإعادة ترتيب $tab';
  }

  @override
  String get assistantEditRegexDescription =>
      'أنشئ قواعد regex لإعادة كتابة رسائل المستخدم/المساعد أو تعديل عرضها بصريًا.';

  @override
  String get assistantEditAddRegexButton => 'إضافة قاعدة Regex';

  @override
  String get assistantRegexAddTitle => 'إضافة قاعدة Regex';

  @override
  String get assistantRegexEditTitle => 'تحرير قاعدة Regex';

  @override
  String get assistantRegexNameLabel => 'اسم القاعدة';

  @override
  String get assistantRegexPatternLabel => 'التعبير النمطي (Regex)';

  @override
  String get assistantRegexReplacementLabel => 'سلسلة الاستبدال';

  @override
  String get assistantRegexScopeLabel => 'نطاق التأثير';

  @override
  String get assistantRegexScopeUser => 'المستخدم';

  @override
  String get assistantRegexScopeAssistant => 'المساعد';

  @override
  String get assistantRegexScopeVisualOnly => 'بصري فقط';

  @override
  String get assistantRegexScopeReplaceOnly => 'استبدال فقط';

  @override
  String get assistantRegexAddAction => 'إضافة';

  @override
  String get assistantRegexSaveAction => 'حفظ';

  @override
  String get assistantRegexDeleteButton => 'حذف';

  @override
  String get assistantRegexValidationError =>
      'يرجى إدخال الاسم والتعبير النمطي، وتحديد نطاق واحد على الأقل.';

  @override
  String get assistantRegexInvalidPattern => 'تعبير نمطي غير صالح';

  @override
  String get assistantRegexCancelButton => 'إلغاء';

  @override
  String get assistantRegexUntitled => 'قاعدة بلا عنوان';

  @override
  String get assistantEditCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get assistantEditCustomHeadersAdd => 'إضافة ترويسة';

  @override
  String get assistantEditCustomHeadersEmpty => 'لم تتم إضافة ترويسات';

  @override
  String get assistantEditCustomBodyTitle => 'جسم مخصص';

  @override
  String get assistantEditCustomBodyAdd => 'إضافة عنصر جسم';

  @override
  String get assistantEditCustomBodyEmpty => 'لم تتم إضافة عناصر جسم';

  @override
  String get assistantEditHeaderNameLabel => 'اسم الترويسة';

  @override
  String get assistantEditHeaderValueLabel => 'قيمة الترويسة';

  @override
  String get assistantEditBodyKeyLabel => 'مفتاح الجسم';

  @override
  String get assistantEditBodyValueLabel => 'قيمة الجسم (JSON)';

  @override
  String get assistantEditDeleteTooltip => 'حذف';

  @override
  String get assistantEditAssistantNameLabel => 'اسم المساعد';

  @override
  String get assistantEditUseAssistantAvatarTitle =>
      'استخدام صورة المساعد الرمزية';

  @override
  String get assistantEditUseAssistantAvatarSubtitle =>
      'استخدام صورة المساعد الرمزية بدلًا من صورة النموذج';

  @override
  String get assistantEditUseAssistantNameTitle => 'استخدام اسم المساعد';

  @override
  String get assistantEditChatModelTitle => 'نموذج المحادثة';

  @override
  String get assistantEditChatModelSubtitle =>
      'نموذج المحادثة الافتراضي لهذا المساعد (يعود إلى الإعداد العام عند عدم التحديد)';

  @override
  String get assistantEditTemperatureDescription =>
      'يتحكم في العشوائية، النطاق 0–2';

  @override
  String get assistantEditTopPDescription =>
      'لا تغيّر هذا الإعداد ما لم تكن تعرف ما تفعله';

  @override
  String get assistantEditParameterDisabled =>
      'معطّل (يستخدم الإعداد الافتراضي للمزود)';

  @override
  String get assistantEditParameterDisabled2 => 'معطّل (بلا قيود)';

  @override
  String get assistantEditContextMessagesTitle => 'رسائل السياق';

  @override
  String get assistantEditContextMessagesDescription =>
      'عدد الرسائل الأخيرة التي تُحفظ في السياق';

  @override
  String get assistantEditStreamOutputTitle => 'الإخراج المتدفق';

  @override
  String get assistantEditStreamOutputDescription => 'تفعيل الردود المتدفقة';

  @override
  String get assistantEditThinkingBudgetTitle => 'التفكير';

  @override
  String get assistantEditReasoningFollowDefault =>
      'اتباع الإعداد الافتراضي للنموذج';

  @override
  String get assistantEditReasoningClampedSubtitle =>
      'يُضبط المستوى الفعلي وفق ما يدعمه كل نموذج';

  @override
  String get assistantEditConfigureButton => 'تكوين';

  @override
  String get assistantEditMaxTokensTitle => 'الحد الأقصى للرموز';

  @override
  String get assistantEditMaxTokensDescription => 'اتركه فارغًا لبلا حدود';

  @override
  String get assistantEditMaxTokensHint => 'بلا حدود';

  @override
  String get assistantEditChatBackgroundTitle => 'خلفية المحادثة';

  @override
  String get assistantEditChatBackgroundDescription =>
      'تعيين صورة خلفية لهذا المساعد';

  @override
  String get assistantEditChooseImageButton => 'اختيار صورة';

  @override
  String get assistantEditClearButton => 'مسح';

  @override
  String get desktopNavChatTooltip => 'المحادثة';

  @override
  String get desktopNavTranslateTooltip => 'ترجمة';

  @override
  String get desktopNavStorageTooltip => 'التخزين';

  @override
  String get desktopNavGlobalSearchTooltip => 'البحث العام';

  @override
  String get desktopNavThemeToggleTooltip => 'السمة';

  @override
  String get desktopNavSettingsTooltip => 'الإعدادات';

  @override
  String get desktopAvatarMenuUseEmoji => 'استخدام الرموز التعبيرية';

  @override
  String get cameraPermissionDeniedMessage =>
      'الكاميرا غير متاحة: لم يُمنح الإذن.';

  @override
  String get openSystemSettings => 'فتح الإعدادات';

  @override
  String get desktopAvatarMenuChangeFromImage => 'التغيير من صورة…';

  @override
  String get desktopAvatarMenuReset => 'إعادة تعيين الصورة الرمزية';

  @override
  String get assistantEditAvatarChooseImage => 'اختيار صورة';

  @override
  String get assistantEditAvatarChooseEmoji => 'اختيار رمز تعبيري';

  @override
  String get assistantEditAvatarEnterLink => 'إدخال رابط';

  @override
  String get assistantEditAvatarImportQQ => 'استيراد من QQ';

  @override
  String get assistantEditAvatarReset => 'إعادة تعيين';

  @override
  String get displaySettingsPageChatMessageBackgroundTitle =>
      'خلفية رسائل المحادثة';

  @override
  String get displaySettingsPageChatMessageBackgroundDefault => 'افتراضي';

  @override
  String get displaySettingsPageChatMessageBackgroundFrosted => 'زجاج مصنفر';

  @override
  String get displaySettingsPageChatMessageBackgroundSolid => 'لون ثابت';

  @override
  String get displaySettingsPageAndroidBackgroundChatTitle =>
      'التوليد في الخلفية (Android)';

  @override
  String get displaySettingsPageIosBackgroundChatTitle =>
      'التوليد في الخلفية (iOS)';

  @override
  String get iosBackgroundStatusOn => 'مفعّل';

  @override
  String get iosBackgroundStatusOff => 'معطّل';

  @override
  String get iosLiveActivityTitle => 'النشاط المباشر';

  @override
  String get iosLiveActivitySubtitle =>
      'عرض الردود في الخلفية على شاشة القفل وDynamic Island عند الدعم.';

  @override
  String get notificationChatCompletedTitle => 'اكتمل التوليد';

  @override
  String get notificationChatCompletedBody => 'تم إنشاء رد المساعد';

  @override
  String get assistantEditEmojiDialogTitle => 'اختيار رمز تعبيري';

  @override
  String get assistantEditEmojiDialogHint => 'اكتب أو الصق أي رمز تعبيري';

  @override
  String get assistantEditEmojiDialogCancel => 'إلغاء';

  @override
  String get assistantEditEmojiDialogSave => 'حفظ';

  @override
  String get assistantEditImageUrlDialogTitle => 'إدخال رابط الصورة';

  @override
  String get assistantEditImageUrlDialogHint =>
      'مثال: https://example.com/avatar.png';

  @override
  String get assistantEditImageUrlDialogCancel => 'إلغاء';

  @override
  String get assistantEditImageUrlDialogSave => 'حفظ';

  @override
  String get assistantEditQQAvatarDialogTitle => 'استيراد من QQ';

  @override
  String get assistantEditQQAvatarDialogHint => 'أدخل رقم QQ (5–12 رقمًا)';

  @override
  String get assistantEditQQAvatarRandomButton => 'رقم عشوائي';

  @override
  String get assistantEditQQAvatarFailedMessage =>
      'تعذّر جلب صورة QQ عشوائية. يرجى المحاولة مجددًا.';

  @override
  String get assistantEditQQAvatarDialogCancel => 'إلغاء';

  @override
  String get assistantEditQQAvatarDialogSave => 'حفظ';

  @override
  String get assistantEditGalleryErrorMessage =>
      'تعذّر فتح المعرض. جرّب إدخال رابط صورة.';

  @override
  String get assistantEditGeneralErrorMessage =>
      'حدث خطأ ما. جرّب إدخال رابط صورة.';

  @override
  String get providerDetailPageMultiKeyModeTitle => 'وضع المفاتيح المتعددة';

  @override
  String get providerDetailPageManageKeysButton => 'إدارة المفاتيح';

  @override
  String get multiKeyPageTitle => 'مدير المفاتيح المتعددة';

  @override
  String get multiKeyPageDetect => 'فحص';

  @override
  String get multiKeyPageAdd => 'إضافة';

  @override
  String get multiKeyPageAddHint => 'أدخل مفاتيح API، مفصولة بفاصلة أو مسافة';

  @override
  String multiKeyPageImportedSnackbar(int n) {
    return 'تم استيراد $n من المفاتيح';
  }

  @override
  String get multiKeyPagePleaseAddModel => 'أضف نموذجًا أولًا';

  @override
  String get multiKeyPageTotal => 'الإجمالي';

  @override
  String get multiKeyPageNormal => 'طبيعي';

  @override
  String get multiKeyPageError => 'خطأ';

  @override
  String get multiKeyPageAccuracy => 'الدقة';

  @override
  String get multiKeyPageStrategyTitle => 'استراتيجية موازنة الحمل';

  @override
  String get multiKeyPageStrategyRoundRobin => 'التناوب الدوري';

  @override
  String get multiKeyPageStrategyPriority => 'الأولوية';

  @override
  String get multiKeyPageStrategyLeastUsed => 'الأقل استخدامًا';

  @override
  String get multiKeyPageStrategyRandom => 'عشوائي';

  @override
  String get multiKeyPageNoKeys => 'لا توجد مفاتيح API';

  @override
  String get multiKeyPageStatusActive => 'نشط';

  @override
  String get multiKeyPageStatusDisabled => 'معطّل';

  @override
  String get multiKeyPageStatusError => 'خطأ';

  @override
  String get multiKeyPageStatusRateLimited => 'محدود المعدل';

  @override
  String get multiKeyPageEditAlias => 'تحرير الاسم المستعار';

  @override
  String get multiKeyPageEdit => 'تعديل';

  @override
  String get multiKeyPageKey => 'مفتاح API';

  @override
  String get multiKeyPagePriority => 'الأولوية (1–10)';

  @override
  String get multiKeyPageDuplicateKeyWarning => 'هذا المفتاح موجود بالفعل';

  @override
  String get multiKeyPageAlias => 'الاسم المستعار';

  @override
  String get multiKeyPageCancel => 'إلغاء';

  @override
  String get multiKeyPageSave => 'حفظ';

  @override
  String get multiKeyPageDelete => 'حذف';

  @override
  String get assistantEditSystemPromptTitle => 'الموجّه النظامي';

  @override
  String get assistantEditSystemPromptHint => 'أدخل الموجّه النظامي…';

  @override
  String get assistantEditSystemPromptImportButton => 'استيراد ملف';

  @override
  String get assistantEditSystemPromptImportSuccess =>
      'تم تحديث الموجّه النظامي من الملف';

  @override
  String get assistantEditSystemPromptImportFailed => 'فشل استيراد الملف';

  @override
  String get assistantEditSystemPromptImportEmpty => 'الملف فارغ';

  @override
  String get assistantEditAvailableVariables => 'المتغيرات المتاحة:';

  @override
  String get assistantEditVariableDate => 'التاريخ';

  @override
  String get assistantEditVariableTime => 'الوقت';

  @override
  String get assistantEditVariableDatetime => 'التاريخ والوقت';

  @override
  String get assistantEditVariableModelId => 'معرّف النموذج';

  @override
  String get assistantEditVariableModelName => 'اسم النموذج';

  @override
  String get assistantEditVariableLocale => 'اللغة';

  @override
  String get assistantEditVariableTimezone => 'المنطقة الزمنية';

  @override
  String get assistantEditVariableSystemVersion => 'إصدار النظام';

  @override
  String get assistantEditVariableDeviceInfo => 'معلومات الجهاز';

  @override
  String get assistantEditVariableBatteryLevel => 'مستوى البطارية';

  @override
  String get assistantEditVariableNickname => 'الاسم المستعار';

  @override
  String get assistantEditVariableAssistantName => 'اسم المساعد';

  @override
  String get assistantEditMessageTemplateTitle => 'قالب الرسالة';

  @override
  String get assistantEditVariableRole => 'المساعد';

  @override
  String get assistantEditVariableMessage => 'المحتوى';

  @override
  String get assistantEditPreviewTitle => 'معاينة';

  @override
  String get assistantEditPromptTimeVarWarning =>
      'استخدام متغيرات الوقت في الموجّه النظامي يجعل بداية كل طلب مختلفة، فلا يتحقق التخزين المؤقت للموجّه ويرتفع كل من التكلفة وزمن أول رمز. إذا كان النموذج بحاجة إلى معرفة الوقت الحالي، فاستخدم مفتاح «إلحاق الوقت الحالي» أدناه.';

  @override
  String get assistantEditPromptIso8601Title => 'استخدام تنسيق ISO 8601';

  @override
  String get assistantEditPromptIso8601Subtitle =>
      'يشمل إزاحة المنطقة الزمنية، مثال: 2026-08-08T14:30:05+08:00';

  @override
  String get assistantEditPromptAppendTimeTitle => 'إلحاق الوقت الحالي';

  @override
  String get assistantEditPromptAppendTimeSubtitle =>
      'يُلحق وقت الإرسال بنهاية كل رسالة مستخدم. يبقى الوقت في نهاية الطلب، فلا يتأثر التخزين المؤقت للموجّه.';

  @override
  String get assistantEditPromptAppendTimeInfoTitle => 'تنسيق الوقت المُلحق';

  @override
  String assistantEditPromptAppendTimeInfoBody(String example) {
    return 'عند التفعيل، يُلحق سطر فارغ ثم الوسم التالي بنهاية كل رسالة مستخدم:\n\n$example\n\nالطابع الزمني هو وقت إرسال الرسالة نفسها، فيبقى ثابتًا عند إعادة المحاولة.';
  }

  @override
  String get assistantEditPromptAppendTimeInfoClose => 'فهمت';

  @override
  String get assistantEditPromptTimeVarDialogTitle =>
      'الموجّه النظامي يحتوي على متغيرات وقت';

  @override
  String assistantEditPromptTimeVarDialogBody(String variables) {
    return 'يستخدم موجّهك النظامي $variables. يُعاد عرض الموجّه النظامي في كل طلب، لذا فإن متغيرات الوقت تجعل بداية كل طلب مختلفة ولا يتحقق التخزين المؤقت للموجّه. فكّر في إزالة هذه المتغيرات واستخدام «إلحاق الوقت الحالي» بدلًا منها — فهو يضع الوقت في نهاية الطلب ولا يؤثر في البادئة.';
  }

  @override
  String get assistantEditPromptTimeVarDialogRemove => 'انتقل للإزالة';

  @override
  String get assistantEditPromptTimeVarDialogKeep => 'تفعيل على أي حال';

  @override
  String get codeBlockPreviewButton => 'معاينة';

  @override
  String get codeBlockSaveAsButton => 'حفظ كملف';

  @override
  String get codeBlockCollapseButton => 'طي';

  @override
  String get codeBlockExpandButton => 'توسيع';

  @override
  String get codeBlockDefaultFileNameStem => 'كود';

  @override
  String get markdownTableLabel => 'جدول';

  @override
  String get markdownTableExportCsvTooltip => 'تصدير CSV';

  @override
  String get markdownTableSaveImageTooltip => 'حفظ في المعرض';

  @override
  String get markdownTableDefaultFileNameStem => 'جدول';

  @override
  String get markdownTableCopiedCsvSnackbar =>
      'تم نسخ CSV. اضغط مطولًا على «نسخ» للنسخ كصورة.';

  @override
  String get markdownTableCopiedMarkdownSnackbar => 'تم نسخ الجدول.';

  @override
  String codeBlockCollapsedLines(int n) {
    return '… تم طي $n سطور';
  }

  @override
  String get htmlPreviewNotSupportedOnLinux =>
      'معاينة HTML غير مدعومة على Linux';

  @override
  String get assistantEditSampleUser => 'المستخدم';

  @override
  String get assistantEditSampleMessage => 'مرحبًا';

  @override
  String get assistantEditSampleReply => 'مرحبًا، كيف يمكنني مساعدتك؟';

  @override
  String get assistantEditMcpNoServersMessage =>
      'لا توجد خوادم MCP قيد التشغيل';

  @override
  String get assistantEditMcpConnectedTag => 'متصل';

  @override
  String assistantEditMcpToolsCountTag(String enabled, String total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get assistantEditModelUseGlobalDefault =>
      'استخدام الإعداد العام الافتراضي';

  @override
  String get assistantSettingsPageTitle => 'إعدادات المساعد';

  @override
  String get assistantSettingsCopyButton => 'نسخ';

  @override
  String get assistantSettingsCopySuccess => 'تم نسخ المساعد';

  @override
  String get assistantSettingsCopySuffix => 'نسخ';

  @override
  String get assistantSettingsDeleteButton => 'حذف';

  @override
  String get assistantSettingsEditButton => 'تعديل';

  @override
  String get assistantSettingsAddSheetTitle => 'اسم المساعد';

  @override
  String get assistantSettingsAddSheetHint => 'أدخل اسمًا';

  @override
  String get assistantSettingsAddSheetCancel => 'إلغاء';

  @override
  String get assistantSettingsAddSheetSave => 'حفظ';

  @override
  String get desktopAssistantsListTitle => 'المساعدون';

  @override
  String get desktopSidebarTabAssistants => 'المساعدون';

  @override
  String get desktopSidebarTabTopics => 'المواضيع';

  @override
  String get desktopTrayMenuShowWindow => 'إظهار النافذة';

  @override
  String get desktopTrayMenuExit => 'خروج';

  @override
  String get hotkeyToggleAppVisibility => 'إظهار التطبيق / إخفاؤه';

  @override
  String get hotkeyCloseWindow => 'إغلاق النافذة';

  @override
  String get hotkeyOpenSettings => 'فتح الإعدادات';

  @override
  String get hotkeyNewTopic => 'موضوع جديد';

  @override
  String get hotkeySwitchModel => 'تبديل النموذج';

  @override
  String get hotkeyToggleAssistantPanel => 'تبديل عرض المساعدين';

  @override
  String get hotkeyToggleTopicPanel => 'تبديل عرض المواضيع';

  @override
  String get hotkeysPressShortcut => 'اضغط اختصارًا';

  @override
  String get hotkeysResetDefault => 'إعادة تعيين إلى الافتراضي';

  @override
  String get hotkeysClearShortcut => 'مسح الاختصار';

  @override
  String get hotkeysResetAll => 'إعادة تعيين جميع الاختصارات إلى الافتراضيات';

  @override
  String get assistantEditTemperatureTitle => 'درجة الحرارة';

  @override
  String get assistantEditTopPTitle => 'Top-p';

  @override
  String get assistantSettingsDeleteDialogTitle => 'حذف المساعد';

  @override
  String get assistantSettingsDeleteDialogContent =>
      'هل أنت متأكد من حذف هذا المساعد؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get assistantSettingsDeleteDialogCancel => 'إلغاء';

  @override
  String get assistantSettingsDeleteDialogConfirm => 'حذف';

  @override
  String get assistantSettingsAtLeastOneAssistantRequired =>
      'يلزم الاحتفاظ بمساعد واحد على الأقل';

  @override
  String get mcpAssistantSheetTitle => 'خوادم MCP';

  @override
  String get mcpSessionRowLabel => 'خوادم MCP للجلسة';

  @override
  String get mcpSessionTitle => 'خوادم MCP للجلسة';

  @override
  String get mcpSessionHint =>
      'اختر خوادم MCP لهذه المحادثة فقط. عند عدم اختيار أي شيء، تتبع المحادثة قائمة MCP المفعّلة للمساعد.';

  @override
  String get mcpSessionFollowAssistant => 'اتباع إعدادات المساعد';

  @override
  String get mcpSessionEmpty =>
      'لا توجد خوادم MCP متصلة. اتصل بأحدها في الإعدادات أولًا.';

  @override
  String get mcpAssistantSheetSubtitle => 'الخوادم المفعّلة لهذا المساعد';

  @override
  String get mcpAssistantSheetSelectAll => 'تحديد الكل';

  @override
  String get mcpAssistantSheetClearAll => 'مسح';

  @override
  String get backupPageTitle => 'النسخ الاحتياطي والاستعادة';

  @override
  String get backupPageWebDavTab => 'WebDAV';

  @override
  String get backupPageImportExportTab => 'استيراد/تصدير';

  @override
  String get backupPageWebDavServerUrl => 'رابط خادم WebDAV';

  @override
  String get backupPageUsername => 'اسم المستخدم';

  @override
  String get backupPagePassword => 'كلمة المرور';

  @override
  String get backupPagePath => 'المسار';

  @override
  String get backupPageChatsLabel => 'المحادثات';

  @override
  String get backupPageFilesLabel => 'الملفات';

  @override
  String get backupPageTestDone => 'اكتمل الاختبار';

  @override
  String get backupPageTestConnection => 'اختبار الاتصال';

  @override
  String get backupPageRestartRequired => 'إعادة التشغيل مطلوبة';

  @override
  String get backupPageRestartContent =>
      'تم الاستيراد بنجاح. أعد تشغيل SoLab لتطبيقه بأمان.';

  @override
  String backupPageRestartContentWithSkipped(int count) {
    return 'اكتمل الاستيراد، ولكن تم تخطي $count محادثة بسبب ترتيب رسائل غير صالح. أعد تشغيل SoLab لتطبيق البيانات المستوردة بأمان.';
  }

  @override
  String get restartAppFailedMessage =>
      'تعذّر إعادة تشغيل SoLab تلقائيًا. أغلقه تمامًا ثم افتحه مجددًا.';

  @override
  String get backupRestoreRolledBackTitle => 'تم التراجع عن الاستعادة';

  @override
  String get backupRestoreRolledBackContent =>
      'تعذّر إكمال الاستعادة. تحقق SoLab من بياناتك السابقة واحتفظ بها.';

  @override
  String get backupRestoreFailureTitle => 'الاستعادة تحتاج إلى معالجة';

  @override
  String get backupRestoreFailureContent =>
      'تعذّر على SoLab التحقق من مجموعة بيانات كاملة قديمة أو جديدة، لذا لم يتم فتح بيانات المحادثة. أغلق SoLab ثم حاول مجددًا. إذا تكررت المشكلة، احتفظ برمز التشخيص لفريق الدعم.';

  @override
  String get backupRestoreBusinessLeaseUnavailableTitle => 'SoLab يعمل بالفعل';

  @override
  String get backupRestoreBusinessLeaseUnavailableContent =>
      'ما زالت بيانات SoLab قيد الاستخدام من عملية تطبيق أخرى. أغلق أي نافذة أخرى لـ SoLab ثم أعد التشغيل. لم تفتح هذه العملية بيانات محادثتك.';

  @override
  String get restoreProgressTitle => 'جارٍ استعادة نسختك الاحتياطية';

  @override
  String get restoreProgressWarning =>
      'أبقِ SoLab مفتوحًا حتى انتهاء العملية. إذا أغلقته الآن، فستبدأ من جديد عند التشغيل التالي.';

  @override
  String get restoreProgressStageCheckingBackup =>
      'جارٍ التحقق من النسخة الاحتياطية';

  @override
  String get restoreProgressStagePreservingCurrentData =>
      'جارٍ الاحتفاظ ببياناتك الحالية';

  @override
  String get restoreProgressStageInstallingBackup =>
      'جارٍ تثبيت النسخة الاحتياطية';

  @override
  String get restoreProgressStageVerifying => 'جارٍ التحقق';

  @override
  String get restoreProgressStageRollingBack => 'جارٍ استعادة بياناتك السابقة';

  @override
  String get restoreProgressStageFinishing => 'على وشك الانتهاء';

  @override
  String get backupRestoreFailureRestartButton => 'إعادة تشغيل SoLab';

  @override
  String get backupRestoreFailureCopyButton => 'نسخ رمز التشخيص';

  @override
  String get backupRestoreFailureCopied => 'تم نسخ رمز التشخيص';

  @override
  String backupRestoreFailureDiagnostic(String code) {
    return 'رمز التشخيص: $code';
  }

  @override
  String get startupRecoveryMoreOptions => 'خيارات استرداد أخرى';

  @override
  String get startupRecoveryRepairButton => 'إصلاح وإعادة تشغيل';

  @override
  String get startupRecoveryExportButton => 'تصدير نسخة من بياناتي';

  @override
  String get startupRecoveryResetButton => 'إعادة تعيين البيانات';

  @override
  String get startupRecoveryBusy => 'جارٍ العمل…';

  @override
  String get startupRecoveryExportSucceeded => 'تم حفظ نسخة من بياناتك.';

  @override
  String get startupRecoveryExportFailed => 'تعذّر تصدير نسخة من بياناتك.';

  @override
  String get startupRecoveryRepairFailed =>
      'تعذّر على الإصلاح حل المشكلة. صدّر نسخة من بياناتك، ثم أعد التعيين.';

  @override
  String get startupRecoveryResetFailed =>
      'فشلت إعادة التعيين. أغلق SoLab تمامًا، ثم افتحه مجددًا.';

  @override
  String get startupRecoveryResetDialogTitle => 'إعادة تعيين كل البيانات؟';

  @override
  String get startupRecoveryResetDialogContent =>
      'سيؤدي هذا إلى حذف قاعدة بيانات SoLab على هذا الجهاز نهائيًا والبدء من جديد. إذا كنت قد تحتاج هذه البيانات، صدّر نسخة أولًا. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get startupRecoveryResetDialogConfirm =>
      'إعادة التعيين وإعادة التشغيل';

  @override
  String get startupRecoveryResetDialogCancel => 'إلغاء';

  @override
  String get startupRecoveryWhatFailed => 'ما الذي فشل';

  @override
  String get startupRecoveryStageLabel => 'المرحلة';

  @override
  String get startupRecoveryStageRestore => 'بوابة الاستعادة';

  @override
  String get startupRecoveryStageDatabase => 'بدء تشغيل قاعدة البيانات';

  @override
  String get startupRecoveryDiagnosticLabel => 'الرمز التشخيصي';

  @override
  String get startupRecoverySchemaLabel => 'إصدار قاعدة البيانات';

  @override
  String startupRecoverySchemaValue(String installed, int expected) {
    return '$installed على القرص · $expected متوقع في هذا البناء';
  }

  @override
  String get startupRecoveryAppVersionLabel => 'التطبيق';

  @override
  String get startupRecoveryUnknownValue => 'غير معروف';

  @override
  String get startupRecoveryCollecting => 'جارٍ جمع معلومات التشخيص…';

  @override
  String get startupRecoveryShowDetails => 'إظهار التفاصيل التقنية';

  @override
  String get startupRecoveryHideDetails => 'إخفاء التفاصيل التقنية';

  @override
  String get startupRecoveryCopyReport => 'نسخ التقرير الكامل';

  @override
  String get startupRecoveryReportCopied => 'تم نسخ التقرير الكامل';

  @override
  String get startupRecoveryShareReport => 'تصدير التقرير';

  @override
  String startupRecoveryReportStored(String path) {
    return 'تم حفظ نسخة من هذا التقرير في $path';
  }

  @override
  String startupRecoveryReportSaved(String path) {
    return 'تم حفظ التقرير في $path';
  }

  @override
  String get startupRecoveryReportShared => 'تم تصدير التقرير.';

  @override
  String get startupRecoveryReportSaveFailed => 'تعذّر تصدير التقرير.';

  @override
  String get startupRecoverySectionDataTitle => 'بياناتك';

  @override
  String get startupRecoverySectionDataBody =>
      'لم يُحذف أي شيء. احفظ نسخة في مكان آمن قبل تجربة أي مما يلي.';

  @override
  String startupRecoveryExportSavedTo(String path) {
    return 'تم حفظ نسخة من بياناتك في $path';
  }

  @override
  String get startupRecoverySectionRepairTitle => 'التشخيص والإصلاح';

  @override
  String get startupRecoverySectionRepairBody =>
      'فحص السلامة يقرأ قاعدة البيانات فقط. الإصلاح يمسح البيانات الوصفية المتبقية من تحديث متقطع ويعيد محاولة بدء التشغيل؛ ولا يحذف المحادثات أبدًا.';

  @override
  String get startupRecoveryIntegrityButton => 'فحص سلامة قاعدة البيانات';

  @override
  String get startupRecoveryIntegrityHealthy =>
      'لم يعثر SQLite على أي تلف في ملف قاعدة البيانات.';

  @override
  String startupRecoveryIntegrityDamaged(String detail) {
    return 'أبلغ SQLite عن مشاكل — $detail';
  }

  @override
  String get startupRecoveryIntegrityMissing =>
      'لم يُعثر على ملف قاعدة بيانات في مجلد البيانات.';

  @override
  String get startupRecoveryIntegrityFailed => 'تعذّر تشغيل فحص السلامة.';

  @override
  String get startupRecoveryDangerZone => 'منطقة الخطر';

  @override
  String get startupRecoveryDangerBody =>
      'إعادة التعيين تحذف قاعدة بيانات SoLab على هذا الجهاز نهائيًا. صدّر نسخة من بياناتك أولًا — فإعادة التعيين تدمر أيضًا الأدلة اللازمة لإصلاح المشكلة الأساسية.';

  @override
  String get startupRecoveryResetAcknowledge =>
      'لقد صدّرت نسخة، أو لا أحتاج هذه البيانات.';

  @override
  String get startupDatabaseUpdateRequiredTitle => 'حدّث SoLab للمتابعة';

  @override
  String get startupDatabaseUpdateRequiredContent =>
      'أُنشئت قاعدة بيانات المحادثة على هذا الجهاز بإصدار أحدث من SoLab ولا يمكن لهذا الإصدار فتحها. لم تتغير بياناتك. ثبّت أحدث إصدار من SoLab، ثم افتحه مجددًا.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeTitle =>
      'إذا كنت تحتاج إصدارًا أقدم';

  @override
  String get startupDatabaseUpdateRequiredDowngradeIntro =>
      'لا يمكن لهذا الإصدار فتح قاعدة البيانات على هذا الجهاز. إذا كان لا بد من الاستمرار في استخدام إصدار أقدم، اتبع الخطوات أدناه. لا تحذف البيانات هنا أو تكتب فوقها حتى تحصل على نسخة احتياطية.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep1 =>
      'ثبّت أحدث إصدار من SoLab وافتحه، ثم صدّر نسخة احتياطية من الإعدادات ← النسخ الاحتياطي.';

  @override
  String startupDatabaseUpdateRequiredDowngradeStep2(String url) {
    return 'افتح $url وحوّل تلك النسخة الاحتياطية إلى الإصدار الأقدم الذي تريد استخدامه.';
  }

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep3 =>
      'بعد التأكد من أن البيانات على هذا الجهاز محفوظة احتياطيًا، ثبّت الإصدار الأقدم واستورد النسخة المحوّلة.';

  @override
  String get startupDatabaseUpdateRequiredOpenTool => 'فتح أداة التحويل';

  @override
  String backupPageRestoreFailedMessage(String error) {
    return 'فشلت الاستعادة: $error';
  }

  @override
  String backupPageExportFailedMessage(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get backupPageOK => 'موافق';

  @override
  String get backupPageCancel => 'إلغاء';

  @override
  String get backupPageSelectImportMode => 'اختر وضع الاستيراد';

  @override
  String get backupPageSelectImportModeDescription =>
      'اختر وضع الاستعادة. يحدد مفتاحا المحادثة والملفات المكونات المشمولة.';

  @override
  String get backupPageOverwriteMode => 'استبدال كامل';

  @override
  String get backupPageOverwriteModeDescription =>
      'استبدال المكونات المحددة فقط؛ مع الاحتفاظ بالمكونات غير المحددة والإعدادات المحلية غير المرتبطة';

  @override
  String get backupPageMergeMode => 'دمج';

  @override
  String get backupPageMergeModeDescription =>
      'الاحتفاظ بالبيانات المحلية وإضافة بيانات النسخة الاحتياطية. يتم تخطي المحادثات المطابقة، وتتلقى المحادثات المتعارضة معرّفات جديدة.';

  @override
  String get backupPageRestore => 'استعادة';

  @override
  String get backupPageForwardCompatTitle => 'النسخة الاحتياطية من إصدار أحدث';

  @override
  String backupPageForwardCompatBody(int backupVersion, int currentVersion) {
    return 'أُنشئت هذه النسخة الاحتياطية بواسطة إصدار أحدث من SoLab (تنسيق البيانات $backupVersion؛ وهذا الإصدار يدعم $currentVersion)، ولا توضح ما إذا كانت الإصدارات الأقدم تستطيع قراءتها.\n\nيمكنك المتابعة: سيتم تخطي أي محتوى لا يتعرف عليه هذا الإصدار، ولن يتم تعديل ملف النسخة الاحتياطية نفسه. ولكن إذا غيّر الإصدار الأحدث طريقة تخزين البيانات الحالية، فقد يتم استيراد بعض المحتوى بشكل غير صحيح.\n\nالخيار الأكثر أمانًا هو تحديث SoLab أولًا.';
  }

  @override
  String get backupPageForwardCompatContinue => 'استيراد على أي حال';

  @override
  String get backupPageForwardCompatCancel => 'إلغاء';

  @override
  String get backupPageSchemaTooNewMessage =>
      'أُنشئت هذه النسخة الاحتياطية بواسطة إصدار أحدث من SoLab ولا يمكن لهذا الإصدار قراءتها. يرجى تحديث SoLab ثم المحاولة مجددًا.';

  @override
  String get backupPageBackupUploaded => 'تم رفع النسخة الاحتياطية';

  @override
  String get backupPageBackup => 'نسخة احتياطية';

  @override
  String get backupPageExporting => 'جارٍ التصدير...';

  @override
  String get backupProgressCancel => 'إلغاء';

  @override
  String get backupProgressCancelled => 'تم الإلغاء';

  @override
  String get backupProgressPreparing => 'جارٍ التحضير';

  @override
  String get backupProgressSnapshotting => 'جارٍ إنشاء لقطة لقاعدة البيانات';

  @override
  String get backupProgressPacking => 'جارٍ التغليف';

  @override
  String get backupProgressVerifying => 'جارٍ التحقق';

  @override
  String get backupProgressUploading => 'جارٍ الرفع';

  @override
  String get backupProgressDownloading => 'جارٍ التنزيل';

  @override
  String get backupProgressExtracting => 'جارٍ فك الضغط';

  @override
  String get backupProgressValidating => 'جارٍ التحقق من الصحة';

  @override
  String get backupProgressReadingSettings => 'جارٍ قراءة الإعدادات';

  @override
  String get backupProgressStaging => 'جارٍ التجهيز';

  @override
  String get backupProgressCommitting => 'جارٍ الحفظ';

  @override
  String get backupProgressImportingSessions => 'جارٍ استيراد الجلسات';

  @override
  String get backupProgressImportingMessages => 'جارٍ استيراد الرسائل';

  @override
  String get backupProgressMaterializingFiles => 'جارٍ كتابة الملفات';

  @override
  String get backupProgressListingRemote => 'جارٍ سرد النسخ الاحتياطية البعيدة';

  @override
  String get backupProgressFinalizing => 'جارٍ الإنهاء';

  @override
  String backupProgressBytes(String done, String total) {
    return '$done / $total';
  }

  @override
  String backupProgressItems(String done, String total) {
    return '$done / $total';
  }

  @override
  String get backupPageExportToFile => 'تصدير إلى ملف';

  @override
  String get backupExportSecretsWarningTitle =>
      'النسخة الاحتياطية لا تتضمن الأسرار';

  @override
  String get backupExportSecretsWarning =>
      'هذه النسخة الاحتياطية لا تتضمن مفاتيح API أو رموز الوصول أو كلمات المرور. ستحتاج إلى إعادة إدخالها بعد الاستعادة. احتفظ بملف النسخة الاحتياطية في مكان آمن ولا تشاركه مع الآخرين.';

  @override
  String get backupPageExportToFileSubtitle => 'تصدير بيانات التطبيق إلى ملف';

  @override
  String get backupPageImportBackupFile => 'استيراد ملف نسخة احتياطية';

  @override
  String get backupPageImportBackupFileSubtitle =>
      'استيراد ملف نسخة احتياطية محلي';

  @override
  String get backupPageImportFromOtherApps => 'استيراد من تطبيقات أخرى';

  @override
  String get backupPageNotSupportedYet => 'غير مدعوم بعد';

  @override
  String get backupPageRemoteBackups => 'نسخ احتياطية بعيدة';

  @override
  String get backupPageNoBackups => 'لا توجد نسخ احتياطية';

  @override
  String get backupPageRestoreTooltip => 'استعادة';

  @override
  String get backupPageDeleteTooltip => 'حذف';

  @override
  String get backupPageDeleteConfirmTitle => 'تأكيد الحذف';

  @override
  String backupPageDeleteConfirmContent(Object name) {
    return 'هل أنت متأكد من حذف النسخة الاحتياطية البعيدة «$name»؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get backupPageBackupManagement => 'إدارة النسخ الاحتياطية';

  @override
  String get backupPageWebDavBackup => 'نسخة WebDAV الاحتياطية';

  @override
  String get backupPageWebDavServerSettings => 'إعدادات خادم WebDAV';

  @override
  String get backupPageS3Backup => 'نسخة S3 الاحتياطية';

  @override
  String get backupPageS3ServerSettings => 'إعدادات S3';

  @override
  String get backupPageS3Endpoint => 'نقطة النهاية';

  @override
  String get backupPageS3Region => 'المنطقة';

  @override
  String get backupPageS3Bucket => 'الحاوية';

  @override
  String get backupPageS3AccessKeyId => 'معرّف مفتاح الوصول';

  @override
  String get backupPageS3SecretAccessKey => 'مفتاح الوصول السري';

  @override
  String get backupPageS3SessionToken => 'رمز الجلسة (اختياري)';

  @override
  String get backupPageS3Prefix => 'البادئة';

  @override
  String get backupPageS3PathStyle => 'العنونة بنمط المسار';

  @override
  String get backupPageUserAgent => 'User-Agent';

  @override
  String get backupPageUserAgentHint => 'اختياري';

  @override
  String get backupPageSave => 'حفظ';

  @override
  String get backupPageBackupNow => 'نسخ احتياطي الآن';

  @override
  String get backupPageLocalBackup => 'نسخة احتياطية محلية';

  @override
  String get backupPageImportFromCherryStudio => 'استيراد من Cherry Studio';

  @override
  String backupPageCherryStudioUnsupportedBackupVersion(String version) {
    return 'تستخدم هذه النسخة الاحتياطية تنسيق Cherry Studio الإصدار $version، ولا يستطيع SoLab استيراده بعد. صدّر من Cherry Studio v1 بدلًا من ذلك، أو انتظر تحديث SoLab الذي يدعم نسخ Cherry Studio v2 الاحتياطية.';
  }

  @override
  String get backupPageImportFromChatbox => 'استيراد من Chatbox';

  @override
  String get backupReminderSectionTitle => 'تذكير بالنسخ الاحتياطي';

  @override
  String get backupReminderEnableTitle => 'ذكّرني بالنسخ الاحتياطي';

  @override
  String get backupReminderFrequencyTitle => 'التكرار';

  @override
  String get backupReminderTimeTitle => 'وقت التذكير';

  @override
  String get backupReminderTimeInputHint => 'HH:mm';

  @override
  String get backupReminderTimeInvalid => 'أدخل وقتًا بين 00:00 و23:59.';

  @override
  String get backupReminderLastBackupTitle => 'آخر نسخة احتياطية';

  @override
  String get backupReminderNextReminderTitle => 'التذكير التالي';

  @override
  String get backupReminderNever => 'أبدًا';

  @override
  String get backupReminderDisabled => 'متوقف';

  @override
  String get backupReminderDueNow => 'مستحق الآن';

  @override
  String get backupReminderEveryDay => 'كل يوم';

  @override
  String get backupReminderEveryThreeDays => 'كل 3 أيام';

  @override
  String get backupReminderEveryWeek => 'كل أسبوع';

  @override
  String get backupReminderEveryFourteenDays => 'كل 14 يومًا';

  @override
  String get backupReminderEveryMonth => 'كل شهر';

  @override
  String backupReminderCustomDays(int days) {
    return 'كل $days أيام';
  }

  @override
  String get backupReminderCustomOption => 'مخصص...';

  @override
  String get backupReminderCustomDialogTitle => 'تكرار مخصص';

  @override
  String get backupReminderCustomDialogDescription =>
      'أدخل عدد الأيام الفاصلة بين تذكيرات النسخ الاحتياطي.';

  @override
  String get backupReminderCustomDaysLabel => 'الأيام';

  @override
  String get backupReminderCustomDaysInvalid => 'أدخل رقمًا بين 1 و365.';

  @override
  String get backupReminderSidebarTitle => 'تذكير بالنسخ الاحتياطي';

  @override
  String get backupReminderSidebarSubtitle =>
      'حان موعد النسخ الاحتياطي الذي حددته.';

  @override
  String get backupReminderSidebarAction => 'الانتقال إلى النسخ الاحتياطي';

  @override
  String get backupReminderSnoozeTooltip => 'ذكّرني لاحقًا';

  @override
  String get chatHistoryPageTitle => 'سجل المحادثة';

  @override
  String get chatHistoryPageSearchTooltip => 'بحث';

  @override
  String get chatHistoryPageDeleteAllTooltip => 'حذف غير المثبّتة';

  @override
  String get chatHistoryPageDeleteAllDialogTitle =>
      'حذف المحادثات غير المثبّتة';

  @override
  String get chatHistoryPageDeleteAllDialogContent =>
      'حذف كل محادثة غير مثبّتة لهذا المساعد؟ تبقى المحادثات المثبّتة في مكانها.';

  @override
  String get chatHistoryPageCancel => 'إلغاء';

  @override
  String get chatHistoryPageDelete => 'حذف';

  @override
  String get chatHistoryPageDeletedAllSnackbar =>
      'تم حذف المحادثات غير المثبّتة';

  @override
  String get chatHistoryPageSearchHint => 'بحث في المحادثات';

  @override
  String get chatHistoryPageNoConversations => 'لا توجد محادثات';

  @override
  String get chatHistoryPagePinnedSection => 'مثبّتة';

  @override
  String get chatHistoryPagePin => 'تثبيت';

  @override
  String get chatHistoryPagePinned => 'مثبّتة';

  @override
  String get messageEditPageTitle => 'تعديل الرسالة';

  @override
  String get messageEditPageSave => 'حفظ';

  @override
  String get messageEditPageSaveAndSend => 'حفظ وإرسال';

  @override
  String get messageEditPageHint => 'أدخل الرسالة…';

  @override
  String get userMessageEditSaveOnly => 'حفظ فقط';

  @override
  String get userMessageEditUnsupportedSnackbar =>
      'هذا المحتوى لا يدعم التحرير';

  @override
  String get userMessageEditOverwriteTitle => 'تنبيه';

  @override
  String get userMessageEditOverwriteContent =>
      'سيؤدي التحرير إلى الكتابة فوق الإدخال الحالي. هل تريد الكتابة فوقه؟';

  @override
  String get selectCopyPageTitle => 'تحديد ونسخ';

  @override
  String get selectCopyPageCopyAll => 'نسخ الكل';

  @override
  String get selectCopyPageCopiedAll => 'تم نسخ الكل';

  @override
  String get bottomToolsSheetCamera => 'الكاميرا';

  @override
  String get bottomToolsSheetPhotos => 'الصور';

  @override
  String get bottomToolsSheetUpload => 'رفع ملف';

  @override
  String get bottomToolsSheetClearContext => 'مسح السياق';

  @override
  String get compressContext => 'ضغط السياق';

  @override
  String get compressContextDesc => 'لخّص وابدأ محادثة جديدة';

  @override
  String get clearContextDesc => 'وضع علامة لحد السياق';

  @override
  String contextCompactAutoState(int percent) {
    return 'الضغط التلقائي مفعّل · عند $percent٪ من النافذة';
  }

  @override
  String get contextAutoCompactTitle => 'الضغط التلقائي';

  @override
  String get contextAutoCompactDesc =>
      'اضغط السجل قبل الإرسال عند بلوغ استخدام السياق الحدّ (يستخدم النموذج)';

  @override
  String get contextAutoCompactThreshold => 'حدّ التفعيل';

  @override
  String contextAutoCompactEnabledState(int percent) {
    return 'مفعّل · عند $percent٪ من النافذة';
  }

  @override
  String get contextAutoCompactDisabledState => 'معطّل';

  @override
  String contextAutoRetryEnabledState(int count) {
    return 'مفعّل · حتى $count محاولات إعادة';
  }

  @override
  String get contextAutoRetryDisabledState => 'معطّل';

  @override
  String chatUsageTokens(String value) {
    return '$value tok';
  }

  @override
  String chatUsageContext(Object used, Object window) {
    return '$used / $window';
  }

  @override
  String chatUsageCumulative(Object value) {
    return 'إجمالي $value tok';
  }

  @override
  String chatUsageCacheHit(String percent) {
    return 'إصابة التخزين المؤقت $percent%';
  }

  @override
  String chatUsageContextPercent(int percent) {
    return '$percent%';
  }

  @override
  String get contextAutoRetryTitle => 'إعادة الاتصال التلقائية';

  @override
  String get contextAutoRetryDesc =>
      'إعادة المحاولة تلقائيًا عند انقطاع الشبكة أو انشغال المزود (3 افتراضيًا)';

  @override
  String get contextAutoRetryAttempts => 'محاولات الإعادة';

  @override
  String contextAutoRetryTimes(int count) {
    return '$count مرات';
  }

  @override
  String get contextManagement => 'إدارة السياق';

  @override
  String get compressingContext => 'جارٍ ضغط السياق...';

  @override
  String get compressContextFailed => 'فشل ضغط السياق';

  @override
  String get compressContextNoMessages => 'لا توجد رسائل لضغطها';

  @override
  String get compressContextNoConversation => 'لا توجد محادثة لضغطها';

  @override
  String get compressContextNoModel => 'لم يتم تكوين نموذج ضغط';

  @override
  String get compressContextEmptySummary => 'أعاد الضغط ملخصًا فارغًا';

  @override
  String get compressContextOptionsTitle => 'ضغط السياق';

  @override
  String get compressContextOptionsDesc =>
      'اختر الجزء من المحادثة الحالية الذي يُرسل إلى نموذج الضغط.';

  @override
  String get compressContextKeepStart => 'البداية';

  @override
  String get compressContextKeepRecent => 'الأخيرة';

  @override
  String get compressContextUnlimited => 'غير محدود';

  @override
  String get compressContextMaxCharsLabel => 'الأحرف';

  @override
  String get compressContextInvalidLimit => 'أدخل عدد أحرف موجبًا';

  @override
  String get compressContextStartButton => 'ضغط';

  @override
  String get compressContextModelLabel => 'النموذج';

  @override
  String get compressContextModelUnset => 'حدّد نموذجًا';

  @override
  String get compressContextKeepRecentMessages => 'الاحتفاظ بـ N';

  @override
  String get compressContextKeepCountLabel => 'الاحتفاظ بالرسائل الأخيرة';

  @override
  String get compressContextKeepAllMessages =>
      'الاحتفاظ بهذا العدد يغطي جميع الرسائل — لا يوجد ما يمكن ضغطه';

  @override
  String compressContextEstimatePreview(
    int summarized,
    int kept,
    int minTokens,
    int maxTokens,
    int totalTokens,
  ) {
    return 'تلخيص $summarized من الأحرف، والاحتفاظ بـ $kept من الأحرف حرفيًا ← نحو $minTokens–$maxTokens من الرموز (الأصل نحو $totalTokens من الرموز)';
  }

  @override
  String get bottomToolsSheetLearningMode => 'وضع التعلم';

  @override
  String get bottomToolsSheetLearningModeDescription =>
      'يساعدك على التعلم خطوة بخطوة';

  @override
  String get bottomToolsSheetConfigurePrompt => 'تكوين الموجّه';

  @override
  String get bottomToolsSheetPrompt => 'الموجّه';

  @override
  String get bottomToolsSheetPromptHint => 'أدخل نص الموجّه المراد حقنه';

  @override
  String get bottomToolsSheetResetDefault => 'إعادة تعيين إلى الافتراضي';

  @override
  String get bottomToolsSheetSave => 'حفظ';

  @override
  String get bottomToolsSheetOcr => 'التعرف على النصوص (OCR)';

  @override
  String get messageMoreSheetTitle => 'إجراءات أخرى';

  @override
  String get messageMoreSheetSelectCopy => 'تحديد ونسخ';

  @override
  String get messageMoreSheetRenderWebView => 'عرض كصفحة ويب';

  @override
  String get messageMoreSheetNotImplemented => 'غير مُنفَّذ بعد';

  @override
  String get messageMoreSheetEdit => 'تعديل';

  @override
  String get messageMoreSheetShare => 'مشاركة';

  @override
  String get messageMoreSheetSelectMessages => 'تحديد الرسائل';

  @override
  String get messageMoreSheetCreateBranch => 'إنشاء فرع';

  @override
  String get messageMoreSheetDelete => 'حذف هذه النسخة';

  @override
  String get messageMoreSheetDeleteAllVersions => 'حذف كل النسخ';

  @override
  String get reasoningBudgetSheetTitle => 'قوة سلسلة الاستدلال';

  @override
  String get reasoningLevelSheetTitle => 'الاستدلال';

  @override
  String get reasoningLevelAuto => 'تلقائي';

  @override
  String get reasoningLevelAutoSubtitle =>
      'يستخدم الإعداد الافتراضي للنموذج أو المزود';

  @override
  String get reasoningLevelOff => 'إيقاف';

  @override
  String get reasoningLevelOffSubtitle => 'أوقف الاستدلال وأجب مباشرة';

  @override
  String get reasoningLevelMinimal => 'الحد الأدنى';

  @override
  String get reasoningLevelMinimalSubtitle =>
      'استخدم أخف قدر من الاستدلال للإجابة عن الأسئلة';

  @override
  String get reasoningLevelLow => 'منخفض';

  @override
  String get reasoningLevelLowSubtitle =>
      'استخدم قدرًا خفيفًا من الاستدلال للإجابة عن الأسئلة';

  @override
  String get reasoningLevelMedium => 'متوسط';

  @override
  String get reasoningLevelMediumSubtitle =>
      'استخدم قدرًا معتدلًا من الاستدلال للإجابة عن الأسئلة';

  @override
  String get reasoningLevelHigh => 'مرتفع';

  @override
  String get reasoningLevelHighSubtitle =>
      'استخدم قدرًا كبيرًا من الاستدلال للأسئلة المعقدة';

  @override
  String get reasoningLevelXhigh => 'مرتفع جدًا';

  @override
  String get reasoningLevelXhighSubtitle =>
      'استخدم عمق استدلال عالٍ جدًا للمسائل الأصعب';

  @override
  String get reasoningLevelMax => 'الأقصى';

  @override
  String get reasoningLevelMaxSubtitle =>
      'استخدم أقصى عمق استدلال للمسائل الأصعب';

  @override
  String get reasoningLevelFollowModelDefaultSubtitle =>
      'استخدم الإعداد الافتراضي للنموذج عندما لا يحدد المساعد واحدًا';

  @override
  String get reasoningLevelNoReasoning => 'هذا النموذج لا يدعم الاستدلال';

  @override
  String get reasoningLevelCustomBudget => 'ميزانية استدلال مخصصة';

  @override
  String get reasoningLevelCustomBudgetHint => 'ميزانية الرموز، مثال: 2048';

  @override
  String get reasoningLevelCompactMin => 'الأدنى';

  @override
  String get reasoningLevelCompactLow => 'منخفض';

  @override
  String get reasoningLevelCompactMid => 'متوسط';

  @override
  String get reasoningLevelCompactHigh => 'مرتفع';

  @override
  String get reasoningLevelCompactXhigh => 'مرتفع جدًا';

  @override
  String get reasoningLevelCompactMax => 'الأقصى';

  @override
  String reasoningLevelBudgetTokens(String budget) {
    return '$budget من الرموز';
  }

  @override
  String chatMessageWidgetFileNotFound(String fileName) {
    return 'الملف غير موجود: $fileName';
  }

  @override
  String chatMessageWidgetCannotOpenFile(String message) {
    return 'تعذّر فتح الملف: $message';
  }

  @override
  String chatMessageWidgetOpenFileError(String error) {
    return 'فشل فتح الملف: $error';
  }

  @override
  String get chatMessageWidgetCopiedToClipboard => 'تم النسخ إلى الحافظة';

  @override
  String get chatMessageWidgetResendTooltip => 'إعادة الإرسال';

  @override
  String get chatMessageWidgetMoreTooltip => 'المزيد';

  @override
  String get chatMessageWidgetThinking => 'جارٍ التفكير...';

  @override
  String get chatMessageWidgetTranslation => 'الترجمة';

  @override
  String get chatMessageWidgetTranslating => 'جارٍ الترجمة...';

  @override
  String get chatMessageWidgetCitationNotFound =>
      'تعذّر العثور على مصدر الاقتباس';

  @override
  String chatMessageWidgetCannotOpenUrl(String url) {
    return 'تعذّر فتح الرابط: $url';
  }

  @override
  String get chatMessageWidgetOpenLinkError => 'فشل فتح الرابط';

  @override
  String get chatMessageWidgetAttachmentUnavailable => 'المرفق غير متاح';

  @override
  String chatMessageWidgetCitationsTitle(int count) {
    return 'الاقتباسات ($count)';
  }

  @override
  String get chatMessageWidgetSearchResultsTitle => 'نتائج البحث';

  @override
  String get chatMessageWidgetCitationSourcesTitle => 'مصادر الاقتباس';

  @override
  String get chatMessageWidgetRegenerateTooltip => 'إعادة التوليد';

  @override
  String get chatMessageWidgetRegenerateConfirmTitle => 'تأكيد إعادة التوليد';

  @override
  String get chatMessageWidgetRegenerateConfirmContent =>
      'إعادة التوليد تحدّث هذه الرسالة فقط وتبقي الرسائل التي بعدها. متابعة؟';

  @override
  String get chatMessageWidgetRegenerateConfirmDeleteTrailingContent =>
      'ستؤدي إعادة التوليد إلى حذف جميع الرسائل التي بعد هذه الرسالة ولا يمكن التراجع عن ذلك. متابعة؟';

  @override
  String get chatMessageWidgetRegenerateConfirmCancel => 'إلغاء';

  @override
  String get chatMessageWidgetRegenerateConfirmOk => 'إعادة التوليد';

  @override
  String get chatMessageWidgetStopTooltip => 'إيقاف';

  @override
  String get chatMessageWidgetSpeakTooltip => 'قراءة بصوت عالٍ';

  @override
  String get chatMessageWidgetTranslateTooltip => 'ترجمة';

  @override
  String get chatMessageWidgetBuiltinSearchHideNote =>
      'إخفاء بطاقات أداة البحث المدمجة';

  @override
  String get chatMessageWidgetDeepThinking => 'تفكير عميق';

  @override
  String chatMessageWidgetWebSearch(String query) {
    return 'بحث على الويب: $query';
  }

  @override
  String get chatMessageWidgetBuiltinSearch => 'بحث مدمج';

  @override
  String get chatMessageWidgetReadClipboard => 'قراءة الحافظة';

  @override
  String get chatMessageWidgetWriteClipboard => 'كتابة إلى الحافظة';

  @override
  String get chatMessageWidgetSpeakingTitle => 'جارٍ القراءة:';

  @override
  String chatMessageWidgetSpeakText(String text) {
    return 'جارٍ القراءة: $text';
  }

  @override
  String get chatMessageWidgetMemoryRead => 'قراءة الذاكرة';

  @override
  String get chatMessageWidgetMemoryUpdate => 'تحديث الذاكرة';

  @override
  String get chatMessageWidgetMemorySearchProfile => 'بحث في الذاكرة';

  @override
  String get chatMessageWidgetMemoryEdit => 'تعديل الذاكرة';

  @override
  String get chatMessageWidgetMemoryDelete => 'حذف الذاكرة';

  @override
  String get chatMessageWidgetUpdateUserProfile =>
      'تحديث الملف الشخصي للمستخدم';

  @override
  String get chatMessageWidgetChatSearch => 'بحث في المحادثات السابقة';

  @override
  String get chatMessageWidgetCreateMemory => 'إنشاء ذاكرة';

  @override
  String chatMessageWidgetToolCall(String name) {
    return 'استدعاء أداة: $name';
  }

  @override
  String chatMessageWidgetToolResult(String name) {
    return 'نتيجة الأداة: $name';
  }

  @override
  String get chatMessageWidgetNoResultYet => '(لا توجد نتيجة بعد)';

  @override
  String get chatMessageWidgetArguments => 'الوسائط';

  @override
  String get chatMessageWidgetResult => 'النتيجة';

  @override
  String get chatMessageWidgetImages => 'الصور';

  @override
  String chatMessageWidgetCitationsCount(int count) {
    return '$count اقتباسات';
  }

  @override
  String chatSelectionSelectedCountTitle(int count) {
    return 'تم تحديد $count رسالة';
  }

  @override
  String get chatSelectionExportTxt => 'TXT';

  @override
  String get chatSelectionExportMd => 'MD';

  @override
  String get chatSelectionExportImage => 'صورة';

  @override
  String get chatSelectionThinkingTools => 'أدوات التفكير';

  @override
  String get chatSelectionThinkingContent => 'محتوى التفكير';

  @override
  String get chatSelectionDeleteSelected => 'حذف المحدد';

  @override
  String get chatSelectionSelectMessagesToDelete =>
      'يرجى تحديد الرسائل المراد حذفها';

  @override
  String chatSelectionDeleteSelectedConfirm(int count) {
    return 'حذف $count نسخة محددة؟ لا يمكن التراجع عن ذلك.';
  }

  @override
  String chatSelectionDeleteSelectedAllVersionsConfirm(int count) {
    return 'حذف جميع نسخ $count رسالة محددة؟ لا يمكن التراجع عن ذلك.';
  }

  @override
  String get messageExportSheetAssistant => 'مساعد';

  @override
  String get messageExportSheetDefaultTitle => 'محادثة جديدة';

  @override
  String get messageExportSheetExporting => 'جارٍ التصدير…';

  @override
  String messageExportSheetExportFailed(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String messageExportSheetExportedAs(String filename) {
    return 'تم التصدير باسم $filename';
  }

  @override
  String get displaySettingsPageEnableDollarLatexTitle => 'عرض \$...\$ المضمّن';

  @override
  String get displaySettingsPageEnableDollarLatexSubtitle =>
      'عرض الصيغ الرياضية المضمّنة داخل \$...\$';

  @override
  String get displaySettingsPageEnableMathTitle => 'عرض الصيغ الرياضية';

  @override
  String get displaySettingsPageEnableMathSubtitle =>
      'عرض صيغ LaTeX الرياضية (مضمّنة وكتل)';

  @override
  String get displaySettingsPageEnableUserMarkdownTitle =>
      'عرض رسائل المستخدم بصيغة Markdown';

  @override
  String get displaySettingsPageEnableReasoningMarkdownTitle =>
      'عرض الاستدلال (التفكير) بصيغة Markdown';

  @override
  String get displaySettingsPageEnableAssistantMarkdownTitle =>
      'عرض رسائل المساعد بصيغة Markdown';

  @override
  String get displaySettingsPageMobileCodeBlockWrapTitle =>
      'التفاف كتل التعليمات البرمجية في الجوال';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockTitle =>
      'طي كتل التعليمات البرمجية تلقائيًا';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesTitle =>
      'حد الطي التلقائي';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesUnit => 'سطر';

  @override
  String get displaySettingsPageCollapseLongUserMessagesTitle =>
      'طي الرسائل الطويلة';

  @override
  String get displaySettingsPageCollapseLongUserMessagesSubtitle =>
      'اطوِ رسائل المستخدم التي تتجاوز الحد خلف زر توسيع';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsTitle => 'حد الطي';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsUnit => 'حرف';

  @override
  String get chatMessageExpandLongText => 'توسيع';

  @override
  String get chatMessageCollapseLongText => 'طي';

  @override
  String get messageExportSheetFormatTitle => 'تنسيق التصدير';

  @override
  String get messageExportSheetMarkdown => 'Markdown';

  @override
  String get messageExportSheetSingleMarkdownSubtitle =>
      'تصدير هذه الرسالة كملف Markdown';

  @override
  String get messageExportSheetBatchMarkdownSubtitle =>
      'تصدير الرسائل المحددة كملف Markdown';

  @override
  String get messageExportSheetPlainText => 'نص عادي';

  @override
  String get messageExportSheetSingleTxtSubtitle =>
      'تصدير هذه الرسالة كملف TXT';

  @override
  String get messageExportSheetBatchTxtSubtitle =>
      'تصدير الرسائل المحددة كملف TXT';

  @override
  String get messageExportSheetExportImage => 'تصدير كصورة';

  @override
  String get messageExportSheetSingleExportImageSubtitle =>
      'تحويل هذه الرسالة إلى صورة PNG';

  @override
  String get messageExportSheetBatchExportImageSubtitle =>
      'تحويل الرسائل المحددة إلى صورة PNG';

  @override
  String get messageExportSheetShowThinkingAndToolCards =>
      'إظهار بطاقات التفكير العميق والأدوات';

  @override
  String get messageExportSheetShowThinkingContent => 'إظهار محتوى التفكير';

  @override
  String get messageExportThinkingContentLabel => 'محتوى التفكير';

  @override
  String get messageExportSheetDateTimeWithSecondsPattern =>
      'yyyy-MM-dd HH:mm:ss';

  @override
  String get exportDisclaimerAiGenerated =>
      'المحتوى مولّد بواسطة الذكاء الاصطناعي. يرجى التحقق بعناية.';

  @override
  String get imagePreviewSheetSaveImage => 'حفظ الصورة';

  @override
  String get imagePreviewSheetSaveSuccess => 'تم الحفظ في المعرض';

  @override
  String imagePreviewSheetSaveFailed(String error) {
    return 'فشل الحفظ: $error';
  }

  @override
  String get sideDrawerMenuRename => 'إعادة تسمية';

  @override
  String get sideDrawerMenuPin => 'تثبيت';

  @override
  String get sideDrawerMenuUnpin => 'إلغاء التثبيت';

  @override
  String get sideDrawerMenuRegenerateTitle => 'إعادة توليد العنوان';

  @override
  String get sideDrawerMenuCopy => 'نسخ';

  @override
  String get sideDrawerMenuMoveTo => 'نقل إلى';

  @override
  String get sideDrawerMenuDelete => 'حذف';

  @override
  String get sideDrawerMenuSelect => 'تحديد متعدد';

  @override
  String sideDrawerSelectionTitle(int count) {
    return 'تم تحديد $count عناصر';
  }

  @override
  String get sideDrawerSelectionSelectAll => 'تحديد الكل';

  @override
  String get sideDrawerSelectionDeselectAll => 'إلغاء تحديد الكل';

  @override
  String get sideDrawerSelectionPin => 'تثبيت';

  @override
  String get sideDrawerSelectionUnpin => 'إلغاء التثبيت';

  @override
  String get sideDrawerSelectionMove => 'نقل';

  @override
  String get sideDrawerSelectionDelete => 'حذف';

  @override
  String get sideDrawerSelectionDeleteConfirmTitle => 'حذف المحادثات';

  @override
  String sideDrawerSelectionDeleteConfirmContent(int count) {
    return 'حذف $count محادثات؟';
  }

  @override
  String sideDrawerDeleteSelectedSnackbar(int count) {
    return 'تم حذف $count محادثات';
  }

  @override
  String sideDrawerMoveSelectedSnackbar(int count) {
    return 'تم نقل $count محادثات';
  }

  @override
  String sideDrawerDeleteSnackbar(String title) {
    return 'تم حذف «$title»';
  }

  @override
  String get sideDrawerRenameHint => 'أدخل الاسم الجديد';

  @override
  String get sideDrawerCancel => 'إلغاء';

  @override
  String get sideDrawerOK => 'موافق';

  @override
  String get sideDrawerSave => 'حفظ';

  @override
  String get sideDrawerGreetingMorning => 'صباح الخير 👋';

  @override
  String get sideDrawerGreetingNoon => 'نهارك سعيد 👋';

  @override
  String get sideDrawerGreetingAfternoon => 'طاب يومك 👋';

  @override
  String get sideDrawerGreetingEvening => 'مساء الخير 👋';

  @override
  String get sideDrawerDateToday => 'اليوم';

  @override
  String get sideDrawerDateYesterday => 'أمس';

  @override
  String get sideDrawerDateShortPattern => 'MMM d';

  @override
  String get sideDrawerDateFullPattern => 'MMM d, yyyy';

  @override
  String get sideDrawerSearchHint => 'البحث في المساعد الحالي';

  @override
  String get sideDrawerSearchAssistantsHint => 'البحث في المساعدين';

  @override
  String get sideDrawerTopicSearchModeLabel => 'وضع المواضيع';

  @override
  String get sideDrawerGlobalSearchModeLabel => 'الوضع العام';

  @override
  String get sideDrawerSearchModeSwipeToTopicHint =>
      'مرّر شريط البحث للبحث في المواضيع';

  @override
  String get sideDrawerSearchModeSwipeToGlobalHint =>
      'مرّر شريط البحث للبحث العام';

  @override
  String get sideDrawerGlobalSearchHint => 'البحث في كل الجلسات';

  @override
  String get sideDrawerGlobalSearchEmptyHint => 'ابحث في العناوين والرسائل';

  @override
  String get sideDrawerGlobalSearchNoResults => 'لا توجد جلسات مطابقة';

  @override
  String sideDrawerGlobalSearchResultCount(int count) {
    return '$count نتائج';
  }

  @override
  String sideDrawerUpdateTitle(String version) {
    return 'إصدار جديد: $version';
  }

  @override
  String sideDrawerUpdateTitleWithBuild(String version, int build) {
    return 'إصدار جديد: $version ($build)';
  }

  @override
  String get sideDrawerLinkCopied => 'تم نسخ الرابط';

  @override
  String get sideDrawerPinnedLabel => 'مثبّت';

  @override
  String get sideDrawerHistory => 'السجل';

  @override
  String get sideDrawerSettings => 'الإعدادات';

  @override
  String get sideDrawerChooseAssistantTitle => 'اختيار مساعد';

  @override
  String get sideDrawerChooseImage => 'اختيار صورة';

  @override
  String get sideDrawerChooseEmoji => 'اختيار رمز تعبيري';

  @override
  String get sideDrawerEnterLink => 'إدخال رابط';

  @override
  String get sideDrawerImportFromQQ => 'الاستيراد من QQ';

  @override
  String get sideDrawerReset => 'إعادة تعيين';

  @override
  String get providerAvatarChooseBuiltInIcon => 'اختيار أيقونة مدمجة';

  @override
  String get providerAvatarIconDialogTitle => 'اختيار أيقونة مدمجة';

  @override
  String get providerAvatarIconSearchHint => 'البحث في الأيقونات';

  @override
  String get providerAvatarIconNoResults => 'لم يتم العثور على أيقونات';

  @override
  String get providerAvatarInputLobehubIcon => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarChooseLobehubIcon => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarLobehubDialogTitle => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarLobehubDialogHint =>
      'أدخل اسم أيقونة LobeHub، مثال: openai';

  @override
  String get sideDrawerEmojiDialogTitle => 'اختيار رمز تعبيري';

  @override
  String get sideDrawerEmojiDialogHint => 'اكتب أو الصق أي رمز تعبيري';

  @override
  String get sideDrawerImageUrlDialogTitle => 'إدخال رابط الصورة';

  @override
  String get sideDrawerImageUrlDialogHint =>
      'مثال: https://example.com/avatar.png';

  @override
  String get sideDrawerQQAvatarDialogTitle => 'الاستيراد من QQ';

  @override
  String get sideDrawerQQAvatarInputHint => 'أدخل رقم QQ (5–12 رقمًا)';

  @override
  String get sideDrawerQQAvatarFetchFailed =>
      'تعذّر جلب صورة QQ عشوائية. يُرجى المحاولة مجددًا.';

  @override
  String get sideDrawerRandomQQ => 'QQ عشوائي';

  @override
  String get sideDrawerGalleryOpenError =>
      'تعذّر فتح المعرض. جرّب إدخال رابط صورة.';

  @override
  String get sideDrawerGeneralImageError => 'حدث خطأ ما. جرّب إدخال رابط صورة.';

  @override
  String get sideDrawerSetNicknameTitle => 'تعيين لقب';

  @override
  String get sideDrawerNicknameLabel => 'اللقب';

  @override
  String get sideDrawerNicknameHint => 'أدخل اللقب الجديد';

  @override
  String get sideDrawerRename => 'إعادة تسمية';

  @override
  String get chatInputBarHint => 'اكتب رسالة للذكاء الاصطناعي';

  @override
  String get chatInputBarSelectModelTooltip => 'اختيار النموذج';

  @override
  String get chatInputBarOnlineSearchTooltip => 'بحث على الإنترنت';

  @override
  String get chatInputBarReasoningStrengthTooltip => 'قوة الاستدلال';

  @override
  String get chatInputBarMcpServersTooltip => 'خوادم MCP';

  @override
  String get chatInputBarToolsTooltip => 'الأدوات';

  @override
  String get chatInputBarMoreTooltip => 'إضافة';

  @override
  String get chatInputBarVoiceInputTooltip => 'إدخال صوتي';

  @override
  String get chatInputBarVoiceCancelTooltip => 'تجاهل التسجيل';

  @override
  String get chatInputBarVoiceStopTooltip => 'إيقاف وتحويل إلى نص';

  @override
  String get chatInputBarVoiceSendTooltip => 'تحويل إلى نص وإرسال';

  @override
  String get chatInputBarVoiceTranscribing => 'جارٍ التعرّف…';

  @override
  String get chatInputBarVoiceAttachAudioTooltip => 'إيقاف وحفظ كصوت';

  @override
  String get chatInputBarVoiceSendAudioTooltip => 'إرسال التسجيل';

  @override
  String get chatInputBarVoiceSavingAudio => 'جارٍ حفظ الصوت…';

  @override
  String get audioClipPlayTooltip => 'تشغيل الصوت';

  @override
  String get audioClipPauseTooltip => 'إيقاف مؤقت';

  @override
  String get audioClipPlaybackFailed => 'تعذّر تشغيل هذا الصوت';

  @override
  String get chatInputBarImageProcessing => 'جارٍ معالجة الصورة';

  @override
  String get chatInputBarImageMode => 'وضع الصور';

  @override
  String get chatInputBarDisableImageModeTooltip => 'إيقاف وضع الصور';

  @override
  String get chatInputBarQueuedPending => 'في قائمة الانتظار للإرسال';

  @override
  String get chatInputBarQueuedCancel => 'إلغاء قائمة الانتظار';

  @override
  String get subagentRunCancel => 'إيقاف هذا الوكيل الفرعي';

  @override
  String get subagentRunCancelling => 'جارٍ الإيقاف…';

  @override
  String get subagentCardTitle => 'وكيل فرعي';

  @override
  String get subagentCardTeamTitle => 'فريق الخبراء';

  @override
  String subagentCardSteps(int steps) {
    return '$steps من الخطوات';
  }

  @override
  String subagentCardToolsUsed(String tools) {
    return 'الأدوات: $tools';
  }

  @override
  String get subagentCardNoConclusion => 'لم يتم إرجاع خلاصة';

  @override
  String get subagentCardStatusOk => 'تم';

  @override
  String get subagentCardStatusTimeout => 'انتهت المهلة';

  @override
  String get subagentCardStatusCancelled => 'أُلغيت';

  @override
  String get subagentCardStatusFailed => 'فشلت';

  @override
  String subagentCardMembersProgress(int done, int total) {
    return 'اكتمل $done/$total من الأعضاء';
  }

  @override
  String get workflowTitle => 'سير العمل';

  @override
  String get workflowGenerateTitle => 'توليد سير عمل بالذكاء الاصطناعي';

  @override
  String get workflowToolSwitchTitle => 'السماح بسير العمل في المحادثة';

  @override
  String get workflowToolSwitchSub =>
      'عند التفعيل، يمكن لذكاء المحادثة قراءة سير العمل هنا وتشغيله؛ أما توليد الذكاء الاصطناعي فمتاح في هذه الصفحة فقط.';

  @override
  String get workflowGenerateHint =>
      'صف سير العمل الذي تريده؛ سيرتبه الذكاء الاصطناعي في مخطط عقد يمكنك ضبطه بدقة.';

  @override
  String get workflowGeneratePlaceholder =>
      'مثال: ترجمة نص إنجليزي، ثم مراجعة المصطلحات، ثم إخراج النقاط الرئيسية وعناصر الإجراء';

  @override
  String get workflowGenerateAction => 'توليد';

  @override
  String get workflowGenerateRunning => 'جارٍ التوليد…';

  @override
  String get workflowGenerateLive => 'جارٍ توليد سير العمل…';

  @override
  String workflowGenerateCounts(int nodes, int edges) {
    return '$nodes عقد · $edges روابط';
  }

  @override
  String get workflowGenerateDone => 'تم توليد سير العمل';

  @override
  String get workflowGenerateRetry => 'إعادة المحاولة';

  @override
  String get workflowGenerateEntry => 'توليد سير عمل بالذكاء الاصطناعي';

  @override
  String get workflowGenerateEntrySub =>
      'صف حاجتك، وسيبني الذكاء الاصطناعي المخطط ويحفظه';

  @override
  String get workflowNew => 'سير عمل جديد';

  @override
  String get workflowSaved => 'تم الحفظ';

  @override
  String get workflowSave => 'حفظ';

  @override
  String get workflowAddNode => 'إضافة عقدة';

  @override
  String get workflowNodeName => 'اسم العقدة';

  @override
  String get workflowDone => 'تم';

  @override
  String workflowNodesCount(int count) {
    return '$count عقد';
  }

  @override
  String get workflowEmpty => 'لا توجد سير عمل بعد';

  @override
  String get workflowRun => 'تشغيل';

  @override
  String get workflowDelete => 'حذف';

  @override
  String workflowDeleteConfirm(String name) {
    return 'حذف «$name»؟';
  }

  @override
  String get workflowUndo => 'تراجع';

  @override
  String get workflowRedo => 'إعادة';

  @override
  String get workflowFitView => 'ملاءمة العرض';

  @override
  String get workflowDeleteNode => 'حذف العقدة';

  @override
  String get workflowDeleteConnection => 'حذف الاتصال';

  @override
  String workflowLinkHint(String name) {
    return 'تم تحديد «$name» ← انقر على منفذ هدف أو بطاقة للاتصال';
  }

  @override
  String get workflowLinkCancel => 'إلغاء';

  @override
  String get workflowLinkConnected => 'تم الاتصال';

  @override
  String get workflowLinkSelf => 'لا يمكن لعقدة الاتصال بنفسها';

  @override
  String workflowLinkNoInput(String name) {
    return '«$name» ليس لها مدخل — اتصل بها من عقدة أخرى';
  }

  @override
  String get workflowLinkBusy =>
      'هذا المدخل متصل بالفعل (المدخل الواحد يقبل خطًا واحدًا؛ استخدم عقدة دمج لعدة مصادر)';

  @override
  String get workflowLinkSameSide =>
      'الطرفان يشيران في الاتجاه نفسه — صل مخرجًا بمدخل';

  @override
  String get workflowRename => 'إعادة تسمية';

  @override
  String get workflowDuplicate => 'تكرار';

  @override
  String workflowCopySuffix(String name) {
    return '$name نسخة';
  }

  @override
  String get workflowBuiltIn => 'مدمج';

  @override
  String workflowNoConfig(String type) {
    return 'عقدة $type لا تحتاج إلى تكوين';
  }

  @override
  String get workflowStop => 'إيقاف';

  @override
  String get workflowRunInput => 'الإدخال الأولي (اختياري)';

  @override
  String get workflowStopping => 'جارٍ الإيقاف بعد العقدة الحالية';

  @override
  String get workflowRunCancelled => 'تم الإلغاء';

  @override
  String get workflowRunDone => 'اكتمل التشغيل';

  @override
  String workflowRunWarnings(int count) {
    return '$count تحذيرات';
  }

  @override
  String workflowRunSkipped(int count) {
    return '$count عقد لم تُنفَّذ';
  }

  @override
  String get workflowCannotRun => 'لا يمكن التشغيل بعد';

  @override
  String get workflowIssues => 'فحوصات ما قبل التشغيل';

  @override
  String get workflowMore => 'المزيد';

  @override
  String get workflowExport => 'تصدير إلى الحافظة';

  @override
  String get workflowImport => 'استيراد من الحافظة';

  @override
  String get workflowExported => 'تم النسخ إلى الحافظة';

  @override
  String get workflowImportFailed =>
      'لا يوجد سير عمل قابل للاستيراد في الحافظة';

  @override
  String get workflowRestoreDefault => 'استعادة الافتراضي';

  @override
  String get workflowModified => 'معدَّل';

  @override
  String get workflowCommandUnavailable =>
      'يتطلب بيئة الحماية (غير موصولة بعد)';

  @override
  String get workflowTypeStart => 'البدء';

  @override
  String get workflowTypeStartDesc => 'مدخل التدفق';

  @override
  String get workflowTypeText => 'نص';

  @override
  String get workflowTypeTextDesc => 'إخراج محتوى ثابت';

  @override
  String get workflowTypeAi => 'توليد بالذكاء الاصطناعي';

  @override
  String get workflowTypeAiDesc => 'توليد نص بالنموذج';

  @override
  String get workflowTypeCommand => 'أمر';

  @override
  String get workflowTypeCommandDesc => 'تنفيذ أمر shell';

  @override
  String get workflowTypeHttp => 'طلب HTTP';

  @override
  String get workflowTypeHttpDesc => 'إرسال طلب شبكة';

  @override
  String get workflowTypeCondition => 'شرط';

  @override
  String get workflowTypeConditionDesc => 'التفرع حسب صح / خطأ';

  @override
  String get workflowTypeLoop => 'حلقة';

  @override
  String get workflowTypeLoopDesc =>
      'التقسيم إلى قائمة مرقمة (لا توجد حلقة مخطط فرعي بعد)';

  @override
  String get workflowTypeMerge => 'دمج';

  @override
  String get workflowTypeMergeDesc => 'ربط جميع الفروع الواردة';

  @override
  String get workflowTypeExtract => 'استخراج';

  @override
  String get workflowTypeExtractDesc => 'Regex / مسار JSON من المخرجات السابقة';

  @override
  String get workflowTypeDelay => 'تأخير';

  @override
  String get workflowTypeDelayDesc => 'الانتظار لعدد الثواني المحدد';

  @override
  String get workflowTypeOutput => 'إخراج';

  @override
  String get workflowTypeOutputDesc => 'عرض النتيجة النهائية';

  @override
  String get workflowTypeEnd => 'النهاية';

  @override
  String get workflowTypeEndDesc => 'مخرج التدفق';

  @override
  String get workflowFieldText => 'محتوى النص';

  @override
  String get workflowFieldPrompt => 'الموجّه';

  @override
  String get workflowFieldSystem => 'موجّه النظام (اختياري)';

  @override
  String get workflowFieldCommand => 'الأمر';

  @override
  String get workflowFieldUrl => 'URL';

  @override
  String get workflowFieldMethod => 'الطريقة (GET/POST)';

  @override
  String get workflowFieldBody => 'جسم الطلب (اختياري)';

  @override
  String get workflowFieldExpression => 'تعبير الشرط';

  @override
  String get workflowFieldItems => 'تعبير العناصر (اختياري)';

  @override
  String get workflowFieldPattern => 'Regex أو مسار JSON';

  @override
  String get workflowFieldSeconds => 'الثواني';

  @override
  String get workflowFieldTemplate => 'قالب الإخراج';

  @override
  String get workflowFieldSeparator => 'الفاصل (اختياري)';

  @override
  String get subagentQueueTitle => 'قائمة انتظار الوكلاء الفرعيين';

  @override
  String get subagentQueueEmpty => 'لم يتم تشغيل أي وكيل فرعي بعد';

  @override
  String get subagentSectionRunning => 'قيد التشغيل';

  @override
  String get subagentSectionRecent => 'الأخيرة';

  @override
  String get subagentTranscriptReasoning => 'تفكير';

  @override
  String get subagentTranscriptToolResult => 'نتيجة الأداة';

  @override
  String get subagentViewTranscript => 'عرض النص';

  @override
  String get chatInputBarInsertNewline => 'سطر جديد';

  @override
  String get chatInputBarExpand => 'توسيع';

  @override
  String get chatInputBarCollapse => 'طي';

  @override
  String get contextUsageTitle => 'نافذة السياق';

  @override
  String get contextUsageStateExact => 'دقيق (من آخر رد)';

  @override
  String get contextUsageCalibratedBasis => 'مُعايَر وفق آخر طلب';

  @override
  String get contextUsageStateExactCalibrated =>
      'دقيق (التفصيل مُقاس وفق التقدير)';

  @override
  String get contextUsageStateEstimated => 'تقديري';

  @override
  String get contextUsageStateStale => 'قديم، جارٍ التحديث…';

  @override
  String get contextUsageStateComputing => 'جارٍ الحساب…';

  @override
  String get contextUsageStateNone => 'لا توجد بيانات بعد';

  @override
  String get contextUsageBucketSystem => 'الموجّه النظامي';

  @override
  String get contextUsageBucketInjections => 'حقن التعليمات';

  @override
  String get contextUsageBucketHistory => 'الرسائل';

  @override
  String get contextUsageBucketTools => 'الأدوات المدمجة';

  @override
  String get contextUsageBucketMemory => 'الذاكرة';

  @override
  String get contextUsageBucketWorldBook => 'كتب العالم';

  @override
  String get contextUsageBucketSkills => 'المهارات';

  @override
  String get contextUsageBucketWorkspace => 'مساحة العمل';

  @override
  String get contextUsageBucketSearch => 'موجّه البحث';

  @override
  String get contextUsageBucketMcpTools => 'أدوات MCP';

  @override
  String get contextUsageBucketAttachments => 'المرفقات';

  @override
  String get contextUsageBucketDraft => 'المسودة';

  @override
  String get contextUsageBucketUsed => 'المُستخدَم';

  @override
  String get contextUsageFreeSpace => 'المساحة الحرة';

  @override
  String contextUsageUsedWindow(String used, String window, int percent) {
    return '$used / $window ($percent٪)';
  }

  @override
  String get contextUsageNoWindow => 'لا توجد نافذة سياق';

  @override
  String get contextUsageSetWindow => 'تعيين نافذة السياق';

  @override
  String get contextUsageRefresh => 'تحديث';

  @override
  String get mcpPageBackTooltip => 'رجوع';

  @override
  String get mcpPageAddMcpTooltip => 'إضافة MCP';

  @override
  String get mcpPageNoServers => 'لا توجد خوادم MCP';

  @override
  String get mcpPageErrorDialogTitle => 'خطأ في الاتصال';

  @override
  String get mcpPageErrorNoDetails => 'لا توجد تفاصيل';

  @override
  String get mcpPageClose => 'إغلاق';

  @override
  String get mcpPageReconnect => 'إعادة الاتصال';

  @override
  String get mcpPageStatusConnected => 'متصل';

  @override
  String get mcpPageStatusConnecting => 'جارٍ الاتصال…';

  @override
  String get mcpPageStatusDisconnected => 'غير متصل';

  @override
  String get mcpPageStatusAuthorizationRequired => 'يلزم التفويض';

  @override
  String get mcpPageStatusAuthorizing => 'جارٍ التفويض…';

  @override
  String get mcpPageStatusDisabled => 'معطّل';

  @override
  String get mcpPageOAuthRequired => 'يلزم تسجيل الدخول عبر OAuth';

  @override
  String get mcpPageOAuthSignIn => 'تسجيل الدخول عبر OAuth';

  @override
  String mcpPageToolsCount(int enabled, int total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get mcpPageConnectionFailed => 'فشل الاتصال';

  @override
  String get mcpPageDetails => 'التفاصيل';

  @override
  String get mcpPageDelete => 'حذف';

  @override
  String get mcpPageConfirmDeleteTitle => 'تأكيد الحذف';

  @override
  String get mcpPageConfirmDeleteContent =>
      'يمكن التراجع عن ذلك عبر «تراجع». هل تريد الحذف؟';

  @override
  String get mcpPageServerDeleted => 'تم حذف الخادم';

  @override
  String get mcpPageUndo => 'تراجع';

  @override
  String get mcpPageCancel => 'إلغاء';

  @override
  String get mcpConversationSheetTitle => 'خوادم MCP';

  @override
  String get mcpConversationSheetSubtitle =>
      'اختر الخوادم المفعّلة لهذه المحادثة';

  @override
  String get mcpConversationSheetSelectAll => 'تحديد الكل';

  @override
  String get mcpConversationSheetClearAll => 'مسح';

  @override
  String get mcpConversationSheetNoRunning => 'لا توجد خوادم MCP قيد التشغيل';

  @override
  String get mcpConversationSheetConnected => 'متصل';

  @override
  String mcpConversationSheetToolsCount(int enabled, int total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get mcpServerEditSheetEnabledLabel => 'مفعّل';

  @override
  String get mcpServerEditSheetNameLabel => 'الاسم';

  @override
  String get mcpServerEditSheetTransportLabel => 'نوع النقل';

  @override
  String get mcpServerEditSheetUrlLabel => 'عنوان URL للخادم';

  @override
  String get mcpServerEditSheetCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get mcpServerEditSheetHeaderNameLabel => 'اسم الترويسة';

  @override
  String get mcpServerEditSheetHeaderNameHint => 'مثال: Authorization';

  @override
  String get mcpServerEditSheetHeaderValueLabel => 'قيمة الترويسة';

  @override
  String get mcpServerEditSheetHeaderValueHint => 'مثال: Bearer xxxxxx';

  @override
  String get mcpServerEditSheetRemoveHeaderTooltip => 'إزالة';

  @override
  String get mcpServerEditSheetAddHeader => 'إضافة ترويسة';

  @override
  String get mcpServerEditSheetTitleEdit => 'تعديل MCP';

  @override
  String get mcpServerEditSheetTitleAdd => 'إضافة MCP';

  @override
  String get mcpServerEditSheetSyncToolsTooltip => 'مزامنة الأدوات';

  @override
  String get mcpServerEditSheetTabBasic => 'أساسي';

  @override
  String get mcpServerEditSheetTabTools => 'الأدوات';

  @override
  String get mcpServerEditSheetNoToolsHint =>
      'لا توجد أدوات، انقر على التحديث للمزامنة';

  @override
  String get mcpServerEditSheetCancel => 'إلغاء';

  @override
  String get mcpServerEditSheetSave => 'حفظ';

  @override
  String get mcpServerEditSheetUrlRequired => 'يرجى إدخال عنوان URL للخادم';

  @override
  String get defaultModelPageBackTooltip => 'رجوع';

  @override
  String get defaultModelPageTitle => 'النموذج الافتراضي';

  @override
  String get defaultModelPageChatModelTitle => 'نموذج المحادثة';

  @override
  String get defaultModelPageChatModelSubtitle =>
      'نموذج المحادثة الافتراضي العام';

  @override
  String get defaultModelPageTitleModelTitle => 'نموذج تلخيص العناوين';

  @override
  String get defaultModelPageTitleModelSubtitle =>
      'يلخّص عناوين المحادثات باستخدام نموذج المحادثة الحالي افتراضيًا، أو نموذج محدد.';

  @override
  String get titleModelThinkingTitle => 'تفعيل التفكير';

  @override
  String get defaultModelPageSummaryModelTitle => 'نموذج الملخص';

  @override
  String get defaultModelPageSummaryModelSubtitle =>
      'يُستخدم لإنشاء ملخصات المحادثات؛ يُفضَّل استخدام نماذج سريعة ورخيصة';

  @override
  String get defaultModelPageSuggestionModelTitle => 'نموذج اقتراحات المحادثة';

  @override
  String get defaultModelPageSuggestionModelSubtitle =>
      'يُنشئ فقاعات اقتراحات للمتابعة باستخدام نموذج المحادثة الحالي أو نموذج محدد. معطّل افتراضيًا.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyTitle =>
      'تكرار تحديث الملخص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyDescription =>
      'حدّث ملخصات المحادثات الأخيرة بعد العدد المحدد من الرسائل الجديدة.';

  @override
  String assistantEditRecentChatsSummaryFrequencyOption(int count) {
    return 'كل $count';
  }

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomButton => 'مخصص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomTitle =>
      'تكرار ملخص مخصص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomDescription =>
      'أدخل عدد الرسائل الجديدة التي يجب أن تتراكم قبل تحديث ملخص المحادثات الأخيرة.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomLabel =>
      'عدد الرسائل الجديدة';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomHint =>
      'أدخل عددًا أكبر من 0';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomInvalid =>
      'يرجى إدخال عدد صحيح أكبر من 0';

  @override
  String get defaultModelPageTranslateModelTitle => 'نموذج الترجمة';

  @override
  String get defaultModelPageTranslateModelSubtitle =>
      'يُستخدم لترجمة محتوى الرسائل؛ يُفضَّل استخدام نماذج سريعة ودقيقة';

  @override
  String get defaultModelPageOcrModelTitle => 'نموذج OCR';

  @override
  String backgroundTaskFailed(String task, String error) {
    return 'فشلت $task: $error';
  }

  @override
  String get defaultModelPageOcrModelSubtitle =>
      'يُستخدم لاستخراج النصوص والأوصاف من الصور';

  @override
  String get defaultModelPageOcrModelRequiresImageInput =>
      'حدّد نموذجًا موسومًا بدعم إدخال الصور لاستخدامه في OCR';

  @override
  String get defaultModelPagePromptLabel => 'موجّه';

  @override
  String get defaultModelPageTitlePromptHint =>
      'أدخل قالب الموجّه لتلخيص العناوين';

  @override
  String get defaultModelPageSummaryPromptHint =>
      'أدخل قالب الموجّه لإنشاء الملخص';

  @override
  String get defaultModelPageSuggestionPromptHint =>
      'أدخل قالب الموجّه لاقتراحات المحادثة';

  @override
  String get defaultModelPageTranslatePromptHint => 'أدخل قالب الموجّه للترجمة';

  @override
  String get defaultModelPageOcrPromptHint => 'أدخل قالب الموجّه لفهم صور OCR';

  @override
  String get defaultModelPageResetDefault => 'إعادة التعيين إلى الافتراضي';

  @override
  String get defaultModelPageDisable => 'تعطيل';

  @override
  String get defaultModelPageSave => 'حفظ';

  @override
  String defaultModelPageTitleVars(String contentVar, String localeVar) {
    return 'المتغيرات: محتوى المحادثة: $contentVar، اللغة: $localeVar';
  }

  @override
  String defaultModelPageSummaryVars(
    String previousSummaryVar,
    String userMessagesVar,
  ) {
    return 'المتغيرات: الملخص السابق: $previousSummaryVar، الرسائل الجديدة: $userMessagesVar';
  }

  @override
  String defaultModelPageSuggestionVars(String contentVar, String localeVar) {
    return 'المتغيرات: المحادثة: $contentVar، اللغة: $localeVar';
  }

  @override
  String get defaultModelPageCompressModelTitle => 'نموذج الضغط';

  @override
  String get defaultModelPageCompressModelSubtitle =>
      'يُستخدم لضغط سياق المحادثة؛ يُفضَّل استخدام نماذج سريعة';

  @override
  String get defaultModelPageCompressPromptHint =>
      'أدخل قالب الموجّه لضغط السياق';

  @override
  String defaultModelPageCompressVars(String contentVar, String localeVar) {
    return 'المتغيرات: المحادثة: $contentVar، اللغة: $localeVar';
  }

  @override
  String defaultModelPageTranslateVars(String sourceVar, String targetVar) {
    return 'المتغيرات: النص المصدر: $sourceVar، اللغة الهدف: $targetVar';
  }

  @override
  String get defaultModelPageUseCurrentModel => 'استخدام نموذج المحادثة الحالي';

  @override
  String get defaultModelPageNotEnabled => 'غير مفعّل';

  @override
  String get translatePagePasteButton => 'لصق';

  @override
  String get translatePageCopyResult => 'نسخ النتيجة';

  @override
  String get translatePageClearAll => 'مسح الكل';

  @override
  String get translatePageInputHint => 'أدخل النص المراد ترجمته…';

  @override
  String get translatePageOutputHint => 'ستظهر نتيجة الترجمة هنا…';

  @override
  String get modelDetailSheetAddModel => 'إضافة نموذج';

  @override
  String get modelDetailSheetEditModel => 'تعديل النموذج';

  @override
  String get modelDetailSheetBasicTab => 'أساسي';

  @override
  String get modelDetailSheetAdvancedTab => 'متقدم';

  @override
  String get modelDetailSheetBuiltinToolsTab => 'الأدوات المدمجة';

  @override
  String get modelDetailSheetModelIdLabel => 'معرّف النموذج';

  @override
  String get modelDetailSheetModelIdHint =>
      'مطلوب، يُفضَّل استخدام أحرف صغيرة وأرقام وشرطات';

  @override
  String get modelDetailSheetModelNameLabel => 'اسم النموذج';

  @override
  String get modelDetailSheetModelTypeLabel => 'نوع النموذج';

  @override
  String get modelDetailSheetChatType => 'المحادثة';

  @override
  String get modelDetailSheetEmbeddingType => 'تضمين';

  @override
  String get modelDetailSheetInputModesLabel => 'أوضاع الإدخال';

  @override
  String get modelDetailSheetOutputModesLabel => 'أوضاع الإخراج';

  @override
  String get modelDetailSheetAbilitiesLabel => 'القدرات';

  @override
  String get modelDetailSheetTextMode => 'نص';

  @override
  String get modelDetailSheetImageMode => 'صورة';

  @override
  String get modelDetailSheetToolsAbility => 'أدوات';

  @override
  String get modelDetailSheetReasoningAbility => 'استدلال';

  @override
  String get modelDetailSheetCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get modelDetailSheetAddHeader => 'إضافة ترويسة';

  @override
  String get modelDetailSheetCustomBodyTitle => 'جسم مخصص';

  @override
  String get modelFetchInvertTooltip => 'عكس التحديد';

  @override
  String get modelDetailSheetSaveFailedMessage =>
      'فشل الحفظ. يُرجى المحاولة مجددًا.';

  @override
  String get modelDetailSheetAddBody => 'إضافة جسم';

  @override
  String get modelDetailSheetBuiltinToolsDescription =>
      'تعتمد الأدوات المدمجة على المزود ووضع API.';

  @override
  String get modelDetailSheetUrlContextTool => 'سياق URL';

  @override
  String get modelDetailSheetUrlContextToolDescription =>
      'تفعيل استيعاب محتوى URL';

  @override
  String get modelDetailSheetCodeExecutionTool => 'تنفيذ التعليمات البرمجية';

  @override
  String get modelDetailSheetCodeExecutionToolDescription =>
      'تفعيل أداة تنفيذ التعليمات البرمجية';

  @override
  String get modelDetailSheetYoutubeTool => 'YouTube';

  @override
  String get modelDetailSheetYoutubeToolDescription =>
      'تفعيل قراءة روابط YouTube (اكتشاف الروابط في الموجّهات تلقائيًا)';

  @override
  String get modelDetailSheetOpenaiBuiltinToolsResponsesOnlyHint =>
      'يتطلب OpenAI Responses API.';

  @override
  String get modelDetailSheetWebFetchTool => 'جلب الويب';

  @override
  String get modelDetailSheetOpenrouterWebFetchToolDescription =>
      'تفعيل أداة جلب الويب في خادم OpenRouter';

  @override
  String get modelDetailSheetClaudeWebFetchToolDescription =>
      'السماح لـ Claude بجلب الصفحات وملفات PDF من الروابط في المحادثة';

  @override
  String get modelDetailSheetClaudeCodeExecutionToolDescription =>
      'السماح لـ Claude بتشغيل Python و Bash في بيئة Anthropic المعزولة';

  @override
  String get modelDetailSheetOpenrouterShellTool => 'طرفية';

  @override
  String get modelDetailSheetOpenrouterShellToolDescription =>
      'تشغيل أوامر Shell في بيئة معزولة مستضافة';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterTool =>
      'مفسّر التعليمات البرمجية';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterToolDescription =>
      'تفعيل أداة مفسّر التعليمات البرمجية (حاوية تلقائية، حد الذاكرة 4g)';

  @override
  String get modelDetailSheetOpenaiImageGenerationTool => 'توليد الصور';

  @override
  String get modelDetailSheetOpenaiImageGenerationToolDescription =>
      'تفعيل أداة توليد الصور';

  @override
  String get modelDetailSheetCancelButton => 'إلغاء';

  @override
  String get modelDetailSheetAddButton => 'إضافة';

  @override
  String get modelDetailSheetConfirmButton => 'تأكيد';

  @override
  String get modelDetailSheetInvalidIdError =>
      'يُرجى إدخال معرّف نموذج صالح (حرفان على الأقل)';

  @override
  String get modelDetailSheetHeaderKeyHint => 'مفتاح الترويسة';

  @override
  String get modelDetailSheetHeaderValueHint => 'قيمة الترويسة';

  @override
  String get modelDetailSheetBodyKeyHint => 'مفتاح الجسم';

  @override
  String get modelDetailSheetBodyJsonHint => 'JSON الجسم';

  @override
  String get modelSpecFormSourceCustom => 'مخصص';

  @override
  String get modelSpecFormSourceCatalog => 'الكتالوج';

  @override
  String get modelSpecFormSourceInferred => 'مستنتج';

  @override
  String get modelSpecFormSourceDefault => 'افتراضي';

  @override
  String get modelSpecFormReset => 'إعادة تعيين إلى الافتراضي';

  @override
  String get modelSpecFormModalitiesSection => 'الوسائط والقدرات';

  @override
  String get modelSpecFormImageType => 'صورة';

  @override
  String get modelSpecFormAudioMode => 'صوت';

  @override
  String get modelSpecFormVideoMode => 'فيديو';

  @override
  String get modelSpecFormPdfMode => 'PDF';

  @override
  String get modelSpecFormStructuredOutputAbility => 'الإخراج المنظم';

  @override
  String get modelSpecFormReasoningSection => 'الاستدلال';

  @override
  String get modelSpecFormDialect => 'نمط الاستدلال';

  @override
  String get modelSpecFormDialectNone => 'لا شيء';

  @override
  String get modelSpecFormDialectNoneSubtitle => 'بدون حقول استدلال';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffort => 'جهد استدلال OpenAI';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffortSubtitle =>
      'reasoning_effort';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoning =>
      'استدلال OpenAI Responses';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoningSubtitle =>
      'reasoning.effort';

  @override
  String get modelSpecFormDialectOpenrouterReasoning => 'استدلال OpenRouter';

  @override
  String get modelSpecFormDialectOpenrouterReasoningSubtitle => 'reasoning';

  @override
  String get modelSpecFormDialectAnthropicBudget => 'ميزانية Anthropic';

  @override
  String get modelSpecFormDialectAnthropicBudgetSubtitle =>
      'thinking.budget_tokens';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffort =>
      'جهد تكيفي من Anthropic';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectAnthropicEffort => 'جهد Anthropic';

  @override
  String get modelSpecFormDialectAnthropicEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectGeminiThinkingBudget => 'ميزانية تفكير Gemini';

  @override
  String get modelSpecFormDialectGeminiThinkingBudgetSubtitle =>
      'thinkingConfig.thinkingBudget';

  @override
  String get modelSpecFormDialectGeminiThinkingLevel => 'مستوى تفكير Gemini';

  @override
  String get modelSpecFormDialectGeminiThinkingLevelSubtitle =>
      'thinkingConfig.thinkingLevel';

  @override
  String get modelSpecFormDialectQwenEnableThinking => 'تفعيل التفكير في Qwen';

  @override
  String get modelSpecFormDialectQwenEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectThinkingType => 'نوع التفكير';

  @override
  String get modelSpecFormDialectThinkingTypeSubtitle => 'thinking.type';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinking =>
      'تفعيل التفكير في SiliconFlow';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectInternThinkingMode => 'وضع التفكير في Intern';

  @override
  String get modelSpecFormDialectInternThinkingModeSubtitle => 'thinking_mode';

  @override
  String get modelSpecFormDialectChatTemplateKwargs => 'وسائط قالب المحادثة';

  @override
  String get modelSpecFormDialectChatTemplateKwargsSubtitle =>
      'chat_template_kwargs.enable_thinking';

  @override
  String get modelSpecFormDialectKimiThinking => 'تفكير Kimi';

  @override
  String get modelSpecFormDialectKimiThinkingSubtitle => 'thinking';

  @override
  String get modelSpecFormDialectCustom => 'JSON مخصص';

  @override
  String get modelSpecFormDialectCustomSubtitle => 'تصحيح JSON لكل مستوى';

  @override
  String get modelSpecFormLevels => 'المستويات المدعومة';

  @override
  String get modelSpecFormCanDisable => 'السماح بالتعطيل';

  @override
  String get modelSpecFormDefaultLevel => 'المستوى الافتراضي';

  @override
  String get modelSpecFormBudgets => 'ميزانيات الرموز';

  @override
  String modelSpecFormBudgetPlaceholder(String tokens) {
    return '$tokens';
  }

  @override
  String modelSpecFormCustomPatch(String level) {
    return 'تصحيح JSON ($level)';
  }

  @override
  String get modelSpecFormCustomPatchHint => 'مثال: reasoning_effort: high';

  @override
  String get modelSpecFormInvalidJson =>
      'يجب أن يكون تصحيح الاستدلال المخصص كائن JSON صالحًا';

  @override
  String get modelSpecFormInvalidNumber => 'يُرجى إدخال رقم صالح';

  @override
  String get modelSpecFormStrategySection => 'الإستراتيجية';

  @override
  String get modelSpecFormSampling => 'أخذ العينات';

  @override
  String get modelSpecFormRequestQuirks => 'توافق الطلب';

  @override
  String get modelSpecFormDynamicWebSearch =>
      'أدوات بحث الويب بالتصفية الديناميكية';

  @override
  String get modelSpecFormDynamicWebSearchSubtitle =>
      'عند تفعيل التصفية الديناميكية، يتم إرسال أدوات بحث الويب والجلب من إصدار 2026-03-18';

  @override
  String get modelSpecFormRemoteImageUrls => 'روابط الصور البعيدة';

  @override
  String get modelSpecFormRemoteImageUrlsSubtitle =>
      'إرسال روابط الصور http(s) كما هي؛ وعند التعطيل، تُحذف الروابط البعيدة ويُرسَل المحلي فقط';

  @override
  String get modelSpecFormPromptCacheControl => 'علامة التخزين المؤقت للموجّه';

  @override
  String get modelSpecFormPromptCacheControlSubtitle =>
      'عند تفعيل التخزين المؤقت للموجّه، تُضاف cache_control إلى طلبات OpenRouter';

  @override
  String get modelSpecFormSamplingAlways => 'دائمًا';

  @override
  String get modelSpecFormSamplingAlwaysSubtitle =>
      'الاحتفاظ بحقول أخذ العينات مثل temperature';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOff =>
      'فقط عند تعطيل الاستدلال';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOffSubtitle =>
      'إزالة حقول أخذ العينات أثناء تفكير النموذج';

  @override
  String get modelSpecFormSamplingNever => 'أبدًا';

  @override
  String get modelSpecFormSamplingNeverSubtitle =>
      'إزالة حقول أخذ العينات دائمًا';

  @override
  String get modelSpecFormReplay => 'إعادة تشغيل الاستدلال';

  @override
  String get modelSpecFormReplayNone => 'لا شيء';

  @override
  String get modelSpecFormReplayNoneSubtitle =>
      'عدم إرسال الاستدلال السابق إلى النموذج';

  @override
  String get modelSpecFormReplayToolTurns => 'أدوار الأدوات';

  @override
  String get modelSpecFormReplayToolTurnsSubtitle =>
      'إعادة تشغيل الاستدلال في أدوار استدعاء الأدوات فقط';

  @override
  String get modelSpecFormReplayAll => 'الكل';

  @override
  String get modelSpecFormReplayAllSubtitle =>
      'إعادة تشغيل الاستدلال في كل دور متابعة';

  @override
  String get modelSpecFormReplayField => 'حقل إعادة التشغيل';

  @override
  String get modelSpecFormReplayFieldReasoningContent => 'reasoning_content';

  @override
  String get modelSpecFormReplayFieldReasoning => 'reasoning';

  @override
  String get modelSpecFormReplayFieldReasoningDetails => 'reasoning_details';

  @override
  String get modelSpecFormLimitsSection => 'الحدود';

  @override
  String get modelSpecFormLimitsPricingSection => 'الحدود والأسعار';

  @override
  String get modelSpecFormContextWindow => 'نافذة السياق';

  @override
  String get modelSpecFormMaxOutput => 'أقصى إخراج';

  @override
  String get modelSpecFormPricingSection => 'السعر / 1M';

  @override
  String get modelSpecFormPricingInput => 'الإدخال';

  @override
  String get modelSpecFormPricingOutput => 'الإخراج';

  @override
  String get modelSpecFormPricingCacheRead => 'قراءة التخزين المؤقت';

  @override
  String get modelSpecFormPricingCacheWrite => 'كتابة التخزين المؤقت';

  @override
  String get modelSpecFormCurrency => 'العملة';

  @override
  String get modelSpecFormAdvancedSection => 'الطلب';

  @override
  String get modelSelectSheetSearchHint => 'ابحث عن النماذج أو المزودين';

  @override
  String get modelSelectSheetFavoritesSection => 'المفضلة';

  @override
  String get modelSelectSheetFollowAssistant => 'اتباع المساعد';

  @override
  String get modelSelectSheetFavoriteTooltip => 'مفضلة';

  @override
  String get modelSelectSheetChatType => 'المحادثة';

  @override
  String get modelSelectSheetEmbeddingType => 'تضمين';

  @override
  String get providerDetailPageShareTooltip => 'مشاركة';

  @override
  String get providerDetailPageDeleteProviderTooltip => 'حذف المزود';

  @override
  String get providerDetailPageDeleteProviderTitle => 'حذف المزود';

  @override
  String get providerDetailPageDeleteProviderContent =>
      'هل أنت متأكد من حذف هذا المزود؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get providerDetailPageCancelButton => 'إلغاء';

  @override
  String get providerDetailPageDeleteButton => 'حذف';

  @override
  String get providerDetailPageProviderDeletedSnackbar => 'تم حذف المزود';

  @override
  String get providerDetailPageConfigTab => 'التكوين';

  @override
  String get providerDetailPageModelsTab => 'النماذج';

  @override
  String get providerDetailPageCustomRequestTitle => 'طلب مخصص';

  @override
  String get providerDetailPageCustomRequestDescription =>
      'ينطبق على كل نموذج من هذا المزود. تتجاوز إعدادات النموذج هذه القيم؛ وتتجاوز هذه القيم إعدادات المساعد.';

  @override
  String get providerDetailPageNetworkTab => 'الشبكة';

  @override
  String get providerDetailPageEnabledTitle => 'مفعّل';

  @override
  String get providerDetailPageManageSectionTitle => 'إدارة';

  @override
  String get providerDetailPageNameLabel => 'الاسم';

  @override
  String get providerDetailPageApiKeyHint => 'اتركه فارغًا لاستخدام الافتراضي';

  @override
  String get providerDetailPageHideTooltip => 'إخفاء';

  @override
  String get providerDetailPageShowTooltip => 'إظهار';

  @override
  String get providerDetailPageApiPathLabel => 'مسار API';

  @override
  String get providerDetailPageResponseApiTitle => 'Response API (/responses)';

  @override
  String get providerDetailPagePromptCacheKeyTitle =>
      'إرسال مفتاح ذاكرة التخزين المؤقت للمحادثة';

  @override
  String get providerDetailPagePromptCacheKeyHelp =>
      'يضيف prompt_cache_key ثابتًا لكل محادثة إلى طلبات OpenAI المتوافقة. فعّله فقط إذا كان مزودك يدعمه. تتقدم قيم Body المخصصة؛ ولا تُضمن إصابات ذاكرة التخزين المؤقت.';

  @override
  String get providerDetailPageAihubmixAppCodeLabel => 'APP-Code (خصم 10%)';

  @override
  String get providerDetailPageAihubmixAppCodeHelp =>
      'يضيف ترويسة APP-Code إلى الطلبات للحصول على خصم 10%. يؤثر على AIhubmix فقط.';

  @override
  String get providerDetailPageClaudePromptCachingTitle =>
      'التخزين المؤقت لموجّهات Claude';

  @override
  String get providerDetailPageClaudePromptCachingHelp =>
      'يضيف cache_control إلى طلبات Claude عبر Anthropic أو OpenRouter.';

  @override
  String get providerDetailPageClaudePromptCachingTtlTitle =>
      'مدة التخزين المؤقت (TTL)';

  @override
  String get providerDetailPageClaudePromptCachingTtlHelp =>
      '5 دقائق هي الافتراضية. تكلفة الكتابة لمدة ساعة واحدة أعلى، لكنها قد تقلل إعادة البناء في المحادثات الطويلة.';

  @override
  String get providerDetailPageClaudePromptCachingTtl5m => '5 دقائق';

  @override
  String get providerDetailPageClaudePromptCachingTtl1h => 'ساعة واحدة';

  @override
  String get providerDetailPageBalanceTitle => 'رصيد الحساب';

  @override
  String get providerDetailPageBalanceInfo => 'الحصول على رصيد الحساب';

  @override
  String get providerDetailPageBalanceApiPathLabel => 'مسار API للرصيد';

  @override
  String get providerDetailPageBalanceResultPathLabel => 'مسار JSON للنتيجة';

  @override
  String get providerDetailPageBalanceQueryButton => 'التحقق من الرصيد';

  @override
  String get providerDetailPageBalanceQuerying => 'جارٍ التحقق…';

  @override
  String get providerDetailPageBalanceResetDefaultsButton => 'إعادة تعيين';

  @override
  String get providerDetailPageBalanceResetDefaultsTooltip =>
      'إعادة تعيين إعدادات الرصيد';

  @override
  String providerDetailPageBalanceResult(String value) {
    return 'الرصيد: $value';
  }

  @override
  String providerDetailPageBalanceError(String message) {
    return 'فشل الاستعلام عن الرصيد: $message';
  }

  @override
  String get providerDetailPageVertexAiTitle => 'Vertex AI';

  @override
  String get providerDetailPageLocationLabel => 'الموقع';

  @override
  String get providerDetailPageProjectIdLabel => 'معرّف المشروع';

  @override
  String get providerDetailPageServiceAccountJsonLabel =>
      'JSON لحساب الخدمة (الصق أو استورد)';

  @override
  String get providerDetailPageImportJsonButton => 'استيراد JSON';

  @override
  String get providerDetailPageImportJsonReadFailedMessage =>
      'فشلت قراءة الملف';

  @override
  String get providerDetailPageTestButton => 'اختبار';

  @override
  String get providerDetailPageSaveButton => 'حفظ';

  @override
  String get providerDetailPageProviderRemovedMessage => 'تمت إزالة المزود';

  @override
  String get providerDetailPageNoModelsTitle => 'لا توجد نماذج';

  @override
  String get providerDetailPageNoModelsSubtitle =>
      'انقر على الأزرار أدناه لإضافة نماذج';

  @override
  String get providerDetailPageDeleteModelButton => 'حذف';

  @override
  String get providerDetailPageConfirmDeleteTitle => 'تأكيد الحذف';

  @override
  String get providerDetailPageConfirmDeleteContent =>
      'يمكن التراجع عن ذلك عبر «تراجع». هل تريد الحذف؟';

  @override
  String get providerDetailPageModelDeletedSnackbar => 'تم حذف النموذج';

  @override
  String get providerDetailPageUndoButton => 'تراجع';

  @override
  String get providerDetailPageAddNewModelButton => 'إضافة نموذج';

  @override
  String get providerDetailPageFetchModelsButton => 'جلب';

  @override
  String get providerDetailPageEnableProxyTitle => 'تفعيل الوكيل';

  @override
  String get providerDetailPageHostLabel => 'المضيف';

  @override
  String get providerDetailPagePortLabel => 'المنفذ';

  @override
  String get providerDetailPageUsernameOptionalLabel =>
      'اسم المستخدم (اختياري)';

  @override
  String get providerDetailPagePasswordOptionalLabel => 'كلمة المرور (اختياري)';

  @override
  String get providerDetailPageSavedSnackbar => 'تم الحفظ';

  @override
  String get providerDetailPageEmbeddingsGroupTitle => 'التضمينات';

  @override
  String get providerDetailPageOtherModelsGroupTitle => 'أخرى';

  @override
  String get providerDetailPageRemoveGroupTooltip => 'إزالة المجموعة';

  @override
  String get providerDetailPageAddGroupTooltip => 'إضافة المجموعة';

  @override
  String get providerDetailPageFilterHint => 'اكتب اسم نموذج للتصفية';

  @override
  String get providerDetailPageDeleteText => 'حذف';

  @override
  String get providerDetailPageEditTooltip => 'تعديل';

  @override
  String get providerDetailPageTestConnectionTitle => 'اختبار الاتصال';

  @override
  String get providerDetailPageSelectModelButton => 'اختيار نموذج';

  @override
  String get providerDetailPageChangeButton => 'تغيير';

  @override
  String get providerDetailPageUseStreamingLabel => 'استخدام البث';

  @override
  String get providerDetailPageTestingMessage => 'جارٍ الاختبار…';

  @override
  String get providerDetailPageTestSuccessMessage => 'نجاح';

  @override
  String get providersPageTitle => 'المزودون';

  @override
  String get providersPageImportTooltip => 'استيراد';

  @override
  String get providersPageAddTooltip => 'إضافة';

  @override
  String get providersPageSearchHint => 'ابحث عن المزودين أو المجموعات';

  @override
  String get providersPageProviderAddedSnackbar => 'تمت إضافة المزود';

  @override
  String get modelCatalogTitle => 'كتالوج النماذج';

  @override
  String modelCatalogSourceBundled(String date) {
    return 'لقطة مدمجة · $date';
  }

  @override
  String modelCatalogSourceRemote(String date) {
    return 'models.dev · تم التحديث في $date';
  }

  @override
  String get modelCatalogAutoUpdate => 'تحديث تلقائي كل 24 ساعة';

  @override
  String get modelCatalogRefresh => 'تحديث الآن';

  @override
  String get modelCatalogUpdated => 'تم تحديث كتالوج النماذج';

  @override
  String modelCatalogRefreshFailed(String error) {
    return 'فشل التحديث: $error';
  }

  @override
  String modelCatalogProviderCount(int count) {
    return '$count مزود';
  }

  @override
  String modelCatalogModelCount(int count) {
    return '$count نموذج';
  }

  @override
  String get providerGroupsGroupLabel => 'المجموعة';

  @override
  String get providerGroupsOther => 'أخرى';

  @override
  String get providerGroupsOtherUngroupedOption => 'أخرى (غير مجمّعة)';

  @override
  String get providerGroupsPickerTitle => 'اختيار مجموعة';

  @override
  String get providerGroupsManageTitle => 'إدارة المجموعات';

  @override
  String get providerGroupsManageAction => 'إدارة المجموعات';

  @override
  String get providerGroupsCreateNewGroupAction => 'مجموعة جديدة…';

  @override
  String get providerGroupsCreateDialogTitle => 'مجموعة جديدة';

  @override
  String get providerGroupsNameHint => 'اسم المجموعة';

  @override
  String get providerGroupsCreateDialogCancel => 'إلغاء';

  @override
  String get providerGroupsCreateDialogOk => 'إنشاء';

  @override
  String get providerGroupsCreateFailedToast => 'فشل إنشاء المجموعة';

  @override
  String get providerGroupsDeleteConfirmTitle => 'حذف المجموعة؟';

  @override
  String get providerGroupsDeleteConfirmContent =>
      'سيتم نقل المزودين في هذه المجموعة إلى «أخرى».';

  @override
  String get providerGroupsDeleteConfirmCancel => 'إلغاء';

  @override
  String get providerGroupsDeleteConfirmOk => 'حذف';

  @override
  String get providerGroupsDeletedToast => 'تم حذف المجموعة';

  @override
  String get providerGroupsEmptyState => 'لا توجد مجموعات بعد.';

  @override
  String get providerGroupsExpandToMoveToast => 'يُرجى توسيع المجموعة أولًا.';

  @override
  String get providersPageSiliconFlowName => 'SiliconFlow';

  @override
  String get providersPageAliyunName => 'Aliyun';

  @override
  String get providersPageZhipuName => 'Zhipu AI';

  @override
  String get providersPageByteDanceName => 'ByteDance';

  @override
  String get providersPageEnabledStatus => 'مفعّل';

  @override
  String get providersPageDisabledStatus => 'معطّل';

  @override
  String get providersPageModelsCountSuffix => ' نماذج';

  @override
  String get providersPageModelsCountSingleSuffix => ' نموذج';

  @override
  String get addProviderSheetTitle => 'إضافة مزود';

  @override
  String get addProviderSheetEnabledLabel => 'مفعّل';

  @override
  String get addProviderSheetNameLabel => 'الاسم';

  @override
  String get addProviderSheetApiPathLabel => 'مسار API';

  @override
  String get addProviderSheetVertexAiLocationLabel => 'الموقع';

  @override
  String get addProviderSheetVertexAiProjectIdLabel => 'معرّف المشروع';

  @override
  String get addProviderSheetVertexAiServiceAccountJsonLabel =>
      'JSON حساب الخدمة (الصق أو استورد)';

  @override
  String get addProviderSheetImportJsonButton => 'استيراد JSON';

  @override
  String get addProviderSheetCancelButton => 'إلغاء';

  @override
  String get addProviderSheetAddButton => 'إضافة';

  @override
  String get importProviderSheetTitle => 'استيراد مزود';

  @override
  String get importProviderSheetScanQrTooltip => 'مسح رمز QR';

  @override
  String get importProviderSheetFromGalleryTooltip => 'من المعرض';

  @override
  String importProviderSheetImportSuccessMessage(int count) {
    return 'تم استيراد $count مزود';
  }

  @override
  String importProviderSheetImportFailedMessage(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String get importProviderSheetImportErrorEmptyInput => 'الإدخال فارغ';

  @override
  String get importProviderSheetImportErrorInvalidPrefix =>
      'بادئة رمز المشاركة غير صالحة';

  @override
  String get importProviderSheetImportErrorMissingOAuthProvider =>
      'مزود OAuth مفقود';

  @override
  String get importProviderSheetImportErrorNoValidLines => 'لا توجد أسطر صالحة';

  @override
  String get importProviderSheetImportErrorQrNotDetected =>
      'تعذّر قراءة رمز QR';

  @override
  String importProviderSheetImportErrorUnknownProviderType(String type) {
    return 'نوع مزود غير معروف: $type';
  }

  @override
  String get importProviderSheetImportErrorUnsupportedFormat =>
      'التنسيق غير مدعوم';

  @override
  String get importProviderSheetDescription =>
      'الصق سلاسل المشاركة (يدعم أسطرًا متعددة) أو JSON الخاص بـ ChatBox';

  @override
  String get importProviderSheetInputHint => 'ai-provider:v1:... أو JSON';

  @override
  String get importProviderSheetCancelButton => 'إلغاء';

  @override
  String get importProviderSheetImportButton => 'استيراد';

  @override
  String get shareProviderSheetTitle => 'مشاركة المزود';

  @override
  String get shareProviderSheetDescription => 'انسخ أو شارك عبر رمز QR.';

  @override
  String get shareProviderSheetApiKeyWarning =>
      'رمز المشاركة هذا يحتوي على مفتاح API الحي أو بيانات تسجيل الدخول الخاصة بك. أي شخص يحصل عليه يستطيع استخدام حسابك وإنفاق رصيدك. شاركه فقط مع أشخاص وأجهزة تثق بها.';

  @override
  String get shareProviderSheetIncludeApiKey => 'تضمين مفتاح API';

  @override
  String get shareProviderSheetWithoutApiKey => 'بدون مفتاح API';

  @override
  String get shareProviderSheetNoKeyIncluded =>
      'لا يتضمن مفتاح API — سيحتاج المستلم إلى إدخال مفتاحه الخاص.';

  @override
  String get shareProviderSheetCopiedMessage => 'تم النسخ';

  @override
  String get shareProviderSheetCopyButton => 'نسخ';

  @override
  String get shareProviderSheetShareButton => 'مشاركة';

  @override
  String get desktopProviderContextMenuShare => 'مشاركة';

  @override
  String get desktopProviderShareCopyText => 'نسخ النص';

  @override
  String get desktopProviderShareCopyQr => 'نسخ رمز QR';

  @override
  String get providerDetailPageApiBaseUrlLabel => 'رابط API الأساسي';

  @override
  String get providerBaseUrlInsecureError =>
      'يجب أن يستخدم رابط الأساس https، أو http على localhost فقط. وإلا فسيُرسَل مفتاح API الخاص بك دون تشفير.';

  @override
  String get providerDetailPageModelsTitle => 'النماذج';

  @override
  String get providerModelsGetButton => 'الحصول';

  @override
  String get providerDetailPageCapsVision => 'الرؤية';

  @override
  String get providerDetailPageCapsImage => 'توليد الصور';

  @override
  String get providerDetailPageCapsTool => 'الأدوات';

  @override
  String get providerDetailPageCapsReasoning => 'الاستدلال';

  @override
  String get qrScanPageTitle => 'مسح رمز QR';

  @override
  String get qrScanPageInstruction => 'وجّه رمز QR داخل الإطار';

  @override
  String get searchServicesPageBackTooltip => 'رجوع';

  @override
  String get searchServicesPageTitle => 'خدمات البحث';

  @override
  String get searchServicesPageDone => 'تم';

  @override
  String get searchServicesPageEdit => 'تعديل';

  @override
  String get searchServicesPageAddProvider => 'إضافة مزود';

  @override
  String get searchServicesPageSearchProviders => 'البحث عن المزودين';

  @override
  String get searchServicesPageGeneralOptions => 'خيارات عامة';

  @override
  String get searchServicesPageAutoTestTitle =>
      'اختبار الاتصالات تلقائيًا عند التشغيل';

  @override
  String get searchServicesPageMaxResults => 'الحد الأقصى للنتائج';

  @override
  String get searchServicesPageTimeoutSeconds => 'المهلة (بالثواني)';

  @override
  String get searchServicesPageAtLeastOneServiceRequired =>
      'يلزم وجود خدمة بحث واحدة على الأقل';

  @override
  String get searchServicesPageTestingStatus => 'جارٍ الاختبار…';

  @override
  String get searchServicesPageConnectedStatus => 'متصل';

  @override
  String get searchServicesPageFailedStatus => 'فشل الاتصال';

  @override
  String get searchServicesPageNotTestedStatus => 'لم يُختبر';

  @override
  String get searchServicesPageEditServiceTooltip => 'تحرير الخدمة';

  @override
  String get searchServicesPageTestConnectionTooltip => 'اختبار الاتصال';

  @override
  String get searchServicesPageDeleteServiceTooltip => 'حذف الخدمة';

  @override
  String get searchServicesPageConfiguredStatus => 'مُهيَّأة';

  @override
  String get miniMapTitle => 'خريطة مصغرة';

  @override
  String get miniMapTooltip => 'خريطة مصغرة';

  @override
  String get miniMapScrollToBottomTooltip => 'التمرير إلى الأسفل';

  @override
  String miniMapSearchMatchCount(int count) {
    return '$count';
  }

  @override
  String get miniMapSearchNoResults => 'لا توجد رسائل مطابقة';

  @override
  String get searchServicesPageApiKeyRequiredStatus => 'يلزم مفتاح API';

  @override
  String get searchServicesPageUrlRequiredStatus => 'يلزم URL';

  @override
  String get searchServicesAddDialogTitle => 'إضافة خدمة بحث';

  @override
  String get searchServicesAddDialogServiceType => 'نوع الخدمة';

  @override
  String get searchServicesAddDialogBingLocal => 'محلي';

  @override
  String get searchServicesAddDialogCancel => 'إلغاء';

  @override
  String get searchServicesAddDialogAdd => 'إضافة';

  @override
  String get searchServicesAddDialogApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get searchServicesFieldCustomUrlOptional => 'URL مخصص (اختياري)';

  @override
  String get searchServicesFieldCountry => 'البلد';

  @override
  String get searchServicesFieldExcludeDomains => 'النطاقات المستثناة';

  @override
  String get searchServicesFieldIncludeDomains => 'النطاقات المضمّنة';

  @override
  String get searchServicesFieldLanguage => 'اللغة';

  @override
  String get searchServicesFieldLocation => 'الموقع';

  @override
  String get searchServicesDialogApiKey => 'مفتاح API';

  @override
  String get searchServicesDialogModel => 'نموذج';

  @override
  String get searchServicesDialogSystemPrompt => 'موجّه النظام';

  @override
  String get searchServicesAddDialogInstanceUrl => 'URL النسخة';

  @override
  String get searchServicesAddDialogUrlRequired => 'URL مطلوب';

  @override
  String get searchServicesAddDialogEnginesOptional => 'محركات البحث (اختياري)';

  @override
  String get searchServicesAddDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesAddDialogUsernameOptional =>
      'اسم المستخدم (اختياري)';

  @override
  String get searchServicesAddDialogPasswordOptional => 'كلمة المرور (اختياري)';

  @override
  String get searchServicesAddDialogRegionOptional =>
      'المنطقة (اختياري، الافتراضي: us-en)';

  @override
  String get searchServicesEditDialogEdit => 'تعديل';

  @override
  String get searchServicesEditDialogCancel => 'إلغاء';

  @override
  String get searchServicesEditDialogSave => 'حفظ';

  @override
  String get searchServicesEditDialogBingLocalNoConfig =>
      'لا يلزم أي تهيئة لبحث Bing المحلي.';

  @override
  String get searchServicesEditDialogApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get searchServicesEditDialogInstanceUrl => 'URL النسخة';

  @override
  String get searchServicesEditDialogUrlRequired => 'URL مطلوب';

  @override
  String get searchServicesEditDialogEnginesOptional =>
      'محركات البحث (اختياري)';

  @override
  String get searchServicesEditDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesEditDialogUsernameOptional =>
      'اسم المستخدم (اختياري)';

  @override
  String get searchServicesEditDialogPasswordOptional =>
      'كلمة المرور (اختياري)';

  @override
  String get searchServicesEditDialogRegionOptional =>
      'المنطقة (اختياري، الافتراضي: us-en)';

  @override
  String get searchServiceEditorProviderTypeTitle => 'مزود البحث';

  @override
  String get searchServiceEditorConfigurationTitle => 'التهيئة';

  @override
  String get searchServiceEditorNoConfiguration =>
      'لا يتطلب هذا المزود أي تهيئة إضافية.';

  @override
  String get searchServiceEditorMultiKeyTitle => 'تدوير المفاتيح المتعددة';

  @override
  String get searchServiceEditorMultiKeyNone => 'غير مُهيَّأ';

  @override
  String get searchApiKeysPageDescription =>
      'تتناوب المفاتيح حسب ترتيبها في القائمة، والأول هو المفتاح الرئيسي. لا يتم الاستعلام عن الاستهلاك لتجنب تقييد المزود للمعدل.';

  @override
  String get searchApiKeysPagePrimaryBadge => 'رئيسي';

  @override
  String get searchApiKeysPageBatchHint =>
      'الصق مفتاحًا أو أكثر — مفتاح في كل سطر أو مفصولة بفواصل';

  @override
  String searchApiKeysPageBatchResult(String added, String skipped) {
    return 'تمت إضافة $added، وتخطي $skipped مكرر';
  }

  @override
  String get searchApiKeysPageAdd => 'إضافة';

  @override
  String get searchApiKeysPageEmpty => 'لم يتم تهيئة أي مفاتيح بعد.';

  @override
  String searchServiceEditorMultiKeyCount(String count) {
    return '$count مفاتيح';
  }

  @override
  String get searchServiceEditorUsageTitle => 'استهلاك الحساب';

  @override
  String get searchServiceEditorUsageNotQueried =>
      'لم يتم الاستعلام عن الاستهلاك بعد.';

  @override
  String get searchServiceEditorUsageQuery => 'التحقق من الاستهلاك';

  @override
  String get searchServiceEditorUsageQuerying => 'جارٍ التحقق…';

  @override
  String searchServiceEditorUsageRemaining(String remaining) {
    return '$remaining رصيد متبقٍ';
  }

  @override
  String searchServiceEditorUsageBalance(String balance) {
    return 'الرصيد: $balance';
  }

  @override
  String searchServiceEditorUsageUsed(String used, String limit) {
    return 'تم استخدام $used من $limit رصيد';
  }

  @override
  String searchServiceEditorUsageFailed(String message) {
    return 'تعذّر الاستعلام عن الاستهلاك: $message';
  }

  @override
  String get searchServiceEditorTestTitle => 'اختبار البحث';

  @override
  String get searchServiceEditorTestQueryHint => 'أدخل استعلامًا';

  @override
  String get searchServiceEditorTestRun => 'تشغيل بحث تجريبي';

  @override
  String get searchServiceEditorTestRunning => 'جارٍ البحث…';

  @override
  String get searchServiceEditorTestNoResults => 'لم يُرجع المزود أي نتائج.';

  @override
  String searchServiceEditorTestFailed(String message) {
    return 'فشل البحث: $message';
  }

  @override
  String get searchServiceEditorResultOpenTooltip => 'فتح النتيجة';

  @override
  String get searchServiceEditorDeleteTooltip => 'حذف خدمة البحث';

  @override
  String get searchServiceEditorDeleteTitle => 'حذف خدمة البحث؟';

  @override
  String searchServiceEditorDeleteMessage(String provider) {
    return 'حذف $provider؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get searchServiceEditorDeleteConfirm => 'حذف';

  @override
  String get searchServiceEditorDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get searchServiceEditorDiscardMessage =>
      'ستفقد إعدادات خدمة البحث غير المحفوظة.';

  @override
  String get searchServiceEditorKeepEditing => 'متابعة التحرير';

  @override
  String get searchServiceEditorDiscard => 'تجاهل';

  @override
  String get searchSettingsSheetTitle => 'إعدادات البحث';

  @override
  String get searchSettingsSheetBuiltinSearchTitle => 'البحث المدمج';

  @override
  String get searchSettingsSheetBuiltinSearchDescription =>
      'تفعيل البحث المدمج في النموذج';

  @override
  String get searchSettingsSheetClaudeDynamicSearchTitle =>
      'التصفية الديناميكية';

  @override
  String get searchSettingsSheetClaudeDynamicSearchDescription =>
      'تصفية النتائج لتوفير الرموز';

  @override
  String get searchSettingsSheetWebSearchTitle => 'بحث الويب';

  @override
  String get searchSettingsSheetWebSearchDescription =>
      'تفعيل بحث الويب في المحادثة';

  @override
  String get searchSettingsSheetOpenSearchServicesTooltip => 'فتح خدمات البحث';

  @override
  String get searchSettingsSheetNoServicesMessage =>
      'لا توجد خدمات. أضف من خدمات البحث.';

  @override
  String get aboutPageEasterEggMessage =>
      'شكرًا لاستكشافك! \n(لا توجد مفاجأة بعد)';

  @override
  String get aboutPageEasterEggButton => 'رائع!';

  @override
  String get aboutPageKelivoSearchUnlocked =>
      'انفتح باب بلا اسم قليلًا. قد تجده في الإعدادات.';

  @override
  String get aboutPageKelivoSearchAlreadyUnlocked =>
      'لقد عبرت هذا الباب من قبل.';

  @override
  String get aboutPageAppName => 'SoLab';

  @override
  String get aboutPageAppDescription => 'مساعد ذكاء اصطناعي مفتوح المصدر';

  @override
  String get aboutPageNoQQGroup => 'لا توجد مجموعة QQ بعد';

  @override
  String get aboutPageVersion => 'الإصدار';

  @override
  String aboutPageVersionDetail(String version, String buildNumber) {
    return '$version / $buildNumber';
  }

  @override
  String get aboutPageSystem => 'النظام';

  @override
  String get aboutPageLoadingPlaceholder => '...';

  @override
  String get aboutPageUnknownPlaceholder => '-';

  @override
  String get aboutPagePlatformMacos => 'macOS';

  @override
  String get aboutPagePlatformWindows => 'Windows';

  @override
  String get aboutPagePlatformLinux => 'Linux';

  @override
  String get aboutPagePlatformAndroid => 'Android';

  @override
  String get aboutPagePlatformIos => 'iOS';

  @override
  String aboutPagePlatformOther(String os) {
    return 'أخرى ($os)';
  }

  @override
  String get aboutPageWebsite => 'الموقع الرسمي';

  @override
  String get aboutPageGithub => 'GitHub';

  @override
  String get aboutPageLicense => 'الترخيص';

  @override
  String get aboutPageJoinQQGroup => 'الانضمام إلى مجموعة QQ الخاصة بنا';

  @override
  String get aboutPageQQGroupOne => 'مجموعة SoLab الأولى';

  @override
  String get aboutPageQQGroupTwo => 'مجموعة SoLab الثانية';

  @override
  String get aboutPageQQGroupThree => 'مجموعة SoLab الثالثة';

  @override
  String get aboutPageJoinDiscord => 'انضم إلينا على Discord';

  @override
  String get displaySettingsPageShowUserAvatarTitle =>
      'إظهار الصورة الرمزية للمستخدم';

  @override
  String get displaySettingsPageShowUserAvatarSubtitle =>
      'عرض الصورة الرمزية للمستخدم في رسائل المحادثة';

  @override
  String get displaySettingsPageShowUserNameTimestampTitle =>
      'إظهار اسم المستخدم والطابع الزمني';

  @override
  String get displaySettingsPageShowUserNameTimestampSubtitle =>
      'إظهار اسم المستخدم والطابع الزمني أسفله في رسائل المحادثة';

  @override
  String get displaySettingsPageShowUserNameTitle => 'إظهار اسم المستخدم';

  @override
  String get displaySettingsPageShowUserTimestampTitle =>
      'إظهار الطابع الزمني للمستخدم';

  @override
  String get displaySettingsPageShowUserMessageActionsTitle =>
      'إظهار إجراءات رسائل المستخدم';

  @override
  String get displaySettingsPageShowUserMessageActionsSubtitle =>
      'عرض أزرار النسخ وإعادة الإرسال والمزيد أسفل رسائلك';

  @override
  String get displaySettingsPageShowModelNameTimestampTitle =>
      'إظهار اسم النموذج والطابع الزمني';

  @override
  String get displaySettingsPageShowModelNameTimestampSubtitle =>
      'إظهار اسم النموذج والطابع الزمني أسفله في رسائل المحادثة';

  @override
  String get displaySettingsPageShowModelNameTitle => 'إظهار اسم النموذج';

  @override
  String get displaySettingsPageShowModelTimestampTitle =>
      'إظهار الطابع الزمني للنموذج';

  @override
  String get displaySettingsPageShowProviderInChatMessageTitle =>
      'إظهار المزود بعد اسم النموذج';

  @override
  String get displaySettingsPageShowProviderInChatMessageSubtitle =>
      'عرض اسم المزود بعد معرّف النموذج في رسائل المحادثة (مثال: النموذج | المزود)';

  @override
  String get displaySettingsPageChatModelIconTitle => 'أيقونة نموذج المحادثة';

  @override
  String get displaySettingsPageChatModelIconSubtitle =>
      'إظهار أيقونة النموذج في رسائل المحادثة';

  @override
  String get displaySettingsPageShowTokenStatsTitle =>
      'إظهار إحصاءات الرموز والسياق';

  @override
  String get displaySettingsPageSharedStepsBubbleTitle =>
      'مشاركة فقاعة واحدة للخطوات';

  @override
  String get displaySettingsPageSharedStepsBubbleSubtitle =>
      'عرض الخطوات كما في النسخة الأصلية: فقاعة مشتركة واحدة لكل دور مع خط زمني بين الخطوات';

  @override
  String get displaySettingsPageShowTotalTokensTitle =>
      'إظهار الرموز للدور بأكمله';

  @override
  String get displaySettingsPageShowTotalTokensSubtitle =>
      'اجمع الاستخدام عبر جميع طلبات API في الرد. عند الإيقاف، اعرض الطلب الأخير فقط. تتضمن الإحصاءات دائمًا جميع الطلبات.';

  @override
  String get displaySettingsPageShowTokenStatsSubtitle =>
      'إظهار استخدام الرموز وعدد الرسائل';

  @override
  String get displaySettingsPageShowThinkingCardsTitle =>
      'إظهار بطاقات التفكير';

  @override
  String get displaySettingsPageShowThinkingCardsSubtitle =>
      'عند الإيقاف، تُخفى بطاقات عملية التفكير في المحادثة.';

  @override
  String get displaySettingsPageShowToolCardsTitle => 'إظهار بطاقات الأدوات';

  @override
  String get displaySettingsPageShowToolCardsSubtitle =>
      'عند الإيقاف، تُخفى بطاقات استخدام الأدوات في المحادثة.';

  @override
  String get displaySettingsShowReasoningLevelBadge =>
      'إظهار مستوى الاستدلال على الزر';

  @override
  String get displaySettingsShowReasoningLevelBadgeSubtitle =>
      'إظهار المستوى الحالي بجانب أيقونة الاستدلال في شريط الإدخال';

  @override
  String get displaySettingsPageAutoCollapseThinkingTitle =>
      'طي التفكير تلقائيًا';

  @override
  String get displaySettingsPageAutoCollapseThinkingSubtitle =>
      'طي الاستدلال بعد الانتهاء';

  @override
  String get displaySettingsPageCollapseThinkingStepsTitle =>
      'طي خطوات التفكير';

  @override
  String get displaySettingsPageCollapseThinkingStepsSubtitle =>
      'إظهار أحدث الخطوات فقط حتى التوسيع';

  @override
  String get displaySettingsPageShowToolResultSummaryTitle =>
      'إظهار ملخص نتائج الأدوات';

  @override
  String get displaySettingsPageInsertSuggestionOnlyTitle =>
      'إدراج الاقتراحات دون إرسال';

  @override
  String get displaySettingsPageShowToolResultSummarySubtitle =>
      'عرض نص الملخص أسفل خطوات الأدوات';

  @override
  String get displaySettingsPageHideToolResultImagesTitle =>
      'إخفاء الصور في نتائج الأدوات';

  @override
  String get displaySettingsPageRegenerateDeleteTrailingMessagesTitle =>
      'حذف الرسائل أدناه عند إعادة التوليد';

  @override
  String get displaySettingsPageShowRegenerateConfirmDialogTitle =>
      'التأكيد قبل إعادة التوليد';

  @override
  String get displaySettingsPageForkKeepMessageVersionsTitle =>
      'الاحتفاظ بإصدارات الرسائل عند التفرع';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsTitle =>
      'الاحتفاظ ببطاقات التفكير والأدوات عند تحرير المساعد';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsSubtitle =>
      'عند الإيقاف، يحتفظ الإصدار المحرر بنص المساعد فقط. ولا يزال التبديل للخلف يعرض بطاقات التفكير والأدوات السابقة.';

  @override
  String chainOfThoughtExpandSteps(Object count) {
    return 'عرض $count خطوات إضافية';
  }

  @override
  String get chainOfThoughtCollapse => 'طي';

  @override
  String get displaySettingsPageShowChatListDateTitle =>
      'إظهار تواريخ قائمة المحادثات';

  @override
  String get displaySettingsPageShowChatListDateSubtitle =>
      'عرض تسميات مجموعات التاريخ في قائمة المحادثات';

  @override
  String get displaySettingsPageEnableImageCropperTitle => 'تفعيل قص الصور';

  @override
  String get displaySettingsPageEnableImageCropperSubtitle =>
      'قص الصور بعد اختيارها من المعرض أو الكاميرا';

  @override
  String get displaySettingsPageKeepSidebarOpenOnAssistantTapTitle =>
      'إبقاء الشريط الجانبي مفتوحًا عند اختيار مساعد';

  @override
  String get displaySettingsPageKeepSidebarOpenOnTopicTapTitle =>
      'إبقاء الشريط الجانبي مفتوحًا عند اختيار موضوع';

  @override
  String get displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle =>
      'عدم طي قائمة المساعدين عند إغلاق الشريط الجانبي';

  @override
  String get displaySettingsPageShowUpdatesTitle => 'إظهار التحديثات';

  @override
  String get displaySettingsPageShowUpdatesSubtitle =>
      'إظهار إشعارات تحديث التطبيق';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationTitle =>
      'إبقاء الشاشة مضاءة أثناء التوليد';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationSubtitle =>
      'يمنع شاشة القفل من مقاطعة التوليد. يزيد من استهلاك البطارية.';

  @override
  String get displaySettingsPageMessageNavButtonsTitle =>
      'أزرار التنقل بين الرسائل';

  @override
  String get displaySettingsPageMessageNavButtonsSubtitle =>
      'اختر متى تظهر أزرار الانتقال السريع';

  @override
  String get displaySettingsPageMessageNavButtonsModeAlways => 'إظهار دائمًا';

  @override
  String get displaySettingsPageMessageNavButtonsModeScroll =>
      'إظهار أثناء التمرير';

  @override
  String get displaySettingsPageMessageNavButtonsModeHover =>
      'إظهار عند تمرير المؤشر';

  @override
  String get displaySettingsPageMessageNavButtonsModeScrollAndHover =>
      'إظهار أثناء التمرير أو تمرير المؤشر';

  @override
  String get displaySettingsPageMessageNavButtonsModeNever =>
      'عدم الإظهار أبدًا';

  @override
  String get displaySettingsPageUseNewAssistantAvatarUxTitle =>
      'إظهار الصورة الرمزية للمساعد في شريط عنوان المحادثة';

  @override
  String get displaySettingsPageHapticsOnSidebarTitle =>
      'الاهتزاز اللمسي في الشريط الجانبي';

  @override
  String get displaySettingsPageHapticsOnSidebarSubtitle =>
      'تفعيل التغذية اللمسية عند فتح الشريط الجانبي أو إغلاقه';

  @override
  String get displaySettingsPageHapticsGlobalTitle => 'الاهتزاز اللمسي العام';

  @override
  String get displaySettingsPageHapticsIosSwitchTitle =>
      'الاهتزاز اللمسي عند التبديل';

  @override
  String get displaySettingsPageHapticsOnListItemTapTitle =>
      'الاهتزاز اللمسي عند عناصر القائمة';

  @override
  String get displaySettingsPageHapticsOnCardTapTitle =>
      'الاهتزاز اللمسي عند البطاقات';

  @override
  String get displaySettingsPageHapticsOnGenerateTitle =>
      'الاهتزاز اللمسي عند التوليد';

  @override
  String get displaySettingsPageHapticsOnGenerateSubtitle =>
      'تفعيل التغذية اللمسية أثناء توليد الرسائل';

  @override
  String get displaySettingsPageNewChatAfterDeleteTitle =>
      'محادثة جديدة بعد حذف الموضوع';

  @override
  String get displaySettingsPageNewChatOnAssistantSwitchTitle =>
      'محادثة جديدة عند تبديل المساعدين';

  @override
  String get displaySettingsPageNewChatOnLaunchTitle =>
      'محادثة جديدة عند التشغيل';

  @override
  String get displaySettingsPageEnterToSendTitle => 'مفتاح Enter للإرسال';

  @override
  String get displaySettingsPageLongPasteAsFileTitle => 'لصق النص الطويل كملف';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdTitle => 'حد التحويل';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdUnit => 'حرف';

  @override
  String get displaySettingsPageSendShortcutTitle => 'اختصار الإرسال';

  @override
  String get displaySettingsPageSendShortcutEnter => 'Enter';

  @override
  String get displaySettingsPageSendShortcutCtrlEnter => 'Ctrl/Cmd + Enter';

  @override
  String get displaySettingsPageAutoSwitchTopicsTitle =>
      'التبديل التلقائي إلى المواضيع';

  @override
  String get desktopDisplaySettingsTopicPositionTitle => 'موضع الموضوع';

  @override
  String get desktopDisplaySettingsTopicPositionLeft => 'اليسار';

  @override
  String get desktopDisplaySettingsTopicPositionRight => 'اليمين';

  @override
  String get displaySettingsPageNewChatOnLaunchSubtitle =>
      'إنشاء محادثة جديدة تلقائيًا عند التشغيل';

  @override
  String get displaySettingsPageChatFontSizeTitle => 'حجم خط المحادثة';

  @override
  String get displaySettingsPageAutoScrollEnableTitle =>
      'التمرير التلقائي إلى الأسفل';

  @override
  String get displaySettingsPageAutoScrollIdleTitle =>
      'تأخير العودة التلقائية للتمرير';

  @override
  String get displaySettingsPageAutoScrollIdleSubtitle =>
      'مدة الانتظار بعد توقف المستخدم عن التمرير قبل الانتقال إلى الأسفل';

  @override
  String get displaySettingsPageAutoScrollDisabledLabel => 'متوقف';

  @override
  String get displaySettingsPageChatFontSampleText => 'هذا نص محادثة تجريبي';

  @override
  String get displaySettingsPageChatBackgroundMaskTitle =>
      'شفافية طبقة خلفية المحادثة';

  @override
  String get displaySettingsPageChatInputBackgroundOpacityTitle =>
      'شفافية خلفية مربع الإدخال';

  @override
  String get displaySettingsPageThemeSettingsTitle => 'إعدادات السمة';

  @override
  String get displaySettingsPageThemeColorTitle => 'لون السمة';

  @override
  String get desktopSettingsFontsTitle => 'الخطوط';

  @override
  String get linuxHideTitleBarTitle => 'إخفاء شريط عنوان النظام';

  @override
  String get linuxHideTitleBarDescription =>
      'يخفي أيضًا أزرار النافذة. استخدم مدير النوافذ لنقل النافذة وتغيير حجمها وإغلاقها.';

  @override
  String get linuxHideTitleBarError =>
      'تعذّر تغيير شريط العنوان. يرجى إعادة المحاولة.';

  @override
  String get displaySettingsPageTrayTitle => 'علبة النظام';

  @override
  String get displaySettingsPageTrayShowTrayTitle => 'إظهار أيقونة العلبة';

  @override
  String get displaySettingsPageTrayMinimizeOnCloseTitle =>
      'التصغير إلى العلبة عند الإغلاق';

  @override
  String get desktopFontAppLabel => 'خط التطبيق';

  @override
  String get desktopFontCodeLabel => 'خط التعليمات البرمجية';

  @override
  String get desktopFontFamilySystemDefault => 'الافتراضي للنظام';

  @override
  String get desktopFontFamilyMonospaceDefault => 'أحادي المسافة';

  @override
  String get desktopFontFilterHint => 'تصفية الخطوط…';

  @override
  String get displaySettingsPageAppFontTitle => 'خط التطبيق';

  @override
  String get displaySettingsPageCodeFontTitle => 'خط التعليمات البرمجية';

  @override
  String get fontPickerChooseLocalFile => 'اختيار ملف محلي';

  @override
  String get desktopFontLoading => 'جارٍ تحميل الخطوط…';

  @override
  String get displaySettingsPageFontLocalFileLabel => 'ملف محلي';

  @override
  String get displaySettingsPageFontResetLabel => 'إعادة تعيين إعدادات الخط';

  @override
  String get displaySettingsPageOtherSettingsTitle => 'إعدادات أخرى';

  @override
  String get themeSettingsPageDynamicColorSection => 'الألوان الديناميكية';

  @override
  String get themeSettingsPageUseDynamicColorTitle =>
      'ألوان النظام الديناميكية';

  @override
  String get themeSettingsPageUseDynamicColorSubtitle =>
      'مطابقة ألوان النظام (Android 12+) — تتجاوز لوحة الألوان المختارة';

  @override
  String get themeSettingsPageImmersiveModeTitle => 'وضع ملء الشاشة';

  @override
  String get themeSettingsPageImmersiveModeSubtitle =>
      'إخفاء شريطي الحالة والتنقّل؛ اسحب من الحافة لإظهارهما مؤقتًا';

  @override
  String get themeSettingsPageUsePureBackgroundTitle => 'خلفية نقية';

  @override
  String get themeSettingsPageUsePureBackgroundSubtitle =>
      'الفقاعات وعناصر التمييز تتبع السمة.';

  @override
  String get themeAdvancedSettingsPageTitle => 'إعدادات السمة المتقدمة';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesTitle =>
      'أسطح متدرجة (تجريبي)';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesSubtitle =>
      'صفحة أغمق وبطاقات أفتح؛ وكلاهما يحافظ على درجة لون السمة. أوقفها لاستعادة المظهر السابق.';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesTitle =>
      'تدرج بلاطات النوافذ المنبثقة';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesSubtitle =>
      'افتراضيًا، تطابق البلاطات خلفية النافذة المنبثقة.';

  @override
  String get themeSettingsPageColorPalettesSection => 'لوحات الألوان';

  @override
  String get themeSettingsPageCustomPaletteName => 'مخصص';

  @override
  String get themeSettingsPageCustomColorReset => 'إعادة تعيين';

  @override
  String get themeSettingsPageCustomThemesSection => 'سمات مخصصة';

  @override
  String get customThemeNewTheme => 'سمة جديدة';

  @override
  String get customThemeEditTheme => 'تعديل السمة';

  @override
  String get customThemeImportTheme => 'استيراد سمة';

  @override
  String get customThemeNameLabel => 'اسم السمة';

  @override
  String get customThemePrimaryColor => 'أساسي';

  @override
  String get customThemeSecondaryColor => 'ثانوي';

  @override
  String get customThemeTertiaryColor => 'ثالث';

  @override
  String get customThemeColorAuto => 'تلقائي';

  @override
  String get customThemeSave => 'حفظ';

  @override
  String get customThemeCancel => 'إلغاء';

  @override
  String get customThemeDelete => 'حذف';

  @override
  String get customThemeDeleteConfirm => 'حذف هذه السمة؟';

  @override
  String get customThemeCopied => 'تم نسخ JSON السمة إلى الحافظة';

  @override
  String get customThemeCopyAction => 'نسخ';

  @override
  String get customThemeImportHint => 'الصق JSON السمة هنا';

  @override
  String get customThemeImportInvalid => 'JSON سمة غير صالح';

  @override
  String get customThemeHexLabel => 'سداسي عشري';

  @override
  String get ttsServicesPageBackButton => 'رجوع';

  @override
  String get ttsServicesPageTitle => 'خدمات الصوت';

  @override
  String get ttsServicesSectionTitle => 'تحويل النص إلى كلام';

  @override
  String get ttsServicesPageSettingsTooltip => 'إعدادات TTS';

  @override
  String get ttsServicesPageAddTooltip => 'إضافة';

  @override
  String get asrServicesSectionTitle => 'التعرف على الكلام';

  @override
  String get asrServicesSectionDescription =>
      'حوّل الكلام إلى نص باستخدام خدمة على الجهاز أو خدمة النظام أو خدمة سحابية.';

  @override
  String get asrServicesAddTooltip => 'إضافة خدمة تعرف على الكلام';

  @override
  String get asrServicesEmptyTitle => 'لا توجد خدمة تعرف على الكلام';

  @override
  String get asrServicesEmptySubtitle =>
      'أضف خدمة ليظهر الميكروفون في حقل إدخال المحادثة.';

  @override
  String get asrServicesOnDeviceGroup => 'على الجهاز';

  @override
  String get asrServicesCloudGroup => 'سحابية';

  @override
  String get asrServicesSystemTitle => 'النظام';

  @override
  String get asrServicesSystemSubtitle =>
      'يستخدم أداة التعرف المدمجة في الجهاز';

  @override
  String get asrServicesLocalTitle => 'نموذج دون اتصال';

  @override
  String get asrServicesLocalSubtitle =>
      'يعمل دون اتصال على هذا الجهاز بعد التنزيل';

  @override
  String get asrServicesOpenAiTitle => 'OpenAI Realtime';

  @override
  String get asrServicesOpenAiSubtitle => 'نسخ فوري منخفض زمن الاستجابة';

  @override
  String get asrServicesDashScopeTitle => 'DashScope';

  @override
  String get asrServicesDashScopeSubtitle => 'نسخ فوري من Qwen';

  @override
  String get asrServicesVolcengineTitle => 'Volcengine';

  @override
  String get asrServicesVolcengineSubtitle => 'نسخ متدفق من Doubao';

  @override
  String get asrServicesMimoTitle => 'MiMo';

  @override
  String get asrServicesMimoSubtitle => 'نسخ سحابي مقسّم';

  @override
  String get asrServicesStepTitle => 'Step';

  @override
  String get asrServicesStepSubtitle => 'نسخ سحابي مقسّم من Step Audio';

  @override
  String get asrServicesAddTitle => 'إضافة خدمة تعرف على الكلام';

  @override
  String get asrServicesEditTitle => 'تحرير خدمة التعرف على الكلام';

  @override
  String get asrServicesSelectedLabel => 'محددة';

  @override
  String get asrServicesUnavailableLabel => 'غير متاحة';

  @override
  String get asrServicesEditAction => 'تعديل';

  @override
  String get asrServicesDeleteAction => 'حذف';

  @override
  String get asrServicesCancelAction => 'إلغاء';

  @override
  String get asrServicesAddAction => 'إضافة';

  @override
  String get asrServicesSaveAction => 'حفظ';

  @override
  String get asrServicesNameLabel => 'الاسم';

  @override
  String get asrServicesApiKeyLabel => 'مفتاح API';

  @override
  String get asrServicesEndpointLabel => 'عنوان الخدمة';

  @override
  String get asrServicesModelLabel => 'النموذج';

  @override
  String get asrServicesResourceIdLabel => 'معرّف المورد';

  @override
  String get asrServicesLanguageLabel => 'اللغة';

  @override
  String get asrServicesAutomaticLabel => 'تلقائي';

  @override
  String get asrServicesApiKeyRequired => 'أدخل مفتاح API لاستخدام هذه الخدمة.';

  @override
  String get asrServicesChooseModelTitle => 'النموذج';

  @override
  String get asrServicesModelDownloadAction => 'تنزيل';

  @override
  String get asrServicesModelUseAction => 'استخدام هذا النموذج';

  @override
  String get asrServicesModelDeleteAction => 'حذف التنزيل';

  @override
  String get asrServicesModelDownloadedLabel => 'تم تنزيله';

  @override
  String get asrServicesModelDownloadingLabel => 'جارٍ التنزيل…';

  @override
  String get asrServicesModelNotDownloadedLabel => 'لم يتم تنزيله';

  @override
  String asrServicesDownloadFailed(String error) {
    return 'فشل تنزيل النموذج: $error';
  }

  @override
  String get asrServicesSystemChecking => 'جارٍ التحقق…';

  @override
  String get asrServicesSystemAvailable => 'متاح';

  @override
  String get asrServicesSystemCheckFailed =>
      'خدمة التعرف على الكلام في النظام غير متاحة على هذا الجهاز.';

  @override
  String get asrServicesMicrophonePermissionDenied =>
      'لم يتم منح إذن الميكروفون.';

  @override
  String get asrServicesNoSpeechDetected => 'لم يتم رصد أي كلام.';

  @override
  String asrServicesRecognitionFailed(String error) {
    return 'فشل التعرف على الكلام: $error';
  }

  @override
  String get ttsServicesPageAddNotImplemented => 'إضافة خدمة TTS غير منفذة بعد';

  @override
  String get ttsServicesPageSystemTtsTitle => 'TTS النظام';

  @override
  String get ttsServicesPageSystemTtsAvailableSubtitle =>
      'استخدام تحويل النص إلى كلام المدمج في النظام';

  @override
  String ttsServicesPageSystemTtsUnavailableSubtitle(String error) {
    return 'غير متاح: $error';
  }

  @override
  String get ttsServicesPageSystemTtsUnavailableNotInitialized => 'غير مهيأ';

  @override
  String get ttsServicesPageTestSpeechText => 'مرحبًا، هذا اختبار صوتي.';

  @override
  String get ttsServicesPageConfigureTooltip => 'تكوين';

  @override
  String get ttsServicesPageTestVoiceTooltip => 'اختبار الصوت';

  @override
  String get ttsServicesPageStopTooltip => 'إيقاف';

  @override
  String get ttsServicesPageDeleteTooltip => 'حذف';

  @override
  String get ttsServicesPageSystemTtsSettingsTitle => 'إعدادات TTS النظام';

  @override
  String get ttsServicesPageEngineLabel => 'المحرك';

  @override
  String get ttsServicesPageAutoLabel => 'تلقائي';

  @override
  String get ttsServicesPageLanguageLabel => 'اللغة';

  @override
  String get ttsServicesPageSpeechRateLabel => 'سرعة الكلام';

  @override
  String get ttsServicesPagePitchLabel => 'نبرة الصوت';

  @override
  String get ttsServicesPageSettingsSavedMessage => 'تم حفظ الإعدادات.';

  @override
  String get ttsServicesPageDoneButton => 'تم';

  @override
  String get ttsServicesPageNetworkSectionTitle => 'TTS عبر الشبكة';

  @override
  String get ttsServicesPageNoNetworkServices => 'لا توجد خدمات TTS.';

  @override
  String get ttsServicesDialogAddTitle => 'إضافة خدمة TTS';

  @override
  String get ttsServicesDialogEditTitle => 'تعديل خدمة TTS';

  @override
  String get ttsServicesDialogProviderType => 'مزود الخدمة';

  @override
  String get ttsServicesDialogCancelButton => 'إلغاء';

  @override
  String get ttsServicesDialogAddButton => 'إضافة';

  @override
  String get ttsServicesDialogSaveButton => 'حفظ';

  @override
  String get ttsServicesFieldNameLabel => 'الاسم';

  @override
  String get ttsServicesFieldApiKeyLabel => 'مفتاح API';

  @override
  String get ttsServicesFieldBaseUrlLabel => 'عنوان API الأساسي';

  @override
  String get ttsServicesFieldModelLabel => 'النموذج';

  @override
  String get ttsServicesFieldVoiceLabel => 'الصوت';

  @override
  String get ttsServicesFieldVoiceIdLabel => 'معرّف الصوت';

  @override
  String get ttsServicesFieldEmotionLabel => 'العاطفة';

  @override
  String get ttsServicesFieldSpeedLabel => 'السرعة';

  @override
  String get ttsServicesFieldLanguageTypeLabel => 'نوع اللغة';

  @override
  String get ttsServicesFieldLanguageLabel => 'اللغة';

  @override
  String get ttsServicesFieldWorkspaceIdLabel => 'معرّف مساحة العمل';

  @override
  String get ttsServicesFieldRegionLabel => 'المنطقة';

  @override
  String get ttsServicesFieldFormatLabel => 'تنسيق الصوت';

  @override
  String get ttsServicesFieldOutputFormatLabel => 'تنسيق الإخراج';

  @override
  String get ttsServicesFieldSampleRateLabel => 'معدل العينة';

  @override
  String get ttsServicesFieldVolumeLabel => 'مستوى الصوت';

  @override
  String get ttsServicesFieldPitchLabel => 'نبرة الصوت';

  @override
  String get ttsServicesFieldLanguageBoostLabel => 'تعزيز اللغة';

  @override
  String get ttsServicesFieldBitrateLabel => 'معدل البت';

  @override
  String get ttsServicesFieldChannelLabel => 'القنوات';

  @override
  String get ttsServicesFieldSubtitlesLabel => 'توليد ترجمة';

  @override
  String get ttsServicesFieldPronunciationDictionaryLabel =>
      'قاموس النطق (إدخال واحد في كل سطر)';

  @override
  String get ttsServicesFieldInstructionLabel => 'وصف الأسلوب / الصوت';

  @override
  String get ttsServicesFieldStreamingLabel => 'البث المباشر';

  @override
  String get ttsServicesFieldOptimizeTextPreviewLabel => 'تحسين معاينة النص';

  @override
  String get ttsServicesFieldReferenceAudioLabel =>
      'الصوت المرجعي (URI بيانات WAV/MP3)';

  @override
  String get ttsServicesFieldChooseReferenceAudioButton =>
      'اختيار الصوت المرجعي';

  @override
  String get ttsServicesFieldTemperatureLabel => 'درجة العشوائية';

  @override
  String get ttsServicesFieldTopPLabel => 'Top-p';

  @override
  String get ttsServicesFieldLatencyLabel => 'وضع زمن الاستجابة';

  @override
  String get ttsServicesEmotionAutoLabel => 'مطابقة تلقائية';

  @override
  String get ttsServicesValidationApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get ttsServicesValidationReferenceIdRequired =>
      'معرّف الصوت / المرجع مطلوب';

  @override
  String get ttsServicesValidationInstructionRequired => 'وصف الصوت مطلوب';

  @override
  String ttsServicesValidationSampleRate(String format, String rates) {
    return 'يتطلب تنسيق $format معدل $rates هرتز.';
  }

  @override
  String get ttsServicesViewDetailsButton => 'عرض التفاصيل';

  @override
  String get ttsServicesDialogErrorTitle => 'تفاصيل الخطأ';

  @override
  String get ttsServicesCloseButton => 'إغلاق';

  @override
  String get ttsSettingsPageTitle => 'إعدادات TTS';

  @override
  String get ttsSettingsPlaybackSection => 'التشغيل';

  @override
  String get ttsSettingsAutoPlayTitle => 'التشغيل التلقائي لردود المساعد';

  @override
  String get ttsSettingsAutoPlayDescription =>
      'بدء تشغيل TTS تلقائيًا بعد اكتمال رد المساعد.';

  @override
  String get ttsSettingsCacheReplayTitle =>
      'إعادة استخدام الصوت عند إعادة التشغيل';

  @override
  String get ttsSettingsCacheReplayDescription =>
      'إعادة تشغيل الصوت الشبكي المُولَّد دون طلب خدمة TTS مجددًا.';

  @override
  String get ttsSettingsTextSelectionSection => 'اختيار النص';

  @override
  String get ttsSettingsTextSelectionFallbackDescription =>
      'إذا لم يُعثر على نص مطابق، يُشغَّل الرد كاملًا.';

  @override
  String get ttsSettingsTextSelectionFullTextTitle => 'النص الكامل';

  @override
  String get ttsSettingsTextSelectionFullTextDescription =>
      'تشغيل رد المساعد كاملًا.';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyTitle =>
      'النص داخل علامات الاقتباس فقط';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyDescription =>
      'تشغيل النص داخل “” أو ‘’ أو \"\" أو \'\' أو 「」 أو 『』.';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesTitle =>
      'النص خارج الأقواس';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesDescription =>
      'تخطي النص داخل () و（）。';

  @override
  String get ttsSettingsTextSelectionItalicOnlyTitle => 'النص المائل فقط';

  @override
  String get ttsSettingsTextSelectionItalicOnlyDescription =>
      'تشغيل نص Markdown أو HTML المائل.';

  @override
  String get ttsSettingsTextSelectionNonItalicTitle => 'النص غير المائل فقط';

  @override
  String get ttsSettingsTextSelectionNonItalicDescription =>
      'تخطي نص Markdown أو HTML المائل.';

  @override
  String get ttsFloatingPlayerLabel => 'مشغل TTS';

  @override
  String get ttsFloatingPauseTooltip => 'إيقاف مؤقت';

  @override
  String get ttsFloatingResumeTooltip => 'استئناف';

  @override
  String get ttsFloatingReplayTooltip => 'إعادة التشغيل';

  @override
  String get ttsFloatingRewind15Tooltip => 'الرجوع 15 ثانية';

  @override
  String get ttsFloatingForward15Tooltip => 'التقدم 15 ثانية';

  @override
  String get ttsFloatingSpeedTooltip => 'سرعة التشغيل';

  @override
  String get ttsFloatingCloseTooltip => 'إغلاق المشغل';

  @override
  String get ttsFloatingExpandTooltip => 'توسيع عناصر التحكم في التشغيل';

  @override
  String get ttsFloatingCollapseTooltip => 'طي عناصر التحكم في التشغيل';

  @override
  String get ttsFloatingSaveTooltip => 'حفظ الصوت';

  @override
  String get ttsSaveDialogTitle => 'حفظ صوت TTS';

  @override
  String get ttsSaveSuccess => 'تم حفظ الصوت بنجاح.';

  @override
  String get ttsSaveNothing => 'لا يوجد صوت متاح للحفظ.';

  @override
  String ttsSaveFailed(String message) {
    return 'فشل حفظ الصوت: $message';
  }

  @override
  String imageViewerPageShareFailedOpenFile(String message) {
    return 'تعذر المشاركة، تمت محاولة فتح الملف: $message';
  }

  @override
  String imageViewerPageShareFailed(String error) {
    return 'فشلت المشاركة: $error';
  }

  @override
  String get imageViewerPageShareButton => 'مشاركة الصورة';

  @override
  String get imageViewerPageCloseButton => 'إغلاق المعاينة';

  @override
  String get imageViewerPageSaveButton => 'حفظ الصورة';

  @override
  String get imageViewerPageCopyButton => 'نسخ الصورة';

  @override
  String get imageViewerPagePreviousButton => 'الصورة السابقة';

  @override
  String get imageViewerPageNextButton => 'الصورة التالية';

  @override
  String get imageViewerPageZoomInButton => 'تكبير';

  @override
  String get imageViewerPageZoomOutButton => 'تصغير';

  @override
  String get imageViewerPageResetZoomButton => 'إعادة تعيين التكبير';

  @override
  String get imageViewerPageFlipHorizontalButton => 'قلب أفقي';

  @override
  String get imageViewerPageFlipVerticalButton => 'قلب عمودي';

  @override
  String get imageViewerPageRotateLeftButton => 'تدوير إلى اليسار';

  @override
  String get imageViewerPageRotateRightButton => 'تدوير إلى اليمين';

  @override
  String imageViewerPageCounter(int index, int total) {
    return '$index/$total';
  }

  @override
  String imageViewerPageImageLabel(int index, int total) {
    return 'الصورة $index من $total';
  }

  @override
  String get imageViewerPageImageLoadFailed => 'تعذر تحميل الصورة';

  @override
  String get imageViewerPageSaveSuccess => 'تم الحفظ في المعرض';

  @override
  String imageViewerPageSaveFailed(String error) {
    return 'فشل الحفظ: $error';
  }

  @override
  String get settingsShare => 'SoLab - مساعد ذكاء اصطناعي مفتوح المصدر';

  @override
  String get searchProviderBingLocalDescription =>
      'يستخدم استخراج الويب لجلب نتائج Bing. لا يلزم مفتاح API؛ وقد يكون غير مستقر.';

  @override
  String get searchProviderDuckDuckGoDescription =>
      'بحث DuckDuckGo الذي يركّز على الخصوصية عبر DDGS. لا يلزم مفتاح API؛ ويدعم اختيار المنطقة.';

  @override
  String get searchProviderBraveDescription =>
      'محرك بحث مستقل من Brave. يركّز على الخصوصية دون تتبع أو إنشاء ملفات تعريف.';

  @override
  String get searchProviderExaDescription =>
      'بحث عصبي بفهم دلالي. ممتاز للبحث العلمي وإيجاد محتوى محدد.';

  @override
  String get searchProviderLinkUpDescription =>
      'واجهة بحث بإجابات موثقة بالمصادر. تقدم النتائج وملخصات مولّدة بالذكاء الاصطناعي.';

  @override
  String get searchProviderMetasoDescription =>
      'بحث صيني من Metaso. مُحسَّن للمحتوى الصيني مع قدرات ذكاء اصطناعي.';

  @override
  String get searchProviderSearXNGDescription =>
      'محرك بحث تجميعي يحترم الخصوصية. يلزم نسخة مستضافة ذاتيًا؛ دون تتبع.';

  @override
  String get searchProviderTavilyDescription =>
      'واجهة بحث بالذكاء الاصطناعي مُحسَّنة لنماذج LLM. تقدم نتائج عالية الجودة وذات صلة.';

  @override
  String get searchProviderZhipuDescription =>
      'بحث صيني بالذكاء الاصطناعي من Zhipu AI. مُحسَّن للمحتوى والاستعلامات الصينية.';

  @override
  String get searchProviderOllamaDescription =>
      'واجهة بحث ويب من Ollama. تُثري النماذج بمعلومات محدثة.';

  @override
  String get searchProviderJinaDescription =>
      'أساس بحث بالذكاء الاصطناعي مع التضمينات وإعادة الترتيب وقارئ الويب والبحث العميق والنماذج اللغوية الصغيرة. متعدد اللغات والوسائط.';

  @override
  String get searchServiceNameBingLocal => 'Bing (محلي)';

  @override
  String get searchServiceNameDuckDuckGo => 'DuckDuckGo';

  @override
  String get searchServiceNameTavily => 'Tavily';

  @override
  String get searchServiceNameExa => 'Exa';

  @override
  String get searchServiceNameZhipu => 'Zhipu AI';

  @override
  String get searchServiceNameSearXNG => 'SearXNG';

  @override
  String get searchServiceNameLinkUp => 'LinkUp';

  @override
  String get searchServiceNameBrave => 'Brave Search';

  @override
  String get searchServiceNameMetaso => 'Metaso';

  @override
  String get searchServiceNameOllama => 'Ollama';

  @override
  String get searchServiceNameJina => 'Jina';

  @override
  String get searchServiceNamePerplexity => 'Perplexity';

  @override
  String get searchProviderPerplexityDescription =>
      'واجهة بحث Perplexity API. نتائج ويب مرتبة مع عوامل تصفية للمنطقة والنطاقات.';

  @override
  String get searchServiceNameBocha => 'Bocha';

  @override
  String get searchProviderBochaDescription =>
      'واجهة بحث ويب Bocha. نتائج ويب دقيقة مع ملخصات اختيارية.';

  @override
  String get searchServiceNameDoubao => 'Doubao';

  @override
  String get searchProviderDoubaoDescription =>
      'واجهة بحث ويب Doubao من Volcano Engine.';

  @override
  String get searchServiceNameSerper => 'Serper';

  @override
  String get searchProviderSerperDescription =>
      'واجهة بحث Google من Serper. نتائج ويب سريعة مع عوامل تصفية اختيارية للبلد واللغة والوقت والصفحات.';

  @override
  String get searchServiceNameQuerit => 'Querit';

  @override
  String get searchProviderQueritDescription =>
      'واجهة بحث Querit لتطبيقات LLM. تُرجع نتائج ويب فورية مع عوامل تصفية للموقع والوقت والبلد واللغة.';

  @override
  String get searchServiceNameGrok => 'Grok';

  @override
  String get searchProviderGrokDescription =>
      'بحث Grok عبر واجهة xAI Responses API. يستخدم أدوات بحث الويب وX ويُرجع مصادر موثقة.';

  @override
  String get searchServiceNameStepFun => 'StepFun';

  @override
  String get searchProviderStepFunDescription =>
      'بحث ويب StepFun عبر POST /v1/search.';

  @override
  String get searchServiceNameFirecrawl => 'Firecrawl';

  @override
  String get searchProviderFirecrawlDescription =>
      'واجهة بحث Firecrawl Search API v2. مفتاح API اختياري. لا يُدعم الاستخراج (Scrape) هنا.';

  @override
  String get searchServiceNameTinyFish => 'TinyFish';

  @override
  String get searchProviderTinyFishDescription =>
      'واجهة بحث TinyFish Search API مع عوامل تصفية للمنطقة واللغة. يلزم مفتاح API. لا يُدعم الجلب/الاستخراج (Fetch/Scrape) هنا.';

  @override
  String get searchServiceNameAnySearch => 'AnySearch';

  @override
  String get searchProviderAnySearchDescription =>
      'بحث موحد لوكلاء الذكاء الاصطناعي مع توجيه تلقائي عبر الويب ومصادر البيانات المتخصصة. مفتاح API اختياري.';

  @override
  String get searchServiceNameKagi => 'Kagi';

  @override
  String get searchProviderKagiDescription =>
      'واجهة بحث Kagi Search API. تُرجع نتائج بحث ويب مميزة من Kagi.';

  @override
  String get searchServiceNameKimi => 'Kimi';

  @override
  String get searchProviderKimiDescription =>
      'واجهة بحث Kimi Search API. تُرجع نسخة Pro مقتطفات محتوى ويب ذات صلة؛ وتُرجع نسخة Basic العناوين والروابط والمقتطفات.';

  @override
  String get searchServiceNameParallel => 'Parallel';

  @override
  String get searchProviderParallelDescription =>
      'واجهة بحث Parallel Search API. تُرجع مقتطفات ويب مُحسَّنة لنماذج LLM مع أوضاع turbo وfast وbasic وadvanced.';

  @override
  String get searchServicesDialogSearchMode => 'وضع البحث';

  @override
  String get searchServiceNameYou => 'You.com';

  @override
  String get searchProviderYouDescription =>
      'واجهة بحث You.com Search API. تُرجع نتائج ويب وأخبار مع إبرازات أو مقتطفات.';

  @override
  String get searchServicesDialogContentMode => 'وضع المحتوى';

  @override
  String get searchServicesDialogHighlights => 'أبرز النتائج';

  @override
  String get searchServicesDialogSnippets => 'مقتطفات';

  @override
  String get searchServicesDialogWebSearch => 'بحث الويب';

  @override
  String get searchServicesDialogLlmContext => 'سياق LLM';

  @override
  String get searchServicesDialogMaximumTokens => 'الحد الأقصى للرموز';

  @override
  String get searchServicesDialogMaximumTokensInvalid =>
      'يجب أن يكون الحد الأقصى للرموز بين 1024 و32768.';

  @override
  String get searchServiceNameKelivo => 'SoLab';

  @override
  String get searchServicesDialogCountryOptional => 'البلد/المنطقة (اختياري)';

  @override
  String get searchServicesDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesDialogTimeFilterOptional =>
      'عامل تصفية الوقت (اختياري)';

  @override
  String get searchServicesDialogPageOptional => 'الصفحة (اختياري)';

  @override
  String get searchServicesDialogPageInvalid =>
      'يجب أن تكون الصفحة عددًا صحيحًا موجبًا.';

  @override
  String get searchServicesDialogSitesIncludeOptional =>
      'تضمين المواقع (اختياري)';

  @override
  String get searchServicesDialogSitesExcludeOptional =>
      'استبعاد المواقع (اختياري)';

  @override
  String get searchServicesDialogTimeRangeOptional => 'النطاق الزمني (اختياري)';

  @override
  String get searchServicesDialogCountriesOptional => 'البلدان (اختياري)';

  @override
  String get searchServicesDialogLanguagesOptional => 'اللغات (اختياري)';

  @override
  String get searchServicesDialogSitesHint => 'example.com, docs.example.com';

  @override
  String get searchServicesDialogTimeRangeHint => 'd7';

  @override
  String get searchServicesDialogCountriesHint => 'united states, japan';

  @override
  String get searchServicesDialogLanguagesHint => 'english, japanese';

  @override
  String get generationInterrupted => 'تمت مقاطعة التوليد';

  @override
  String get titleForLocale => 'محادثة جديدة';

  @override
  String get temporaryChatTitle => 'محادثة مؤقتة';

  @override
  String get temporaryChatEmptyMessage =>
      'لا تظهر المحادثات المؤقتة في السجل، وستُحذف نهائيًا بعد مغادرتك.';

  @override
  String get temporaryChatToggleTooltip => 'تبديل المحادثة المؤقتة';

  @override
  String get quickPhraseBackTooltip => 'رجوع';

  @override
  String get quickPhraseGlobalTitle => 'عبارة سريعة';

  @override
  String get quickPhraseAssistantTitle => 'العبارة السريعة للمساعد';

  @override
  String get quickPhraseAddTooltip => 'إضافة عبارة سريعة';

  @override
  String get quickPhraseEmptyMessage => 'لا توجد عبارات سريعة بعد';

  @override
  String get quickPhraseAddTitle => 'إضافة عبارة سريعة';

  @override
  String get quickPhraseEditTitle => 'تعديل عبارة سريعة';

  @override
  String get quickPhraseTitleLabel => 'العنوان';

  @override
  String get quickPhraseContentLabel => 'المحتوى';

  @override
  String get quickPhraseCancelButton => 'إلغاء';

  @override
  String get quickPhraseSaveButton => 'حفظ';

  @override
  String get instructionInjectionTitle => 'حقن التعليمات';

  @override
  String get instructionInjectionBackTooltip => 'رجوع';

  @override
  String get instructionInjectionAddTooltip => 'إضافة تعليمة';

  @override
  String get instructionInjectionImportTooltip => 'استيراد من الملفات';

  @override
  String get instructionInjectionEmptyMessage =>
      'لا توجد بطاقات حقن تعليمات بعد';

  @override
  String get instructionInjectionDefaultTitle => 'وضع التعلم';

  @override
  String get instructionInjectionAddTitle => 'إضافة حقن تعليمات';

  @override
  String get instructionInjectionEditTitle => 'تحرير حقن التعليمات';

  @override
  String get instructionInjectionNameLabel => 'الاسم';

  @override
  String get instructionInjectionPromptLabel => 'موجّه';

  @override
  String get instructionInjectionPositionLabel => 'موضع الحقن';

  @override
  String get instructionInjectionPositionBeforeSystem => 'قبل موجّه النظام';

  @override
  String get instructionInjectionPositionAfterSystem => 'بعد موجّه النظام';

  @override
  String get instructionInjectionPositionConversationStart => 'بداية المحادثة';

  @override
  String get instructionInjectionPositionBeforeLatestUser => 'قبل أحدث رسالة';

  @override
  String get instructionInjectionUngroupedGroup => 'بلا مجموعة';

  @override
  String get instructionInjectionGroupLabel => 'المجموعة';

  @override
  String get instructionInjectionGroupHint => 'اختياري';

  @override
  String instructionInjectionImportSuccess(int count) {
    return 'تم استيراد $count من التعليمات';
  }

  @override
  String get instructionInjectionSheetSubtitle =>
      'اختر موجّهًا لتطبيقه قبل المحادثة';

  @override
  String get mcpJsonEditButtonTooltip => 'تحرير JSON';

  @override
  String get mcpJsonEditTitle => 'تحرير JSON';

  @override
  String get mcpJsonEditParseFailed => 'فشل تحليل JSON';

  @override
  String get mcpJsonEditSavedApplied => 'تم الحفظ والتطبيق';

  @override
  String get mcpTimeoutSettingsTooltip => 'تعيين مهلة استدعاء الأداة';

  @override
  String get mcpTimeoutDialogTitle => 'مهلة استدعاء الأداة';

  @override
  String get mcpTimeoutSecondsLabel => 'مهلة استدعاء الأداة (بالثواني)';

  @override
  String get mcpTimeoutInvalid => 'أدخل عددًا موجبًا من الثواني';

  @override
  String get quickPhraseEditButton => 'تعديل';

  @override
  String get quickPhraseDeleteButton => 'حذف';

  @override
  String get quickPhraseMenuTitle => 'عبارة سريعة';

  @override
  String get chatInputBarQuickPhraseTooltip => 'عبارة سريعة';

  @override
  String get assistantEditQuickPhraseDescription =>
      'إدارة العبارات السريعة لهذا المساعد. انقر الزر أدناه لإضافة عبارات.';

  @override
  String get assistantEditManageQuickPhraseButton => 'إدارة العبارات السريعة';

  @override
  String get assistantEditPageMemoryTab => 'الذاكرة';

  @override
  String get assistantEditLocalToolTimeInfoTitle => 'معلومات الوقت';

  @override
  String get assistantEditLocalToolTimeInfoSubtitle =>
      'قراءة تاريخ الجهاز ويوم الأسبوع والوقت والمنطقة الزمنية وإزاحة UTC والطابع الزمني.';

  @override
  String get assistantEditLocalToolClipboardTitle => 'الحافظة';

  @override
  String get assistantEditLocalToolClipboardSubtitle =>
      'قراءة نص عادي من حافظة الجهاز أو الكتابة فيها عند الحاجة الصريحة.';

  @override
  String get assistantEditLocalToolTextToSpeechTitle => 'تحويل النص إلى كلام';

  @override
  String get assistantEditLocalToolTextToSpeechSubtitle =>
      'دع المساعد يقرأ النص بصوت عالٍ باستخدام تشغيل TTS المكوّن.';

  @override
  String get assistantEditLocalToolAskUserTitle => 'سؤال المستخدم';

  @override
  String get assistantEditLocalToolAskUserSubtitle =>
      'دع المساعد يطرح أسئلة قصيرة ويتابع بعد إجابتك.';

  @override
  String get assistantEditLocalToolCalculateTitle => 'الآلة الحاسبة';

  @override
  String get assistantEditLocalToolCalculateSubtitle =>
      'تقييم التعابير الرياضية، يدعم + - * / والأس والجذر التربيعي وsin وcos وغيرها.';

  @override
  String get assistantEditLocalToolLocationTitle => 'الموقع الحالي';

  @override
  String get assistantEditLocalToolLocationSubtitle =>
      'قراءة موقع لمرة واحدة من هذا الجهاز، يتطلب إذن الموقع.';

  @override
  String get assistantEditLocalToolWeatherTitle => 'الطقس';

  @override
  String get assistantEditLocalToolWeatherSubtitle =>
      'احصل على طقس Apple للموقع الحالي أو موقع محدد. يظهر إسناد WeatherKit في النتيجة.';

  @override
  String get assistantEditLocalToolHealthTitle => 'ملخص الصحة';

  @override
  String get assistantEditLocalToolHealthSubtitle =>
      'قراءة ملخص نشاط يحافظ على الخصوصية من Apple Health، يتطلب الوصول إلى بيانات الصحة.';

  @override
  String assistantEditLocalToolHealthSelectedCount(int selected, int total) {
    return 'تم تحديد $selected/$total';
  }

  @override
  String get healthDataSettingsTitle => 'بيانات الصحة';

  @override
  String get healthDataSettingsDescription =>
      'إشارات HealthKit المتاحة للمساعد الحالي في المحادثات اليومية. تتحكم المفاتيح فيما قد يحاول SoLab قراءته؛ وما زال iOS هو من يدير الوصول الفعلي إلى بيانات الصحة.';

  @override
  String healthDataSettingsBadge(int selected, int total) {
    return '$selected/$total مفعّلة';
  }

  @override
  String get healthDataSettingsIosReadTitle => 'قراءة صحة iOS';

  @override
  String get healthDataSettingsIosReadSubtitle =>
      'الجهاز متاح، ونطاق القراءة يديره iOS';

  @override
  String get healthDataSettingsOpenSystemSettings => 'فتح إعدادات النظام';

  @override
  String get healthDataSettingsEnableAll => 'تفعيل الكل';

  @override
  String get healthDataSettingsDisableAll => 'تعطيل الكل';

  @override
  String get healthDataSettingsCategoryActivity => 'النشاط';

  @override
  String get healthDataSettingsCategoryRest => 'الراحة';

  @override
  String get healthDataSettingsCategoryHeart => 'القلب';

  @override
  String get healthDataSettingsCategoryBody => 'الجسم';

  @override
  String get healthDataSettingsTypeStepsTitle => 'الخطوات';

  @override
  String get healthDataSettingsTypeStepsSubtitle => 'ملخص خطوات المشي';

  @override
  String get healthDataSettingsTypeDaylightTitle => 'ضوء الشمس';

  @override
  String get healthDataSettingsTypeDaylightSubtitle =>
      'مدة التعرض لضوء النهار في الخارج';

  @override
  String get healthDataSettingsTypeActiveEnergyTitle => 'الطاقة';

  @override
  String get healthDataSettingsTypeActiveEnergySubtitle =>
      'طاقة النشاط المحروقة';

  @override
  String get healthDataSettingsTypeExerciseMinutesTitle => 'التمارين';

  @override
  String get healthDataSettingsTypeExerciseMinutesSubtitle =>
      'دقائق تمارين Apple';

  @override
  String get healthDataSettingsTypeStandTimeTitle => 'الوقوف';

  @override
  String get healthDataSettingsTypeStandTimeSubtitle => 'مدة الوقوف';

  @override
  String get healthDataSettingsTypeDistanceTitle => 'المسافة';

  @override
  String get healthDataSettingsTypeDistanceSubtitle => 'مسافة المشي والجري';

  @override
  String get healthDataSettingsTypeWorkoutsTitle => 'التدريبات';

  @override
  String get healthDataSettingsTypeWorkoutsSubtitle =>
      'سجلات التدريب: النوع والمدة والمسافة والطاقة';

  @override
  String get healthDataSettingsTypeSleepTitle => 'النوم';

  @override
  String get healthDataSettingsTypeSleepSubtitle =>
      'آخر 24 ساعة: النوم ومدة البقاء في السرير وفترات الاستيقاظ ومراحل النوم';

  @override
  String get healthDataSettingsTypeMindfulnessTitle => 'الاسترخاء';

  @override
  String get healthDataSettingsTypeMindfulnessSubtitle =>
      'فترات التأمل أو الراحة';

  @override
  String get healthDataSettingsTypeHeartRateTitle => 'معدل ضربات القلب';

  @override
  String get healthDataSettingsTypeHeartRateSubtitle =>
      'أحدث عينة لمعدل ضربات القلب';

  @override
  String get healthDataSettingsTypeRestingHeartRateTitle =>
      'معدل ضربات القلب في الراحة';

  @override
  String get healthDataSettingsTypeRestingHeartRateSubtitle =>
      'عينة معدل ضربات القلب في حالة الراحة';

  @override
  String get healthDataSettingsTypeBloodOxygenTitle => 'أكسجين الدم';

  @override
  String get healthDataSettingsTypeBloodOxygenSubtitle => 'تشبع الدم بالأكسجين';

  @override
  String get healthDataSettingsTypeDietaryEnergyTitle => 'طاقة النظام الغذائي';

  @override
  String get healthDataSettingsTypeDietaryEnergySubtitle =>
      'سجل السعرات الغذائية';

  @override
  String get healthDataSettingsTypeWaterTitle => 'الماء';

  @override
  String get healthDataSettingsTypeWaterSubtitle => 'سجل كمية الماء المشروبة';

  @override
  String get healthDataSettingsTypeWeightTitle => 'الوزن';

  @override
  String get healthDataSettingsTypeWeightSubtitle => 'عينة وزن الجسم';

  @override
  String get healthDataSettingsTypeBmiTitle => 'BMI';

  @override
  String get healthDataSettingsTypeBmiSubtitle => 'مؤشر كتلة الجسم';

  @override
  String get healthDataSettingsTypeBloodGlucoseTitle => 'سكر الدم';

  @override
  String get healthDataSettingsTypeBloodGlucoseSubtitle => 'عينة سكر الدم';

  @override
  String get assistantEditLocalToolRemindersQueryTitle =>
      'الاستعلام عن التذكيرات';

  @override
  String get assistantEditLocalToolRemindersQuerySubtitle =>
      'قراءة التذكيرات على هذا الجهاز، يتطلب الوصول الكامل إلى التذكيرات.';

  @override
  String get assistantEditLocalToolRemindersCreateTitle => 'إنشاء تذكير';

  @override
  String get assistantEditLocalToolRemindersCreateSubtitle =>
      'إنشاء تذكير على هذا الجهاز بعد تأكيدك، يتطلب الوصول الكامل إلى التذكيرات.';

  @override
  String get assistantEditLocalToolRemindersCompleteTitle => 'إكمال تذكير';

  @override
  String get assistantEditLocalToolRemindersCompleteSubtitle =>
      'وضع علامة «تم» على تذكير بعد تأكيدك، يتطلب الوصول الكامل إلى التذكيرات.';

  @override
  String get assistantEditMemorySwitchDescription =>
      'السماح للمساعد بإنشاء الذكريات واستخدامها عبر المحادثات.';

  @override
  String get assistantEditRecentChatsSwitchTitle => 'مرجع المحادثات الأخيرة';

  @override
  String get assistantEditRecentChatsSwitchDescription =>
      'تضمين عناوين المحادثات الأخيرة للمساعدة في السياق.';

  @override
  String get assistantEditAddMemoryButton => 'إضافة ذاكرة';

  @override
  String get assistantEditMemoryEmpty => 'لا توجد ذكريات بعد';

  @override
  String get assistantEditMemoryDialogTitle => 'الذاكرة';

  @override
  String get assistantEditMemoryDialogHint => 'أدخل محتوى الذاكرة';

  @override
  String get assistantEditAddQuickPhraseButton => 'إضافة عبارة سريعة';

  @override
  String get multiKeyPageDeleteSnackbarDeletedOne => 'تم حذف مفتاح واحد';

  @override
  String get multiKeyPageUndo => 'تراجع';

  @override
  String get multiKeyPageUndoRestored => 'تمت الاستعادة';

  @override
  String get multiKeyPageDeleteErrorsTooltip => 'حذف الأخطاء';

  @override
  String get multiKeyPageDeleteErrorsConfirmTitle =>
      'حذف جميع المفاتيح الخاطئة؟';

  @override
  String get multiKeyPageDeleteErrorsConfirmContent =>
      'سيؤدي هذا إلى إزالة جميع المفاتيح المميزة كخاطئة.';

  @override
  String multiKeyPageDeletedErrorsSnackbar(int n) {
    return 'تم حذف $n من المفاتيح الخاطئة';
  }

  @override
  String get providerDetailPageProviderTypeTitle => 'نوع المزود';

  @override
  String get displaySettingsPageChatItemDisplayTitle => 'عرض عناصر المحادثة';

  @override
  String get displaySettingsPageRenderingSettingsTitle => 'إعدادات العرض';

  @override
  String get displaySettingsPageBehaviorStartupTitle => 'السلوك وبدء التشغيل';

  @override
  String get displaySettingsPageHapticsSettingsTitle => 'التغذية اللمسية';

  @override
  String get assistantSettingsNoPromptPlaceholder => 'لا يوجد موجّه بعد';

  @override
  String get providersPageMultiSelectTooltip => 'تحديد متعدد';

  @override
  String get providersPageDeleteSelectedConfirmContent =>
      'حذف المزودين المحددين؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get providersPageDeleteSelectedSnackbar => 'تم حذف المزودين المحددين';

  @override
  String providersPageExportSelectedTitle(int count) {
    return 'تصدير $count من المزودين';
  }

  @override
  String get providersPageExportCopyButton => 'نسخ';

  @override
  String get providersPageExportShareButton => 'مشاركة';

  @override
  String get providersPageExportCopiedSnackbar => 'تم نسخ رمز التصدير';

  @override
  String get providersPageDeleteAction => 'حذف';

  @override
  String get providersPageExportAction => 'تصدير';

  @override
  String get providersPageRestoreDeletedTooltip =>
      'استعادة المزودين المدمجين المحذوفين';

  @override
  String get providersPageRestoreDeletedTitle => 'المزودون المدمجون المحذوفون';

  @override
  String get providersPageRestoreDeletedButton => 'استعادة';

  @override
  String providersPageRestoredSnackbar(String name) {
    return 'تمت استعادة $name';
  }

  @override
  String get assistantEditPresetTitle => 'محادثة مُعدّة مسبقًا';

  @override
  String get assistantEditPresetAddUser => 'إضافة رسالة مستخدم مُعدّة';

  @override
  String get assistantEditPresetAddAssistant => 'إضافة رسالة مساعد مُعدّة';

  @override
  String get assistantEditPresetInputHintUser => 'أدخل رسالة المستخدم…';

  @override
  String get assistantEditPresetInputHintAssistant => 'أدخل رسالة المساعد…';

  @override
  String get assistantEditPresetEmpty => 'لا توجد رسائل مُعدّة بعد';

  @override
  String get assistantEditPresetEditDialogTitle => 'تحرير الرسالة المُعدّة';

  @override
  String get assistantEditPresetRoleUser => 'المستخدم';

  @override
  String get assistantEditPresetRoleAssistant => 'المساعد';

  @override
  String get desktopTtsPleaseAddProvider =>
      'أضف مزود تحويل النص إلى كلام (TTS) أولًا';

  @override
  String get settingsPageNetworkProxy => 'وكيل الشبكة';

  @override
  String get networkProxyEnableLabel => 'تفعيل الوكيل';

  @override
  String get networkProxySettingsHeader => 'إعدادات الوكيل';

  @override
  String get networkProxyType => 'نوع الوكيل';

  @override
  String get networkProxyTypeHttp => 'HTTP';

  @override
  String get networkProxyTypeHttps => 'HTTPS';

  @override
  String get networkProxyTypeSocks5 => 'SOCKS5';

  @override
  String get networkProxyServerHost => 'الخادم';

  @override
  String get networkProxyPort => 'المنفذ';

  @override
  String get networkProxyUsername => 'اسم المستخدم';

  @override
  String get networkProxyPassword => 'كلمة المرور';

  @override
  String get networkProxyBypassLabel => 'تجاوز الوكيل';

  @override
  String get networkProxyBypassHint =>
      'مضيفات أو CIDR مفصولة بفواصل، مثال: localhost,127.0.0.1,192.168.0.0/16,*.local';

  @override
  String get networkProxyOptionalHint => 'اختياري';

  @override
  String get networkProxyTestHeader => 'اختبار الاتصال';

  @override
  String get networkProxyTestUrlHint => 'عنوان URL للاختبار';

  @override
  String get networkProxyTestButton => 'اختبار';

  @override
  String get networkProxyTesting => 'جارٍ الاختبار…';

  @override
  String get networkProxyTestSuccess => 'نجح الاتصال';

  @override
  String networkProxyTestFailed(String error) {
    return 'فشل الاختبار: $error';
  }

  @override
  String get networkProxyNoUrl => 'أدخل عنوان URL';

  @override
  String get networkProxyPriorityNote =>
      'عند تفعيل الوكيل العام ووكيل المزود معًا، تكون الأولوية لوكيل المزود.';

  @override
  String get settingsPageAutoRetry => 'إعادة المحاولة التلقائية';

  @override
  String get autoRetryEnableLabel => 'تفعيل إعادة المحاولة التلقائية';

  @override
  String get autoRetryMaxRetries => 'الحد الأقصى لإعادة المحاولة';

  @override
  String get autoRetryInitialDelay => 'التأخير الأولي (مللي ثانية)';

  @override
  String get autoRetryMultiplier => 'مضاعف التراجع التدريجي';

  @override
  String get autoRetryMaxDelay => 'الحد الأقصى للتأخير (مللي ثانية)';

  @override
  String get autoRetryJitter => 'تفاوت عشوائي';

  @override
  String get autoRetryJitterSubtitle => 'عشوائية كل انتظار بنسبة ±20%';

  @override
  String get autoRetryOnNetworkError => 'إعادة المحاولة عند أخطاء الشبكة';

  @override
  String get autoRetryStatusCodes => 'رموز الحالة القابلة لإعادة المحاولة';

  @override
  String get autoRetryKeywords => 'كلمات إعادة المحاولة';

  @override
  String get autoRetryStopKeywords => 'كلمات إيقاف إعادة المحاولة';

  @override
  String get autoRetryAddHint => 'إضافة';

  @override
  String get autoRetryRestoreDefaults => 'استعادة الافتراضيات';

  @override
  String get autoRetryFooter =>
      'تعمل إعادة المحاولة التلقائية فقط إذا لم تُنتج استجابة النموذج الحالية أي مخرجات بعد.';

  @override
  String autoRetryCountdown(int seconds, int attempt, int maxRetries) {
    return '$seconds ثوانٍ حتى إعادة المحاولة ($attempt/$maxRetries)';
  }

  @override
  String get desktopShowProviderInModelCapsule =>
      'إظهار المزود في كبسولة النموذج';

  @override
  String get messageWebViewOpenInBrowser => 'فتح في المتصفح';

  @override
  String get messageWebViewConsoleLogs => 'سجلات وحدة التحكم';

  @override
  String get messageWebViewNoConsoleMessages => 'لا توجد رسائل وحدة تحكم';

  @override
  String get messageWebViewRefreshTooltip => 'تحديث';

  @override
  String get messageWebViewForwardTooltip => 'إلى الأمام';

  @override
  String get chatInputBarOcrTooltip => 'التعرف الضوئي على الحروف في الصور';

  @override
  String get providerDetailPageMultiSelectButton => 'تحديد متعدد';

  @override
  String get providerDetailPageBatchDetectButton => 'الكشف';

  @override
  String get providerDetailPageBatchDetecting => 'جارٍ الكشف…';

  @override
  String get providerDetailPageBatchDetectStart => 'بدء الكشف';

  @override
  String get providerDetailPageDetectSuccess => 'نجح الكشف';

  @override
  String get providerDetailPageDetectFailed => 'فشل الكشف';

  @override
  String get providerDetailPageDeleteSelectedModelsButton => 'حذف';

  @override
  String get providerDetailPageDeleteSelectedModelsTooltip =>
      'حذف النماذج المحددة';

  @override
  String providerDetailPageDeleteSelectedModelsConfirm(int count) {
    return 'حذف $count نموذج محدد؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get providerDetailPageDeleteFailedDetectedModelsButton =>
      'حذف غير المتاح';

  @override
  String get providerDetailPageDeleteFailedDetectedModelsTooltip =>
      'حذف النماذج التي فشل كشفها';

  @override
  String providerDetailPageDeleteFailedDetectedModelsConfirm(int count) {
    return 'حذف $count نموذج فشل كشفها؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String providerDetailPageSelectedModelsDeletedSnackbar(int count) {
    return 'تم حذف $count نموذج';
  }

  @override
  String get providerDetailPageDeleteAllModelsTooltip => 'حذف جميع النماذج';

  @override
  String get providerDetailPageDeleteAllModelsWarning =>
      'لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get requestLogSettingTitle => 'تسجيل الطلبات';

  @override
  String get requestLogSettingSubtitle =>
      'عند التفعيل، تُكتب تفاصيل الطلب/الاستجابة في logs/logs.txt (يُدوَّر يوميًا).';

  @override
  String get flutterLogSettingTitle => 'تسجيل Flutter';

  @override
  String get flutterLogSettingSubtitle =>
      'عند التفعيل، تُكتب أخطاء Flutter ومخرجات print في logs/flutter_logs.txt (يُدوَّر يوميًا).';

  @override
  String get contextLogSettingTitle => 'سجل السياق';

  @override
  String get contextLogSettingSubtitle =>
      'عند التفعيل، تُكتب الرسائل الفعلية المرسلة إلى النموذج في logs/context_logs.txt (تُدوَّر يوميًا).';

  @override
  String get contextLogViewerTitle => 'السياق';

  @override
  String contextLogSnapshotMessages(int count) {
    return '$count رسائل';
  }

  @override
  String contextLogSnapshotTokens(int count) {
    return '$count رموز';
  }

  @override
  String get contextLogSourceSystemPrompt => 'الموجّه النظامي';

  @override
  String get contextLogSourceMemoryRules => 'قواعد الذاكرة';

  @override
  String get contextLogSourceSearchPrompt => 'موجّه البحث';

  @override
  String get contextLogSourceInstructionInjection => 'تعليمة';

  @override
  String get contextLogSourceWorldBook => 'كتاب العالم';

  @override
  String get contextLogSourceMemorySnapshot => 'لقطة الذاكرة';

  @override
  String get contextLogSourceChatHistory => 'سجل المحادثة';

  @override
  String get contextLogSourceToolCall => 'استدعاء أداة';

  @override
  String get contextLogSourceToolResult => 'نتيجة الأداة';

  @override
  String get contextLogTokensEstimateHint =>
      'أعداد الرموز تقديرية فقط؛ اعتمد الاستهلاك الفعلي للنموذج كمصدر موثوق.';

  @override
  String contextLogSnapshotsCount(int count) {
    return '$count لقطات';
  }

  @override
  String get contextLogSnapshotFallbackTitle => 'لقطة';

  @override
  String get contextLogKindFull => 'لقطة كاملة';

  @override
  String get contextLogKindUpdate => 'تحديث تدريجي';

  @override
  String get contextLogSectionComposition => 'التكوين';

  @override
  String get contextLogLoadOlder => 'تحميل السجلات الأقدم';

  @override
  String get contextLogLoading => 'جارٍ التحميل...';

  @override
  String get contextLogAllLoaded => 'تم تحميل كل السجلات';

  @override
  String get logViewerTitle => 'سجلات الطلبات';

  @override
  String get logViewerEmpty => 'لا توجد سجلات بعد';

  @override
  String get logViewerCurrentLog => 'السجل الحالي';

  @override
  String get logViewerExport => 'تصدير';

  @override
  String get logViewerOpenFolder => 'فتح مجلد السجلات';

  @override
  String logViewerRequestsCount(int count) {
    return '$count من الطلبات';
  }

  @override
  String get logViewerFieldId => 'المعرّف';

  @override
  String get logViewerFieldMethod => 'الطريقة';

  @override
  String get logViewerFieldStatus => 'الحالة';

  @override
  String get logViewerFieldStarted => 'بدأ';

  @override
  String get logViewerFieldEnded => 'انتهى';

  @override
  String get logViewerFieldDuration => 'المدة';

  @override
  String get logViewerSectionSummary => 'ملخص';

  @override
  String get logViewerSectionParameters => 'المعلمات';

  @override
  String get logViewerSectionRequestHeaders => 'ترويسات الطلب';

  @override
  String get logViewerSectionRequestBody => 'جسم الطلب';

  @override
  String get logViewerSectionResponseHeaders => 'ترويسات الاستجابة';

  @override
  String get logViewerSectionResponseBody => 'جسم الاستجابة';

  @override
  String get logViewerSectionWarnings => 'التحذيرات';

  @override
  String get logViewerErrorTitle => 'خطأ';

  @override
  String logViewerMoreCount(int count) {
    return '+$count إضافية';
  }

  @override
  String get logViewerSectionAttachments => 'المرفقات';

  @override
  String get logViewerPayloadOmitted => 'تم حذفها';

  @override
  String get logViewerShowMore => 'عرض المزيد';

  @override
  String get logSettingsTitle => 'إعدادات السجلات';

  @override
  String get logSettingsSaveOutput => 'حفظ مخرجات الاستجابة';

  @override
  String get logSettingsSaveOutputSubtitle =>
      'تسجيل كل جزء متدفق (قد يبطئ التوليد). أجسام أخطاء HTTP تُسجل دائمًا.';

  @override
  String get logSettingsElidePayloads => 'حذف الحمولات الكبيرة';

  @override
  String get logSettingsElidePayloadsSubtitle =>
      'استبدال الصور والملفات المضمنة بصيغة base64 بعنصر نائب. يبقي السجلات صغيرة ويجعل العارض أسرع.';

  @override
  String get logSettingsAutoDelete => 'الحذف التلقائي';

  @override
  String get logSettingsAutoDeleteSubtitle =>
      'حذف السجلات الأقدم من عدد الأيام المحدد';

  @override
  String get logSettingsAutoDeleteDisabled => 'معطل';

  @override
  String logSettingsAutoDeleteDays(int count) {
    return '$count من الأيام';
  }

  @override
  String get logSettingsMaxSize => 'الحد الأقصى لحجم السجل';

  @override
  String get logSettingsMaxSizeSubtitle => 'عند التجاوز، تُحذف أقدم السجلات';

  @override
  String get logSettingsMaxSizeUnlimited => 'غير محدود';

  @override
  String get assistantEditManageSummariesTitle => 'إدارة الملخصات';

  @override
  String get assistantEditSummaryEmpty => 'لا توجد ملخصات بعد';

  @override
  String get assistantEditSummaryDialogTitle => 'تحرير الملخص';

  @override
  String get assistantEditSummaryDialogHint => 'أدخل محتوى الملخص';

  @override
  String get assistantEditDeleteSummaryTitle => 'مسح الملخص';

  @override
  String get assistantEditDeleteSummaryContent =>
      'هل أنت متأكد من مسح هذا الملخص؟';

  @override
  String get homePageProcessingFiles => 'جارٍ معالجة الملفات...';

  @override
  String get settingsPageWorldBook => 'كتاب العالم';

  @override
  String get settingsPageMemory => 'الذاكرة';

  @override
  String get memorySettingsPageTitle => 'الذاكرة';

  @override
  String get memorySettingsGlobalSubtitle => 'وضع الذاكرة والنموذج والموجّهات';

  @override
  String get memorySettingsModeSection => 'وضع الذاكرة';

  @override
  String get memorySettingsModelSection => 'نموذج الذاكرة';

  @override
  String get memorySettingsModelTitle => 'نموذج المعالجة';

  @override
  String get memorySettingsModelUnset => 'غير محدد';

  @override
  String get memorySettingsModelTip =>
      'بعد تفعيل «التنظيم التلقائي للذاكرة»، يُستدعى هذا النموذج كثيرًا في الخلفية. يُفضَّل اختيار نموذج رخيص وسريع.';

  @override
  String get memorySettingsAboutTitle => 'عن الذاكرة';

  @override
  String get memorySettingsAboutSubtitle => 'كيف تعمل الذاكرة ومتى تُشغَّل';

  @override
  String get memoryAboutQuickstartTitle => 'البدء';

  @override
  String get memoryAboutQuickstartBody =>
      '1. في «الإعدادات ← الذاكرة»، اختر نموذج معالجة.\n2. في تبويب «الذاكرة» الخاص بالمساعد، فعّل الذاكرة طويلة المدى والتنظيم التلقائي.\n3. تحدث لبضع جولات أو اضغط «تنظيم»، ثم افتح «كل الذكريات» لترى ما تم حفظه.';

  @override
  String get memoryAboutTypesTitle => 'أنواع الذاكرة';

  @override
  String get memoryAboutTypesBody =>
      'الهوية: حقائق ثابتة عن المستخدم، مثل كيفية مخاطبته ودوره ولغته وتفضيلاته طويلة المدى. اكتب عبارات كاملة بصيغة الغائب.\n\nسير العمل: كيف يحب إنجاز عمله — الأدوات والتنسيقات وعادات المراجعة.\n\nالنبرة: كيف يريد أن يتحدث المساعد — مثل النبرة وطول الردود وأسلوب اللغة.\n\nالتعليمات: قواعد دائمة يجب على المساعد اتباعها، وليست مهام لمرة واحدة من هذه المحادثة.';

  @override
  String get memoryAboutScopeTitle => 'عام أم خاص بالمساعد';

  @override
  String get memoryAboutScopeBody =>
      'الذكريات العامة تُحقن لكل مساعد. أما ذكريات نطاق المساعد فلا يراها إلا ذلك المساعد. استخدم النطاق العام للحقائق التي يجب أن ترافق المستخدم في كل مكان، واستخدم نطاق المساعد للقواعد أو السياق الخاص بشخصية واحدة.';

  @override
  String get memoryAboutInjectionTitle => 'كيف تُحقن الذكريات';

  @override
  String get memoryAboutInjectionBody =>
      'في بداية المحادثة، تُوضَع أحدث العناصر من كل نوع في سياق النموذج. إذا تجاوز نوعٌ ما حد الحقن، تُوسَم الكتلة بـ mode=\"summary\" مع ذكر العدد الإجمالي وعدد العناصر المعروضة؛ ويمكن جلب الباقي باستخدام memory_search_profile. ارفع الحد في «الإعدادات ← الذاكرة» لمزيد من الاكتمال بتكلفة رموز أعلى.';

  @override
  String get memoryAboutPipelineTitle => 'خط المعالجة في الخلفية';

  @override
  String get memoryAboutPipelineBody =>
      'يعمل التنظيم التلقائي بعد المحادثات: يقرر ما إذا كان هناك ما يستحق التذكر، ثم يستخرج المرشحات، ويزيل التكرار ويدمج، ثم يلخّص عناصر الهوية في ملف المستخدم عند الحاجة. ويمكنك أيضًا الضغط على «تنظيم» في تبويب «الذاكرة» الخاص بالمساعد. ولهذا يُستدعى نموذج المعالجة كثيرًا.';

  @override
  String get memoryAboutCacheTitle => 'حافظ على سلامة التخزين المؤقت';

  @override
  String get memoryAboutCacheBody =>
      'يُبقي بادئة الذاكرة المحقونة ثابتة حتى تتمكن المحادثات غير المعدّلة من إعادة استخدام ذاكرة التخزين المؤقت للموجّه، مما يخفض التكلفة وزمن الاستجابة. تجنّب التعديلات الجماعية أو إعادة الترتيب دون داعٍ. أما تعديلات العناصر المنفردة اليومية فتأثيرها محدود عادةً.';

  @override
  String get memoryAboutFaqTitle => 'الأسئلة الشائعة';

  @override
  String get memoryAboutFaqWhyNotRememberedTitle => 'لماذا لم يُحفَظ هذا؟';

  @override
  String get memoryAboutFaqWhyNotRememberedBody =>
      'يُتخطّى التنظيم عندما لا توجد رسائل جديدة كافية للتنظيم، أو لا توجد رسائل جديدة أصلًا، أو لم يُختر نموذج معالجة للذاكرة. المحادثات المؤقتة لا تُحفظ في الذاكرة. ويمكنك أيضًا إيقاف الذاكرة أو التنظيم التلقائي لكل مساعد على حدة.';

  @override
  String get memorySettingsThinkingTitle => 'تفعيل التفكير';

  @override
  String get memorySettingsThinkingSubtitle =>
      'السماح لنموذج الذاكرة باستخدام الاستدلال عند دعمه';

  @override
  String get memorySettingsInjectionSection => 'حقن الذاكرة';

  @override
  String get memorySettingsInjectionMaxItemsTitle =>
      'عدد العناصر المحقونة لكل نوع';

  @override
  String get memorySettingsInjectionMaxItemsSubtitle =>
      'عندما يتجاوز نوعٌ ما هذا الحد، تُحقن أحدث العناصر فقط. ويمكن جلب الباقي باستخدام memory_search_profile. العدد الأكبر أكثر اكتمالًا لكنه يستهلك رموزًا أكثر. إذا خصصت موجّه القواعد، حدّثه أو استعد الافتراضي.';

  @override
  String memorySettingsInjectionMaxItemsOption(int n) {
    return '$n';
  }

  @override
  String get memorySettingsInjectionMaxItemsCustomButton => 'مخصص';

  @override
  String get memorySettingsInjectionMaxItemsCustomTitle => 'عدد حقن مخصص';

  @override
  String get memorySettingsInjectionMaxItemsCustomDescription =>
      'أدخل رقمًا بين 1 و100.';

  @override
  String get memorySettingsInjectionMaxItemsCustomLabel => 'العدد';

  @override
  String get memorySettingsInjectionMaxItemsCustomHint => '1–100';

  @override
  String get memorySettingsInjectionMaxItemsCustomInvalid =>
      'أدخل رقمًا بين 1 و100';

  @override
  String get memorySettingsPromptLangSection => 'لغة الموجّه';

  @override
  String get memorySettingsPromptLangAuto => 'تلقائي';

  @override
  String get memorySettingsPromptLangAutoSubtitle =>
      'اتباع لغة الواجهة (الصينية: zh، وغيرها: en)';

  @override
  String get memorySettingsPromptLangZh => 'الصينية';

  @override
  String get memorySettingsPromptLangZhSubtitle =>
      'استخدام موجّهات الذاكرة وأوصاف الأدوات بالصينية دائمًا';

  @override
  String get memorySettingsPromptLangEn => 'الإنجليزية';

  @override
  String get memorySettingsPromptLangEnSubtitle =>
      'استخدام موجّهات الذاكرة وأوصاف الأدوات بالإنجليزية دائمًا';

  @override
  String get memorySettingsPromptsSection => 'قوالب الموجّهات';

  @override
  String get memorySettingsLegacyPromptTitle => 'قواعد الذاكرة القديمة';

  @override
  String get memoryPromptEditRulesTitle => 'قواعد الذاكرة';

  @override
  String get memoryPromptEditRulesSubtitle =>
      'تُحقن في موجّه نظام المحادثة الرئيسي';

  @override
  String get memoryPromptEditGateTitle => 'حارس البوابة';

  @override
  String get memoryPromptEditGateSubtitle =>
      'يقرر ما إذا كانت الجولة تستحق التذكر';

  @override
  String get memoryPromptEditExtractTitle => 'الاستخراج';

  @override
  String get memoryPromptEditExtractSubtitle =>
      'يستخرج عناصر الذاكرة المرشحة من المحادثة';

  @override
  String get memoryPromptEditSmartAddTitle => 'الإضافة الذكية';

  @override
  String get memoryPromptEditSmartAddSubtitle =>
      'حكم إزالة التكرار: NEW / MERGE / CONFLICT / SKIP';

  @override
  String get memoryPromptEditDistillTitle => 'ملخّص الملف الشخصي';

  @override
  String get memoryPromptEditDistillSubtitle =>
      'يلخّص ذكريات الهوية في حقول الملف الشخصي';

  @override
  String get memoryPromptEditMigrateTitle => 'ترحيل الذاكرة القديمة';

  @override
  String get memoryPromptEditMigrateSubtitle =>
      'يُستخدم عند إعادة صياغة نص الذاكرة أثناء الترحيل';

  @override
  String get memoryPromptEditReset => 'استعادة الافتراضي';

  @override
  String get memoryPromptEditSave => 'حفظ';

  @override
  String get memoryPromptEditSectionPerItem => 'موجّه لكل عنصر';

  @override
  String get memoryPromptEditSectionBatch => 'موجّه مجمّع';

  @override
  String get memorySettingsEntriesSection => 'كل الذكريات';

  @override
  String get memorySettingsLegacySection => 'الذاكرة القديمة';

  @override
  String get memorySettingsEntriesTitle => 'قائمة الذاكرة';

  @override
  String get memorySettingsEntriesSubtitle =>
      'تصفح الذكريات وعدّلها وأرشفها واحذفها';

  @override
  String get memorySettingsProfileTitle => 'ملف المستخدم';

  @override
  String get memorySettingsProfileSubtitle => 'حقول هوية منظمة للنموذج';

  @override
  String get memorySettingsLegacyTitle => 'الذكريات القديمة (للقراءة فقط)';

  @override
  String get memorySettingsLegacySubtitle => 'ذكريات قديمة من إصدارات سابقة';

  @override
  String get memoryEntryTypeIdentity => 'الهوية';

  @override
  String get memoryEntryTypeWorkflow => 'سير العمل';

  @override
  String get memoryEntryTypeVoice => 'النبرة';

  @override
  String get memoryEntryTypeInstruction => 'تعليمات';

  @override
  String get memoryEntryScopeGlobal => 'عام';

  @override
  String get memoryEntryScopeAssistant => 'هذا المساعد فقط';

  @override
  String memoryEntryScopeAssistantNamed(String name) {
    return '$name';
  }

  @override
  String get memoryEntrySourceManual => 'يدوي';

  @override
  String get memoryEntrySourceTool => 'أداة';

  @override
  String get memoryEntrySourceExtracted => 'مستخرج';

  @override
  String get memoryEntrySourceDistilled => 'ملخّص';

  @override
  String get memoryEntryStatusActive => 'نشط';

  @override
  String get memoryEntryStatusArchived => 'مؤرشف';

  @override
  String memoryEntryUpdatedAt(String date) {
    return 'حُدِّث في $date';
  }

  @override
  String get memoryEntryActionEdit => 'تعديل';

  @override
  String get memoryEntryActionDelete => 'حذف';

  @override
  String get memoryEntryActionArchive => 'أرشفة';

  @override
  String get memoryEntryActionRestore => 'استعادة';

  @override
  String get memoryEntryActionSwitchScope => 'تغيير النطاق';

  @override
  String get memoryEntryActionBatchDelete => 'حذف المحدد';

  @override
  String get memoryEntryActionAdd => 'إضافة ذاكرة';

  @override
  String get memoryEntryDeleteConfirmTitle => 'حذف هذه الذاكرة؟';

  @override
  String get memoryEntryDeleteConfirmContent =>
      'سيؤدي هذا إلى حذف الذاكرة نهائيًا، ولا يمكن التراجع عنه.';

  @override
  String memoryEntryBatchDeleteConfirmTitle(int count) {
    return 'حذف $count ذكريات؟';
  }

  @override
  String get memoryEntryBatchDeleteConfirmContent =>
      'سيتم حذف الذكريات المحددة نهائيًا.';

  @override
  String get memoryEntrySwitchScopeConfirmTitle => 'تغيير نطاق الذاكرة؟';

  @override
  String get memoryEntrySwitchScopeToGlobal =>
      'جعل هذه الذاكرة عامة (مشتركة بين المساعدين)؟';

  @override
  String get memoryEntrySwitchScopeToAssistant =>
      'قصر هذه الذاكرة على المساعد الحالي؟';

  @override
  String get memoryEntryArchivedSection => 'المؤرشفة';

  @override
  String get memoryEntryEmpty => 'لا توجد ذكريات بعد';

  @override
  String get memoryEntryEmptyDisabled =>
      'الذاكرة طويلة المدى متوقفة لهذا المساعد';

  @override
  String get memoryEntryEditTitle => 'تعديل الذاكرة';

  @override
  String get memoryEntryCreateTitle => 'ذاكرة جديدة';

  @override
  String get memoryEntryContentHint => 'أدخل محتوى الذاكرة';

  @override
  String get memoryEntryTypeLabel => 'النوع';

  @override
  String get memoryEntryScopeLabel => 'النطاق';

  @override
  String get memoryFilterScopeAll => 'كل النطاقات';

  @override
  String get memoryFilterScopeGlobal => 'عام فقط';

  @override
  String get memoryProjectFilterAll => 'كل مساحات العمل';

  @override
  String get memoryProjectFilterTitle => 'مساحة العمل';

  @override
  String get memoryProjectUnknown => 'مساحة عمل غير معروفة';

  @override
  String get memoryProjectBadgeTooltip => 'مرئية في مساحة العمل هذه فقط';

  @override
  String get memoryFilterScopeAssistant => 'المساعد';

  @override
  String get memoryFilterTypeAll => 'كل الأنواع';

  @override
  String get memoryFilterStatusAll => 'كل الحالات';

  @override
  String get memoryFilterStatusActive => 'نشط';

  @override
  String get memoryFilterStatusArchived => 'مؤرشف';

  @override
  String get memorySearchHint => 'ابحث في الذكريات';

  @override
  String get memorySearchEmpty => 'لا توجد ذكريات مطابقة';

  @override
  String memoryOrphanBanner(int count) {
    return '$count ذكريات يتيمة لمساعد (تم حذف المساعد)';
  }

  @override
  String get memoryOrphanCleanupButton => 'تنظيف';

  @override
  String memoryOrphanProjectBanner(int count) {
    return '$count ذكريات تنتمي إلى مساحات عمل محذوفة';
  }

  @override
  String get memoryOrphanProjectRelease => 'جعلها عامة';

  @override
  String get memoryOrphanProjectDelete => 'حذف';

  @override
  String memoryOrphanProjectConfirmContent(int count) {
    return 'حذف $count ذكريات نهائيًا لم تعد مساحة عملها موجودة.';
  }

  @override
  String get memoryOrphanConfirmTitle => 'تنظيف الذكريات اليتيمة؟';

  @override
  String memoryOrphanConfirmContent(int count) {
    return 'حذف $count ذكريات نهائيًا لم يعد مساعدها موجودًا.';
  }

  @override
  String get memoryOrganizeButton => 'تنظيم';

  @override
  String get memoryOrganizeNeedsConversation =>
      'افتح محادثة مع هذا المساعد لتنظيم الذكريات';

  @override
  String get memoryOrganizeNeedsModel =>
      'اختر نموذج ذاكرة أولًا في «الإعدادات ← الذاكرة»';

  @override
  String get memoryOrganizeStatusNever => 'لم تُنظَّم بعد';

  @override
  String memoryOrganizeStatusLast(String when) {
    return 'آخر تنظيم: $when';
  }

  @override
  String memoryOrganizeStatusExtracted(int count) {
    return 'استُخرج $count';
  }

  @override
  String get memoryOrganizeStatusSkipped => 'لا شيء يستحق التذكر';

  @override
  String memoryOrganizeStatusFailed(String reason) {
    return 'فشل: $reason';
  }

  @override
  String memoryOrganizeStatusSkippedReason(String reason) {
    return 'تم التخطي: $reason';
  }

  @override
  String get memoryOutcomeTemporaryConversation =>
      'المحادثات المؤقتة لا تُحفظ في الذاكرة';

  @override
  String get memoryOutcomeMemoryDisabled => 'الذاكرة متوقفة لهذا المساعد';

  @override
  String get memoryOutcomeAutoOrganizeOff => 'التنظيم التلقائي متوقف';

  @override
  String get memoryOutcomeStreaming => 'تم التخطي لأن الرد ما زال يُبث';

  @override
  String get memoryOutcomeBelowThreshold => 'رسائل جديدة غير كافية للتنظيم';

  @override
  String get memoryOutcomeEmptyWindow => 'لا توجد رسائل جديدة للتنظيم';

  @override
  String get memoryOutcomeMemoryModelUnset => 'لم يُختر نموذج معالجة للذاكرة';

  @override
  String get memoryOutcomeMemoryModelMissing =>
      'نموذج الذاكرة المحدد لم يعد متاحًا';

  @override
  String get memoryOutcomeAssistantMissing => 'تعذّر العثور على المساعد';

  @override
  String get memoryOutcomeConversationMissing => 'تعذّر العثور على المحادثة';

  @override
  String get memoryOutcomeQueueOverflow =>
      'كانت قائمة انتظار التنظيم ممتلئة، فتم إسقاط هذه الجولة';

  @override
  String get memoryOutcomeGateRequestFailed =>
      'تعذّر الوصول إلى نموذج الذاكرة لفحص التذكر/التخطي';

  @override
  String get memoryOutcomeGateParseFailed =>
      'أعاد فحص التذكر/التخطي ردًا غير قابل للقراءة';

  @override
  String get memoryOutcomeExtractRequestFailed =>
      'تعذّر الوصول إلى نموذج الذاكرة لاستخراج الذكريات';

  @override
  String get memoryOutcomeExtractParseFailed =>
      'تعذّر تحليل رد استخراج الذاكرة';

  @override
  String get memoryOutcomeDistillFailed => 'تعذّر تلخيص ملف المستخدم';

  @override
  String get memoryOutcomeMemoryExecutionError => 'فشل تشغيل أداة ذاكرة';

  @override
  String get memoryOutcomeUnsupportedTool => 'أداة ذاكرة غير مدعومة';

  @override
  String get memoryOutcomeInvalidMemoryType => 'نوع ذاكرة غير صالح';

  @override
  String get memoryOutcomeInvalidMemoryContent => 'محتوى ذاكرة غير صالح';

  @override
  String get memoryOutcomeInvalidQuery => 'استعلام بحث غير صالح';

  @override
  String get memoryOutcomeInvalidMemoryId => 'معرّف ذاكرة غير صالح';

  @override
  String get memoryOutcomeMemoryNotFound => 'تعذّر العثور على الذاكرة';

  @override
  String get memoryOutcomeInvalidProfileFields => 'حقول ملف شخصي غير صالحة';

  @override
  String get memoryOutcomeChatSearchUnavailable =>
      'البحث في المحادثات غير متاح';

  @override
  String get memoryOrganizeJustNow => 'الآن';

  @override
  String memoryOrganizeMinutesAgo(int n) {
    return 'قبل $n دقيقة';
  }

  @override
  String memoryOrganizeHoursAgo(int n) {
    return 'قبل $n ساعة';
  }

  @override
  String memoryOrganizeDaysAgo(int n) {
    return 'قبل $n يوم';
  }

  @override
  String get memoryModelMissingNotice =>
      'اختر نموذج معالجة للذاكرة أولًا في «الإعدادات ← الذاكرة».';

  @override
  String get memoryModelMissingGoSelect => 'اختيار النموذج';

  @override
  String get memoryEntriesPageTitle => 'كل الذكريات';

  @override
  String get userProfilePageTitle => 'الملف الشخصي للمستخدم';

  @override
  String get userProfilePreferredName => 'الاسم المفضل';

  @override
  String get userProfilePreferredNameHint =>
      'كيف ينبغي للنموذج أن يخاطبك — ولا علاقة له باسم العرض في الشريط الجانبي';

  @override
  String get userProfileGender => 'الجنس';

  @override
  String get userProfilePronouns => 'الضمائر';

  @override
  String get userProfilePreferredLanguage => 'اللغة المفضلة';

  @override
  String get userProfileTimezone => 'المنطقة الزمنية';

  @override
  String get userProfileOccupation => 'المهنة';

  @override
  String get userProfileLocation => 'الموقع';

  @override
  String get userProfileCustomSection => 'حقول مخصصة';

  @override
  String get userProfileAddCustom => 'إضافة حقل مخصص';

  @override
  String get userProfileCustomKeyHint => 'المفتاح (custom.name)';

  @override
  String get userProfileCustomValueHint => 'القيمة';

  @override
  String get userProfileInvalidKey =>
      'يجب أن يكون المفتاح custom. متبوعًا بـ 1–32 حرفًا أو رقمًا أو _ أو -';

  @override
  String get userProfileClear => 'مسح';

  @override
  String get userProfileSave => 'حفظ';

  @override
  String get userProfileEmptyValue => 'غير معيّن';

  @override
  String get legacyMemoryPageTitle => 'الذكريات القديمة';

  @override
  String get legacyMemoryBanner =>
      'هذه الذكريات من إصدار أقدم ولا تُستخدم في المحادثات. يمكنك ترقيتها إلى نظام الذاكرة الحالي.';

  @override
  String get legacyMemoryEmpty => 'لا توجد ذكريات قديمة';

  @override
  String get legacyMemoryCopy => 'نسخ';

  @override
  String get legacyMemoryCopied => 'تم النسخ';

  @override
  String get legacyMemoryExport => 'تصدير';

  @override
  String get legacyMemoryExportTitle => 'تصدير ذكريات SoLab القديمة';

  @override
  String legacyMemoryAssistantHeader(String name) {
    return 'المساعد: $name';
  }

  @override
  String get legacyMemorySearchHint => 'البحث في الذكريات القديمة';

  @override
  String get legacyMemoryMigrate => 'ترقية';

  @override
  String get legacyMemoryMigrationTitle => 'ترقية الذكريات القديمة';

  @override
  String legacyMemoryMigrationSubtitle(int count) {
    return 'استخدم نموذجًا لتصنيف وتنظيف $count من الذكريات القديمة. تبقى النسخ الأصلية دون تغيير.';
  }

  @override
  String get legacyMemoryMigrationModel => 'نموذج الترقية';

  @override
  String get legacyMemoryMigrationChooseModel => 'اختر نموذجًا';

  @override
  String get legacyMemoryMigrationTarget => 'الحفظ في';

  @override
  String get legacyMemoryMigrationTargetGlobal => 'عام';

  @override
  String get legacyMemoryMigrationTargetAssistant => 'المساعد الحالي';

  @override
  String get legacyMemoryMigrationTargetOriginalAssistants =>
      'المساعدون الأصليون';

  @override
  String get legacyMemoryMigrationTargetGlobalDescription =>
      'متاحة لكل المساعدين';

  @override
  String get legacyMemoryMigrationTargetAssistantDescription =>
      'متاحة لهذا المساعد فقط';

  @override
  String get legacyMemoryMigrationTargetOriginalDescription =>
      'يبقى كل ذكرى مع مساعدها الأصلي';

  @override
  String get legacyMemoryMigrationStart => 'بدء الترقية';

  @override
  String get legacyMemoryMigrationAnalyzing => 'جارٍ التحليل باستخدام النموذج';

  @override
  String get legacyMemoryMigrationWriting => 'جارٍ حفظ الذكريات';

  @override
  String legacyMemoryMigrationProgress(int current, int total) {
    return '$current من $total';
  }

  @override
  String get legacyMemoryMigrationComplete => 'اكتملت الترقية';

  @override
  String legacyMemoryMigrationResult(int created, int skipped) {
    return 'تمت ترقية $created · تم تخطي $skipped لأنها موجودة بالفعل';
  }

  @override
  String get legacyMemoryMigrationFailed =>
      'توقفت الترقية. يمكنك إعادة المحاولة؛ وسيتم تخطي الذكريات المحفوظة بالفعل.';

  @override
  String get legacyMemoryMigrationRetry => 'إعادة المحاولة';

  @override
  String get legacyMemoryMigrationClose => 'تم';

  @override
  String get legacyMemoryMigrationContentMode => 'المحتوى';

  @override
  String get legacyMemoryMigrationContentPreserve => 'الاحتفاظ بالنص الأصلي';

  @override
  String get legacyMemoryMigrationContentOrganize => 'إعادة الصياغة بالنموذج';

  @override
  String get legacyMemoryMigrationContentPreserveDescription =>
      'النموذج يصنّف النوع فقط. يُحفظ النص الأصلي كما هو.';

  @override
  String get legacyMemoryMigrationContentOrganizeDescription =>
      'يصنّف النموذج كل ذكرى ويعيد صياغتها باستخدام موجّه الترقية القابل للتحرير.';

  @override
  String get legacyMemoryMigrationBatchSize => 'حجم الدفعة';

  @override
  String legacyMemoryMigrationPartial(int created, int skipped, int failed) {
    return 'تمت ترقية $created · تم تخطي $skipped · فشل $failed';
  }

  @override
  String get legacyMemoryMigrationContinue => 'متابعة الترقية';

  @override
  String get legacyMemoryMigrationErrorNetwork =>
      'خطأ في الشبكة. تحقق من الاتصال وحاول مجددًا.';

  @override
  String get legacyMemoryMigrationErrorFormat =>
      'أعاد النموذج استجابة غير صالحة.';

  @override
  String get legacyMemoryMigrationErrorAuth =>
      'فشلت المصادقة. تحقق من مفتاح API.';

  @override
  String legacyMemoryMigrationErrorOther(String message) {
    return 'فشلت الترقية: $message';
  }

  @override
  String get legacyMemoryModeTitle => 'استخدام الذاكرة القديمة';

  @override
  String get legacyMemoryModeSubtitle => 'إعداد عام لكل المساعدين';

  @override
  String legacyMemoryModeCacheWarning(String token) {
    return 'القالب الافتراضي يحقن الوقت الحالي عبر $token، مما يؤثر في معدل إصابة ذاكرة التخزين المؤقت. احذفه إذا لم تكن بحاجة إليه.';
  }

  @override
  String get memoryUiContentLabel => 'المحتوى';

  @override
  String get memoryUiValueLabel => 'القيمة';

  @override
  String get memoryUiCustomKeyLabel => 'المفتاح';

  @override
  String get memoryUiStatusLabel => 'الحالة';

  @override
  String get memoryUiAssistantLabel => 'المساعد';

  @override
  String get memoryUiAssistantAll => 'كل المساعدين';

  @override
  String get memoryUiSearchClear => 'مسح البحث';

  @override
  String get memoryUiAssistantLegacyTitle => 'الذكريات القديمة (للقراءة فقط)';

  @override
  String get memoryUiAssistantLegacySubtitle =>
      'ذكريات قديمة لهذا المساعد من إصدارات سابقة';

  @override
  String get assistantEditMemorySwitchTitle => 'استخدام الذاكرة طويلة المدى';

  @override
  String get assistantEditMemorySwitchSubtitle =>
      'حقن الذكريات المحفوظة في المحادثات والسماح لهذا المساعد بكتابة ذكريات جديدة';

  @override
  String get assistantEditAutoOrganizeTitle => 'التنظيم التلقائي للذاكرة';

  @override
  String get assistantEditAutoOrganizeSubtitle =>
      'تشغيل مسار الذاكرة بعد المحادثات';

  @override
  String get assistantEditAllowPastRecallTitle =>
      'السماح باستدعاء المحادثات السابقة';

  @override
  String get assistantEditAllowPastRecallSubtitle =>
      'تفعيل البحث في المحادثات عبر المحادثات السابقة';

  @override
  String get assistantEditGenerateSummaryTitle => 'إنشاء ملخصات المحادثات';

  @override
  String get assistantEditGenerateSummarySubtitle =>
      'تُستخدم الملخصات في البحث في المحادثات فقط';

  @override
  String get assistantEditManageMemoryTitle => 'الذكريات الظاهرة لهذا المساعد';

  @override
  String get assistantEditWriteScopeTitle => 'نطاق كتابة الذاكرة';

  @override
  String get assistantEditWriteScopeSubtitle =>
      'المكان الذي تُخزَّن فيه الذكريات الجديدة افتراضيًا';

  @override
  String get assistantEditWriteScopeAlwaysGlobal => 'عام دائمًا';

  @override
  String get assistantEditWriteScopeAlwaysGlobalSubtitle =>
      'تُشارَك الذكريات الجديدة مع كل مساعد';

  @override
  String get assistantEditWriteScopeAlwaysAssistant => 'هذا المساعد فقط دائمًا';

  @override
  String get assistantEditWriteScopeAlwaysAssistantSubtitle =>
      'تبقى الذكريات الجديدة خاصة بهذا المساعد';

  @override
  String get assistantEditWriteScopeToolDefaultGlobal =>
      'النموذج يختار (الافتراضي: عام)';

  @override
  String get assistantEditWriteScopeToolDefaultGlobalSubtitle =>
      'قد يختار النموذج العام أو هذا المساعد؛ والافتراضي هو العام';

  @override
  String get assistantEditWriteScopeToolDefaultAssistant =>
      'النموذج يختار (الافتراضي: هذا المساعد)';

  @override
  String get assistantEditWriteScopeToolDefaultAssistantSubtitle =>
      'قد يختار النموذج العام أو هذا المساعد؛ والافتراضي هو هذا المساعد';

  @override
  String get assistantEditDedupeModeTitle => 'وضع إزالة التكرار';

  @override
  String get assistantEditDedupeModeSubtitle =>
      'كيفية الحكم على المرشحين مقارنة بالذكريات الموجودة';

  @override
  String get assistantEditDedupeModeBatched => 'مجمّع';

  @override
  String get assistantEditDedupeModeBatchedSubtitle =>
      'الحكم على كل المرشحين الجدد في طلب واحد. أسرع وأرخص؛ وأقل دقة عند وصول عناصر كثيرة دفعة واحدة.';

  @override
  String get assistantEditDedupeModePerItem => 'لكل عنصر';

  @override
  String get assistantEditDedupeModePerItemSubtitle =>
      'الحكم على كل مرشح في طلب مستقل. أكثر دقة؛ ويستخدم مكالمات نموذج أكثر.';

  @override
  String get assistantEditOrganizeFrequencyTitle => 'التنظيم كل N جولة';

  @override
  String get assistantEditOrganizeFrequencySubtitle =>
      'تشغيل التنظيم التلقائي بعد هذا العدد من ردود المساعد';

  @override
  String assistantEditOrganizeFrequencyOption(int n) {
    return 'كل $n';
  }

  @override
  String get assistantEditOrganizeFrequencyCustomButton => 'مخصص';

  @override
  String get assistantEditOrganizeFrequencyCustomTitle => 'تكرار مخصص';

  @override
  String get assistantEditOrganizeFrequencyCustomDescription =>
      'أدخل عددًا بين 1 و20.';

  @override
  String get assistantEditOrganizeFrequencyCustomLabel => 'الجولات';

  @override
  String get assistantEditOrganizeFrequencyCustomHint => '1–20';

  @override
  String get assistantEditOrganizeFrequencyCustomInvalid =>
      'أدخل عددًا بين 1 و20';

  @override
  String get worldBookTitle => 'كتاب العالم';

  @override
  String get worldBookAdd => 'إضافة كتاب عالم';

  @override
  String get worldBookEmptyMessage => 'لا توجد كتب عالم بعد';

  @override
  String get worldBookUnnamed => 'كتاب عالم بلا اسم';

  @override
  String get worldBookDisabledTag => 'معطّل';

  @override
  String get worldBookAlwaysOnTag => 'دائم التشغيل';

  @override
  String get worldBookAddEntry => 'إضافة إدخال';

  @override
  String get worldBookExport => 'مشاركة / تصدير';

  @override
  String get worldBookConfig => 'تهيئة';

  @override
  String get worldBookDeleteTitle => 'حذف كتاب العالم';

  @override
  String worldBookDeleteMessage(String name) {
    return 'حذف «$name»؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get worldBookCancel => 'إلغاء';

  @override
  String get worldBookDelete => 'حذف';

  @override
  String worldBookExportFailed(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get worldBookNoEntriesHint => 'لا توجد إدخالات';

  @override
  String get worldBookUnnamedEntry => 'إدخال بلا اسم';

  @override
  String worldBookKeywordsLine(String keywords) {
    return 'الكلمات المفتاحية: $keywords';
  }

  @override
  String get worldBookEditEntry => 'تعديل الإدخال';

  @override
  String get worldBookDeleteEntry => 'حذف الإدخال';

  @override
  String get worldBookNameLabel => 'الاسم';

  @override
  String get worldBookDescriptionLabel => 'الوصف';

  @override
  String get worldBookEnabledLabel => 'مفعّل';

  @override
  String get worldBookSave => 'حفظ';

  @override
  String get worldBookEntryNameLabel => 'اسم الإدخال';

  @override
  String get worldBookEntryEnabledLabel => 'الإدخال مفعّل';

  @override
  String get worldBookEntryPriorityLabel => 'الأولوية';

  @override
  String get worldBookEntryKeywordsLabel => 'الكلمات المفتاحية';

  @override
  String get worldBookEntryKeywordsHint =>
      'اكتب كلمة مفتاحية ثم انقر + لإضافتها.';

  @override
  String get worldBookEntryKeywordInputHint => 'اكتب كلمة مفتاحية';

  @override
  String get worldBookEntryKeywordAddTooltip => 'إضافة كلمة مفتاحية';

  @override
  String get worldBookEntryUseRegexLabel => 'استخدام التعبيرات النمطية';

  @override
  String get worldBookEntryCaseSensitiveLabel => 'حساس لحالة الأحرف';

  @override
  String get worldBookEntryAlwaysOnLabel => 'نشط دائمًا';

  @override
  String get worldBookEntryAlwaysOnHint =>
      'يُحقن دائمًا دون مطابقة الكلمات المفتاحية';

  @override
  String get worldBookEntryScanDepthLabel => 'عمق المسح';

  @override
  String get worldBookEntryContentLabel => 'المحتوى';

  @override
  String get worldBookEntryInjectionPositionLabel => 'موضع الحقن';

  @override
  String get worldBookEntryInjectionRoleLabel => 'دور الحقن';

  @override
  String get worldBookEntryInjectDepthLabel => 'عمق الحقن';

  @override
  String get worldBookInjectionPositionBeforeSystemPrompt =>
      'قبل الموجّه النظامي';

  @override
  String get worldBookInjectionPositionAfterSystemPrompt =>
      'بعد الموجّه النظامي';

  @override
  String get worldBookInjectionPositionTopOfChat => 'أعلى المحادثة';

  @override
  String get worldBookInjectionPositionBottomOfChat => 'أسفل المحادثة';

  @override
  String get worldBookInjectionPositionAtDepth => 'عند عمق محدد';

  @override
  String get worldBookInjectionRoleUser => 'مستخدم';

  @override
  String get worldBookInjectionRoleAssistant => 'مساعد';

  @override
  String get mcpToolNeedsApproval => 'يتطلب موافقة';

  @override
  String get toolApprovalPending => 'بانتظار الموافقة';

  @override
  String get toolApprovalApprove => 'موافقة';

  @override
  String get toolApprovalDeny => 'رفض';

  @override
  String get toolApprovalDenyTitle => 'رفض استدعاء الأداة';

  @override
  String get toolApprovalDenyHint => 'السبب (اختياري)';

  @override
  String toolApprovalDeniedMessage(Object reason, Object toolName) {
    return 'رفض المستخدم استدعاء الأداة \"$toolName\". السبب: $reason';
  }

  @override
  String get askUserCardSubmit => 'إرسال الإجابة';

  @override
  String get askUserCardCustomHint => 'اكتب إجابتك';

  @override
  String get askUserCardSomethingElse => 'شيء آخر';

  @override
  String get askUserCardSkip => 'تخطٍ';

  @override
  String get askUserCardSkipped => 'تم التخطي';

  @override
  String get askUserCardAnswered => 'تمت الإجابة';

  @override
  String get askUserCardInactive =>
      'لم يعد هذا السؤال نشطًا. أعد التوليد أو واصل المحادثة.';

  @override
  String get askUserCardCancelled => 'تم إلغاء السؤال';

  @override
  String askUserCardQuestionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'طرح $count أسئلة',
      one: 'طرح سؤال واحد',
    );
    return '$_temp0';
  }

  @override
  String tokenDetailPromptTokens(int count) {
    return '$count رموز';
  }

  @override
  String tokenDetailPromptTokensWithCache(int count, int cached) {
    return '$count رموز ($cached مخزنة مؤقتًا)';
  }

  @override
  String tokenDetailCompletionTokens(int count) {
    return '$count رموز';
  }

  @override
  String tokenDetailSpeed(String value) {
    return '$value رمز/ث';
  }

  @override
  String tokenDetailDuration(String value) {
    return '$value ث';
  }

  @override
  String tokenDetailFirstToken(String value) {
    return '$value ث (أول رمز)';
  }

  @override
  String tokenDetailTotalTokens(int count) {
    return '$count رموز';
  }

  @override
  String tokenDetailReasoningTokens(int count) {
    return '$count رموز';
  }

  @override
  String tokenDetailCacheWriteTokens(int count) {
    return '$count رمزًا لكتابة التخزين المؤقت';
  }

  @override
  String tokenDetailCost(String amount) {
    return '$amount';
  }

  @override
  String get debugPageTitle => 'تصحيح الأخطاء';

  @override
  String get debugPageConversationToolsTitle => 'أدوات المحادثة';

  @override
  String get debugPageCreateOversizedConversationButton =>
      'إنشاء محادثة ضخمة (30 MB)';

  @override
  String get debugPageCreateManyMessagesConversationButton =>
      'إنشاء محادثة من 1024 رسالة';

  @override
  String get debugPageCreateDailyMixedMarkdownConversationButton =>
      'إنشاء 3000 رسالة Markdown مختلطة يومية';

  @override
  String get debugPageCreateLongReasoningConversationButton =>
      'إنشاء محادثة استدلال طويلة (128 رسالة)';

  @override
  String get debugPageCreatingButton => 'جارٍ الإنشاء...';

  @override
  String get debugPageCreatingOversizedConversation =>
      'جارٍ إنشاء محادثة ضخمة بحجم 30 MB...';

  @override
  String get debugPageCreatingManyMessagesConversation =>
      'جارٍ إنشاء محادثة من 1024 رسالة...';

  @override
  String get debugPageCreatingDailyMixedMarkdownConversation =>
      'جارٍ إنشاء محادثة من 3000 رسالة Markdown مختلطة يومية...';

  @override
  String get debugPageCreatingLongReasoningConversation =>
      'جارٍ إنشاء محادثة تصحيح أخطاء باستدلال طويل...';

  @override
  String get debugPageNoCurrentAssistant =>
      'لا يوجد مساعد حالي. أنشئ مساعدًا أو حدّد واحدًا أولًا.';

  @override
  String debugPageConversationCreated(int count) {
    return 'تم إنشاء محادثة تصحيح أخطاء تضم $count من الرسائل.';
  }

  @override
  String debugPageCreateConversationFailed(String error) {
    return 'فشل إنشاء محادثة تصحيح الأخطاء: $error';
  }

  @override
  String debugPageOversizedConversationTitle(int sizeMB) {
    return 'اختبار المحادثة الضخمة ($sizeMB MB)';
  }

  @override
  String debugPageManyMessagesConversationTitle(int count) {
    return 'اختبار محادثة من $count رسالة';
  }

  @override
  String debugPageDailyMixedMarkdownConversationTitle(int count) {
    return 'اختبار $count رسالة Markdown مختلطة يومية';
  }

  @override
  String debugPageLongReasoningConversationTitle(int count) {
    return 'اختبار استدلال طويل من $count رسالة';
  }

  @override
  String get debugPageOversizedConversationSeedText =>
      'هذا نص تصحيح أخطاء طويل لإعادة إنتاج بطء العرض في المحادثات الضخمة. يتضمن نصًا متكررًا شبيهًا بـ Markdown وعلامات ترقيم ومحتوى CJK وكلمات عادية، حتى يمكن تحليل عرض المحادثة والتخزين والتمرير.';

  @override
  String debugPageManyMessagesSeedText(String role, int index) {
    return 'رسالة $role رقم #$index: عينة تصحيح أخطاء عشوائية سريعة لاختبار عرض القوائم وثبات التمرير وتجميع الرسائل وأداء سجل المحادثة.';
  }

  @override
  String get migrationIntroTitle => 'ترقية تخزين المحادثات';

  @override
  String get migrationIntroSubtitle =>
      'ينقل SoLab سجل المحادثات إلى قاعدة بيانات SQLite أسرع. تتم الترقية قبل فتح التطبيق حتى تبقى بياناتك متسقة.';

  @override
  String get migrationBackupNote =>
      'قبل بدء الترقية، يصدّر SoLab نسخة احتياطية ZIP تتضمن الإعدادات وسجل المحادثات والملفات المحلية.';

  @override
  String get migrationPerformanceNote =>
      'بعد الترقية، يستخدم بدء التشغيل وتحميل السجل والبحث فهارس SQLite لأداء أكثر سلاسة في المحادثات الطويلة.';

  @override
  String get migrationSourceDatabaseLabel => 'Hive';

  @override
  String get migrationTargetDatabaseLabel => 'SQLite';

  @override
  String get migrationChooseFolderButton => 'اختيار مجلد والنسخ الاحتياطي';

  @override
  String get migrationSaveBackupButton => 'حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationStartWithoutBackupButton => 'الترقية دون نسخ احتياطي';

  @override
  String get migrationSkipChatsJsonOption => 'تخطي chats.json';

  @override
  String get migrationSkipChatsJsonDescription =>
      'يستمر في نسخ ملفات Hive الأصلية والإعدادات والملفات المحلية احتياطيًا. يُنصح بهذا الخيار للسجلات الكبيرة جدًا.';

  @override
  String get migrationSkipBackupOption => 'تخطي هذه النسخة الاحتياطية';

  @override
  String get migrationSkipBackupDescription =>
      'اختر هذا فقط إذا كانت لديك نسخة احتياطية موثوقة بالفعل. ستبدأ الترقية فورًا.';

  @override
  String get migrationBackingUpTitle => 'جارٍ النسخ الاحتياطي';

  @override
  String get migrationBackingUpSubtitle =>
      'جارٍ تصدير الإعدادات وسجل المحادثات والملفات المرفوعة والصور والخطوط. أبقِ SoLab مفتوحًا حتى ينتهي ذلك.';

  @override
  String get migrationMigratingTitle => 'جارٍ الترقية إلى SQLite';

  @override
  String get migrationMigratingSubtitle =>
      'جارٍ كتابة المحادثات والرسائل على دفعات حتى لا تثقل السجلات الكبيرة الذاكرة. أبقِ SoLab في المقدمة حتى تنتهي الترقية.';

  @override
  String migrationBackingUpDetail(String fileName) {
    return 'جارٍ نسخ $fileName احتياطيًا';
  }

  @override
  String migrationMigratingDetail(int count) {
    return 'تمت ترقية $count من الرسائل';
  }

  @override
  String get migrationMigratingPrepareDetail =>
      'جارٍ تجهيز قاعدة بيانات SQLite';

  @override
  String get migrationMigratingToolEventsDetail =>
      'جارٍ ترقية سجلات استدعاء الأدوات';

  @override
  String get migrationMigratingValidateDetail =>
      'جارٍ التحقق من البيانات المُرقاة';

  @override
  String get migrationBackupReadyDetail => 'النسخة الاحتياطية ZIP جاهزة';

  @override
  String get migrationSavingBackupZipDetail => 'جارٍ حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationBackupFileSavedTitle => 'تم حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationChecklistBackupFiles =>
      'تصدير النسخة الاحتياطية ZIP من Hive';

  @override
  String get migrationChecklistPrepareSqlite => 'تجهيز قاعدة بيانات SQLite';

  @override
  String get migrationChecklistMigrateMessages => 'ترقية المحادثات والرسائل';

  @override
  String get migrationChecklistMigrateToolEvents => 'ترقية سجلات الأدوات';

  @override
  String get migrationChecklistValidate => 'التحقق من البيانات المُرقاة';

  @override
  String get migrationStepBackup => 'النسخ الاحتياطي';

  @override
  String get migrationStepMigrate => 'الترقية';

  @override
  String get migrationStepComplete => 'تم';

  @override
  String get migrationCompleteTitle => 'اكتملت الترقية';

  @override
  String get migrationCompleteSubtitle =>
      'أصبح سجل محادثاتك مخزنًا الآن في SQLite. أعد تشغيل SoLab للدخول إلى التطبيق بعد الترقية.';

  @override
  String get migrationConversationCount => 'المحادثات';

  @override
  String get migrationMessageCount => 'الرسائل';

  @override
  String get migrationConvertedCount => 'تم تحويلها';

  @override
  String get migrationMalformedCount => 'غير صالحة التنسيق';

  @override
  String get migrationMissingFilesCount => 'ملفات مفقودة';

  @override
  String get migrationRestartButton => 'إعادة تشغيل SoLab';

  @override
  String get migrationFailedTitle => 'فشلت الترقية';

  @override
  String get migrationFailedSubtitle =>
      'بيانات Hive الأصلية ما زالت سليمة. وأي نسخة احتياطية اكتملت سابقًا لم تتغير. راجع السبب أدناه ثم أعد المحاولة.';

  @override
  String get migrationUnknownError => 'خطأ ترقية غير معروف.';

  @override
  String get migrationFailureLogTitle => 'سجل الفشل';

  @override
  String get migrationRetryButton => 'إعادة محاولة الترقية';

  @override
  String get migrationSkipButton => 'تخطي الترقية والبدء من جديد';

  @override
  String get migrationSkipDialogTitle => 'تخطي الترقية؟';

  @override
  String get migrationSkipDialogMessage =>
      'سيبدأ SoLab بقاعدة بيانات محادثات فارغة. يبقى سجل محادثاتك القديم على القرص (يُعاد تسميته بلاحقة ‎.retired) لكنه لن يُرقّى ولن يظهر في التطبيق. استخدم النسخة الاحتياطية ZIP إذا احتجت إلى استعادته لاحقًا.';

  @override
  String get migrationSkipDialogCancel => 'إلغاء';

  @override
  String get migrationSkipDialogConfirm => 'تخطي والبدء من جديد';

  @override
  String get migrationChatsExportDegradedNote =>
      'تم تخطي تصدير chats.json بسبب خطأ. ما زالت النسخة الاحتياطية ZIP تحتوي على ملفات Hive الخام مع سجل محادثاتك الكامل.';

  @override
  String get timelineJumpToLatest => 'الانتقال إلى الأحدث';

  @override
  String largeContentShowMore(int count) {
    return 'عرض $count عناصر إضافية';
  }

  @override
  String get largeContentCollapse => 'طي';

  @override
  String get imageSettingsPageTitle => 'معالجة الصور';

  @override
  String get imageSettingsPageEditSectionTitle => 'التحرير';

  @override
  String get imageSettingsPageQualitySectionTitle => 'جودة رفع الصور';

  @override
  String get imageSettingsPageQualityOriginal => 'الأصلية';

  @override
  String get imageSettingsPageQualityOriginalSubtitle =>
      'دون ضغط؛ تُرفع كما هي';

  @override
  String get imageSettingsPageQualityHigh => 'جودة عالية';

  @override
  String get imageSettingsPageQualityHighSubtitle =>
      'الضلع الأطول 2048 بكسل · الجودة 90';

  @override
  String get imageSettingsPageQualityBalanced => 'متوازنة';

  @override
  String get imageSettingsPageQualityBalancedSubtitle =>
      'الضلع الأطول 1568 بكسل · الجودة 85';

  @override
  String get imageSettingsPageQualitySaver => 'توفير البيانات';

  @override
  String get imageSettingsPageQualitySaverSubtitle =>
      'الضلع الأطول 1024 بكسل · الجودة 70';

  @override
  String get imageSettingsPageQualityCustom => 'مخصصة';

  @override
  String get imageSettingsPageQualityCustomSubtitle => 'اختر جودة الضغط';

  @override
  String get imageSettingsPageCustomQualityTitle => 'جودة الضغط';

  @override
  String get imageSettingsPageCompressTransparentTitle =>
      'ضغط الصور الشفافة والمتحركة';

  @override
  String get imageSettingsPageCompressTransparentSubtitle =>
      'عند التفعيل، تُضغط صيغ PNG الشفافة وGIF وما شابهها؛ وتُملأ المناطق الشفافة بالأبيض، وتحتفظ الصور المتحركة بالإطار الأول فقط.';

  @override
  String get imageSettingsPageFooter =>
      'يتم الضغط عند إضافة الصور. الصور المحفوظة أو المرسلة سابقًا لا تتأثر. تُرسل الصور المضغوطة كملفات JPEG.';

  @override
  String get imageSettingsPageSendSectionTitle => 'الإرسال';

  @override
  String get imageSettingsPageMarkdownImageLinksTitle =>
      'إرسال روابط صور Markdown كصور';

  @override
  String get imageSettingsPageMarkdownImageLinksSubtitle =>
      'عند التفعيل، يُرسل رابط ![alt](url) في نص رسالتك إلى نماذج الرؤية كصورة. وعند التعطيل يبقى نصًا عاديًا. أما الصور التي ترفقها بنفسك فتُرسل دائمًا كصور.';

  @override
  String get memoryTraceSettingsTitle => 'تتبّع خط المعالجة';

  @override
  String get memoryTraceSettingsSubtitle =>
      'افحص كل جولة ذاكرة في الخلفية خطوة بخطوة';

  @override
  String get memoryTracePageTitle => 'تتبّع خط معالجة الذاكرة';

  @override
  String get memoryTraceRecordingSection => 'التسجيل';

  @override
  String get memoryTraceToggleTitle => 'تسجيل تتبّع خط المعالجة';

  @override
  String get memoryTraceToggleSubtitle =>
      'يحتفظ بالموجّهات والردود والتغييرات للجولات الخلفية الأخيرة في الذاكرة فقط';

  @override
  String get memoryTraceRunsSection => 'الجولات الأخيرة';

  @override
  String get memoryTraceEmptyTitle => 'لا توجد سجلات تتبّع بعد';

  @override
  String get memoryTraceEmptySubtitle =>
      'تظهر سجلات التتبّع هنا بعد تشغيل خط معالجة الذاكرة في الخلفية.';

  @override
  String get memoryTraceDisabledTitle => 'التسجيل متوقف';

  @override
  String get memoryTraceDisabledSubtitle =>
      'فعّل التسجيل لالتقاط جولة الذاكرة الخلفية التالية.';

  @override
  String get memoryTraceClearAction => 'مسح';

  @override
  String get memoryTraceClearSheetTitle => 'مسح سجلات التتبّع';

  @override
  String get memoryTraceClearSheetMessage =>
      'سيؤدي هذا إلى إزالة كل سجلات التتبّع المسجلة. سجلات التتبّع لا تُكتب على القرص أبدًا، لذا لن يتأثر أي شيء آخر.';

  @override
  String get memoryTraceClearConfirm => 'مسح السجلات';

  @override
  String get memoryTraceCancel => 'إلغاء';

  @override
  String get memoryTraceClearedToast => 'تم مسح السجلات';

  @override
  String get memoryTraceCopyAction => 'نسخ';

  @override
  String get memoryTraceCopiedToast => 'تم النسخ إلى الحافظة';

  @override
  String get memoryTraceTriggerAuto => 'تلقائي';

  @override
  String get memoryTraceTriggerManual => 'يدوي';

  @override
  String get memoryTraceTriggerTool => 'استدعاء أداة';

  @override
  String get memoryTraceTriggerSummary => 'ملخص';

  @override
  String get memoryTraceScopeAssistant => 'المساعد';

  @override
  String get memoryTraceScopeGlobal => 'عام';

  @override
  String get memoryTraceStepGatekeeper => 'حارس البوابة';

  @override
  String get memoryTraceStepExtract => 'استخراج الذاكرة';

  @override
  String get memoryTraceStepSmartAdd => 'الإضافة الذكية';

  @override
  String get memoryTraceStepDistiller => 'تلخيص ملف المستخدم';

  @override
  String get memoryTraceStepSummary => 'ملخص المحادثة';

  @override
  String get memoryTraceStepChatSearch => 'استرجاع المحادثات السابقة';

  @override
  String get memoryTraceStepTool => 'أداة الذاكرة';

  @override
  String get memoryTraceStatusSuccess => 'نجاح';

  @override
  String get memoryTraceStatusFailed => 'فشل';

  @override
  String get memoryTraceStatusSkipped => 'تم التخطي';

  @override
  String get memoryTraceStatusRunning => 'جارٍ التشغيل';

  @override
  String get memoryTraceOutcomeAdvanced => 'تقدّم المؤشر';

  @override
  String get memoryTraceOutcomeHeld => 'بقي المؤشر ثابتًا';

  @override
  String get memoryTraceOutcomeForced => 'تقدّم قسري للمؤشر';

  @override
  String get memoryTraceDetailTitle => 'تفاصيل التتبّع';

  @override
  String get memoryTraceSectionOverview => 'نظرة عامة';

  @override
  String get memoryTraceSectionPrompt => 'الموجّه';

  @override
  String get memoryTraceSectionResponse => 'الرد الخام';

  @override
  String get memoryTraceSectionParsed => 'النتيجة المحللة';

  @override
  String get memoryTraceSectionMutations => 'التغييرات المطبقة';

  @override
  String get memoryTraceFieldTime => 'وقت البدء';

  @override
  String get memoryTraceFieldDuration => 'المدة';

  @override
  String get memoryTraceFieldTrigger => 'المُشغِّل';

  @override
  String get memoryTraceFieldScope => 'النطاق';

  @override
  String get memoryTraceFieldConversation => 'المحادثة';

  @override
  String get memoryTraceFieldAssistant => 'المساعد';

  @override
  String get memoryTraceFieldWindow => 'نافذة الرسائل';

  @override
  String get memoryTraceFieldWatermark => 'مؤشر التقدم';

  @override
  String get memoryTraceFieldOutcome => 'النتيجة';

  @override
  String get memoryTraceFieldError => 'الخطأ';

  @override
  String get memoryTraceMutationCreated => 'تم الإنشاء';

  @override
  String get memoryTraceMutationMerged => 'تم الدمج';

  @override
  String get memoryTraceMutationEdited => 'تم التعديل';

  @override
  String get memoryTraceMutationArchived => 'تمت الأرشفة';

  @override
  String get memoryTraceMutationLinked => 'تم الربط';

  @override
  String get memoryTraceMutationProfileWritten => 'تمت كتابة حقل الملف الشخصي';

  @override
  String get memoryTraceMutationProfileCleared => 'تم مسح حقل الملف الشخصي';

  @override
  String get memoryTraceMutationSummary => 'تمت كتابة ملخص المحادثة';

  @override
  String get memoryTraceBefore => 'قبل';

  @override
  String get memoryTraceAfter => 'بعد';

  @override
  String get memoryTraceEmptyValue => '(فارغ)';

  @override
  String memoryTraceStepsCount(int count) {
    return '$count خطوات';
  }

  @override
  String memoryTraceMutationsCount(int count) {
    return '$count تغييرات';
  }

  @override
  String memoryTraceRepeatCount(int count) {
    return 'تكرر $count مرات';
  }

  @override
  String memoryTraceWindowValue(int size, int start, int end) {
    return '$size رسائل · #$start–#$end';
  }

  @override
  String get memoryTraceShowMore => 'عرض النص كاملًا';

  @override
  String get memoryTraceShowLess => 'طي';

  @override
  String get messageStyleSettingsPageTitle => 'نمط الرسائل';

  @override
  String get messageStyleSettingsPageReset => 'إعادة تعيين';

  @override
  String get messageStyleSettingsPageResetConfirm =>
      'إعادة تعيين كل تخصيصات نمط الرسائل؟';

  @override
  String get messageStyleSettingsPageCancel => 'إلغاء';

  @override
  String get messageStyleSettingsPageLight => 'فاتح';

  @override
  String get messageStyleSettingsPageDark => 'داكن';

  @override
  String get messageStyleSettingsPageDefaultHint =>
      'النمط الافتراضي يتبع السمة الحالية ولا يتضمن عناصر تحكم إضافية.';

  @override
  String get messageStyleSettingsPageStyleDefaultSubtitle =>
      'يتبع السمة؛ غير قابل للتخصيص';

  @override
  String get messageStyleSettingsPageAssistantFitContent =>
      'ملاءمة فقاعة المساعد للمحتوى';

  @override
  String get messageStyleSettingsPageAssistantFitContentSubtitle =>
      'فقاعات المساعد تلتف حول نصها بدل ملء الصف';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphs =>
      'تقسيم الفقرات إلى فقاعات';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphsSubtitle =>
      'الأسطر الفارغة تقسّم رد المساعد إلى فقاعة لكل فقرة';

  @override
  String get messageStyleSettingsPageStyleFrostedSubtitle => 'زجاج مصنفر شفاف';

  @override
  String get messageStyleSettingsPageStyleSolidSubtitle => 'تعبئة صلبة معتمة';

  @override
  String get messageStyleSettingsPageBlur => 'التمويه';

  @override
  String get messageStyleSettingsPageBlurHint =>
      'ينطبق التمويه على المحتوى خلف الفقاعة. يكاد لا يُرى بدون خلفية محادثة.';

  @override
  String get messageStyleSettingsPageBackgroundColor => 'الخلفية';

  @override
  String get messageStyleSettingsPageBackgroundOpacity => 'عتامة الخلفية';

  @override
  String get messageStyleSettingsPageBorderColor => 'الحد';

  @override
  String get messageStyleSettingsPageBorderOpacity => 'عتامة الحد';

  @override
  String get messageStyleSettingsPageBorderWidth => 'عرض الحد';

  @override
  String get messageStyleSettingsPageTextColor => 'النص';

  @override
  String get messageStyleSettingsPageCornerRadius => 'نصف قطر الزاوية';

  @override
  String get messageStyleSettingsPagePreviewUser => 'هذه رسالة مستخدم';

  @override
  String get messageStyleSettingsPagePreviewAssistant => 'هذا رد من المساعد.';

  @override
  String get messageStyleSettingsPagePreviewThinking => 'جارٍ التفكير';

  @override
  String get messageStyleSettingsPageRoleUser => 'مستخدم';

  @override
  String get messageStyleSettingsPageRoleAssistant => 'مساعد';

  @override
  String get messageStyleSettingsPageRoleAssistantHint =>
      'تنطبق إعدادات المساعد أيضًا على بطاقات التفكير واستدعاء الأدوات والترجمة.';

  @override
  String get localSnapshotSectionTitle => 'النسخ المحلية';

  @override
  String get localSnapshotEnabledTitle => 'الاحتفاظ بنسخ محلية';

  @override
  String get localSnapshotEnabledSubtitle =>
      'يحفظ SoLab دوريًا نسخة من قاعدة بياناته على هذا الجهاز، فلا تكون النسخة الوحيدة أبدًا.';

  @override
  String get localSnapshotIntervalTitle => 'التكرار';

  @override
  String get localSnapshotIntervalAutomatic => 'تلقائي';

  @override
  String get localSnapshotIntervalAutomaticDetail =>
      'يوميًا، وبوتيرة أقل كلما كبرت قاعدة البيانات';

  @override
  String localSnapshotIntervalDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'كل $days أيام',
      one: 'كل يوم',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepTitle => 'النسخ المحفوظة';

  @override
  String localSnapshotKeepValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخ',
      one: 'نسخة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepSubtitle =>
      'بالإضافة إلى نسخة من الأسبوع الماضي وأخرى من الشهر الماضي، لتظل المشكلة قابلة للاسترداد حتى لو مرّت دون ملاحظة.';

  @override
  String get localSnapshotKeepWeekly => 'الاحتفاظ بنسخة من الأسبوع الماضي';

  @override
  String get localSnapshotKeepMonthly => 'الاحتفاظ بنسخة من الشهر الماضي';

  @override
  String get localSnapshotKeepProtectedNote =>
      'أحدث نسخة ما زالت تحتوي على بيانات لا تُزال تلقائيًا أبدًا، مهما كان هذا الإعداد.';

  @override
  String get localSnapshotMaximumTitle => 'حد المساحة';

  @override
  String get localSnapshotMaximumUnlimited => 'بلا حد';

  @override
  String get localSnapshotAnnounceTitle => 'إشعار عند حفظ نسخة';

  @override
  String get localSnapshotAnnounceSubtitle =>
      'تُبلَّغ الأخطاء دائمًا. هذا يضيف فقط رسالة موجزة عند النجاح.';

  @override
  String get localSnapshotTakeNow => 'حفظ نسخة الآن';

  @override
  String get localSnapshotManageCopies => 'إدارة النسخ';

  @override
  String localSnapshotUsage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخ',
      one: 'نسخة واحدة',
      zero: 'لا توجد نسخ',
    );
    return '$_temp0 · $size';
  }

  @override
  String get localSnapshotStatusNever => 'لم تُحفظ أي نسخة بعد';

  @override
  String localSnapshotStatusSuccess(String when) {
    return 'آخر نسخة $when';
  }

  @override
  String localSnapshotStatusFailure(String when, String reason) {
    return 'فشلت آخر محاولة $when: $reason';
  }

  @override
  String get localSnapshotStatusSkippedSpace =>
      'تم التخطي: لا توجد مساحة حرة كافية على هذا الجهاز';

  @override
  String get localSnapshotStatusUnchanged => 'لم يتغير أي شيء منذ آخر نسخة';

  @override
  String get localSnapshotCopiesTitle => 'النسخ المحلية';

  @override
  String get localSnapshotCopiesEmpty => 'لا توجد نسخ محلية بعد';

  @override
  String get localSnapshotCopiesEmptyHint =>
      'تُحفظ نسخة تلقائيًا عند تغيّر بياناتك، وتُحفظ نسخة دائمًا قبل أي استعادة.';

  @override
  String get localSnapshotCopiesScopeNote =>
      'النسخ المحلية موجودة على هذا الجهاز فقط. فهي تحمي من تلف بياناتك داخل التطبيق، لا من فقدان الجهاز أو إلغاء تثبيت SoLab — استخدم النسخ الاحتياطي عبر WebDAV أو S3 لذلك.';

  @override
  String get localSnapshotOriginAutomatic => 'تلقائي';

  @override
  String get localSnapshotOriginManual => 'حفظتَها بنفسك';

  @override
  String get localSnapshotOriginBeforeRestore => 'قبل استعادة';

  @override
  String get localSnapshotKindRecovered => 'أُبعدت جانبًا خلال الاسترداد';

  @override
  String localSnapshotCopyContents(int conversations, int messages) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations محادثات',
      one: 'محادثة واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages رسائل',
      one: 'رسالة واحدة',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get localSnapshotCopyContentsUnknown =>
      'المحتوى غير معروف حتى الاستعادة';

  @override
  String get localSnapshotCopyPinned => 'محفوظة';

  @override
  String get localSnapshotActionRestore => 'استعادة';

  @override
  String get localSnapshotActionExport => 'تصدير';

  @override
  String get localSnapshotActionDelete => 'حذف';

  @override
  String get localSnapshotActionPin => 'الاحتفاظ بهذه النسخة';

  @override
  String get localSnapshotActionUnpin => 'إيقاف الاحتفاظ';

  @override
  String get localSnapshotRestoreTitle => 'استعادة هذه النسخة؟';

  @override
  String localSnapshotRestoreMessage(String when) {
    return 'ستُستبدل محادثاتك وإعداداتك الحالية بهذه النسخة من $when. تُحفظ نسخة مما لديك الآن أولًا، لذا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get localSnapshotRestorePreparing => 'جارٍ تحضير النسخة';

  @override
  String get localSnapshotDeleteTitle => 'حذف هذه النسخة؟';

  @override
  String get localSnapshotDeleteMessage =>
      'ستُزال هذه النسخة من الجهاز نهائيًا. أي بيانات فيها ليست في قاعدة بياناتك الحالية ستضيع.';

  @override
  String get localSnapshotDeleteLastWarning =>
      'هذه هي النسخة الوحيدة التي ما زالت تحتوي على بيانات.';

  @override
  String get localSnapshotExportPreparing => 'جارٍ تحضير التصدير';

  @override
  String get localSnapshotExportDone => 'تم تصدير النسخة';

  @override
  String localSnapshotExportFailed(String reason) {
    return 'تعذّر تصدير النسخة: $reason';
  }

  @override
  String get localSnapshotTakeDone => 'تم حفظ النسخة';

  @override
  String localSnapshotTakeFailed(String reason) {
    return 'تعذّر حفظ نسخة: $reason';
  }

  @override
  String get localSnapshotDeleteDone => 'تم حذف النسخة';

  @override
  String get localSnapshotBusyMessage =>
      'مهمة نسخ احتياطي أخرى قيد التشغيل بالفعل';

  @override
  String get localSnapshotRunInBackground => 'المتابعة في الخلفية';

  @override
  String get localSnapshotRunningInBackground => 'جارٍ حفظ نسخة في الخلفية';

  @override
  String startupRecoveryLocalCopiesAvailable(int count, String when) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخ محلية',
      one: 'نسخة محلية واحدة',
    );
    return 'ما زال هذا الجهاز يحتفظ بـ$_temp0، وأحدثها من $when. إعادة التعيين لا تحذفها — بعد إعادة التشغيل يمكنك استعادة إحداها من الإعدادات ← النسخ الاحتياطي ← النسخ المحلية.';
  }

  @override
  String startupRecoveryRecoveredCopiesDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخ من قاعدة البيانات',
      one: 'نسخة قاعدة بيانات واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تلك النسخ',
      one: 'تلك النسخة',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بها',
      one: 'بها',
    );
    return 'كما يحتفظ أيضًا بـ$_temp0 أُبعدت جانبًا خلال إصلاح سابق، وإعادة التعيين تحذف $_temp1 نهائيًا. صدّر بياناتك أولًا إذا أردت الاحتفاظ $_temp2.';
  }

  @override
  String get toolSchemaSettingsPageTitle => 'أوصاف الأدوات';

  @override
  String get toolSchemaSettingsGroupSearch => 'بحث';

  @override
  String get toolSchemaSettingsGroupMemory => 'الذاكرة';

  @override
  String get toolSchemaSettingsGroupLocal => 'أدوات الجهاز';

  @override
  String get toolSchemaSettingsModified => 'معدَّل';

  @override
  String get toolSchemaSettingsResetDefault => 'استعادة الافتراضي';

  @override
  String get toolSchemaSettingsResetAll => 'استعادة جميع الإعدادات الافتراضية';

  @override
  String get toolSchemaSettingsResetAllTitle =>
      'استعادة جميع الإعدادات الافتراضية؟';

  @override
  String get toolSchemaSettingsResetAllMessage =>
      'سيؤدي هذا إلى استعادة كل أوصاف الأدوات المدمجة إلى الافتراضي في التطبيق. وسيُفقد صياغتك المخصصة.';

  @override
  String get toolSchemaSettingsResetAllConfirm => 'استعادة';

  @override
  String toolSchemaSettingsParamDescriptions(int count) {
    return 'أوصاف المعاملات ($count)';
  }

  @override
  String get toolSchemaSettingsMemoryLangNote =>
      'تتبع الأوصاف الافتراضية لأدوات الذاكرة لغة موجّه الذاكرة. أما الوصف المخصص فيُحفظ مرة واحدة لكل أداة ولن يتبدل عند تغيير تلك اللغة.';

  @override
  String get toolSchemaSettingsDescriptionLabel => 'الوصف';

  @override
  String get toolSchemaSettingsToolName => 'اسم الأداة';

  @override
  String get toolSchemaEditorPageTitle => 'تحرير الوصف';

  @override
  String get toolSchemaSettingsCancel => 'إلغاء';

  @override
  String get workspaceFileNotAvailable => 'الملف غير متاح';

  @override
  String get workspaceTerminalNotAvailable => 'الطرفية غير متاحة';

  @override
  String get workspacePreviewCopyPath => 'نسخ المسار';

  @override
  String get workspacePreviewShare => 'مشاركة';

  @override
  String get workspacePreviewOpenExternally => 'فتح في تطبيق آخر';

  @override
  String get workspacePreviewOpenWith => 'فتح باستخدام…';

  @override
  String get workspacePreviewFileTooLarge =>
      'هذا الملف كبير جدًا ولا يمكن معاينته. افتحه في تطبيق خارجي بدلًا من ذلك.';

  @override
  String get workspacePreviewSource => 'المصدر';

  @override
  String get workspacePreviewRendered => 'المعروضة';

  @override
  String get workspacePreviewFileName => 'الاسم';

  @override
  String get workspacePreviewFileSize => 'الحجم';

  @override
  String get workspacePreviewFileModified => 'آخر تعديل';

  @override
  String get workspacePreviewPathCopied => 'تم نسخ المسار';

  @override
  String workspacePreviewLineCount(int count) {
    return '$count سطر';
  }

  @override
  String get workspaceFilesSort => 'ترتيب';

  @override
  String get workspaceFilesSortName => 'الاسم';

  @override
  String get workspaceFilesSortModified => 'آخر تعديل';

  @override
  String get workspaceFilesSortSize => 'الحجم';

  @override
  String get workspaceFilesSortAscending => 'تصاعدي';

  @override
  String get workspaceFilesSortDescending => 'تنازلي';

  @override
  String get workspaceFilesShowHidden => 'إظهار الملفات المخفية';

  @override
  String get workspaceFilesHideHidden => 'إخفاء الملفات المخفية';

  @override
  String get workspaceFilesRefresh => 'تحديث';

  @override
  String get workspaceFilesNewFolder => 'مجلد جديد';

  @override
  String get workspaceFilesNewFile => 'ملف جديد';

  @override
  String get workspaceFilesImport => 'استيراد';

  @override
  String get workspaceFilesExport => 'تصدير';

  @override
  String get workspaceFilesExportFolder => 'تصدير المجلد';

  @override
  String get workspaceFilesEmpty => 'هذا المجلد فارغ';

  @override
  String get workspaceFilesError => 'تعذّر تحميل هذه الملفات';

  @override
  String get workspaceFilesRetry => 'إعادة المحاولة';

  @override
  String get workspaceFilesPreview => 'معاينة';

  @override
  String get workspaceFilesRename => 'إعادة تسمية';

  @override
  String get workspaceFilesMove => 'نقل';

  @override
  String get workspaceFilesDelete => 'حذف';

  @override
  String get workspaceFilesShare => 'مشاركة';

  @override
  String get workspaceFilesCopyPath => 'نسخ المسار';

  @override
  String get workspaceFilesExportItem => 'تصدير';

  @override
  String get workspaceFilesNameLabel => 'الاسم';

  @override
  String get workspaceFilesNameHint => 'أدخل اسمًا';

  @override
  String get workspaceFilesCreate => 'إنشاء';

  @override
  String get workspaceFilesCancel => 'إلغاء';

  @override
  String get workspaceFilesConfirm => 'تأكيد';

  @override
  String get workspaceFilesSave => 'حفظ';

  @override
  String get workspaceFilesDeleteTitle => 'حذف هذا العنصر؟';

  @override
  String workspaceFilesDeleteMessage(String name) {
    return 'حذف $name؟';
  }

  @override
  String workspaceFilesDeleteFolderMessage(String name) {
    return 'حذف المجلد $name وكل ما بداخله؟';
  }

  @override
  String get workspaceFilesMoveTitle => 'نقل إلى مجلد';

  @override
  String get workspaceFilesMoveHere => 'نقل إلى هنا';

  @override
  String get workspaceFilesPathCopied => 'تم نسخ المسار';

  @override
  String get workspaceFilesInvalidName => 'هذا الاسم غير صالح';

  @override
  String get workspaceFilesInvalidPath => 'هذا المسار خارج هذا المجلد';

  @override
  String workspaceFilesOperationFailed(String error) {
    return 'تعذّر إكمال هذا الإجراء: $error';
  }

  @override
  String get workspaceFilesActions => 'إجراءات';

  @override
  String get workspaceFilesMore => 'المزيد';

  @override
  String get workspaceFilesJustNow => 'الآن';

  @override
  String workspaceFilesMinutesAgo(int count) {
    return 'قبل $count دقيقة';
  }

  @override
  String workspaceFilesHoursAgo(int count) {
    return 'قبل $count ساعة';
  }

  @override
  String workspaceFilesDaysAgo(int count) {
    return 'قبل $count يوم';
  }

  @override
  String get workspaceFilesPanelTitle => 'ملفات المحادثة';

  @override
  String get workspaceFilesTabAttachments => 'المرفقات';

  @override
  String get workspaceFilesTabOutputs => 'المخرجات';

  @override
  String get workspaceFilesTabWorkspace => 'مساحة العمل';

  @override
  String get workspaceFilesNoWorkspaceBound => 'لا توجد مساحة عمل مرتبطة';

  @override
  String get workspaceFilesKindManaged => 'مُدارة';

  @override
  String get workspaceFilesKindLinked => 'مرتبطة';

  @override
  String get workspaceFilesMissingWorkspace => 'تعذّر العثور على مساحة العمل';

  @override
  String get workspaceFilesClose => 'إغلاق';

  @override
  String get workspacesTitle => 'مساحات العمل';

  @override
  String get workspacesCreate => 'إنشاء';

  @override
  String get workspacesCreateTitle => 'مساحة عمل جديدة';

  @override
  String get workspacesNameLabel => 'الاسم';

  @override
  String get workspacesNameHint => 'اسم مساحة العمل';

  @override
  String get workspacesLinkFolder => 'ربط مجلد';

  @override
  String get workspacesEmpty => 'لا توجد مساحات عمل بعد';

  @override
  String get workspacesEmptyCta => 'إنشاء مساحة عمل';

  @override
  String get workspacesSettings => 'الإعدادات';

  @override
  String get workspacesOpenFiles => 'فتح الملفات';

  @override
  String get workspacesLastUsedNever => 'لم تُستخدم أبدًا';

  @override
  String workspacesLastUsed(String when) {
    return 'آخر استخدام $when';
  }

  @override
  String get workspacesDeleteTitle => 'حذف مساحة العمل هذه؟';

  @override
  String workspacesDeleteMessage(String name) {
    return 'حذف مساحة العمل $name؟';
  }

  @override
  String get workspacesDeleteAlsoFiles => 'حذف الملفات أيضًا';

  @override
  String workspacesDeleteMemoryCount(int count) {
    return 'تنتمي $count من الذكريات إلى مساحة العمل هذه';
  }

  @override
  String get workspacesDeleteMemoryKeep =>
      'الاحتفاظ بها (يمكن معالجتها لاحقًا في الذاكرة)';

  @override
  String get workspacesDeleteMemoryRelease =>
      'جعلها عامة (مرئية في كل مساحات العمل)';

  @override
  String get workspacesDeleteMemoryDelete => 'حذفها أيضًا';

  @override
  String get workspacesUnlinkTitle => 'إلغاء ربط مساحة العمل هذه؟';

  @override
  String workspacesUnlinkMessage(String name) {
    return 'إلغاء ربط $name؟ ستبقى الملفات على القرص.';
  }

  @override
  String get workspacesSettingsTitle => 'إعدادات مساحة العمل';

  @override
  String get workspacesShellNeedsApproval => 'السؤال قبل تشغيل أوامر الطرفية';

  @override
  String get workspacesDefaultCwd => 'دليل العمل الافتراضي';

  @override
  String get workspacesDefaultCwdHint => 'مسار نسبي، مثال: src';

  @override
  String get workspacesDefaultCwdInvalid => 'استخدم مسارًا نسبيًا بدون ..';

  @override
  String get workspacesCreateManaged => 'إنشاء مساحة عمل';

  @override
  String get workspacesLinkExisting => 'ربط مجلد موجود';

  @override
  String get workspacesUnlink => 'إلغاء الربط';

  @override
  String get workspacesItemMore => 'إجراءات مساحة العمل';

  @override
  String get workspaceToolDenied => 'مرفوض';

  @override
  String get workspaceToolTimeout => 'انتهت المهلة';

  @override
  String get workspaceToolCancelled => 'أُلغي';

  @override
  String get workspaceToolInterrupted => 'قُطع';

  @override
  String get workspaceToolEnvironmentNotReady =>
      'بيئة الصندوق الرملي غير مثبّتة';

  @override
  String get workspaceToolInstall => 'تثبيت';

  @override
  String get workspaceToolFuzzy => 'تقريبي';

  @override
  String get workspaceToolCreated => 'أُنشئ';

  @override
  String get workspaceToolUpdated => 'حُدِّث';

  @override
  String get workspaceToolTruncated => 'مُقتطع';

  @override
  String get workspaceToolImageTag => 'صورة';

  @override
  String get workspaceToolAllowAll => 'السماح بالكل في هذه الجلسة';

  @override
  String get workspaceToolStdout => 'stdout';

  @override
  String get workspaceToolStderr => 'stderr';

  @override
  String get workspaceToolOpenFullOutput => 'فتح المخرجات كاملة';

  @override
  String get workspaceToolChangedFiles => 'الملفات المتغيرة';

  @override
  String get workspaceToolCancel => 'إلغاء';

  @override
  String get workspaceToolCopyCommand => 'نسخ الأمر';

  @override
  String get workspaceToolCopyOutput => 'نسخ المخرجات';

  @override
  String get workspaceToolCopyDiff => 'نسخ الفرق';

  @override
  String get workspaceToolCopied => 'تم النسخ';

  @override
  String get workspaceToolDiffTruncated => 'الفرق مُقتطع';

  @override
  String get workspaceToolOpenPreview => 'فتح المعاينة';

  @override
  String get workspaceToolNoOutput => 'لا توجد مخرجات';

  @override
  String get workspaceToolNotAvailable => 'غير متاح';

  @override
  String get workspaceToolClose => 'إغلاق';

  @override
  String get workspaceToolTitleShell => 'تشغيل أمر';

  @override
  String get workspaceToolTitleReadFile => 'قراءة ملف';

  @override
  String get workspaceToolTitleViewImage => 'عرض صورة';

  @override
  String get workspaceToolTitleWriteFile => 'كتابة ملف';

  @override
  String get workspaceToolTitleEditFile => 'تحرير ملف';

  @override
  String get workspaceToolTitleListDir => 'سرد المجلد';

  @override
  String get workspaceToolTitleGlob => 'Glob';

  @override
  String get workspaceToolTitleGrep => 'Grep';

  @override
  String get toolStepStatusRunning => 'قيد التشغيل';

  @override
  String get toolStepStatusDone => 'تم';

  @override
  String get toolStepStatusFailed => 'فشل';

  @override
  String get toolStepStatusStopped => 'متوقف';

  @override
  String toolStepLines(int count) {
    return '$count من الأسطر';
  }

  @override
  String toolStepMatches(int count) {
    return '$count من المطابقات';
  }

  @override
  String toolStepFiles(int count) {
    return '$count من الملفات';
  }

  @override
  String toolStepSteps(int count) {
    return '$count من الخطوات';
  }

  @override
  String toolStepTodos(int done, int total) {
    return 'مكتمل $done/$total';
  }

  @override
  String workspaceToolCount(int count) {
    return '$count';
  }

  @override
  String workspaceToolMoreFiles(int count) {
    return '+$count';
  }

  @override
  String workspaceToolDurationMs(int ms) {
    return '$ms مللي ثانية';
  }

  @override
  String workspaceToolDurationSec(String sec) {
    return '$sec ث';
  }

  @override
  String get workspaceEnvTitle => 'البيئة';

  @override
  String workspaceEnvEngineUbuntu(String version) {
    return 'Ubuntu $version (PRoot)';
  }

  @override
  String workspaceEnvEngineAlpine(String version) {
    return 'Alpine $version (iSH)';
  }

  @override
  String get workspaceEnvEngineNative => 'طرفية النظام';

  @override
  String get workspaceEnvPhaseNotInstalled => 'غير مثبّتة';

  @override
  String get workspaceEnvPhaseDownloading => 'جارٍ التنزيل';

  @override
  String get workspaceEnvPhaseVerifying => 'جارٍ التحقق';

  @override
  String get workspaceEnvPhaseExtracting => 'جارٍ الاستخراج';

  @override
  String get workspaceEnvPhasePatching => 'جارٍ الإعداد';

  @override
  String get workspaceEnvPhaseReady => 'جاهزة';

  @override
  String get workspaceEnvPhaseError => 'خطأ';

  @override
  String get workspaceEnvPhaseNeedsRestart => 'يلزم إعادة التشغيل';

  @override
  String workspaceEnvMetaLine(String version, String arch) {
    return '$version · $arch';
  }

  @override
  String workspaceEnvInstalledAt(String date) {
    return 'مثبّتة في $date';
  }

  @override
  String workspaceEnvDiskUsage(String size) {
    return 'استهلاك القرص $size';
  }

  @override
  String workspaceEnvRuntimeReason(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvInstall => 'تثبيت';

  @override
  String get workspaceEnvInstallSubtitleAndroid =>
      'اختر Ubuntu أو Alpine أو Debian، أو استورد صورة rootfs محلية.';

  @override
  String get workspaceEnvInstallSubtitleIos => 'مضمّنة، ولا حاجة إلى التنزيل';

  @override
  String get workspaceEnvCancel => 'إلغاء';

  @override
  String get workspaceEnvRetry => 'إعادة المحاولة';

  @override
  String get workspaceEnvRepair => 'إصلاح';

  @override
  String get workspaceEnvReset => 'إعادة تعيين';

  @override
  String get workspaceEnvResetConfirmTitle => 'إعادة تعيين البيئة؟';

  @override
  String get workspaceEnvResetConfirmBody =>
      'سيؤدي هذا إلى حذف الحزم المثبّتة ونظام ملفات الصندوق الرملي.';

  @override
  String get workspaceEnvCheckForUpdate => 'التحقق من وجود تحديث';

  @override
  String get workspaceEnvSystemUpdate => 'تحديث النظام بالكامل';

  @override
  String get workspaceEnvSystemUpdateConfirmTitle => 'تحديث النظام بالكامل؟';

  @override
  String workspaceEnvSystemUpdateConfirmMessage(String command) {
    return 'سيؤدي هذا إلى ترقية كل الحزم المثبتة. سيتم تنزيل التحديثات وقد يستغرق الأمر بعض الوقت. الأمر: $command';
  }

  @override
  String get workspaceEnvSystemUpdateRunning => 'جارٍ تحديث النظام…';

  @override
  String get workspaceEnvSystemUpdateDone => 'اكتمل تحديث النظام';

  @override
  String get workspaceEnvSystemUpdateFailed => 'فشل تحديث النظام';

  @override
  String get workspaceEnvClose => 'إغلاق';

  @override
  String get workspaceEnvUpdate => 'تحديث';

  @override
  String workspaceEnvAvailableVersion(String version) {
    return 'تتوفر النسخة $version';
  }

  @override
  String get workspaceEnvUpToDate => 'أنت محدّث';
  String get workspaceEnvBusyAlready => 'هناك عملية بيئة جارية بالفعل — انتظر انتهاءها';
  String get workspaceEnvRollingUnknown => 'إصدار متدحرج (rolling): لا يمكن معرفة وجود تحديث من رقم الإصدار؛ حدّث النظام من الداخل أو أعد التثبيت عند الحاجة';

  @override
  String get workspaceEnvRestartBanner => 'أعد تشغيل SoLab للإكمال';

  @override
  String get workspaceEnvDetectingMirrors => 'جارٍ اكتشاف أسرع المرايا…';

  @override
  String workspaceEnvApplyingMirror(String category) {
    return 'جارٍ تطبيق مرآة $category…';
  }

  @override
  String get workspaceEnvMirrorsSection => 'المرايا';

  @override
  String get workspaceEnvUseMirror => 'استخدام المرآة';

  @override
  String get workspaceEnvDetect => 'اكتشاف';

  @override
  String get workspaceEnvOfficial => 'رسمي';

  @override
  String get workspaceEnvMirrorsDisabled =>
      'تعمل تغييرات المرايا داخل الصندوق الرملي، وهي غير متاحة حتى يصبح جاهزًا.';

  @override
  String workspaceEnvMirrorsDisabledReason(String reason) {
    return 'تعمل تغييرات المرايا داخل الصندوق الرملي، وهي غير متاحة حاليًا: $reason';
  }

  @override
  String get workspaceEnvMirrorDetectTitle => 'سرعة المرآة';

  @override
  String workspaceEnvMirrorLatency(int ms) {
    return '$ms ms';
  }

  @override
  String workspaceEnvMirrorFailed(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvErrorUnsupportedAbi => 'هندسة هذا الجهاز غير مدعومة.';

  @override
  String get workspaceEnvErrorArchitectureMismatch =>
      'هندسة الصندوق الرملي المثبّتة لا تطابق هذا التطبيق. أعد تثبيت الصندوق الرملي للمتابعة. وقد تم الاحتفاظ بملفات الصندوق الرملي الحالية.';

  @override
  String get workspaceEnvErrorProotMissing => 'ملف PRoot التنفيذي مفقود.';

  @override
  String get workspaceEnvErrorInsufficientDisk =>
      'لا توجد مساحة تخزين حرة كافية لتثبيت الصندوق الرملي.';

  @override
  String get workspaceEnvErrorInsufficientDiskHint =>
      'حرّر مساحة تخزين أكبر للصورة المحددة ثم حاول مرة أخرى.';

  @override
  String get workspaceEnvErrorNetwork =>
      'فشل التنزيل. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get workspaceEnvErrorChecksumMismatch =>
      'تلف ملف التنزيل. حاول مرة أخرى.';

  @override
  String get workspaceEnvErrorChecksumRefreshAvailable =>
      'نشر المنبع حزمة Arch أحدث وبصمتها مختلفة. راجع التفاصيل ثم أكّد قبول البصمة الجديدة.';

  @override
  String get workspaceEnvAcceptChecksum =>
      'قبول البصمة الجديدة ومتابعة التثبيت';

  @override
  String get workspaceEnvAcceptChecksumTitle => 'قبول بصمة الحزمة الجديدة؟';

  @override
  String get workspaceEnvAcceptChecksumHint =>
      'أكّدت مرايا HTTPS مستقلة بصمة MD5 للأرشيف المنزّل، لكن قبوله قرارك: سيُثبَّت النظام من هذا الأرشيف وستصبح بصمته SHA-256 هي المرجع للتحقق لاحقًا. إن لم تتوقع تحديثًا من المنبع، ألغِ ولا تقبل.';

  @override
  String get workspaceEnvErrorExtractFailed =>
      'تعذّر استخراج صورة الصندوق الرملي.';

  @override
  String get workspaceEnvErrorDetailsLabel => 'تفاصيل الخطأ';

  @override
  String get workspaceEnvErrorPatchFailed =>
      'تعذّر إكمال إعداد الصندوق الرملي.';

  @override
  String get workspaceEnvErrorCancelled => 'أُلغي التثبيت.';

  @override
  String get workspaceEnvErrorGeneric => 'حدث خطأ أثناء تثبيت الصندوق الرملي.';

  @override
  String get workspaceEnvChipInstall => 'تثبيت الصندوق الرملي';

  @override
  String workspaceEnvChipInstalling(int percent) {
    return 'جارٍ التثبيت… $percent %';
  }

  @override
  String get workspaceEnvChipInstallingIndeterminate => 'جارٍ التثبيت…';

  @override
  String get workspaceEnvChipError => 'خطأ في الصندوق الرملي';

  @override
  String get workspaceEnvChipRestart => 'يلزم إعادة التشغيل';

  @override
  String get workspaceEnvNativeExplanation =>
      'على سطح المكتب، يستخدم SoLab طرفية النظام بدلًا من صندوق Linux الرملي.';

  @override
  String workspaceEnvNativeShellPath(String path) {
    return 'الطرفية: $path';
  }

  @override
  String get workspaceEnvNativeShellApproval =>
      'تحتاج أداة الطرفية إلى موافقة ما لم تسمح هذه الجلسة بجميع الأدوات.';

  @override
  String workspaceEnvDownloadProgress(
    String downloaded,
    String total,
    int percent,
  ) {
    return '$downloaded / $total MB ($percent%)';
  }

  @override
  String get workspaceEnvMirrorsFailed => 'تعذّر اكتشاف المرايا';

  @override
  String get workspaceEnvCategoryApt => 'APT';

  @override
  String get workspaceEnvCategoryApk => 'APK';

  @override
  String get workspaceEnvCategoryPip => 'pip';

  @override
  String get workspaceEnvCategoryNpm => 'npm';

  @override
  String get workspaceEnvCategoryPacman => 'Pacman';

  @override
  String get skillsTitle => 'المهارات';

  @override
  String get skillsTab => 'المهارات';

  @override
  String get skillsSearchHint => 'البحث في المهارات';

  @override
  String get skillsEmptyTitle => 'لا توجد مهارات بعد';

  @override
  String get skillsEmptyBody =>
      'المهارة هي مجلد يحتوي على ملف SKILL.md. استورد Markdown، أو ملف ‎.md أو ‎.zip، أو رابط GitHub.';

  @override
  String get skillsEmptyFormat =>
      '---\nname: my-skill\ndescription: ما الذي تفعله هذه المهارة\n---\n\n# التعليمات';

  @override
  String get skillsImport => 'استيراد';

  @override
  String get skillsImportPaste => 'لصق Markdown';

  @override
  String get skillsImportFile => 'من ملف';

  @override
  String get skillsImportGitHub => 'من GitHub';

  @override
  String get skillsImportPasteLabel => 'SKILL.md';

  @override
  String get skillsImportPasteHint =>
      'الصق ملف SKILL.md مع بيانات YAML التمهيدية';

  @override
  String get skillsImportGitHubLabel => 'رابط GitHub';

  @override
  String get skillsImportGitHubHint =>
      'github.com/owner/repo أو github.com/owner/repo/tree/ref/path';

  @override
  String get skillsImportConfirm => 'استيراد';

  @override
  String get skillsCancel => 'إلغاء';

  @override
  String get skillsSave => 'حفظ';

  @override
  String skillsUsedCount(int count) {
    return 'استُخدمت $count من المرات';
  }

  @override
  String get skillsEnabled => 'مفعّلة';

  @override
  String get skillsBrowseFiles => 'تصفح الملفات';

  @override
  String get skillsEdit => 'تعديل';

  @override
  String get skillsExport => 'تصدير';

  @override
  String get skillsDelete => 'حذف';

  @override
  String get skillsDeleteTitle => 'حذف هذه المهارة؟';

  @override
  String skillsDeleteMessage(String name) {
    return 'حذف $name؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get skillsUseAll => 'استخدام كل المهارات';

  @override
  String get skillsUseAllSubtitle => 'كل مهارة مفعّلة متاحة لهذا المساعد.';

  @override
  String get skillsDisabledHint =>
      'فعّل هذه المهارة في صفحة المهارات لاستخدامها هنا.';

  @override
  String get skillsOpenPage => 'إدارة المهارات';

  @override
  String get skillsInheritAssistant => 'الوراثة من المساعد';

  @override
  String get skillsInheritAssistantSubtitle =>
      'استخدام المهارات نفسها التي يستخدمها مساعد هذه المحادثة.';

  @override
  String get skillsActiveLabel => 'نشطة';

  @override
  String get skillsSessionTitle => 'مهارات هذه المحادثة';

  @override
  String get skillsEditTitle => 'تحرير المهارة';

  @override
  String get skillsDetailKindLabel => 'مهارة';

  @override
  String get skillsNoEnabled => 'لا توجد مهارات مفعّلة';

  @override
  String get terminalTitle => 'الطرفية';

  @override
  String get terminalOpenInSystem => 'فتح في طرفية النظام';

  @override
  String get terminalHostDirectory => 'دليل المضيف';

  @override
  String get terminalBindWorkspaceFirst => 'اربط مساحة عمل أولًا';

  @override
  String get terminalNotAvailable => 'غير متاح';

  @override
  String get terminalRuntimeUnavailable => 'بيئة الطرفية غير جاهزة بعد';

  @override
  String get terminalRename => 'إعادة تسمية';

  @override
  String get terminalClose => 'إغلاق';

  @override
  String get terminalClear => 'مسح';

  @override
  String get terminalCloseSession => 'إغلاق الجلسة';

  @override
  String get terminalCopy => 'نسخ';

  @override
  String get terminalPaste => 'لصق';

  @override
  String get terminalNewSession => 'جلسة جديدة';

  @override
  String get terminalMore => 'المزيد';

  @override
  String get terminalNameLabel => 'الاسم';

  @override
  String get terminalCancel => 'إلغاء';

  @override
  String get terminalSave => 'حفظ';

  @override
  String get workspaceDeskMenuWorkspace => 'مساحة العمل';

  @override
  String get workspaceDeskMenuSkills => 'المهارات';

  @override
  String get workspaceDeskBarTitle => 'مساحة العمل';

  @override
  String get workspaceDeskBarNoWorkspace => 'لا توجد مساحة عمل';

  @override
  String get workspaceDeskBarEmptyHint =>
      'اربط مساحة عمل من شريط الأدوات لتصفح الملفات هنا';

  @override
  String get workspaceDeskBarToggle => 'ملفات مساحة العمل';

  @override
  String get workspaceDeskOpenSystemTerminal => 'فتح في طرفية النظام';

  @override
  String get workspaceDeskReveal => 'إظهار في مدير الملفات';

  @override
  String get workspaceDeskBarClose => 'إغلاق شريط مساحة العمل';

  @override
  String get workspaceEntryBind => 'ربط مساحة عمل';

  @override
  String get workspaceEntryUnbind => 'إلغاء الربط';

  @override
  String get workspaceEntryChange => 'تغيير';

  @override
  String get workspaceEntrySetAssistantDefault =>
      'تعيين كمساحة عمل افتراضية للمساعد';

  @override
  String get workspaceEntryLocked => 'مقفلة';

  @override
  String get workspaceEntryChangeConfirmTitle => 'تغيير مساحة العمل؟';

  @override
  String get workspaceEntryUnbindConfirmTitle => 'إلغاء الربط؟';

  @override
  String get workspaceEntryChangeConfirmBody =>
      'استخدمت هذه المحادثة أدوات مساحة العمل بالفعل. وقد لا تعمل روابط الملفات في الرسائل السابقة بعد الآن.';

  @override
  String get workspaceEntryCwd => 'دليل العمل';

  @override
  String get workspaceEntryCwdHint => 'بالنسبة إلى جذر مساحة العمل';

  @override
  String get workspaceEntryCwdInvalid =>
      'هذا المسار غير صالح أو يخرج عن مساحة العمل';

  @override
  String get workspaceEntryCwdMissing => 'هذا المجلد غير موجود';

  @override
  String get workspaceEntryCwdCreate => 'إنشاؤه';

  @override
  String get workspaceEntryFiles => 'الملفات';

  @override
  String get workspaceEntryTerminal => 'الطرفية';

  @override
  String get workspaceEntryOpenSystemTerminal => 'فتح في طرفية النظام';

  @override
  String get workspaceEntryReveal => 'إظهار في مدير الملفات';

  @override
  String get workspaceEntrySessionSkills => 'المهارات';

  @override
  String get workspaceEntryAllowAll => 'السماح بالكل في هذه الجلسة';

  @override
  String get workspaceEntryAllowAllSubtitle =>
      'ستُنفَّذ أوامر Shell في هذه المحادثة دون موافقة.';

  @override
  String get workspaceEntryEnvironment => 'البيئة';

  @override
  String get workspaceEntryManage => 'إدارة مساحات العمل';

  @override
  String get workspaceEntryCreate => 'إنشاء مساحة عمل جديدة…';

  @override
  String get workspaceEntryDefaultWorkspace => 'مساحة العمل الافتراضية';

  @override
  String get workspaceEntryDefaultWorkspaceSubtitle =>
      'تستخدم المحادثات الجديدة مساحة العمل هذه. وتبقى المحادثات الحالية دون تغيير.';

  @override
  String get workspaceEntryDefaultWorkspaceUnset => 'غير معيّنة';

  @override
  String get workspaceEntryDefaultWorkspaceAutomaticSubtitle =>
      'سيتم تذكّر أول مساحة عمل تربطها بمحادثة لتكون مساحة العمل الافتراضية للمحادثات الجديدة.';

  @override
  String workspaceBindingRememberedDefault(String assistant) {
    return 'تم تذكّرها كمساحة العمل الافتراضية لـ«$assistant». وستستخدمها المحادثات الجديدة.';
  }

  @override
  String workspaceBindingSuggestDefault(String assistant) {
    return 'هل تريد استخدام مساحة العمل هذه في المحادثات المستقبلية مع «$assistant» أيضًا؟';
  }

  @override
  String get workspaceBindingUndoDefault => 'تراجع';

  @override
  String get workspaceBindingUseAsDefault => 'تعيين كافتراضية';

  @override
  String get workspaceEntryNone => 'لا شيء';

  @override
  String get workspaceEntryStartConversationFirst => 'ابدأ محادثة أولًا';

  @override
  String get workspaceEntryTooltip => 'مساحة العمل';

  @override
  String get workspaceEntryPickerTitle => 'اختر مساحة عمل';

  @override
  String get settingsPageWorkspace => 'مساحة العمل والبيئة';

  @override
  String get settingsPageSkills => 'المهارات';

  @override
  String get commonClose => 'إغلاق';

  @override
  String get commonBack => 'رجوع';

  @override
  String get commonAdd => 'إضافة';

  @override
  String get commonDelete => 'حذف';

  @override
  String get commonEdit => 'تحرير';

  @override
  String get commonSave => 'حفظ';

  @override
  String get commonSettings => 'الإعدادات';

  @override
  String get commonCopy => 'نسخ';

  @override
  String get commonCancel => 'إلغاء';

  @override
  String get messageExportSheetExportCancelled => 'أُلغي التصدير';

  @override
  String get messageExportSheetExportCancelNote =>
      'يمكنك الإلغاء الآن؛ ستُهمَل النتيجة عند اكتمالها';

  @override
  String get apkDistillCancelled => 'أُلغي إنشاء مسودة الدمج';

  @override
  String get terminalCopyAllOutput => 'نسخ كل المخرجات';

  @override
  String get terminalFontDecrease => 'حجم الخط −';

  @override
  String get terminalFontIncrease => 'حجم الخط +';

  @override
  String get terminalCloseSessionConfirmMessage =>
      'هذه الجلسة ما زالت قيد التشغيل. إغلاقها سينهي العملية.';

  @override
  String get terminalCopiedAll => 'تم نسخ كل المخرجات';

  @override
  String get terminalConfirm => 'تأكيد';

  @override
  String terminalExitCode(int code) {
    return 'الخروج $code';
  }

  @override
  String get workspaceMgmtNewWorkspace => 'مساحة عمل جديدة';

  @override
  String get workspaceMgmtEmptyHint =>
      'أنشئ مساحة عمل لتجميع ملفات المشروع معًا.';

  @override
  String get workspaceMgmtDefaultNeedsRootHint =>
      'مساحة العمل الافتراضية لم يُعيَّن لها مجلد عمل بعد: اضغط عليها واختر مجلداً مرئياً (ضع APK فيه لتعديله مباشرة)، أو أنشئ مساحة عمل جديدة لعزل مشروع.';

  @override
  String get workspaceMgmtKindManagedTitle => 'مساحة عمل مُدارة';

  @override
  String get workspaceMgmtKindManagedSubtitle =>
      'مجلد تديره التطبيق، ويمكن للصندوق الرملي القراءة والكتابة فيه';

  @override
  String get workspaceMgmtKindLinkedTitle => 'مجلد مرتبط';

  @override
  String get workspaceMgmtKindLinkedSubtitle => 'استخدام مجلد على هذا الجهاز';

  @override
  String get workspaceMgmtImportFromFolder => 'استيراد من مجلد';

  @override
  String get workspaceMgmtImportFromFolderSubtitle =>
      'نسخ مجلد إلى مساحة عمل مُدارة جديدة';

  @override
  String get workspaceMgmtKindSection => 'النوع';

  @override
  String get workspaceIsolatedSection => 'العزل';

  @override
  String get workspaceIsolatedLabel => 'مساحة عمل معزولة';

  @override
  String get workspaceIsolatedSubtitle =>
      'النموذج لا يرى ولا يعدّل إلا داخل هذه المساحة، ويبدأ بلا ذاكرة، والذكريات الجديدة تحتاج موافقتك.';

  @override
  String get isolatedPendingMenu => 'ذكريات بانتظار الموافقة';

  @override
  String isolatedPendingTitle(String name) {
    return 'ذكريات بانتظار الموافقة — $name';
  }

  @override
  String get isolatedPendingEmpty => 'لا توجد ذكريات بانتظار الموافقة.';

  @override
  String get isolatedPendingApprove => 'موافقة';

  @override
  String get isolatedPendingReject => 'رفض';

  @override
  String get isolatedPendingApproved => 'تمت الموافقة وحُفظت الذكرى.';

  @override
  String get isolatedPendingRejected => 'تم الرفض.';

  @override
  String isolatedPendingApproveFailed(String error) {
    return 'فشلت الموافقة: $error';
  }

  @override
  String get isolatedPendingProfile => 'حقل الملف الشخصي';

  @override
  String isolatedPendingProfileSet(String key, String value) {
    return '$key = $value';
  }

  @override
  String isolatedPendingProfileClear(String key) {
    return 'مسح $key';
  }

  @override
  String get isolatedWorkspaceDeleteNote =>
      'حذف مساحة العمل المعزولة هذه يمسح كل ما يرتبط بها: مجلدها، وسجلات البناء، وذاكرة التعديلات، والذكريات بانتظار الموافقة، والمهام والأهداف. الذكريات التي وافقت عليها في هذه المساحة تُحذف أيضًا ولا يمكن الاحتفاظ بها.';

  @override
  String get workspaceMgmtCreate => 'إنشاء';

  @override
  String get workspaceMgmtShellApprovalSubtitle => 'السؤال قبل كل أمر';

  @override
  String get workspaceMgmtDefaultCwdRoot => '/';

  @override
  String get workspaceMgmtPickCwdTitle => 'دليل العمل الافتراضي';

  @override
  String get workspaceMgmtFolderPickerUnavailable =>
      'منتقي المجلدات غير متاح على هذا الجهاز.';

  @override
  String get workspaceMgmtImportProgressTitle => 'جارٍ استيراد المجلد';

  @override
  String get workspaceMgmtImportProgressPhase => 'جارٍ نسخ الملفات…';

  @override
  String get workspaceMgmtImportFailed => 'تعذّر استيراد ذلك المجلد.';

  @override
  String workspaceMgmtImportDone(String name) {
    return 'تم استيراد $name';
  }

  @override
  String get workspaceMgmtLastUsedJustNow => 'الآن';

  @override
  String workspaceMgmtLastUsedMinutesAgo(int n) {
    return 'قبل $n دقيقة';
  }

  @override
  String workspaceMgmtLastUsedHoursAgo(int n) {
    return 'قبل $n ساعة';
  }

  @override
  String workspaceMgmtLastUsedDaysAgo(int n) {
    return 'قبل $n يوم';
  }

  @override
  String workspaceMgmtRowDetail(String kind, String when) {
    return '$kind · آخر استخدام $when';
  }

  @override
  String workspaceMgmtRowDetailNever(String kind) {
    return '$kind · لم تُستخدم أبدًا';
  }

  @override
  String get workspacePreviewBack => 'رجوع';

  @override
  String get workspacePreviewWrap => 'التفاف الأسطر';

  @override
  String get workspacePreviewFontDecrease => 'تصغير النص';

  @override
  String get workspacePreviewFontIncrease => 'تكبير النص';

  @override
  String get workspacePreviewCopy => 'نسخ';

  @override
  String get workspacePreviewRetry => 'إعادة المحاولة';

  @override
  String get workspacePreviewLoadError => 'تعذّر تحميل هذا الملف.';

  @override
  String get workspacePreviewRevealInFinder => 'إظهار في Finder';

  @override
  String get workspacePreviewOpenInSystemApp => 'فتح في تطبيق النظام';

  @override
  String get workspacePreviewOpenInBrowser => 'فتح في المتصفح';

  @override
  String get workspacePreviewTable => 'جدول';

  @override
  String get workspacePreviewPlainLanguage => 'الشيفرة';

  @override
  String get workspacePreviewOpen => 'فتح';

  @override
  String get workspacePreviewRevealFailed =>
      'تعذّر إظهار هذا الملف في مدير الملفات.';

  @override
  String get workspacePreviewEmptyTable => 'هذا الجدول فارغ.';

  @override
  String get workspaceFilesNew => 'جديد';

  @override
  String get workspaceFilesFoldersFirst => 'المجلدات أولًا';

  @override
  String get workspaceFilesSelectDirectory => 'اختيار هذا المجلد';

  @override
  String get workspaceFilesEmptyHint =>
      'استخدم «جديد» أو «استيراد» لإضافة ملفات';

  @override
  String get workspaceFilesEmptyAttachments => 'لا توجد مرفقات بعد';

  @override
  String get workspaceFilesEmptyOutputs => 'لم يُنتج المساعد أي ملفات بعد';

  @override
  String get workspaceFilesMoveTo => 'نقل إلى…';

  @override
  String workspaceFilesItemCount(int count) {
    return '$count عنصر';
  }

  @override
  String get skillsImportTooltip => 'استيراد مهارة';

  @override
  String get skillsImportPasteSubtitle =>
      'الصق ملف SKILL.md مع بيانات frontmatter';

  @override
  String get skillsImportFileSubtitle => 'اختر ملف ‎.md أو ‎.zip';

  @override
  String get skillsImportGitHubSubtitle => 'استيراد ملف SKILL.md من مستودع';

  @override
  String get skillsImportResolving => 'جارٍ تحليل المستودع…';

  @override
  String get skillsImportDownloading => 'جارٍ التنزيل…';

  @override
  String get skillsImportExtracting => 'جارٍ فك الضغط…';

  @override
  String get skillsImportInstalling => 'جارٍ التثبيت…';

  @override
  String get skillsImportGitHubRepoLabel => 'رابط المستودع';

  @override
  String get skillsImportGitHubUrlHint =>
      'https://github.com/owner/repo أو owner/repo[/path]';

  @override
  String get skillsImportGitHubHelp =>
      'يُدعم ملف SKILL.md في جذر المستودع أو في مجلد فرعي.';

  @override
  String get skillsEmptyHint =>
      'المهارة هي ملف SKILL.md مع بيانات frontmatter. بعد الاستيراد، يمكن للمساعد استخدامها عند الحاجة.';

  @override
  String get skillsMoreActions => 'المزيد';

  @override
  String get skillsSearchClear => 'مسح';

  @override
  String get skillsSessionEmpty =>
      'لا توجد مهارات مفعّلة بعد. فعّل المهارات في المكتبة أولًا.';

  @override
  String get workspaceToolRunning => 'قيد التشغيل';

  @override
  String workspaceToolLastOutputAgo(String duration) {
    return 'آخر مخرجات قبل $duration';
  }

  @override
  String get workspaceToolNoOutputYet => 'لا مخرجات بعد';

  @override
  String get workspaceToolTitleShellPoll => 'متابعة أمر خلفي';

  @override
  String get workspaceToolTitleShellCancel => 'إيقاف أمر خلفي';

  @override
  String get workspaceToolHelpShellPoll =>
      'متابعة حالة أمر يعمل في الخلفية وآخر مخرجاته.';

  @override
  String get workspaceToolHelpShellCancel => 'إيقاف أمر يعمل في الخلفية.';

  @override
  String workspaceToolExitCode(int code) {
    return 'رمز الخروج $code';
  }

  @override
  String get workspaceToolAwaitingApproval => 'بانتظار الموافقة';

  @override
  String get workspaceToolCompleted => 'تم';

  @override
  String workspaceToolLines(int count) {
    return '$count سطر';
  }

  @override
  String workspaceToolItems(int count) {
    return '$count عنصر';
  }

  @override
  String workspaceToolFileMatches(int count) {
    return '$count مطابقة';
  }

  @override
  String workspaceToolContentMatches(int count) {
    return '$count موضع مطابق';
  }

  @override
  String get workspaceToolExpand => 'توسيع';

  @override
  String get workspaceToolSectionCommand => 'الأمر';

  @override
  String get workspaceToolSectionPath => 'المسار';

  @override
  String get workspaceToolSectionPattern => 'النمط';

  @override
  String get workspaceToolSectionOutput => 'المخرجات';

  @override
  String get workspaceToolSectionDiff => 'الفرق';

  @override
  String get workspaceToolSectionError => 'الخطأ';

  @override
  String get workspaceToolSavedOutput => 'تم حفظ المخرجات كاملة';

  @override
  String get workspaceToolApprove => 'سماح';

  @override
  String get workspaceToolDeny => 'رفض';

  @override
  String get workspaceToolCopy => 'نسخ';

  @override
  String get workspaceEnvEngineLocalShell => 'الطرفية المحلية';

  @override
  String get workspaceEnvInstallEnvironment => 'تثبيت البيئة';

  @override
  String get workspaceEnvInstallDescription =>
      'ثبّت بيئة Linux لتشغيل الأدوات داخل صندوق رملي.';

  @override
  String get workspaceEnvStatusLabel => 'الحالة';

  @override
  String get workspaceEnvStatusInstalled => 'مثبّتة';

  @override
  String get workspaceEnvSizeLabel => 'الحجم';

  @override
  String get workspaceEnvPathLabel => 'المسار';

  @override
  String get workspaceEnvInstalledAtLabel => 'مثبّتة في';

  @override
  String get workspaceEnvArchLabel => 'الهندسة';

  @override
  String workspaceEnvArchVersion(String arch, String version) {
    return '$arch · $version';
  }

  @override
  String get workspaceEnvBrowseSection => 'تصفح';

  @override
  String get workspaceEnvBrowseFiles => 'تصفح نظام الملفات';

  @override
  String get workspaceEnvBrowseFilesDetail =>
      'عرض شجرة المجلدات الكاملة داخل الصندوق الرملي';

  @override
  String get workspaceEnvDetectFastMirrors => 'اكتشاف المرايا السريعة';

  @override
  String get workspaceEnvActionsSection => 'إجراءات';

  @override
  String get workspaceEnvInfoSection => 'معلومات';

  @override
  String get workspaceEnvInfoBody =>
      'البيئة هي نظام ملفات جذر Linux يستخدمه الصندوق الرملي. وتُحفظ مساحات العمل بشكل منفصل، ولا تُحذف عند إعادة تعيين البيئة. وتوجد الملفات في نظام rootfs المستخرج على هذا الجهاز.';

  @override
  String get workspaceEnvRepairDetail => 'إعادة التحقق من الملفات وتصحيحها';

  @override
  String get workspaceEnvUpdateCurrent => 'أنت محدّث';

  @override
  String workspaceEnvUpdateAvailableShort(String version) {
    return 'يتوفر تحديث: $version';
  }

  @override
  String get workspaceEnvResetConfirmMessage =>
      'سيؤدي هذا إلى حذف بيئة Linux بالكامل وأي حزم مثبّتة فيها. ولن تتأثر ملفات مساحة العمل.';

  @override
  String get workspaceEnvRestartDoneBanner =>
      'اكتملت إعادة التعيين. أعد تشغيل التطبيق لإكمال التثبيت.';

  @override
  String get workspaceEnvPathCopied => 'تم نسخ المسار';

  @override
  String get workspaceEnvUseMirrorSubtitle =>
      'كتابة المرآة المحددة في الصندوق الرملي';

  @override
  String get workspaceEnvRegionGlobal => 'عالمي';

  @override
  String get workspaceEnvRegionChina => 'الصين';

  @override
  String get workspaceEnvRegionEurope => 'أوروبا';

  @override
  String get workspaceEnvRegionAsia => 'آسيا';

  @override
  String get workspaceEnvMirrorTimeout => 'انتهت المهلة';

  @override
  String get workspaceEnvSpeedTest => 'اختبار السرعة';

  @override
  String get workspaceEnvApplySuccess => 'تم تطبيق المرآة';

  @override
  String get workspaceEnvApplyFailed => 'تعذّر تطبيق المرآة';

  @override
  String get workspaceEnvRestoreSuccess => 'تمت استعادة المصدر الرسمي';

  @override
  String get workspaceEnvMirrorsTested => 'تم تطبيق أسرع المرايا';

  @override
  String get workspaceEnvRelativeJustNow => 'الآن';

  @override
  String workspaceEnvRelativeMinutesAgo(int count) {
    return 'قبل $count دقيقة';
  }

  @override
  String workspaceEnvRelativeHoursAgo(int count) {
    return 'قبل $count ساعة';
  }

  @override
  String workspaceEnvRelativeDaysAgo(int count) {
    return 'قبل $count يوم';
  }

  @override
  String workspaceEnvDownloadLine(
    String downloaded,
    String total,
    String phase,
  ) {
    return '$downloaded / $total · $phase';
  }

  @override
  String get workspaceEnvNativeUnsandboxed =>
      'تعمل الأوامر على هذا الجهاز مباشرة، لا داخل صندوق رملي، وتحتاج إلى موافقة ما لم تسمح هذه الجلسة بجميع الأدوات.';

  @override
  String get workspaceEnvRootfsTitle => '/';

  @override
  String get workspaceEnvBrowserUnavailable =>
      'نظام ملفات الصندوق الرملي غير متاح.';

  @override
  String get workspaceEnvMirrorNameOfficial => 'رسمي';

  @override
  String get workspaceEnvMirrorNameOfficialCdn => 'CDN الرسمي';

  @override
  String get workspaceEnvMirrorNameOfficialPypi => 'PyPI الرسمي';

  @override
  String get workspaceEnvMirrorNameOfficialNpm => 'npm الرسمي';

  @override
  String get workspaceEnvMirrorNameTuna => 'TUNA تسينغهوا';

  @override
  String get workspaceEnvMirrorNameAlibaba => 'Alibaba Cloud';

  @override
  String get workspaceEnvMirrorNameUstc => 'USTC';

  @override
  String get workspaceEnvMirrorNameHuawei => 'Huawei Cloud';

  @override
  String get workspaceEnvMirrorNameTencent => 'Tencent Cloud';

  @override
  String get workspaceEnvMirrorNameNetease => 'NetEase';

  @override
  String get workspaceEnvMirrorNameLeaseweb => 'LEASEWEB UK';

  @override
  String get workspaceEnvMirrorNameRwth => 'RWTH Germany';

  @override
  String get workspaceEnvMirrorNameJaist => 'JAIST Japan';

  @override
  String get workspaceEnvMirrorNameKakao => 'Kakao Korea';

  @override
  String get workspaceEnvMirrorNameNpmmirror => 'npmmirror';

  @override
  String workspaceEnvSelectionNamed(String name, String region) {
    return '$name · $region';
  }

  @override
  String get workspaceFilesEmptyPickerHint =>
      'انقر «مجلد جديد» لإضافة مجلد فرعي';

  @override
  String get skillsDetailBodyEmpty => 'لا يوجد نص للمهارة بعد';

  @override
  String skillsDetailBodyTooLarge(String size) {
    return 'هذا الملف كبير جدًا للمعاينة ($size).';
  }

  @override
  String get workspaceEnvSizeTimeout => 'انتهت مهلة الحساب';

  @override
  String get workspaceEnvInfoCopied => 'تم نسخ معلومات البيئة';

  @override
  String get workspacePreviewEmptyFile => 'هذا الملف فارغ';

  @override
  String get workspacePreviewEmptyHint => 'لا يوجد شيء لمعاينته.';

  @override
  String get workspacePreviewRevealInExplorer => 'إظهار في مستكشف الملفات';

  @override
  String get workspacePreviewRevealInFileManager => 'إظهار في «الملفات»';

  @override
  String workspaceBindingSetAssistantDefault(String assistant) {
    return 'تم تعيينها كمساحة عمل افتراضية لـ«$assistant»';
  }

  @override
  String get storageSpaceCategoryWorkspaceFiles => 'ملفات مساحة العمل';

  @override
  String get storageSpaceCategoryWorkspaceFilesHint =>
      'ملفات محفوظة في مساحات عمل مُدارة.';

  @override
  String get storageSpaceCategorySandboxEnvironment => 'بيئة الحماية (Sandbox)';

  @override
  String get storageSpaceCategorySandboxEnvironmentHint =>
      'تثبيت الحماية ونظام الملفات الجذري.';

  @override
  String get storageSpaceCategorySkills => 'المهارات';

  @override
  String get storageSpaceCategorySkillsHint => 'ملفات المهارات المثبتة.';

  @override
  String get storageSpaceCategorySessionFiles => 'ملفات المحادثة';

  @override
  String get storageSpaceCategorySessionFilesHint =>
      'مرفقات ومخرجات كل محادثة.';

  @override
  String get storageSpaceManageSkills => 'إدارة المهارات';

  @override
  String get storageSessionFilesCleanOrphans => 'تنظيف ملفات المحادثات اليتيمة';

  @override
  String storageSessionFilesCleanOrphansHint(String size) {
    return 'حذف مجلدات الجلسات التي لم تعد لها محادثة. قابل للاسترداد: $size.';
  }

  @override
  String get workspaceDesktopFolderPath => 'مسار المجلد';

  @override
  String get workspaceDesktopFolderMissing =>
      'اختر مجلدًا موجودًا أو أدخل مساره المطلق.';

  @override
  String get workspaceDesktopManagedHint =>
      'ينشئ SoLab مجلدًا لهذا المشروع ويديره.';

  @override
  String get workspaceDesktopHostHint => 'تستخدم الملفات والأوامر هذا الجهاز.';

  @override
  String get workspaceDesktopSearch => 'بحث في مساحات العمل';

  @override
  String get workspaceDesktopNoResults => 'لا توجد مساحات عمل مطابقة';

  @override
  String get workspaceEnvInstallMissing => 'تثبيت كل المفقود';

  @override
  String get workspaceEnvInstallMissingDetail =>
      'فقط المفقود منها، ويُثبَّت كل عنصر بعد اختيار أسرع مرآة؛ ويتوقف عند الفشل';

  @override
  String workspaceEnvInstallMissingProgress(int done, int total) {
    return 'جارٍ التثبيت $done/$total';
  }

  @override
  String get workspaceEnvDependencies => 'إعدادات البيئة المسبقة';

  @override
  String get workspaceEnvDependenciesDetail =>
      'ثبّت الأدوات في الصندوق الرملي المشترك. ويمكن لجميع مساحات العمل استخدامها.';

  @override
  String get workspaceEnvDependencyPython => 'Python وpip والبيئات الافتراضية';

  @override
  String get workspaceEnvDependencyNode => 'Node.js وnpm';

  @override
  String get workspaceEnvDependencyGit => 'استنساخ المستودعات وإدارة الإصدارات';

  @override
  String get workspaceEnvDependencySsh => 'SSH وSCP وSFTP وتوليد المفاتيح';

  @override
  String get workspaceEnvDependencyNetwork => 'أدوات الشبكة';

  @override
  String get workspaceEnvDependencyArchive => 'أدوات الضغط';

  @override
  String get workspaceEnvDependencyInstalled => 'مثبّتة';

  @override
  String get workspaceEnvDependencyUnknown => 'لم تُفحص';

  @override
  String get workspaceEnvDependencyChecking => 'جارٍ فحص الأدوات…';

  @override
  String get workspaceEnvDependencyInstalling => 'جارٍ التثبيت…';

  @override
  String get workspaceEnvDependencyCheckFailed =>
      'تعذّر فحص الأدوات. انقر «تحديث» لإعادة المحاولة.';

  @override
  String get workspaceEnvDependencyInstallFailed =>
      'لم يكتمل التثبيت. تحقق من السجل أو غيّر مصدر الحزم، ثم أعد المحاولة.';

  @override
  String get workspaceEnvDependencyLog => 'سجل التثبيت';

  @override
  String get workspaceEnvDependencyRefresh => 'تحديث حالة الأدوات';

  @override
  String get workspaceEnvDependencyReadyFirst =>
      'ثبّت الصندوق الرملي أولًا لإضافة هذه الأدوات.';

  @override
  String get workspaceEnvDependencySources => 'مصادر الحزم';

  @override
  String get workspaceEnvDependencySourcesDetail =>
      'يستخدم التثبيت مصدر apt/apk المحدد. أما مصدرا pip وnpm فينطبقان على الحزم التي تثبّتها لاحقًا.';

  @override
  String get workspaceEnvDownloadSource => 'مصدر تنزيل الصندوق الرملي';

  @override
  String get workspaceEnvDownloadAutomatic => 'اختيار أسرع مصدر تلقائيًا';

  @override
  String get workspaceEnvDownloadAutomaticDetail =>
      'اختبار المصدر الرسمي والمرايا المضمّنة قبل التنزيل.';

  @override
  String get workspaceEnvDownloadCustom => 'رابط مخصص';

  @override
  String get workspaceEnvDownloadCustomHint =>
      'https://example.com/ubuntu-base/releases/24.04/release/';

  @override
  String get workspaceEnvDownloadCustomDetail =>
      'أدخل دليل إصدار أو رابط أرشيف كامل. ويجب أن يطابق الأرشيف النظام والنسخة وهندسة الجهاز المحددة.';

  @override
  String get workspaceEnvDownloadInvalidUrl =>
      'أدخل رابط HTTP أو HTTPS صالحًا.';

  @override
  String get workspaceEnvDownloadVerified =>
      'تُتحقق من التنزيلات بمقارنتها مع SHA-256 الرسمي للصورة المحددة. وتُضبط مصادر الحزم بشكل منفصل.';

  @override
  String get workspaceEnvDownloadStart => 'تنزيل وتثبيت';

  @override
  String get workspaceEnvDownloadSave => 'حفظ مصدر التنزيل';

  @override
  String get workspaceToolsTitle => 'الأدوات';

  @override
  String get workspaceToolsDescription =>
      'اختر الأدوات التي يمكن للمحادثات استخدامها في مساحة العمل هذه. تُحفظ التغييرات تلقائيًا.';

  @override
  String get workspaceToolHelpShell => 'تشغيل الأوامر في بيئة مساحة العمل.';

  @override
  String get workspaceToolHelpRead =>
      'قراءة الملفات مع أرقام الأسطر ودعم الترقيم.';

  @override
  String get workspaceToolHelpViewImage =>
      'إتاحة فحص صورة من مساحة العمل للنموذج.';

  @override
  String get workspaceToolHelpWrite =>
      'إنشاء الملفات أو الكتابة فوق محتوياتها.';

  @override
  String get workspaceToolHelpEdit => 'استبدال نص محدد في ملف موجود.';

  @override
  String get workspaceToolHelpList => 'تصفح المجلدات ومحتوياتها.';

  @override
  String get workspaceToolHelpGlob => 'البحث عن الملفات بالاسم أو نمط المسار.';

  @override
  String get workspaceToolHelpGrep => 'البحث عن نص داخل الملفات.';

  @override
  String get workspaceEnvVariablesTitle => 'متغيرات البيئة';

  @override
  String get workspaceEnvVariablesEntryDetail =>
      'متغيرات للأوامر، مع ضوابط لخصوصية المخرجات';

  @override
  String get workspaceEnvVariablesEmpty =>
      'لا توجد متغيرات بعد. أضف مفاتيح API أو إعدادات أخرى لأدواتك.';

  @override
  String get workspaceEnvVariablesScope =>
      'مشتركة بين جميع مساحات العمل. وتنطبق التغييرات على أوامر الوكيل الجديدة وجلسات الطرفية الجديدة داخل التطبيق؛ أعد فتح الجلسات الحالية لتطبيقها. أما طرفيات النظام الخارجية فتحتفظ ببيئتها الخاصة.';

  @override
  String get workspaceEnvPrivacyMode => 'وضع الخصوصية';

  @override
  String get workspaceEnvPrivacyDetail =>
      'يمكن للأوامر استخدام القيم الحقيقية. وقبل إرسال مخرجات أدوات مساحة العمل إلى النموذج، تُستبدل القيم المطابقة التي لا تقل عن 5 أحرف بـ [REDACTED]. وتبقى السجلات المحلية دون تغيير. أما القيم الأقصر فلا تُحجب، لتجنب استبدال الأعلام والأرقام الشائعة عن طريق الخطأ.';

  @override
  String get workspaceEnvVariableAdd => 'إضافة متغير';

  @override
  String get workspaceEnvVariableEdit => 'تحرير المتغير';

  @override
  String get workspaceEnvVariableName => 'الاسم';

  @override
  String get workspaceEnvVariableValue => 'القيمة';

  @override
  String get workspaceEnvVariableNote => 'ملاحظة (اختياري)';

  @override
  String get workspaceEnvVariableNameHint =>
      'استخدم الأحرف والأرقام والشرطات السفلية؛ ولا تبدأ برقم. الأسماء حساسة لحالة الأحرف. ويمكنك الإشارة إلى المتغيرات في الأوامر باستخدام \$NAME.';

  @override
  String get workspaceEnvVariableInvalidName => 'أدخل اسم متغير صالحًا.';

  @override
  String get workspaceEnvVariableInvalidValue =>
      'أدخل قيمة غير فارغة لا تحتوي على أحرف NUL.';

  @override
  String get workspaceEnvVariableDuplicate => 'يوجد متغير بهذا الاسم بالفعل.';

  @override
  String get workspaceEnvVariablesSaveFailed =>
      'تعذّر حفظ إعدادات البيئة. حاول مرة أخرى.';

  @override
  String get incomingShareTitle => 'محتوى مشترك';

  @override
  String get incomingShareReplaceDraft =>
      'يوجد محتوى غير مرسل في مربع الإدخال. هل تريد استبداله بالمحتوى المشترك في محادثة جديدة؟';

  @override
  String get incomingShareFailed =>
      'تعذّر استيراد بعض المحتوى المشترك. تحقق من الوصول إلى الملفات ومساحة التخزين المتاحة. يمكن مشاركة ما يصل إلى 32 ملفًا دفعة واحدة.';

  @override
  String get incomingShareImporting => 'جارٍ الاستيراد';

  @override
  String get incomingShareMoveTo => 'نقل إلى…';

  @override
  String get incomingShareNewChat => 'محادثة جديدة';

  @override
  String get incomingShareMoveHint =>
      'انقل هذه المسودة ومرفقاتها إلى محادثة أخرى. لن يُرسل أي شيء تلقائيًا.';

  @override
  String get incomingShareNoConversations => 'لا توجد محادثات مطابقة';

  @override
  String get chatInputBarRemoveAttachment => 'إزالة المرفق';

  @override
  String get incomingShareMoveFailed =>
      'تعذّر تبديل المحادثات. تم الاحتفاظ بمسودتك.';

  @override
  String attachmentRequiresWorkspace(String name) {
    return 'لاستخدام «$name»، اربط مساحة عمل وفعّل أدوات الملفات، أو انقل هذه المسودة إلى محادثة فيها مساحة عمل. لا يمكن قراءة هذا الملف مباشرة في محادثة عادية.';
  }

  @override
  String get storageSessionFilesUnlinked => 'محادثة غير مرتبطة';

  @override
  String get workspaceExternalMount => 'تركيب مجلد خارجي';

  @override
  String get workspaceExternalMountSubtitle =>
      'تُركَّب المجلدات المحددة في /mounts/<name> وتُشارك بين مساحات العمل. ويمكن لأدوات الذكاء الاصطناعي وShell ومتصفح الملفات الوصول إليها. بحد أقصى 10 مجلدات.';

  @override
  String get workspaceExternalStorageTitle => 'السماح بالوصول إلى الملفات';

  @override
  String get workspaceExternalStorageMessage =>
      'لقراءة المجلدات الخارجية وكتابتها في مساحة العمل وShell، اسمح لـ SoLab بإدارة الملفات في إعدادات Android. في Android 11 أو أحدث، فعّل «الوصول إلى كل الملفات». ثم اختر مجلدًا على الجهاز لتركيبه.';

  @override
  String get workspaceExternalGrantAccess => 'منح الوصول';

  @override
  String get workspaceExternalLocalOnly =>
      'يمكن لـ Android تركيب المجلدات الموجودة على الجهاز فقط. موفّر المستندات هذا لا يوفّر مجلدًا محليًا يمكن لـ Shell الوصول إليه.';

  @override
  String get workspaceExternalUnavailable =>
      'المجلد الخارجي غير متاح. تحقّق من اتصال التخزين والأذونات، ثم اختر المجلد مرة أخرى لاستعادة الوصول.';

  @override
  String get workspaceExternalReconnect => 'اختيار المجلد مرة أخرى';

  @override
  String get workspaceMountAdd => 'إضافة مجلد';

  @override
  String get workspaceMountEdit => 'تحرير التركيب';

  @override
  String get workspaceMountEmpty => 'لا توجد مجلدات مركّبة';

  @override
  String get workspaceMountReadOnly => 'قراءة فقط';

  @override
  String get workspaceMountReadWrite => 'قراءة وكتابة';

  @override
  String get workspaceMountAllowWrite => 'السماح بالكتابة';

  @override
  String get workspaceMountPermissionsHint =>
      'أدوات الملفات الخاصة بالذكاء الاصطناعي ومتصفح الملفات تلتزم بهذا الإعداد. تحمي ضوابط Shell أوامر الملفات الشائعة؛ وقد تتجاوزها نصوص برمجية عشوائية. حفظ تغييرات التركيب يوقف الأوامر الجارية وجلسات الطرفية.';

  @override
  String get workspaceMountBrowse => 'تصفح الملفات';

  @override
  String get workspaceMountUnmount => 'إلغاء التركيب';

  @override
  String get workspaceMountUnmountMessage =>
      'إزالة هذا التركيب؟ سيتم الاحتفاظ بالمجلد الأصلي وملفاته.';

  @override
  String get workspaceMountInactive => 'غير متاح — أعد اختيار المجلد';

  @override
  String get workspaceMountInvalidName =>
      'استخدم اسمًا لا يزيد على 64 حرفًا دون شرطات مائلة أو نقطتين رأسيتين أو أحرف تحكم. لا تستخدم . أو ..';

  @override
  String get workspaceMountDuplicate => 'يوجد تركيب بهذا الاسم بالفعل.';

  @override
  String get workspaceMountLimit =>
      'يمكن تركيب ما يصل إلى 10 مجلدات. ألغِ تركيبًا قبل إضافة آخر.';

  @override
  String get workspaceMountOverlap =>
      'يتعارض هذا المجلد مع تركيب موجود. اختر مجلدًا مختلفًا حتى تبقى الأذونات واضحة.';

  @override
  String get workspaceMountTargetOccupied =>
      'موضع تركيب تحت /mounts يحتوي بالفعل على ملفات محلية. اختر اسم تركيب مختلفًا أو انقل تلك الملفات أولًا. لم تُحذف أي ملفات.';

  @override
  String get workspaceEnvSystemImage => 'صورة النظام';

  @override
  String get workspaceEnvDistribution => 'التوزيعة';

  @override
  String get workspaceEnvSystemVersion => 'الإصدار';

  @override
  String get workspaceEnvLocalImage => 'صورة محلية';

  @override
  String get workspaceEnvChooseImage => 'اختيار أرشيف rootfs';

  @override
  String get workspaceEnvLocalImageHint =>
      'استورد أرشيف نظام ملفات الجذر (.tar.gz أو .tar.xz أو .tar؛ .tar.zst غير مدعوم)، وليس ملف ISO أو صورة قرص. يجب أن يطابق معمارية وحدة المعالجة المركزية في هذا الجهاز وأن يحتوي على /bin/sh. يُكتشف النظام والإصدار بعد الاستخراج.';

  @override
  String get addProviderSheetApiKeyLabel => 'مفتاح API';
  @override
  String get addProviderSheetBaseUrlLabel => 'رابط API الأساسي';
  @override
  String get addProviderUseResponsesApiLabel => 'استخدام Responses API';
  @override
  String get searchServicesFieldCategory => 'الفئة';
  @override
  String get searchServicesFieldCategoryHint => 'مثال: programming / research / gov / business';
  @override
  String get workflowUntitled => 'سير عمل بلا عنوان';
  @override
  String get customThemeLowContrastWarning => 'تباين منخفض: قد يصعب قراءة النص على اللون الأساسي أو لون الخطأ (أقل من 4.5:1).';

  @override
  String get workspaceEnvImportImage => 'استيراد الصورة';

  @override
  String get workspaceEnvInvalidImage =>
      'اختر أرشيف rootfs صالحًا لهذا الجهاز. يجب أن يحتوي على /bin/sh قابل للتنفيذ بمعمارية وحدة المعالجة المركزية المطابقة.';

  @override
  String get workspaceEnvReplaceSystem => 'استبدال النظام';

  @override
  String get workspaceEnvReplaceSystemHint =>
      'يستبدل هذا الحزم والملفات المثبتة داخل البيئة الحالية ويوقف أوامرها وجلسات الطرفية. تُحتفظ بمساحات العمل وملفات المحادثة والمجلدات الخارجية. وإذا فشل تجهيز الصورة الجديدة، تُحتفظ بالبيئة الحالية.';

  @override
  String get workspaceEnvProotOptions => 'خيارات PRoot';

  @override
  String get workspaceEnvShellPath => 'مسار Shell';

  @override
  String get workspaceEnvShellAutomatic => 'تلقائي';

  @override
  String get workspaceEnvShellHint =>
      'اتركه فارغًا لاستخدام /bin/bash عند توفره، وإلا /bin/sh. يجب أن يستخدم Shell مخصص مسارًا مطلقًا داخل البيئة.';

  @override
  String get workspaceEnvProotArguments => 'وسيطات PRoot الإضافية';

  @override
  String get workspaceEnvProotArgumentsHint =>
      'وسيطة واحدة في كل سطر، دون علامات اقتباس Shell. على سبيل المثال، ضع -k و 5.10.0 في سطرين منفصلين، أو استخدم --kernel-release=5.10.0. تسري التغييرات على الأوامر وجلسات الطرفية الجديدة.';

  @override
  String get workspaceEnvProotInvalid =>
      'أدخل مسار Shell مطلقًا صالحًا ووسيطة PRoot واحدة في كل سطر.';

  @override
  String get workspaceFileMissing => 'الملف لم يعد موجودًا';

  @override
  String get workspaceFilePreviewUnavailable => 'المعاينة غير متاحة';

  @override
  String get workspaceToolRelatedFiles => 'الملفات ذات الصلة';

  @override
  String get workspaceToolFilesTruncated => 'يُعرض بعض الملفات فقط.';

  @override
  String get displaySettingsPageShowProducedFilesTitle =>
      'إظهار الملفات أسفل الردود';

  @override
  String get displaySettingsPageShowProducedFilesSubtitle =>
      'إظهار الملفات التي أنشأتها الأدوات أو عدّلتها أسفل الردود.';

  @override
  String get defaultModelPagePerChatModelTitle => 'نموذج لكل محادثة';

  @override
  String get defaultModelPagePerChatModelSubtitle =>
      'عند التفعيل: اختيار نموذج في محادثة ينطبق على تلك المحادثة فقط. عند التعطيل: يصبح نموذج المساعد الحالي، فتتبعه كل المحادثات التي تستخدم ذلك المساعد.';

  @override
  String get googleFontsTitle => 'Google Fonts';

  @override
  String get googleFontsRefresh => 'تحديث قائمة الخطوط';

  @override
  String get googleFontsSearchHint => 'ابحث عن الخطوط أو اللغات';

  @override
  String get googleFontsHint =>
      'نزّل خطًا بوزن عادي لمعاينته وتطبيقه. تعمل الخطوط المثبتة دون اتصال. الفهرس: Expo Google Fonts؛ التنزيلات: Google Fonts.';

  @override
  String get googleFontsNoResults => 'لا توجد خطوط مطابقة';

  @override
  String get googleFontsFailed =>
      'تعذّر تحميل الخط أو تنزيله أو تطبيقه. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get googleFontsDownloading => 'جارٍ تنزيل الخط…';

  @override
  String get googleFontsPreview =>
      'الثعلب البني السريع يقفز فوق الكلب الكسول 0123456789 · معاينة الخط';

  @override
  String get googleFontsLicense => 'ترخيص الخط';

  @override
  String get assistantEditLocationPermissionSettingsMessage =>
      'إذن الموقع محظور. اسمح بالوصول إلى الموقع في إعدادات النظام، ثم فعّل هذه الأداة مجددًا.';

  @override
  String get healthDataSettingsCategoryReproductive => 'الصحة الإنجابية';

  @override
  String get healthDataSettingsTypeMenstrualFlowTitle => 'تدفق الدورة الشهرية';

  @override
  String get healthDataSettingsTypeMenstrualFlowSubtitle =>
      'تدفق الدورة الشهرية المسجل وبدايات الدورات خلال آخر 90 يومًا';

  @override
  String get assistantEditGradientBackgroundTitle => 'خلفية متدرجة';

  @override
  String get assistantEditGradientStaticTitle => 'الوضع الثابت';

  @override
  String get assistantEditGradientStaticDescription =>
      'يوفّر الطاقة أثناء المحادثات الطويلة والبث.';

  @override
  String get assistantEditGradientHorizontal => 'الموضع الأفقي';

  @override
  String get assistantEditGradientVertical => 'الموضع العمودي';

  @override
  String get assistantEditGradientPreview => 'معاينة';

  @override
  String get assistantEditGradientNextFrame => 'إطار آخر';

  @override
  String get backgroundSettingsTitle => 'المهام الخلفية';

  @override
  String get backgroundOverlayKeepAlive => 'نافذة عائمة للبقاء نشطًا';

  @override
  String get backgroundOverlayKeepAliveOn =>
      'إظهار علامة صغيرة في الخلفية؛ انقر عليها لإعادة فتح التطبيق';

  @override
  String get backgroundOverlayKeepAliveOff => 'خدمة أمامية فقط، بدون علامة';

  @override
  String get backgroundTaskTitle => 'مهمة SoLab';

  @override
  String get backgroundCompleted => 'اكتمل التوليد';

  @override
  String get backgroundFailed => 'فشل التوليد. افتح المحادثة للتفاصيل.';

  @override
  String get backgroundCancelled => 'تم إلغاء التوليد';

  @override
  String get backgroundInterrupted =>
      'انقطع التوليد في الخلفية. افتح المحادثة للمتابعة.';

  @override
  String get backgroundRequesting => 'جارٍ الاتصال';

  @override
  String get backgroundGenerating => 'جارٍ توليد الرد';

  @override
  String get backgroundThinking => 'جارٍ التفكير';

  @override
  String get backgroundToolRunning => 'جارٍ تشغيل الأداة';

  @override
  String get backgroundRetrying => 'بانتظار إعادة المحاولة';

  @override
  String get backgroundWorking => 'جارٍ العمل';

  @override
  String get backgroundTasks => 'المهام';

  @override
  String get backgroundStopTasks => 'إيقاف المهام';

  @override
  String get backgroundOpenChat => 'فتح المحادثة';

  @override
  String get backgroundAndroidEnabled => 'التوليد في الخلفية';

  @override
  String get backgroundAndroidEnabledDetail =>
      'إبقاء المهام الحالية قيد التشغيل عند القفل أو في الخلفية أو بعد إزالتها من التطبيقات الأخيرة. يلزم إشعار نظام أثناء تشغيل المهام.';

  @override
  String get backgroundIosEnabled => 'تشغيل محسّن في الخلفية';

  @override
  String get backgroundIosEnabledDetail =>
      'طلب وقت لإنهاء المهام الحالية. فعّل الموقع أو الصوت الصامت بشكل منفصل لدعم إضافي في الخلفية.';

  @override
  String get backgroundNotifications => 'إشعارات المهام';

  @override
  String get backgroundNotificationsDetail =>
      'إشعار عند اكتمال مهمة أو فشلها خارج المحادثة التي تشاهدها. لا يتحكم هذا في إشعار Android المستمر المطلوب.';

  @override
  String get backgroundPrivacy => 'خصوصية حالة المهمة';

  @override
  String get backgroundPrivacyDetail =>
      'إخفاء عناوين المحادثات وتفاصيل الأدوات في الإشعارات والحالة المباشرة. تُعرض فقط الحالة العامة وعدد المهام والوقت المنقضي.';

  @override
  String get backgroundLiveActivities => 'الأنشطة المباشرة';

  @override
  String get backgroundLiveActivitiesDetail =>
      'إظهار المهام الحالية على شاشة القفل وDynamic Island. يعتمد التوفر وطريقة العرض على النظام.';

  @override
  String get backgroundOverlay => 'حالة المهمة العائمة';

  @override
  String get backgroundOverlayDetail =>
      'إظهار كبسولة مهمة قابلة للسحب فوق التطبيقات الأخرى. انقر عليها لفتح المحادثة؛ وإغلاقها يخفي الكبسولة فقط.';

  @override
  String get backgroundLiveUpdates => 'التحديثات المباشرة';

  @override
  String get backgroundLiveUpdatesDetail =>
      'استخدام التحديثات المباشرة في Android 16 على الأجهزة المدعومة. الإشعار المُروَّج له أولوية على الكبسولة العائمة.';

  @override
  String get backgroundLocation => 'التنفيذ بمساعدة الموقع';

  @override
  String get backgroundLocationDetail =>
      'استخدام تحديثات موقع تقريبية أثناء المهام الخلفية. لا تُحفظ الإحداثيات ولا تُرسل إلى خدمات الذكاء الاصطناعي. يتطلب التشغيل المحسّن في الخلفية وإذن الموقع.';

  @override
  String get backgroundSilentAudio => 'البقاء نشطًا بالصوت الصامت';

  @override
  String get backgroundSilentAudioDetail =>
      'تشغيل صوت صامت أثناء تشغيل المهام الخلفية. يفسح المجال للتسجيل وتشغيل الكلام. يتطلب التشغيل المحسّن في الخلفية؛ ولا حاجة لإذن الميكروفون.';

  @override
  String get backgroundSpeech => 'القراءة بصوت عالٍ في الخلفية';

  @override
  String get backgroundSpeechDetail =>
      'متابعة القراءة بصوت عالٍ عبر النظام والشبكة عند القفل أو في الخلفية. عند التعطيل، يؤدي الانتقال إلى الخلفية إلى إيقاف الكلام مؤقتًا.';

  @override
  String get backgroundFinishVisibility => 'مدة عرض حالة الإكمال';

  @override
  String get backgroundFinishImmediately => 'إخفاء فورًا';

  @override
  String get backgroundFinishOneMinute => 'دقيقة واحدة';

  @override
  String get backgroundFinishFiveMinutes => '5 دقائق';

  @override
  String get backgroundFinishUntilForeground => 'حتى العودة إلى التطبيق';

  @override
  String get backgroundFinishVisibilityDetail =>
      'ينطبق على كبسولة Android وبطاقة إكمال شاشة قفل iOS. تؤدي العودة إلى التطبيق إلى مسح حالة الإكمال؛ والحد الأقصى 15 دقيقة. يؤدي الإلغاء إلى الإخفاء فورًا.';

  @override
  String get backgroundOverlayIcon => 'الأيقونة العائمة';

  @override
  String get backgroundIconDefault => 'أيقونة SoLab';

  @override
  String get backgroundIconImage => 'اختيار صورة';

  @override
  String get backgroundIconEmoji => 'اختيار Emoji';

  @override
  String get backgroundPermissionsTitle => 'الأذونات وإعدادات النظام';

  @override
  String get backgroundNotificationsPermission => 'إذن الإشعارات';

  @override
  String get backgroundBatteryOptimization => 'تحسين البطارية';

  @override
  String get backgroundBatteryOptimizationDetail =>
      'السماح باستخدام البطارية دون قيود لعمل خلفي أكثر موثوقية.';

  @override
  String get backgroundAutostart => 'التشغيل التلقائي والاستخدام في الخلفية';

  @override
  String get backgroundAutostartDetail =>
      'تحقق يدويًا من إعدادات التشغيل التلقائي وقيود الخلفية في جهازك. لا يوفر Android طريقة موثوقة للاستعلام عن إذن إعدادات الشركة المصنعة هذه.';

  @override
  String get backgroundLocationPermission => 'إذن الموقع';

  @override
  String get backgroundLocationAlways => 'السماح بالموقع في الخلفية';

  @override
  String get backgroundLocationAlwaysDetail =>
      'يمكنك منح وصول «دائم» لموقع الخلفية. يُطلب الإذن فقط عند اختيار هذا الإجراء.';

  @override
  String get backgroundSystemSettings => 'إعدادات نظام التطبيق';

  @override
  String get backgroundPermissionGranted => 'مسموح';

  @override
  String get backgroundPermissionDenied => 'غير مسموح';

  @override
  String get backgroundPermissionLimited => 'أثناء استخدام التطبيق';

  @override
  String get backgroundPermissionUnknown => 'تحقق يدويًا';

  @override
  String get backgroundPermissionNotDetermined => 'لم يُطلب بعد';

  @override
  String get backgroundRuntimeTitle => 'الحالة الحالية';

  @override
  String get backgroundRuntimeActive => 'قيد التشغيل';

  @override
  String get backgroundRuntimeIdle => 'غير نشط';

  @override
  String get backgroundLocationActive => 'الموقع في الخلفية';

  @override
  String get backgroundAudioActive => 'الصوت الصامت';

  @override
  String get backgroundActivityActive => 'نشاط مباشر';

  @override
  String get backgroundOverlayActive => 'نافذة عائمة';

  @override
  String get backgroundLastError => 'آخر انقطاع أو خطأ';

  @override
  String get backgroundNoError => 'لا يوجد سجل';

  @override
  String get backgroundUnsupported =>
      'غير متاح على هذا الجهاز أو معطّل في إعدادات النظام';

  @override
  String get backgroundIosLimit =>
      'يتحكم iOS في التنفيذ في الخلفية. الأنشطة المباشرة وحدها لا تُبقي التطبيق قيد التشغيل. قد يؤدي فرض إغلاق التطبيق إلى إيقاف التوليد وتأخير إزالة الحالة المباشرة حتى يُفتح التطبيق مجددًا.';

  @override
  String get backgroundAndroidLimit =>
      'تحقق من إعدادات الإشعارات والبطارية وخلفية الشركة المصنعة إذا توقفت المهام. لا يزال بإمكان الإيقاف القسري وإنهاء عملية النظام مقاطعة التوليد.';

  @override
  String get backgroundStale => 'لم يتم تحديث الحالة. افتح التطبيق للتحقق.';

  @override
  String get backgroundIconError =>
      'تعذّر استيراد هذه الصورة. يرجى اختيار صورة أخرى.';

  @override
  String get backgroundNotificationChannels => 'قنوات الإشعارات';

  @override
  String get backgroundCompletionChannel => 'قناة إشعار الإكمال';

  @override
  String get backgroundOngoingChannel => 'قناة إشعار المهمة الجارية';

  @override
  String get backgroundOverlayAppearance => 'مظهر النافذة العائمة';

  @override
  String get backgroundOverlayAppearanceDetail =>
      'الحجم والرسوم وحلقة التقدم والمحتوى المرئي';

  @override
  String get backgroundOverlayPreviewHint =>
      'اسحب للتحريك · انقر لفتح المحادثة · اضغط مطولًا للإخفاء';

  @override
  String get backgroundOverlayCard => 'بطاقة';

  @override
  String get backgroundOverlayCircle => 'أيقونة دائرية';

  @override
  String get backgroundOverlaySize => 'الحجم والشكل';

  @override
  String get backgroundOverlayWidth => 'العرض';

  @override
  String get backgroundOverlayHeight => 'الارتفاع';

  @override
  String get backgroundOverlayCornerRadius => 'نصف قطر الزوايا';

  @override
  String get backgroundOverlayIconSize => 'حجم الأيقونة';

  @override
  String get backgroundOverlayProgressSize => 'قطر حلقة التقدم';

  @override
  String get backgroundOverlayProgressStroke => 'سُمك حلقة التقدم';

  @override
  String get backgroundOverlayContent => 'المحتوى المرئي';

  @override
  String get backgroundOverlayShowProgress => 'إظهار حلقة التقدم';

  @override
  String get backgroundOverlayShowTitle => 'إظهار العنوان';

  @override
  String get backgroundOverlayShowSubtitle => 'إظهار العنوان الفرعي';

  @override
  String get backgroundOverlayShowTime => 'إظهار الوقت المنقضي';

  @override
  String get backgroundOverlayShowClose => 'إظهار زر الإغلاق';

  @override
  String get backgroundOverlayShowBackground => 'إظهار الخلفية';

  @override
  String get backgroundOverlayShowBorder => 'إظهار الحدود';

  @override
  String get backgroundOverlayReset => 'استعادة المظهر الافتراضي';

  @override
  String get mcpStdioEnvironmentRequired =>
      'ثبّت بيئة مساحة العمل لاستخدام STDIO على الهاتف.';

  @override
  String get mcpArgumentsHint =>
      'افصل الوسائط بمسافات؛ وضع القيم التي تحتوي على مسافات بين علامتي اقتباس. استخدم \'\' لوسيطة فارغة.';

  @override
  String get mcpArgumentsInvalid =>
      'تحقق من وجود علامة اقتباس غير مغلقة أو حرف هروب زائد في نهاية الوسائط.';

  @override
  String get mcpImportEnvironment => 'استيراد من البيئة';

  @override
  String get mcpEnvironmentEmpty =>
      'لا توجد متغيرات بيئة. أضفها في إعدادات البيئة.';

  @override
  String get mcpEnvironmentHint =>
      'يرث متغيرات بيئة التشغيل. استورد متغيرًا لتخصيص قيمته لهذا الخادم.';

  @override
  String get mcpImportJson => 'استيراد JSON';

  @override
  String get mcpImportJsonHint =>
      'الصق تكوين MCP الخاص بـ Claude Desktop أو Cursor. عاين وأضف الخوادم دون استبدال الخوادم الحالية.';

  @override
  String get mcpImportPaste => 'لصق من الحافظة';

  @override
  String get mcpImportPreview => 'معاينة';

  @override
  String get mcpImportConfirm => 'استيراد';

  @override
  String get startupRecoverySnapshotTitle => 'الاستعادة من لقطة قاعدة بيانات';

  @override
  String get startupRecoverySnapshotBody =>
      'اختر لقطة على هذا الجهاز لاستعادة محادثاتك وإعداداتك، حتى عندما لا يمكن فتح قاعدة البيانات. لا تُلغِ تثبيت SoLab: فإلغاء التثبيت يزيل هذه اللقطات أيضًا.';

  @override
  String get startupRecoverySnapshotEmpty =>
      'لم يُعثر على لقطات قاعدة بيانات على هذا الجهاز. صدّر بياناتك قبل تجربة إجراءات استرداد أخرى.';

  @override
  String get startupRecoverySnapshotButton => 'اختيار لقطة';

  @override
  String startupRecoverySnapshotConfirm(String when) {
    return 'استعادة المحادثات والإعدادات من $when؟ لن تُشمل التغييرات التي أُجريت بعد هذه اللقطة. ستُحفظ ملفات المرفقات الحالية واللقطة. سيُعاد تشغيل SoLab لإكمال الاستعادة.';
  }

  @override
  String startupRecoverySnapshotFailed(String reason) {
    return 'تعذّر تحضير استعادة اللقطة: $reason';
  }

  @override
  String get startupRecoverySnapshotReady =>
      'اللقطة جاهزة. أعد تشغيل SoLab لإكمال الاستعادة.';

  @override
  String get scheduledTasksTitle => 'المهام المجدولة';

  @override
  String get scheduledTasksDescription =>
      'نفّذ المهام تلقائيًا في الوقت الذي تختاره: ابدأ محادثة جديدة، أو تابع سؤالًا، أو أعد تشغيل سؤال.';

  @override
  String get scheduledTasksEmpty => 'يومك، وفق جدول زمني';

  @override
  String get scheduledTasksEmptyDetail =>
      'أضف مهمة للإيجاز الصباحي، أو مراجعة يومية، أو أي شيء تريد تشغيله بانتظام.';

  @override
  String get scheduledTasksAdd => 'إضافة مهمة';

  @override
  String get scheduledTasksEdit => 'تحرير المهمة';

  @override
  String get scheduledTasksName => 'الاسم';

  @override
  String get scheduledTasksNameHint => 'الإيجاز الصباحي';

  @override
  String get scheduledTasksPrompt => 'الموجّه';

  @override
  String get scheduledTasksPromptHint => 'ما الذي تريد أن يقوم به مساعدك؟';

  @override
  String get scheduledTasksAssistant => 'المساعد';

  @override
  String get scheduledTasksChooseAssistant => 'اختر مساعدًا';

  @override
  String get scheduledTasksAssistantMissing => 'المساعد غير متاح';

  @override
  String get scheduledTasksTime => 'الوقت';

  @override
  String get scheduledTasksTimeHint => 'صيغة 24 ساعة، مثال: 08:00';

  @override
  String get scheduledTasksRepeat => 'التكرار';

  @override
  String get scheduledTasksEveryDay => 'كل يوم';

  @override
  String get scheduledTasksWeekdays => 'أيام العمل';

  @override
  String get scheduledTasksEnabled => 'مفعّلة';

  @override
  String get scheduledTasksPermission => 'المنبهات والتذكيرات';

  @override
  String get scheduledTasksPermissionDetail =>
      'اسمح بالمنبهات الدقيقة لتشغيل المهام في الوقت الذي اخترته. ستنتظر المهام المفعّلة حتى يتم منح الإذن.';

  @override
  String get scheduledTasksPermissionAction => 'السماح';

  @override
  String get scheduledTasksReliability =>
      'أبقِ SoLab دون قيود في إعدادات البطارية لتنفيذ أكثر موثوقية. إيقاف التطبيق قسرًا يلغي المنبهات حتى تعيد فتحه. يتم تخطي عمليات التشغيل الفائتة، وتتبع المهام المنطقة الزمنية للجهاز.';

  @override
  String get scheduledTasksExecutionDetail =>
      'تُحفظ النتائج في المحادثات. يعرض إشعار الإكمال معاينة للرد ويفتح المحادثة عند النقر عليه. تتوقف عمليات التشغيل بعد 10 دقائق أو عند الحاجة إلى إدخال من المستخدم أو موافقة على أداة.';

  @override
  String get scheduledTasksRunNow => 'تشغيل الآن';

  @override
  String get scheduledTasksHistory => 'سجل التشغيل';

  @override
  String get scheduledTasksNoRuns => 'لا توجد عمليات تشغيل بعد';

  @override
  String get scheduledTasksRunning => 'قيد التشغيل';

  @override
  String get scheduledTasksCompleted => 'مكتملة';

  @override
  String get scheduledTasksFailed => 'فشلت';

  @override
  String get scheduledTasksInterrupted => 'تمت مقاطعتها';

  @override
  String get scheduledTasksPaused => 'متوقفة مؤقتًا';

  @override
  String get scheduledTasksWaitingPermission => 'بانتظار الإذن';

  @override
  String scheduledTasksNextRun(String time) {
    return 'التالي: $time';
  }

  @override
  String get scheduledTasksDelete => 'حذف المهمة';

  @override
  String get scheduledTasksDeleteDetail =>
      'حذف هذا الجدول وسجل تشغيله؟ سيتم الاحتفاظ بالمحادثات التي تم إنشاؤها بالفعل.';

  @override
  String get scheduledTasksSave => 'حفظ';

  @override
  String get scheduledTasksCancel => 'إلغاء';

  @override
  String get scheduledTasksInvalid =>
      'أدخل الاسم والموجّه والمساعد، واختر يومًا واحدًا على الأقل لجدول مخصص.';

  @override
  String get scheduledTasksLoading => 'جارٍ التحميل…';

  @override
  String get scheduledTasksOpenChat => 'عرض المحادثة';

  @override
  String get scheduledTasksNeedsInput =>
      'توقفت لأن إدخالًا من المستخدم أو موافقة على أداة كانت مطلوبة. افتح المحادثة للمتابعة.';

  @override
  String get scheduledTasksTimeout => 'تم الوصول إلى الحد الزمني للتنفيذ.';

  @override
  String get scheduledTasksProcessTerminated =>
      'أوقف Android عملية التشغيل السابقة.';

  @override
  String get scheduledTasksOnce => 'مرة واحدة';

  @override
  String get scheduledTasksCustom => 'مخصص';

  @override
  String get scheduledTasksExecution => 'المهمة';

  @override
  String get scheduledTasksMode => 'الإجراء';

  @override
  String get scheduledTasksNewChat => 'محادثة جديدة';

  @override
  String get scheduledTasksFollowUp => 'متابعة';

  @override
  String get scheduledTasksRegenerate => 'إعادة التشغيل';

  @override
  String get scheduledTasksChat => 'المحادثة';

  @override
  String get scheduledTasksChooseChat => 'اختر محادثة';

  @override
  String get scheduledTasksMessage => 'السؤال المراد إعادة تشغيله';

  @override
  String get scheduledTasksChooseMessage => 'اختر سؤالًا';

  @override
  String get scheduledTasksAttachmentMessage => 'رسالة تحتوي على مرفقات';

  @override
  String get scheduledTasksModel => 'النموذج';

  @override
  String get scheduledTasksChooseModel => 'اختر نموذجًا';

  @override
  String get scheduledTasksModelDefault => 'استخدام نموذج المحادثة أو المساعد';

  @override
  String get scheduledTasksSchedule => 'الجدول الزمني';

  @override
  String get scheduledTasksActiveWindow => 'التواريخ النشطة';

  @override
  String get scheduledTasksStartDate => 'تاريخ البدء';

  @override
  String get scheduledTasksEndDate => 'تاريخ الانتهاء';

  @override
  String get scheduledTasksActiveWindowDetail =>
      'يتم التشغيل فقط ضمن هذه التواريخ، بما في ذلك تاريخ الانتهاء. اترك التاريخ فارغًا لعدم وجود حد.';

  @override
  String get scheduledTasksDate => 'التاريخ';

  @override
  String get scheduledTasksDateUnrestricted => 'بلا حد';

  @override
  String get scheduledTasksClear => 'مسح';

  @override
  String get scheduledTasksSearch => 'بحث';

  @override
  String get scheduledTasksNoTargets => 'لا توجد عناصر مطابقة لهذا المساعد';

  @override
  String get scheduledTasksFutureDate =>
      'اختر تاريخًا ووقتًا مستقبليًا للتنفيذ.';

  @override
  String get scheduledTasksDateRangeInvalid =>
      'يجب أن يكون تاريخ الانتهاء في تاريخ البدء أو بعده.';

  @override
  String get scheduledTasksRegenerateDetail =>
      'يولّد إجابة أخرى عن السؤال المحدد باستخدام سياقه الأصلي. يتم الاحتفاظ بالإجابات الحالية والرسائل اللاحقة.';

  @override
  String get scheduledTasksSaving => 'جارٍ الحفظ…';

  @override
  String get scheduledTasksFinished => 'انتهى الجدول';

  @override
  String get scheduledTasksModelMissing =>
      'النموذج المحدد غير متاح. حرّر هذه المهمة لاختيار نموذج آخر.';

  @override
  String get scheduledTasksChatMissing =>
      'المحادثة غير متاحة أو تنتمي إلى مساعد آخر.';

  @override
  String get scheduledTasksMessageMissing => 'السؤال المحدد لم يعد متاحًا.';

  @override
  String get scheduledTasksChatBusy =>
      'هذه المحادثة تولّد ردًا حاليًا. تم تخطي التشغيل المجدول.';

  @override
  String get scheduledTasksDesktopEmpty => 'لا توجد مهام مجدولة';

  @override
  String get scheduledTasksDesktopReliability =>
      'تعمل المهام فقط أثناء تشغيل SoLab، بما في ذلك عند تصغيره أو وجوده في علبة النظام. يتم تخطي الأوقات الفائتة بعد إغلاق التطبيق أو نوم الحاسوب. لن يبدأ SoLab تلقائيًا.';

  @override
  String get scheduledTasksDesktopExecutionDetail =>
      'تُحفظ النتائج في المحادثات. افتحها من سجل تشغيل المهمة. تتوقف عمليات التشغيل بعد 10 دقائق أو عند الحاجة إلى إدخال من المستخدم أو موافقة على أداة.';

  @override
  String get worldBookStickyLabel => 'لزج (رسائل)';

  @override
  String get worldBookStickyHint =>
      'أبقِ هذا الإدخال نشطًا لعدد N من الرسائل بعد التفعيل. التطابقات المتكررة لا تمدّده. 0 تعطّل هذا التأثير.';

  @override
  String get worldBookCooldownLabel => 'فترة التهدئة (رسائل)';

  @override
  String get worldBookCooldownHint =>
      'امنع إعادة التفعيل لعدد N من الرسائل بعد التفعيل أو بعد انتهاء اللزوجة. 0 تعطّل هذا التأثير.';

  @override
  String get worldBookDelayLabel => 'التأخير (رسائل)';

  @override
  String get worldBookDelayHint =>
      'اسمح بالتفعيل فقط بعد أن تبلغ المحادثة N رسائل على الأقل. عُدّ الرسائل الفردية، لا جولات الحوار. 0 تعطّل هذا التأثير.';

  @override
  String get worldBookDragToReorder => 'اسحب لإعادة الترتيب';

  @override
  String worldBookEnabledCount(int enabled, int total) {
    return '$enabled/$total مفعّلة';
  }

  @override
  String get assistantConversationSystemPromptTitle => 'موجّه نظامي لكل محادثة';

  @override
  String get assistantConversationSystemPromptHint =>
      'السماح لكل محادثة باستخدام موجّه نظامي خاص بها.';

  @override
  String get assistantConversationInjectionTitle => 'حقن تعليمات لكل محادثة';

  @override
  String get assistantConversationInjectionHint =>
      'اختر حقن التعليمات وكتب العالم لكل محادثة. لا يُحدَّد شيء افتراضيًا.';

  @override
  String get conversationSystemPromptTitle => 'الموجّه النظامي للمحادثة';

  @override
  String get conversationSystemPromptHint =>
      'يسري على هذه المحادثة فقط. اتركه فارغًا لاستخدام الموجّه النظامي للمساعد.';

  @override
  String get conversationSystemPromptClear => 'استخدام موجّه المساعد';

  @override
  String get conversationSystemPromptPlaceholder =>
      'اكتب موجّهًا نظاميًا لهذه المحادثة…';

  @override
  String get conversationPromptScope => 'هذه المحادثة فقط';

  @override
  String get oauthAccountsTab => 'الحسابات';

  @override
  String get oauthLogin => 'تسجيل الدخول';

  @override
  String oauthLoginTo(String provider) {
    return 'تسجيل الدخول إلى $provider';
  }

  @override
  String get oauthConnected => 'متصل';

  @override
  String get oauthNotConnected => 'غير متصل';

  @override
  String oauthWaiting(String provider) {
    return 'بانتظار تفويض $provider';
  }

  @override
  String get oauthCancel => 'إلغاء التفويض';

  @override
  String get oauthOpenBrowser => 'فتح صفحة التفويض';

  @override
  String get oauthCopyCode => 'نسخ الرمز';

  @override
  String get oauthCodeHint => 'أدخل هذا الرمز في صفحة التفويض';

  @override
  String get oauthDeviceHint =>
      'فعّل تسجيل الدخول برمز الجهاز في إعدادات أمان ChatGPT أو أذونات مساحة العمل أولًا.';

  @override
  String get oauthDeviceLogin => 'استخدام رمز الجهاز';

  @override
  String get oauthDetails => 'عرض تفاصيل الحساب';

  @override
  String get oauthConnectAnother => 'ربط حساب آخر';

  @override
  String get oauthRelogin => 'تسجيل الدخول مجددًا';

  @override
  String get oauthNeedsLogin => 'يلزم تسجيل الدخول';

  @override
  String oauthExpired(String provider) {
    return 'انتهت صلاحية تسجيل الدخول إلى $provider';
  }

  @override
  String get oauthLoginRestored =>
      'تم تسجيل الدخول. استخدم زر إعادة المحاولة في الرسالة للإرسال مجددًا.';

  @override
  String get oauthLogout => 'تسجيل الخروج';

  @override
  String get oauthLogoutDescription =>
      'إزالة بيانات اعتماد هذا الحساب المحفوظة على هذا الجهاز';

  @override
  String get oauthRefreshing => 'جارٍ تجديد التفويض…';

  @override
  String get oauthRefreshUsage => 'تحديث الاستخدام';

  @override
  String get oauthUsageDetails => 'تفاصيل الاستخدام';

  @override
  String get oauthUsageUnavailable => 'الاستخدام غير متاح حاليًا';

  @override
  String oauthLastUpdated(String time) {
    return 'تم التحديث في $time';
  }

  @override
  String get oauthSyncModels => 'مزامنة';

  @override
  String get oauthSyncing => 'جارٍ مزامنة النماذج…';

  @override
  String get oauthModelsHint => 'تُزامَن النماذج المتاحة من حسابك.';

  @override
  String get oauthNoModels => 'زامِن النماذج لبدء المحادثة';

  @override
  String get oauthConnection => 'الاتصال';

  @override
  String get oauthConnectionInfo => 'تفاصيل الاتصال';

  @override
  String get oauthEndpoint => 'نقطة النهاية';

  @override
  String get oauthScope => 'نطاق التفويض';

  @override
  String get oauthAccountId => 'معرّف الحساب';

  @override
  String get oauthTokenExpiry => 'انتهاء صلاحية الرمز';

  @override
  String get oauthName => 'اسم المزود';

  @override
  String get oauthEnabledHint => 'إظهار هذه النماذج في منتقي النماذج';

  @override
  String get oauthNetwork => 'وكيل الشبكة';

  @override
  String get oauthFollowGlobal => 'اتباع الإعدادات العامة';

  @override
  String get oauthCustomRequest => 'طلب مخصص';

  @override
  String get oauthWeekly => 'نافذة أسبوعية';

  @override
  String get oauthMonthly => 'نافذة شهرية';

  @override
  String get oauthTotal => 'الحصة الإجمالية';

  @override
  String oauthHours(String count) {
    return 'نافذة مدتها $count ساعة';
  }

  @override
  String oauthMinutes(String count) {
    return 'نافذة مدتها $count دقيقة';
  }

  @override
  String oauthDays(String count) {
    return 'نافذة مدتها $count يوم';
  }

  @override
  String get oauthWindow => 'نافذة الاستخدام';

  @override
  String oauthResetsAt(String time) {
    return 'تُعاد الضبط في $time';
  }

  @override
  String oauthUsedValue(String value) {
    return 'المستخدَم $value';
  }

  @override
  String get oauthNetworkError => 'تعذّر الاتصال. تحقق من الشبكة وحاول مجددًا.';

  @override
  String get oauthInvalidResponse => 'لم يكتمل التفويض. يُرجى المحاولة مجددًا.';

  @override
  String get oauthTimeout => 'انتهت مهلة التفويض. يُرجى المحاولة مجددًا.';

  @override
  String get oauthDenied => 'لم يُمنح التفويض. يُرجى المحاولة مجددًا.';

  @override
  String get oauthSaving => 'جارٍ ربط الحساب…';

  @override
  String get oauthQuotaExceeded => 'لا تتوفر حصة متاحة في هذا الحساب.';

  @override
  String get oauthRateLimited => 'طلبات كثيرة جدًا. يُرجى المحاولة لاحقًا.';

  @override
  String get oauthPermissionDenied =>
      'لا يمكن لهذا الحساب الوصول إلى هذا المورد.';

  @override
  String get oauthRequestFailed => 'تعذّر على المزود إكمال الطلب.';

  @override
  String get oauthQuotaAvailable => 'الحصة متاحة';

  @override
  String oauthSavedResets(String count) {
    return 'عمليات إعادة تعيين الحصة المتاحة: $count';
  }

  @override
  String get oauthPrimaryWindow => 'النافذة الأساسية';

  @override
  String get oauthSecondaryWindow => 'النافذة الثانوية';

  @override
  String get oauthAuthorizationCode => 'رمز التفويض أو رابط رد الاتصال';

  @override
  String get oauthAuthorizationCodeHint =>
      'إذا لم يعد المتصفح تلقائيًا، الصق رابط رد الاتصال النهائي أو رمز التفويض هنا.';

  @override
  String get oauthInvalidAuthorizationCode =>
      'أدخل الرمز أو رابط رد الاتصال من محاولة تسجيل الدخول هذه.';

  @override
  String get oauthSubmitAuthorizationCode => 'إكمال تسجيل الدخول';

  @override
  String get oauthExtraUsage => 'استخدام إضافي';

  @override
  String get oauthPromptCachingHelp =>
      'أعد استخدام السياق عبر الرسائل واختر مدة الاحتفاظ بالذاكرة المؤقتة.';

  @override
  String get scheduledTasksPreparation => 'التنفيذ والإشعارات';

  @override
  String get scheduledTasksAllowPreparation => 'السماح بالتجهيز المسبق';

  @override
  String get scheduledTasksPreparationDetail =>
      'التجهيز المسبق مخصص للمهام النصية التي لا تحتاج إلى معلومات حديثة. لا يمكنه استخدام الأدوات أو المرفقات، أو تنفيذ إجراءات خارجية.';

  @override
  String get scheduledTasksIOSDetail =>
      'تمنع قيود الخلفية في iOS إيقاظ SoLab في وقت محدد لتشغيل نموذج. بدلًا من ذلك، يتم تجهيز المحتوى أثناء إمكانية تشغيل التطبيق، ويعرض النظام إشعارًا في الوقت المجدول. يتم تجهيز التكرار التالي فقط. قد لا يكتمل التجهيز بعد مغادرة التطبيق؛ أعد فتح SoLab لتجهيز التكرارات اللاحقة.';

  @override
  String get scheduledTasksContextPolicy => 'سياق المحادثة';

  @override
  String get scheduledTasksContextLatest => 'متابعة أحدث محادثة';

  @override
  String get scheduledTasksContextSnapshot => 'استخدام لقطة التجهيز';

  @override
  String get scheduledTasksUnavailable => 'عند تعذّر التنفيذ';

  @override
  String get scheduledTasksRemind => 'إرسال تذكير فقط';

  @override
  String get scheduledTasksSkip => 'تخطي هذه المرة';

  @override
  String get scheduledTasksNotify => 'إشعارات النتائج';

  @override
  String get scheduledTasksShowPreview => 'عرض نص النتيجة في الإشعارات';

  @override
  String get scheduledTasksPreparationWindow => 'التجهيز قبل الموعد بحد أقصى';

  @override
  String get scheduledTasksPreparationAttempts => 'حد المحاولات التلقائية';

  @override
  String get scheduledTasksPreparationCooldown =>
      'الحد الأدنى للفاصل الزمني (بالدقائق)';

  @override
  String get scheduledTasksPreparationBudget =>
      'تجهيز واحد فقط في كل مرة عبر جميع المهام. يتوقف التجهيز التلقائي بعد ست محاولات إجمالية في الساعة، بما في ذلك الطلبات الملغاة. لا يخضع «جهّز الآن» لحدود عدد المحاولات.';

  @override
  String get scheduledTasksPreparing => 'جارٍ تجهيز النتيجة';

  @override
  String get scheduledTasksPrepared => 'تم تجهيز النتيجة';

  @override
  String get scheduledTasksPendingPreparation => 'لم يتم تجهيز النتيجة بعد';

  @override
  String get scheduledTasksNotificationRegistered => 'تمت جدولة الإشعار';

  @override
  String get scheduledTasksNotificationUnavailable => 'لم تتم جدولة الإشعار';

  @override
  String get scheduledTasksReminded => 'حان موعده · تذكير فقط';

  @override
  String get scheduledTasksSkipped => 'تم تخطيه';

  @override
  String get scheduledTasksCancelled => 'تم إلغاؤه';

  @override
  String get scheduledTasksReminderBody =>
      'حان موعد مهمتك المجدولة. افتح SoLab للمتابعة.';

  @override
  String get scheduledTasksResultBody => 'نتيجة مهمتك المجدولة جاهزة.';

  @override
  String get scheduledTasksNotificationPermission => 'السماح بإشعارات المهام';

  @override
  String get scheduledTasksPreparationCost =>
      'يستدعي التجهيز النموذج وقد يكلّف مبلغًا إضافيًا. مع «متابعة أحدث محادثة»، قد تؤدي الرسائل الجديدة قبل موعد الاستحقاق إلى إبطال نتيجة مجهّزة. قد تتم محاسبتك على مخرجات غير مستخدمة أو ملغاة، ويؤدي التجهيز مجددًا إلى طلب نموذج آخر.';

  @override
  String get scheduledTasksAllowPreparationTip =>
      'ولّد النتيجة التالية قبل وقتها المجدول، أثناء إمكانية تشغيل SoLab. تبقى النتيجة خارج المحادثة حتى يحين موعدها. يستخدم التجهيز النص فقط، دون أدوات أو مرفقات أو أجسام طلب مخصصة. وقد يترتب عليه رسوم نموذج.';

  @override
  String get scheduledTasksContextPolicyTip =>
      'متابعة أحدث محادثة: قبل موعد استحقاق المهمة، تؤدي الرسائل الجديدة أو التعديلات أو تبديل إصدارات الرسائل إلى إبطال النتيجة المجهّزة؛ ويستهلك التجهيز مجددًا محاولة أخرى وقد يكلّف مبلغًا إضافيًا. عند حلول الموعد، تُضاف نتيجة الإشعار المحفوظة إلى المحادثة دون تغيير.\n\nاستخدام لقطة التجهيز: احتفظ بالنتيجة المجهّزة حتى لو تغيرت المحادثة. ولن تعكس الرسائل اللاحقة.';

  @override
  String get scheduledTasksPreparationWindowTip =>
      'المدة التي يمكن أن يبدأ فيها التجهيز قبل الوقت المجدول، حتى 24 ساعة. على سبيل المثال، فتح SoLab ظهرًا يمكن أن يجهّز تذكير صباح اليوم التالي. نافذة أكبر تمنح فرصًا أكثر للتجهيز، لكن النتيجة قد تكون أقل حداثة. لا يغيّر ذلك الوقت المجدول ولا يضمن التنفيذ في الخلفية. يتجاوز «جهّز الآن» فترة الانتظار التلقائية هذه وجميع حدود المحاولات.';

  @override
  String get scheduledTasksPreparationAttemptsTip =>
      'يتوقف التجهيز التلقائي عندما تصل هذه المرة إلى حد المحاولات الإجمالي. تُحتسب المحاولات الأولى والإخفاقات والإلغاءات والتجهيز اليدوي كلها في السجل. لا يزال بإمكان «جهّز الآن» العمل بعد الوصول إلى هذا الحد. قد تؤدي المحاولات الأكثر إلى رسوم نموذج أكبر؛ وهذا ليس حدًا للإنفاق.';

  @override
  String get scheduledTasksPreparationCooldownTip =>
      'الحد الأدنى للوقت بين بدء محاولات التجهيز لنفس المرة. الانتظار الأطول يقلل الطلبات المتكررة. لا تزال إعادة المحاولة تحتاج إلى إمكانية تشغيل التطبيق؛ فهي ليست مؤقتًا في الخلفية. يتجاوز «جهّز الآن» فترة الانتظار التلقائية هذه وجميع حدود المحاولات.';

  @override
  String get scheduledTasksUnavailableTip =>
      'إذا لم تتوفر نتيجة مجهّزة وتعذّر تشغيل المهمة عند حلول موعدها، فأرسل تذكيرًا أو تخطَّ هذه المرة. لا يحتوي التذكير على إجابة مولّدة ويتطلب تفعيل الإشعارات. إذا كان SoLab مفتوحًا عند حلول موعد المهمة، فيمكنه تشغيل المهمة حينها.';

  @override
  String get scheduledTasksNotifyTip =>
      'اسمح بإشعارات النتائج والتذكيرات الاحتياطية. إيقاف هذا الخيار لا يوقف المهمة أو استدعاءات النموذج، ولا يمنع رسوم التجهيز. يلزم أيضًا إذن إشعارات النظام.';

  @override
  String get scheduledTasksShowPreviewTip =>
      'اعرض نص النتيجة المجهّزة في الإشعار، بما في ذلك على شاشة القفل إذا سمحت إعدادات النظام بذلك. أوقف هذا الخيار لعرض إشعار عام؛ وتبقى النتيجة الكاملة متاحة في المحادثة. تنطبق أيضًا إعدادات خصوصية الإشعارات العامة.';

  @override
  String scheduledTasksHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعة',
      one: 'ساعة واحدة',
    );
    return '$_temp0';
  }

  @override
  String scheduledTasksMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get scheduledTasksPreparationOff => 'التجهيز متوقف';

  @override
  String get scheduledTasksPreparationQueued => 'في الانتظار';

  @override
  String get scheduledTasksPreparationQueuedDetail =>
      'يتم تجهيز مهمة أخرى. تستمر المهام المؤهلة حسب ترتيب موعد الاستحقاق.';

  @override
  String get scheduledTasksPreparationIdle => 'بانتظار المحادثة';

  @override
  String get scheduledTasksPreparationIdleDetail =>
      'يستأنف التجهيز بعد انتهاء الردود النشطة واستقرار سياق هذه المهمة.';

  @override
  String get scheduledTasksPreparationWindowWaiting => 'خارج نافذة التجهيز';

  @override
  String get scheduledTasksPreparationCooldownWaiting =>
      'بانتظار إعادة المحاولة';

  @override
  String scheduledTasksPreparationRetryAt(String time) {
    return 'يمكن إعادة المحاولة بعد $time';
  }

  @override
  String get scheduledTasksPreparationLimitReached =>
      'تم الوصول إلى حد المحاولات التلقائية';

  @override
  String scheduledTasksPreparationAttemptsUsed(int count, int limit) {
    return 'استخدمت هذه المرة $count محاولة؛ والحد التلقائي هو $limit. استخدم «جهّز الآن» للمتابعة يدويًا.';
  }

  @override
  String get scheduledTasksPreparationHourlyLimit =>
      'تم الوصول إلى الحد التلقائي لكل ساعة';

  @override
  String get scheduledTasksPreparationHourlyLimitDetail =>
      'التجهيز التلقائي متوقف مؤقتًا حتى تتوفر سعة ساعية. لا يزال بإمكانك استخدام «جهّز الآن».';

  @override
  String get scheduledTasksPreparationUnavailable => 'التجهيز غير متاح';

  @override
  String get scheduledTasksPreparationReadFailed =>
      'تعذّرت قراءة سياق المهمة. سيتم التحقق مجددًا قريبًا؛ راجع سجل التنفيذ للتفاصيل.';

  @override
  String get scheduledTasksPreparationResultRetained =>
      'تعذّر التحقق من السياق. تم الاحتفاظ بالنتيجة المجهّزة وسيتم التحقق منها مجددًا.';

  @override
  String get scheduledTasksPreparationContextChanged =>
      'تغيّر سياق المحادثة أو المهمة، لذا تم تجاهل النتيجة السابقة.';

  @override
  String get scheduledTasksPreparationPublishing =>
      'بانتظار الإضافة إلى المحادثة';

  @override
  String get scheduledTasksPreparationPublishingDetail =>
      'ستُضاف النتيجة المحفوظة إلى المحادثة عند انتهاء الرد الحالي.';

  @override
  String get scheduledTasksPreparationPrompt => 'موجّه التجهيز';

  @override
  String get scheduledTasksPreparationPromptTip =>
      'تعليمات نظام إضافية تُستخدم فقط عند تجهيز هذه المهمة مسبقًا، منفصلة عن تعليمات المهمة. يمكنك تغيير الأسلوب أو إزالة هذه التعليمات تمامًا. تبقى الأدوات والمعلومات المباشرة غير متاحة. يؤدي تحرير هذا الموجّه إلى إبطال أي نتيجة مجهّزة قبل موعد الاستحقاق؛ وقد يترتب على تجهيزها مجددًا رسوم نموذج أخرى.';

  @override
  String get scheduledTasksPreparationPromptEmpty =>
      'اتركه فارغًا لعدم إضافة تعليمات تجهيز';

  @override
  String scheduledTasksPreparationPromptVariables(
    String timeVariable,
    String offsetVariable,
  ) {
    return 'العناصر النائبة: $timeVariable هو وقت التسليم المحلي المخطط؛ و$offsetVariable هو إزاحة UTC الخاصة به. يتم استبدالها عند تجهيز النتيجة.';
  }

  @override
  String get scheduledTasksPrepareNow => 'جهّز الآن';

  @override
  String get scheduledTasksPrepareNowDetail =>
      'جهّز النتيجة التالية الآن وسلّمها في الوقت المجدول. لا تنطبق فترات الانتظار التلقائية وحدود المحاولات. وقد يترتب على ذلك رسوم نموذج. يتم إعادة استخدام نتيجة مجهّزة موجودة.';

  @override
  String get scheduledTasksPrepareNowReady =>
      'النتيجة التالية مجهّزة بالفعل. لم يتم إجراء أي طلب نموذج إضافي.';

  @override
  String get scheduledTasksPrepareNowStarted =>
      'جارٍ تجهيز النتيجة التالية لوقتها المجدول.';

  @override
  String get scheduledTasksPrepareNowBusy =>
      'يتم تجهيز مهمة أخرى. يُرجى المحاولة مجددًا عند انتهائها.';

  @override
  String get scheduledTasksPrepareNowChatBusy =>
      'يُرجى انتظار انتهاء الرد الحالي، ثم المحاولة مجددًا.';

  @override
  String get scheduledTasksPrepareNowDisabled =>
      'فعّل هذه المهمة والتجهيز المسبق أولًا. لا يمكن تجهيز مهام إعادة التوليد مسبقًا.';

  @override
  String get scheduledTasksPrepareNowUnavailable =>
      'التجهيز غير متاح بعد. يُرجى المحاولة مجددًا قريبًا.';

  @override
  String get scheduledTasksPrepareNowNoUpcoming =>
      'لا توجد مرة قادمة للتجهيز. تحقق من وقت المهمة وحالتها المفعّلة.';

  @override
  String get phoneControlTitle => 'التحكم بالهاتف';

  @override
  String get phoneControlSubtitle =>
      'قراءة الشاشة وتنفيذ الإجراءات عبر إمكانية الوصول';

  @override
  String get phoneControlAccessibilityService => 'خدمة إمكانية الوصول';

  @override
  String get phoneControlOpenSettings => 'فتح إعدادات إمكانية الوصول';

  @override
  String get phoneControlRefresh => 'تحديث الحالة';

  @override
  String get phoneControlChecking => 'جارٍ التحقق من حالة الخدمة…';

  @override
  String get phoneControlReady => 'مفعّلة ومتصلة';

  @override
  String get phoneControlDisabled => 'غير مفعّلة';

  @override
  String get phoneControlDisconnected =>
      'مفعّلة، لكنها غير متصلة. جرّب إيقاف الخدمة ثم تشغيلها في إعدادات النظام، ثم حدّث الحالة.';

  @override
  String get phoneControlStatusUnavailable =>
      'تعذّر قراءة حالة الخدمة. حدّث لإعادة المحاولة.';

  @override
  String get phoneControlSettingsUnavailable =>
      'تعذّر فتح الإعدادات. افتح إعدادات نظام Android ثم إمكانية الوصول يدويًا.';

  @override
  String get phoneControlUsageTitle => 'كيفية الاستخدام';

  @override
  String get phoneControlDisclosure =>
      'في مهام التحكم بالهاتف التي تطلبها في المحادثة، يمكن للمساعد قراءة الشاشة الحالية، والنقر، وإدخال النص، والتمرير، والتنقل، وفتح التطبيقات. يُرسل محتوى الشاشة إلى مزود النموذج المُهيأ لتلك المحادثة، ويُحفظ في نتائج أدواتها. تُخفى حقول كلمات المرور. لا تسجّل هذه الخدمة محتوى الشاشة باستمرار. يمكنك إيقاف هذه الأداة عن المساعد، أو تعطيل الخدمة في إعدادات النظام في أي وقت.';

  @override
  String get phoneControlAssistantTitle => 'فعّل الأداة لمساعدك';

  @override
  String get phoneControlAssistantHint =>
      'يلزم إكمال الإعدادين معًا: فعّل «التحكم بالهاتف في SoLab» في إعدادات إمكانية الوصول بالنظام، ثم فعّل «التحكم بالهاتف» ضمن «الأدوات المحلية» للمساعد الذي تستخدمه (متاح أيضًا من قائمة أدوات المحادثة). يُهيأ كل مساعد على حدة. أبقِ الهاتف مفتوحًا أثناء تنفيذ المهمة.';

  @override
  String get phoneControlRestrictedTitle =>
      'لا يمكنك تفعيل مفتاح إمكانية الوصول؟';

  @override
  String get phoneControlRestrictedHint =>
      'بالنسبة إلى بعض ملفات APK المنزّلة، يتطلب Android أولًا تفعيل «السماح بالإعدادات المقيدة» من قائمة معلومات التطبيق. انقر لفتح معلومات تطبيق SoLab، ثم عُد إلى إعدادات إمكانية الوصول.';

  @override
  String get phoneControlEnableAssistant =>
      'السماح لهذا المساعد باستخدام التحكم بالهاتف';

  @override
  String get settingsPageWorkspaceSection => 'مساحة العمل';

  @override
  String get settingsPageApkWorkbench => 'منصة عمل APK';

  @override
  String get settingsPageBackgroundSection => 'الخلفية وإبقاء التطبيق نشطًا';

  @override
  String get assistantEditPageWorkspaceTab => 'مساحة العمل';

  @override
  String get assistantEditLocalToolScreenTimeTitle => 'وقت الشاشة';

  @override
  String get assistantEditLocalToolScreenTimeSubtitle =>
      'الاستعلام عن استخدام التطبيقات للشاشة على هذا الجهاز، يتطلب إذن الوصول إلى الاستخدام.';

  @override
  String get chatMessageWidgetScreenTimeTotal => 'إجمالي وقت الشاشة';

  @override
  String get chatMessageWidgetScreenTimePermissionRequired =>
      'لم يُمنح إذن الوصول إلى بيانات الاستخدام. يرجى تفعيله في إعدادات النظام ثم المحاولة مجددًا.';

  @override
  String get assistantEditLocalToolCalendarQueryTitle => 'الاستعلام عن التقويم';

  @override
  String get assistantEditLocalToolCalendarQuerySubtitle =>
      'قراءة أحداث التقويم على هذا الجهاز، يتطلب إذن التقويم.';

  @override
  String get assistantEditLocalToolCalendarCreateTitle => 'إنشاء حدث';

  @override
  String get assistantEditLocalToolCalendarCreateSubtitle =>
      'إنشاء أحداث تقويم على هذا الجهاز بعد تأكيدك، يتطلب إذن التقويم.';

  @override
  String get worldBookEntryAdvancedTitle => 'الحقن المتقدم';

  @override
  String get worldBookEntryAdvancedSubtitle =>
      'التعبيرات النمطية، وحساسية حالة الأحرف، ونطاق المسح، والموضع، والدور، والأولوية';

  @override
  String get worldBookEntryUseRegexHint =>
      'فعّله فقط إذا كنت تعرف التعبيرات النمطية. الكلمات المفتاحية العادية لا تحتاجه.';

  @override
  String get worldBookEntryCaseSensitiveHint =>
      'نادرًا ما يُحتاج للصينية؛ فعّله عندما يجب أن تطابق الاختصارات اللاتينية بدقة.';

  @override
  String get skillsOurSectionTitle => 'مهارات SoLab';

  @override
  String get skillsBuiltinSectionTitle => 'المهارات المدمجة';

  @override
  String get skillsBuiltinGlobalSectionTitle => 'مهارات عامة (لكل المساعدين)';

  @override
  String skillsBuiltinAssistantSectionTitle(String name) {
    return 'خاصة بـ«$name»';
  }

  @override
  String get skillsBuiltinAssistantFallbackName => 'المساعد الحالي';

  @override
  String get backgroundOverlayPet => 'سمكة سمينة كبيرة';

  @override
  String get backgroundOverlayPetSlime => 'سلايم';

  @override
  String get backgroundOverlaySnapToEdge =>
      'الانجذاب إلى أقرب حافة بعد 3 ثوانٍ من عدم النشاط';

  @override
  String get backgroundOverlayShowInApp => 'الإظهار داخل SoLab';

  @override
  String get backgroundOverlayShowInAppDetail =>
      'إبقاء علامة البقاء نشطًا ظاهرة أثناء وجود SoLab في المقدمة (Android فقط).';

  @override
  String settingsPageFilesCount(int count, String size) {
    return '$count ملفات · $size';
  }

  @override
  String storageSpaceFilesCount(int count) {
    return '$count ملفات';
  }

  @override
  String get storageSpaceSubCacheBlutter => 'فهرس تحليل Blutter';

  @override
  String get storageSpaceSubCacheDexio => 'ذاكرة استخراج DEX المؤقتة';

  @override
  String get storageSpaceSubCacheOutput => 'مخرجات إعادة البناء / فك التشفير';

  @override
  String get storageSpaceSubSolabReports => 'تقارير تحليل APK';

  @override
  String get mcpServerEditSheetStdioOnlyDesktop =>
      'STDIO متاح على سطح المكتب فقط';

  @override
  String get iosBackgroundSettingsPageTitle => 'التوليد في خلفية iOS';

  @override
  String get iosBackgroundGenerationEnableTitle => 'التوليد في الخلفية';

  @override
  String get iosBackgroundGenerationEnableSubtitle =>
      'استخدم وقت خلفية iOS لإبقاء الرد الحالي قيد التشغيل بعد مغادرة التطبيق للواجهة الأمامية.';

  @override
  String get iosBackgroundTaskRefreshTitle => 'استرداد مهام الخلفية';

  @override
  String get iosBackgroundTaskRefreshSubtitle =>
      'اطلب من iOS فرص التحديث والمعالجة عندما تسمح ظروف النظام.';

  @override
  String get iosBackgroundNotificationsTitle => 'إشعارات المهام';

  @override
  String get iosBackgroundNotificationsSubtitle =>
      'إرسال إشعار محلي عند اكتمال رد الخلفية أو انقطاعه.';

  @override
  String get iosBackgroundLimitNoticeTitle => 'قد يوقف iOS العمل مع ذلك';

  @override
  String get iosBackgroundLimitNoticeBody =>
      'تستخدم هذه الخيارات وقت الخلفية المدعوم من Apple وBackgroundTasks والإشعارات والأنشطة المباشرة. وهي تحسّن الاستمرارية لكنها لا تستطيع إجبار iOS على إبقاء SoLab قيد التشغيل للأبد.';

  @override
  String get iosBackgroundUnsupportedLiveActivity =>
      'يتطلب iOS 16.1 أو أحدث وتمكين الأنشطة المباشرة في الإعدادات.';

  @override
  String get iosBackgroundNativeStatusTitle => 'حالة النظام';

  @override
  String get iosBackgroundNativeStatusUnavailable =>
      'غير متاح حتى التشغيل على iOS';

  @override
  String get iosBackgroundLiveActivityAvailable => 'الأنشطة المباشرة متاحة';

  @override
  String get iosBackgroundLiveActivityUnavailable =>
      'الأنشطة المباشرة غير متاحة';

  @override
  String get iosBackgroundNotificationsAuthorized => 'الإشعارات مسموح بها';

  @override
  String get iosBackgroundNotificationsNotAuthorized =>
      'الإشعارات غير مسموح بها';

  @override
  String get iosBackgroundGenerationActiveTitle => 'SoLab قيد التوليد';

  @override
  String get iosBackgroundGenerationActiveDetail => 'المساعد يرد في الخلفية';

  @override
  String get iosBackgroundGenerationStreamingDetail => 'يتم استلام رد المساعد';

  @override
  String iosBackgroundGenerationTokenCount(int count) {
    return '$count من الرموز';
  }

  @override
  String get iosBackgroundGenerationCompleteTitle => 'اكتمل التوليد';

  @override
  String get iosBackgroundGenerationCompleteDetail => 'رد المساعد جاهز';

  @override
  String get iosBackgroundGenerationInterruptedTitle => 'انقطع التوليد';

  @override
  String get iosBackgroundGenerationInterruptedDetail =>
      'توقف رد الخلفية قبل اكتماله';

  @override
  String get iosBackgroundGenerationCancelledDetail => 'توقف التوليد';

  @override
  String get androidBackgroundStatusOn => 'مفعّل';

  @override
  String get androidBackgroundStatusOff => 'معطّل';

  @override
  String get androidBackgroundStatusOther => 'مفعّل مع إشعار';

  @override
  String get androidBackgroundOptionOn => 'مفعّل';

  @override
  String get androidBackgroundOptionOnNotify => 'مفعّل مع الإشعار عند الانتهاء';

  @override
  String get androidBackgroundOptionOff => 'معطّل';

  @override
  String get androidBackgroundNotificationTitle => 'SoLab قيد التشغيل';

  @override
  String get androidBackgroundNotificationText =>
      'إبقاء توليد المحادثة نشطًا في الخلفية';

  @override
  String get mcpServerTitle => 'خادم MCP';

  @override
  String get mcpServerStatusOff => 'مغلق';

  @override
  String get mcpServerStatusRunning => 'قيد التشغيل';

  @override
  String get mcpServerSheetDesc =>
      'اعرض أدوات SoLab المدمجة (SO/DEX/APK/الملفات) كنقطة نهاية MCP على الشبكة المحلية، ليتمكن عملاء الذكاء الاصطناعي على سطح المكتب (Claude Code وCursor وغيرهما) من الاتصال بها واستدعائها مباشرة. يتعارض مع وضع الوكيل: أثناء تفعيله تُعطَّل أدوات الوكيل داخل التطبيق وتخدم جميع الأدوات الذكاء الاصطناعي الخارجي فقط، ويؤدي تعطيله إلى استعادتها. على Android يُبقي الخدمة الأمامية نشطة لتجنب تجميد الخلفية.';

  @override
  String get mcpServerPortLabel => 'المنفذ';

  @override
  String get mcpServerTokenLabel => 'رمز الوصول';

  @override
  String get mcpServerAuthTitle => 'حماية الوصول';

  @override
  String get mcpServerAuthDesc =>
      'عند التفعيل، يجب على العملاء تقديم الرمز عبر ترويسة التفويض (Authorization: Bearer <token>)؛ وعند التعطيل، يمكن لأي عميل على الشبكة المحلية الاتصال مباشرة.';

  @override
  String get mcpServerCopyToken => 'نسخ';

  @override
  String get mcpServerCopied => 'تم النسخ';

  @override
  String get mcpServerRegenerateToken => 'إعادة توليد';

  @override
  String get mcpServerUrlsLabel => 'نقاط الاتصال';

  @override
  String get mcpServerNoNetwork =>
      'لم يتم العثور على عنوان شبكة محلية. اتصل بشبكة Wi-Fi وحاول مجددًا.';

  @override
  String get mcpServerSave => 'حفظ';

  @override
  String get mcpServerEditSheetSseRetryHint =>
      'إذا فشل اتصال SSE، حاول عدة مرات';

  @override
  String get modelDetailSheetProviderOverrideDescription =>
      'تجاوزات المزود: تخصيص المزود لنموذج معيّن. (غير منفَّذة بعد)';

  @override
  String get modelDetailSheetAddProviderOverride => 'إضافة تجاوز مزود';

  @override
  String get modelDetailSheetBuiltinToolsUnsupportedHint =>
      'المزود الحالي لا يدعم هذه الأدوات المدمجة.';

  @override
  String get modelDetailSheetOpenrouterWebFetchTool => 'جلب الويب';

  @override
  String get aboutPageOpenSourceLicenses => 'التراخيص والمصادر';

  @override
  String get memoryOutcomeQuotaCooldown =>
      'استُنفدت حصة نموذج الذاكرة؛ تم إيقاف التنظيم مؤقتًا (فترة تهدئة، ويُستأنف تلقائيًا)';

  @override
  String get settingsPageSubagents => 'الوكلاء الفرعيون';

  @override
  String get subagentsPageSubtitle =>
      'حدد وكلاء فرعيين مستقلين يمكن للمساعد الرئيسي إرسالهم (بحث / مراجعة / تحقق متقاطع)';

  @override
  String get subagentsPageEmpty =>
      'لا توجد وكلاء فرعيون بعد. انقر على + لإنشاء واحد.';

  @override
  String get subagentsAdd => 'وكيل فرعي جديد';

  @override
  String get subagentsEdit => 'تعديل الوكيل الفرعي';

  @override
  String get subagentsName => 'الاسم';

  @override
  String get subagentsSlugHint =>
      'يُحوَّل الاسم إلى معرّف صغير (slug) يُستخدم كقيمة الوكيل في أداة الوكيل الفرعي';

  @override
  String get subagentsDescription =>
      'الوصف (يختار المساعد الرئيسي هذا الوكيل الفرعي بناءً عليه)';

  @override
  String get subagentsSystemPrompt => 'الموجّه الخاص';

  @override
  String get subagentsTools => 'فئات الأدوات المسموحة';

  @override
  String get subagentsToolsRead => 'قراءة';

  @override
  String get subagentsToolsWrite => 'كتابة';

  @override
  String get subagentsToolsShell => 'طرفية';

  @override
  String get subagentsMaxSteps => 'الحد الأقصى للخطوات';

  @override
  String get subagentsTimeout => 'المهلة (بالثواني)';

  @override
  String get subagentsRequiresApproval => 'اسألني قبل الإرسال';

  @override
  String get subagentsDelete => 'حذف';

  @override
  String get subagentsSaved => 'تم الحفظ';

  @override
  String get subagentsSlugLabel => 'المعرف';

  @override
  String get subagentsTaskLabel => 'مهمة';

  @override
  String get subagentsDispatchLabel => 'إرسال';

  @override
  String get subagentsUsageTitle => 'كيفية الاستخدام';

  @override
  String get subagentsUsageBody =>
      'يرسل المساعد الرئيسي وكيلًا فرعيًا بناءً على وصفه كلما احتاج إلى بحث أو مراجعة مستقلة. يمكنك أيضًا تسمية واحد بنفسك — اكتب / واختره، أو اكتب الأمر أدناه.';

  @override
  String get subagentsUsageNote =>
      'الوكيل الفرعي مثيل مستقل: يشغّل حلقة أدواته الخاصة ويسلم السجل والاستنتاجات إلى المحادثة الرئيسية.';

  @override
  String get subagentsSectionBuiltIn => 'مدمج';

  @override
  String get subagentsBuiltInTag => 'مدمج';

  @override
  String get subagentsBuiltInNote =>
      'الوكلاء الفرعيون المدمجون للقراءة فقط: لا يمكن تغيير الوصف والميزانية؛ وقد يختار النموذج الرئيسي فئات الأدوات عند الإرسال.';

  @override
  String get subagentsSectionTemplates => 'جديد من قالب';

  @override
  String get subagentsTemplatesHint =>
      'القالب مجرد نقطة بداية — عدّله قبل الحفظ.';

  @override
  String get subagentsSectionCustom => 'وكلاء فرعيون مخصصون';

  @override
  String get subagentsCustomEmpty =>
      'لا توجد وكلاء فرعيون مخصصون بعد: انقر على + في الأعلى. للبدء من دور جاهز، استخدم إعدادات الأدوار المسبقة داخل المحرر.';

  @override
  String get subagentsSectionBasic => 'الأساسيات';

  @override
  String subagentsToolsGranted(int count) {
    return 'يمنح $count أدوات';
  }

  @override
  String get subagentsToolsFootnote =>
      'تحدد الفئات ما يمكن للوكيل الفرعي لمسه: القراءة فقط لا تغيّر شيئًا، والكتابة مطلوبة لتعديل المنتجات.';

  @override
  String get subagentsCategoryReadDesc =>
      'قراءة الملفات والبحث والتحليل (أدوات للقراءة فقط، إضافة إلى قراءة قائمة المهام)';

  @override
  String get subagentsCategoryWriteDesc =>
      'تغيير المنتجات والتصحيحات والتوقيع (أدوات معدِّلة، إضافة إلى كتابة قائمة المهام)';

  @override
  String get subagentsCategoryShellDesc =>
      'Shell في بيئة الحماية (يشغّله المساعد الرئيسي عبر أدوات مساحة العمل)';

  @override
  String get subagentsShellNoGrant => 'لا حاجة لمنح';

  @override
  String get subagentsSectionBudget => 'الميزانية والموافقة';

  @override
  String get subagentsApprovalSubtitle =>
      'عند التفعيل، يسألك المساعد الرئيسي قبل كل إرسال.';

  @override
  String get subagentsBudgetFootnote =>
      'يعمل بلا حد للخطوات أو الوقت حتى يُنجز المهمة أو توقفه بزر الإيقاف؛ وتُحفظ الأعمال المنجزة وتُسلَّم إلى المحادثة الرئيسية.';

  @override
  String get subagentsSectionPrompt => 'الموجّه المخصص';

  @override
  String get subagentsPromptHint =>
      'اكتب فقط مهام هذا الوكيل الفرعي وانضباطه؛ واتركه فارغًا لاستخدام الانضباط العام. الإنجليزية أكثر استقرارًا للنماذج.';

  @override
  String get subagentsValidationName => 'الاسم مطلوب';

  @override
  String get subagentsValidationSteps => 'يجب أن تكون الخطوات بين 1 و500';

  @override
  String get subagentsValidationTimeout =>
      'يجب أن تكون المهلة بين 10 و3600 ثانية';

  @override
  String get subagentsSlugTaken => 'هذا المعرف مستخدم بالفعل من وكيل فرعي آخر';

  @override
  String get subagentsDeleteConfirmTitle => 'حذف الوكيل الفرعي';

  @override
  String get subagentsDeleteConfirmBody =>
      'لن يتمكن المساعد الرئيسي من إرساله بعد ذلك. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get subagentsUsageRules =>
      'قاعدتان صارمتان: (1) لا يمكن للوكيل الفرعي استخدام إلا الأدوات التي يملكها المساعد الحالي أيضًا (وكلاء نطاق التطوير لا يمكنهم لمس أدوات APK أبدًا، والعكس صحيح)؛ (2) الوكيل الفرعي للقراءة فقط لا يغيّر شيئًا — تُرفض إجراءات الكتابة فورًا.';

  @override
  String get subagentsCapabilityTitle => 'القدرة الفعلية';

  @override
  String get subagentsCapabilityShellNote =>
      'يشغّله المساعد الرئيسي عبر أدوات مساحة العمل (غير ممنوحة للوكلاء الفرعيين)';

  @override
  String get subagentsCapabilityFootnote =>
      'هذه أعداد الأدوات التي يمنحها المساعد الحالي فعليًا للوكيل الفرعي (تقاطع الفئات مع أدوات المساعد نفسه)؛ وبتغيير المساعد تتغير الأرقام.';

  @override
  String get subagentsDomainAny => 'عام';

  @override
  String get subagentsDomainDev => 'تطوير';

  @override
  String get subagentsDomainApk => 'APK';

  @override
  String get subagentsDomainLabel => 'يناسب';

  @override
  String get subagentsDevRosterNote =>
      'أدوار التطوير: بحث للقراءة فقط / منفذ للقراءة والكتابة / مراجعة للقراءة فقط. أرسلها أثناء استخدام مساعد التطوير.';

  @override
  String get subagentsApkRosterNote =>
      'أدوار APK: تحليل للقراءة فقط / مصحح للقراءة والكتابة / تحقق للقراءة فقط. أرسلها أثناء استخدام SoLab؛ ويرفضها مساعد التطوير (لا توجد أدوات APK).';

  @override
  String get subagentsSectionTeams => 'فرق الخبراء';

  @override
  String get subagentsTeamsHint =>
      'يضم الفريق 4 أعضاء كحد أقصى ويشغّل عضوين بالتوازي كحد أقصى؛ وتربطهم سلاسل blockedBy وتُسلسل نطاقات الكتابة المتداخلة تلقائيًا. احكم على التشغيل من حالة كل عضو والتحذيرات.';

  @override
  String get subagentsSwitchSection => 'قدرات الذكاء الاصطناعي';

  @override
  String get subagentsSwitchSubagentTitle =>
      'السماح لهذا المساعد بإرسال وكلاء فرعيين';

  @override
  String get subagentsSwitchSubagentSubtitle =>
      'يؤدي التعطيل إلى إزالة أداة الوكيل الفرعي من هذا المساعد: لن يراها النموذج بعد ذلك وسيُرفض أي استدعاء لها. وتبقى واجهة MCP دون تغيير.';

  @override
  String get subagentsSwitchTeamsTitle => 'السماح بفرق الخبراء (team)';

  @override
  String get subagentsSwitchTeamsSubtitle =>
      'يؤدي التعطيل إلى الإبقاء على المهام الفردية فقط: تختفي team / members من الأداة وتُرفض عند الإرسال.';

  @override
  String get subagentsSwitchTodoTitle => 'السماح بقائمة المهام';

  @override
  String get subagentsSwitchTodoSubtitle =>
      'يؤدي التعطيل إلى إزالة todo_write / todo_read من هذا المساعد: لن يراها النموذج بعد ذلك وسيُرفض أي استدعاء لها. وعند التفعيل، تكون القائمة هي الذاكرة الخارجية للمهام الطويلة.';

  @override
  String get subagentsSwitchSkillsTitle => 'السماح بتحميل المهارات';

  @override
  String get subagentsSwitchSkillsSubtitle =>
      'يؤدي التعطيل إلى إزالة get_solab_skill / get_installed_skills: لن يتمكن النموذج بعد ذلك من تحميل حزمة مهارة وسيُرفض أي استدعاء لها.';

  @override
  String get subagentsSwitchVerifyTitle => 'السماح بالمراجعة المستقلة';

  @override
  String get subagentsSwitchVerifySubtitle =>
      'يؤدي التفعيل إلى إخبار النموذج بإرسال مراجع للقراءة فقط بعد إجراء تغيير. ويحتاج أيضًا إلى مفتاح الوكيل الفرعي، وليس له أداة خاصة به.';

  @override
  String get subagentsSwitchFootnote =>
      'تُحفظ المفاتيح الخمسة كلها لكل مساعد وتسري من الطلب التالي؛ ومفتاح الوكيل الفرعي هو نفسه الموجود في صف الوكيل الفرعي في قائمة الأدوات المحلية للمساعد.';

  @override
  String get subagentsGrantedNow => 'ممنوحة من المساعد الحالي';

  @override
  String get subagentsNoToolsNow => 'لا شيء إطلاقًا (سيُرفض الإرسال مسبقًا)';

  @override
  String get subagentsPromptPresets =>
      'إعدادات الأدوار المسبقة (انقر لملء الموجّه والفئات، قابلة للتعديل)';

  @override
  String get chatToolsTodoTitle => 'قائمة مهام الجلسة';

  @override
  String chatToolsTodoProgress(int done, int total) {
    return 'تم $done/$total';
  }

  @override
  String get todoStatusPending => 'معلقة';

  @override
  String get todoStatusInProgress => 'قيد التنفيذ';

  @override
  String get todoStatusDone => 'تم';

  @override
  String get workspaceSetupRequiredTitle => 'يلزم دليل عمل';

  @override
  String workspaceSetupRequiredBody(String files) {
    return '$files\n\nملفات APK والملفات الثنائية والأرشيفات هي أهداف للتحليل: يجب وضعها في دليل العمل حتى يتمكن الذكاء الاصطناعي من فكّها وفكّ تجميعها وتحليلها بالأدوات. لم يُضبط دليل عمل بعد — اختر مجلدًا على هذا الجهاز (مثل /storage/emulated/0/Ai). ستُنسخ الملفات إلى هناك تلقائيًا.';
  }

  @override
  String get workspaceSetupGoAction => 'الإعداد';

  @override
  String workspaceEnvInstallMissingCount(int count) {
    return 'تثبيت $count من التبعيات المفقودة';
  }

  @override
  String get workspaceEnvInstallMissingNone => 'جميع التبعيات مثبتة';

  @override
  String get workspaceEnvInstallMissingNotReady =>
      'البيئة غير جاهزة — ثبّت بيئة Linux وابدأ تشغيلها أولًا';

  @override
  String get workspaceEnvMountHintReady =>
      'البيئة الافتراضية جاهزة: مساحة العمل هذه مركّبة كصندوق رمل (/workspace).';

  @override
  String get workspaceEnvMountHintUnavailable =>
      'البيئة الافتراضية غير متاحة (غير مثبتة / غير جاهزة). ثبّتها من صفحة البيئة — وستصبح قابلة للاستخدام تلقائيًا.';

  @override
  String get workspaceRowSandboxReady => 'تركيب صندوق الرمل · البيئة جاهزة';

  @override
  String get workspaceRowSandboxUnavailable =>
      'تركيب صندوق الرمل · البيئة غير متاحة';

  @override
  String get workspaceRowSandboxUnknown => 'تركيب صندوق الرمل';

  @override
  String get workspaceRowDirectDefault => 'دليل محلي · وصول مباشر إلى الملفات';

  @override
  String get workspaceEnvInstallMissingBusy => 'جارٍ التثبيت…';

  @override
  String get assistantOperatorConventionsTitle => 'اتفاقيات المشغّل';

  @override
  String get assistantOperatorConventionsHint =>
      'نفّذ الطلبات ضمن النطاق مباشرة؛ بلا تعليقات حول التفويض، وبلا تأكيدات متكررة سبق أن ضبطتها طبقة الأدوات. العمل خارج النطاق يُذكر في سطر واحد: السبب الدقيق مع أقرب بديل قابل للتنفيذ (للمساعد المدمج في الهندسة العكسية فقط).';

  @override
  String get sessionModePlanBanner => 'وضع الخطة · بحث فقط مع خطة خطوة بخطوة';

  @override
  String get sessionModeGoalBanner => 'وضع الهدف';

  @override
  String sessionModeGoalBannerWithGoal(String goal) {
    return 'وضع الهدف · $goal';
  }

  @override
  String get sessionModeExitTooltip => 'الخروج من الوضع (عودة للعادي)';

  @override
  String get apkBoundaryLabel => 'الحد';

  @override
  String get apkBoundaryRead => 'قراءة';

  @override
  String get apkBoundaryModify => 'تعديل';

  @override
  String get apkBoundaryAuto => 'تلقائي';

  @override
  String get workspaceCardNoDirectory =>
      'لم يتم تعيين مجلد عمل · اضغط هنا لاختيار واحد';

  @override
  String get workspaceNeedsAllFilesAccess =>
      'يلزم إذن «الوصول إلى كل الملفات» لاختيار مجلد';

  @override
  String get contextCompacting => 'جارٍ ضغط السياق…';

  @override
  String get contextCompacted => 'تم ضغط السياق';

  @override
  String get contextNoCompressibleMessages =>
      'لا توجد رسائل قديمة قابلة للضغط بعد';

  @override
  String contextCompactFailed(String error) {
    return 'لم يكتمل ضغط السياق: $error';
  }

  @override
  String get apkSignatureBypassTitle => 'إزالة التوقيع الافتراضية';

  @override
  String get apkSignatureBypassOff => 'متوقف';

  @override
  String get apkSignatureBypassNormal => 'إزالة عادية';

  @override
  String get apkSignatureBypassOriginalApk => 'إزالة بالحزمة الأصلية';

  @override
  String get apkSignatureBypassDpatch => 'إزالة DPatch';

  @override
  String get fieldRefsIndexModeTitle => 'وضع فهرس FieldRefs';

  @override
  String get fieldRefsModeAuto => 'تكيّفي (موصى به)';

  @override
  String get fieldRefsModeAutoDesc =>
      'تكيّفي (موصى به): يبدأ المسح عند التشغيل البارد، ويبني فهرساً تلقائياً عند تكرار الاستعلامات';

  @override
  String get fieldRefsModeAlwaysIndex => 'بناء الفهرس دائماً';

  @override
  String get fieldRefsModeAlwaysScan => 'مسح دائماً';

  @override
  String get fieldRefsModeAlwaysScanDesc => 'مسح دائماً (بدون فهرس)';

  @override
  String get semanticIndexSkipNoisyLabel =>
      'الفهرس الدلالي يتخطّى الفروع المزعجة';

  @override
  String get semanticIndexSkipOn => 'مفعّل (يسري بعد إعادة البناء)';

  @override
  String get semanticIndexSkipOff => 'متوقف (افتراضي)';

  @override
  String get apkSettingsTitle => 'إعدادات APK';

  @override
  String get apkCustomFeaturesLabel => 'خصائص مخصصة';

  @override
  String get apkCustomFeaturesDetail =>
      'مكتبة قواعد خصائص الإعلانات: تصفح حسب الفئة / مزامنة الاشتراكات / مفاتيح الموردين';

  @override
  String get apkMemoryLabel => 'الذاكرة (خبرات / ملاحظات)';

  @override
  String get apkMemoryDetail =>
      'خبرات APK وملاحظات التعديل مدمجة في نظام الذاكرة وتُدار معاً';

  @override
  String get apkDistillLabel => 'تنظيم ودمج الخبرات';

  @override
  String get apkDistillBusy => 'جارٍ إنشاء مسودة دمج…';

  @override
  String get apkDistillDetail =>
      'دمج الخبرات المتناثرة لنفس التطبيق في خبرة واحدة';

  @override
  String apkAnalysisDone(String stage) {
    return 'اكتمل التحليل · $stage';
  }

  @override
  String apkAnalysisProgress(int percent, String stage) {
    return 'جارٍ التحليل $percent% · $stage';
  }

  @override
  String get aboutAuthorLabel => 'مؤلف البرنامج';

  @override
  String get aboutFeatureAiInfraDesc =>
      'كتب العالم، وذاكرة المساعد، وحقن التعليمات، ومساعد SoLab المدمج';

  @override
  String get aboutFeatureAiInfraTitle => 'البنية التحتية للذكاء الاصطناعي';

  @override
  String get aboutFeatureApkWorkbenchDesc =>
      'فك حزم ملفات APK المصرَّح بها وتحليلها وتعديلها وإعادة توقيعها، وتُنشأ المخرجات بشكل منفصل في دليل العمل.';

  @override
  String get aboutFeatureApkWorkbenchTitle => 'منصة عمل APK';

  @override
  String get aboutFeatureChatDesc => 'مبني على إطار Kelivo مفتوح المصدر';

  @override
  String get aboutFeatureChatTitle =>
      'محادثة الذكاء الاصطناعي والوصول متعدد النماذج';

  @override
  String get aboutFeatureDexDesc =>
      'تحديد methods/fields، وقراءة smali وكتابتها، والمراجع المتقاطعة، والبحث العكسي عن الفئات المبهمة';

  @override
  String get aboutFeatureDexTitle => 'محرك تحليل DEX وتصحيحه';

  @override
  String get aboutFeatureFlutterAotDesc =>
      'مُشغِّل معزول مدمج مع مطابقة تلقائية للإصدار؛ يبني فهارس مجمّع الكائنات والسلاسل والدوال، ويعود إلى التفكيك الأصلي عند غياب جسم الدالة، ويمكنه إعادة الكتابة إلى libapp.so بعد التحقق.';

  @override
  String get aboutFeatureFlutterAotTitle => 'أداة تحليل Flutter AOT';

  @override
  String get aboutFeatureMcpServerDesc =>
      'خدمة MCP عبر HTTP على الشبكة المحلية (اختيارية)؛ وتتوقف أدوات الوكيل المحلية أثناء تشغيلها.';

  @override
  String get aboutFeatureMcpServerTitle => 'خادم MCP داخل العملية';

  @override
  String get aboutFeatureReportDesc =>
      'فحوصات اتساق reportSourceApk / boundApk وحداثة reportFreshness';

  @override
  String get aboutFeatureReportTitle => 'نظام تقارير التحليل';

  @override
  String get aboutFeatureRuleLibraryDesc =>
      'سمات حزم SDK الإعلانية، ومفاتيح سريعة للمورّدين، ومزامنة اشتراك اختيارية';

  @override
  String get aboutFeatureRuleLibraryTitle => 'مكتبة قواعد السمات';

  @override
  String get aboutFeatureSoDesc =>
      'تحليل ELF، وتحديد الدوال وتدفق التحكم والتشفير، والتفكيك، والتنفيذ المحاكى';

  @override
  String get aboutFeatureSoTitle => 'محرك تحليل SO';

  @override
  String get aboutSolabAuthorizedOnly =>
      'لا تعالج إلا ملفات APK التي تملكها أو حصلت على إذن صريح بشأنها. الرخص والمكوّنات الفعلية والمصادر التاريخية مذكورة في مجموعات أدناه.';

  @override
  String get aboutSolabIntro =>
      'استكمالًا لمشروع Kelivo؛ يُنشر كود المشروع بموجب AGPL-3.0.';

  @override
  String get aboutSolabTitle => 'حول SoLab';

  @override
  String get androidBackgroundAgentMode => 'وضع Agent';

  @override
  String androidBackgroundCallFailed(String error) {
    return 'فشل استدعاء خدمة البقاء نشطًا: $error';
  }

  @override
  String get androidBackgroundDefaultText => 'مهمة خلفية قيد التشغيل';

  @override
  String androidBackgroundInitFailed(String error) {
    return 'فشل التهيئة: $error';
  }

  @override
  String get androidBackgroundMcpMode => 'وضع MCP';

  @override
  String get androidBackgroundPortLabel => 'المنفذ';

  @override
  String get androidBackgroundStartFailed =>
      'تعذّر تشغيل خدمة الواجهة الأمامية (إذا كان التطبيق في الخلفية، فإن Android 12+ يقيّد التشغيل من الخلفية - يُرجى العودة إلى الواجهة وإعادة المحاولة)';

  @override
  String get apkBudgetAdd40 => 'أضف 40';

  @override
  String get apkBudgetAdd80 => 'أضف 80';

  @override
  String get apkBudgetQuestion =>
      'نفدت ميزانية تحليل APK. هل تأذن بميزانية إضافية لمواصلة التحديد؟';

  @override
  String get apkBudgetStopReport => 'أوقف وقدّم تقريرًا';

  @override
  String get apkCancel => 'إلغاء';

  @override
  String apkDistillDone(int count) {
    return 'تم تنظيم $count من التطبيقات؛ ويحتفظ كل تطبيق الآن بتجربة واحدة كاملة';
  }

  @override
  String apkDistillDoneWithFailures(int count, int failedCount, String titles) {
    return 'تم تنظيم $count؛ وفشل $failedCount (البنود الأصلية دون تغيير): $titles';
  }

  @override
  String get apkDistillFailedEmpty => 'فشل التقطير: لم يتم إنتاج أي مسودة دمج.';

  @override
  String apkDistillMergeButton(int checked, int total) {
    return 'دمج $checked/$total مجموعة';
  }

  @override
  String get apkDistillNoEntries => 'لا توجد تجارب APK لتنظيمها بعد.';

  @override
  String get apkDistillNoTitle => '(بدون عنوان)';

  @override
  String get apkDistillNothingToDo =>
      'لا حاجة للتنظيم: كل تطبيق لديه تجربة واحدة فقط بالفعل.';

  @override
  String apkDistillNothingToDoReasons(String reasons) {
    return 'لا حاجة للتنظيم: $reasons.';
  }

  @override
  String get apkDistillPreviewDeterministic =>
      'لم يتم تكوين نموذج ذاكرة؛ يتم استخدام الدمج الكامل الحتمي';

  @override
  String apkDistillPreviewGroup(int count, String solution) {
    return '$count بنود → $solution';
  }

  @override
  String get apkDistillPreviewLlm =>
      'تم الدمج بواسطة نموذج الذاكرة؛ وبعد التأكيد، تُحفظ ذاكرة واحدة كاملة فقط';

  @override
  String apkDistillPreviewTitle(int count) {
    return 'معاينة التقطير ($count مجموعة)';
  }

  @override
  String apkDistillReasonDegenerate(int count) {
    return 'لدى $count من البنود بصمات متدهورة (لا شركة / لا حزمة / لا بصمة)';
  }

  @override
  String apkDistillReasonNoAppId(int count) {
    return 'يفتقد $count من البنود اسم الحزمة (لا يمكن تحديد ما إذا كانت لنفس التطبيق، لذا لا تُدمج تحفظًا)';
  }

  @override
  String apkDistillReasonSingle(int count) {
    return 'لدى $count من التطبيقات تجربة واحدة فقط لكل منها';
  }

  @override
  String apkDistillSkippedNote(int count) {
    return '؛ تم تخطي $count مجموعة أخرى تعذّر دمجها';
  }

  @override
  String apkDistillTitlesMore(int count, String titles) {
    return '$titles وغيرها (المجموع $count)';
  }

  @override
  String get apkDistillFailedTitlesDialogTitle => 'العناوين التي فشلت';

  @override
  String get apkDistillViewFailedTitles => 'عرض العناوين الفاشلة';

  @override
  String get apkFieldRefsSwitchFailed => 'فشل تبديل وضع FieldRefs';

  @override
  String get apkInstallVerifyBroken => 'لا يعمل';

  @override
  String get apkInstallVerifyQuestion =>
      'ثبّت النسخة النهائية وجرّبها، هل نجح التعديل؟';

  @override
  String get apkInstallVerifyWorks => 'يعمل';

  @override
  String get apkRuleAddAction => 'إضافة';

  @override
  String apkRuleAddFailed(String error) {
    return 'فشلت الإضافة: $error';
  }

  @override
  String apkRuleAddSubscriptionFailed(String error) {
    return 'فشلت الإضافة: $error';
  }

  @override
  String get apkRuleAddSubscriptionTitle => 'إضافة مصدر اشتراك';

  @override
  String get apkRuleAddSubtitle =>
      'تتم مزامنة القواعد تلقائيًا مع مكتبة القواعد الأصلية بعد إضافتها';

  @override
  String get apkRuleAddTitle => 'إضافة قاعدة';

  @override
  String get apkRuleAdded => 'تمت إضافة القاعدة ومزامنتها مع مكتبة القواعد';

  @override
  String get apkRuleCategoryAdActivities => 'أنشطة الإعلانات';

  @override
  String get apkRuleCategoryAdAssetFiles => 'ملفات موارد الإعلانات';

  @override
  String get apkRuleCategoryAdAssetPaths => 'مسارات الأصول (ad_asset_paths)';

  @override
  String get apkRuleCategoryAdKeyStrings =>
      'السلاسل النصية المفتاحية للإعلانات';

  @override
  String get apkRuleCategoryAdPermissions => 'أذونات الإعلانات';

  @override
  String get apkRuleCategoryAdReceivers => 'مستقبِلات الإعلانات';

  @override
  String get apkRuleCategoryAdServices => 'خدمات الإعلانات';

  @override
  String get apkRuleCategoryAdViewNames => 'أسماء عروض الإعلانات';

  @override
  String get apkRuleCategoryAssetKeywords =>
      'الكلمات المفتاحية لأسماء ملفات الأصول';

  @override
  String get apkRuleCategoryClassKeywords => 'الكلمات المفتاحية للفئات';

  @override
  String get apkRuleCategoryDetectionDebug =>
      'الكلمات المفتاحية لمكافحة التصحيح';

  @override
  String get apkRuleCategoryDetectionEmulator =>
      'الكلمات المفتاحية لكشف المحاكي';

  @override
  String get apkRuleCategoryDetectionRoot => 'الكلمات المفتاحية لكشف الروت';

  @override
  String get apkRuleCategoryDetectionVpn => 'الكلمات المفتاحية لكشف VPN';

  @override
  String get apkRuleCategoryFlutterStringPatterns =>
      'سلاسل إعلانات Flutter AOT';

  @override
  String get apkRuleCategoryForceFalseMethods => 'طرق الإعلانات (force false)';

  @override
  String get apkRuleCategoryForceTrueMethods => 'طرق العضوية (force true)';

  @override
  String get apkRuleCategoryLabel => 'الفئة';

  @override
  String get apkRuleCategoryLibFileKeywords => 'أسماء مكتبات SO الإعلانية';

  @override
  String get apkRuleCategoryMethodNeutralizeKeywords => 'كلمات تحييد الطرق';

  @override
  String get apkRuleCategoryMethodPatterns => 'أنماط الطرق';

  @override
  String get apkRuleCategoryResLayoutKeywords =>
      'الكلمات المفتاحية لأسماء ملفات التخطيط';

  @override
  String get apkRuleCategoryRootFileKeywords =>
      'الكلمات المفتاحية لملفات الدليل الجذر';

  @override
  String get apkRuleCategorySdkPackages => 'حزم SDK';

  @override
  String get apkRuleCategoryShellSignatures =>
      'بصمات أداة التغليف (libxxx.so = اسم أداة التغليف)';

  @override
  String get apkRuleCategoryTimeMethods => 'طرق اختطاف الوقت';

  @override
  String get apkRuleCategoryUrlPatterns => 'أنماط الروابط';

  @override
  String get apkRuleDbNotReady => 'قاعدة البيانات غير جاهزة';

  @override
  String get apkRuleDeleteAction => 'حذف';

  @override
  String apkRuleDeleteConfirm(String name) {
    return 'هل أنت متأكد من حذف القاعدة «$name»؟ ستتم المزامنة مع مكتبة القواعد الأصلية بعد الحذف.';
  }

  @override
  String apkRuleDeleteFailed(String error) {
    return 'فشل الحذف: $error';
  }

  @override
  String apkRuleDeleteSubscriptionConfirm(String name) {
    return 'هل أنت متأكد من حذف الاشتراك «$name»؟\nستبقى القواعد التي تمت مزامنتها في المكتبة ولن تُحذف معه.';
  }

  @override
  String get apkRuleDeleteSubscriptionTitle => 'حذف الاشتراك';

  @override
  String get apkRuleDeleteTitle => 'حذف القاعدة';

  @override
  String apkRuleDeleted(String name) {
    return 'تم حذف القاعدة «$name»';
  }

  @override
  String get apkRuleDeselectAll => 'إلغاء تحديد الكل';

  @override
  String get apkRuleEmptyCategory => 'لا توجد قواعد في هذه الفئة بعد';

  @override
  String get apkRuleImportAction => 'استيراد';

  @override
  String apkRuleImportDone(int added) {
    return 'اكتمل الاستيراد: تمت إضافة $added عنصرًا جديدًا، وتم تخطي العناصر الموجودة تلقائيًا';
  }

  @override
  String apkRuleImportFailed(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String get apkRuleImportJsonHint =>
      'الصق المحتوى بصيغة ad_patterns_default.json: sdk_packages و class_keywords و ...';

  @override
  String get apkRuleImportJsonTitle => 'استيراد قواعد JSON';

  @override
  String get apkRuleImportTooltip => 'استيراد JSON';

  @override
  String apkRuleLastSync(int count, String time) {
    return 'آخر مزامنة $time · $count في المكتبة';
  }

  @override
  String get apkRuleNameLabel => 'الاسم (اتركه فارغًا لاستخدام محتوى المطابقة)';

  @override
  String apkRuleNetworkFailed(String text) {
    return 'فشل طلب الشبكة: $text';
  }

  @override
  String get apkRuleNeverSynced => 'لم تتم المزامنة بعد';

  @override
  String apkRuleNoMatch(String query) {
    return 'لا توجد قواعد تطابق «$query»';
  }

  @override
  String get apkRuleNoSubscriptions => 'لا توجد مصادر اشتراك بعد';

  @override
  String get apkRuleNoSubscriptionsHint =>
      'اشترك في مكتبة ميزات إعلانية عبر الإنترنت، وبعد المزامنة تُدمج في المكتبة تلقائيًا\nانقر على «+» أسفل اليمين لإضافة مكتبة ميزات عبر الإنترنت';

  @override
  String get apkRulePageTitle => 'الميزات المخصصة';

  @override
  String get apkRulePatternEmpty => 'لا يمكن أن يكون محتوى المطابقة فارغًا';

  @override
  String get apkRulePatternLabel => 'محتوى المطابقة (مثال: com.example.ad.Sdk)';

  @override
  String get apkRulePatternRequired => 'يرجى إدخال محتوى المطابقة';

  @override
  String get apkRuleRequestTimeout =>
      'انتهت مهلة الطلب، يرجى إعادة المحاولة لاحقًا';

  @override
  String get apkRuleRiskHigh => 'عالية الخطورة';

  @override
  String get apkRuleRiskLabel => 'مستوى الخطورة';

  @override
  String get apkRuleRiskLow => 'منخفضة الخطورة';

  @override
  String get apkRuleRiskMedium => 'متوسطة الخطورة';

  @override
  String get apkRuleSaveAction => 'حفظ';

  @override
  String apkRuleSearchHint(String category) {
    return 'ابحث في قواعد $category';
  }

  @override
  String get apkRuleSelectAll => 'تحديد الكل';

  @override
  String get apkRuleSourceCustom => 'مخصصة';

  @override
  String get apkRuleSourceImport => 'مستوردة';

  @override
  String get apkRuleSourceSeed => 'مدمجة';

  @override
  String get apkRuleSourceSubscription => 'اشتراك';

  @override
  String get apkRuleStatCategories => 'الفئات المشمولة';

  @override
  String get apkRuleStatEnabled => 'المفعّلة';

  @override
  String get apkRuleStatTotal => 'إجمالي القواعد';

  @override
  String get apkRuleSubscriptionBadFormat =>
      'تنسيق مصدر الاشتراك غير صحيح (يلزم بنية ad_patterns.json)';

  @override
  String get apkRuleSubscriptionEmpty =>
      'مصدر الاشتراك فارغ أو لا يحتوي على قواعد يمكن التعرف عليها';

  @override
  String get apkRuleSubscriptionManage => 'إدارة اشتراكات القواعد';

  @override
  String get apkRuleSubscriptionManageDetail =>
      'إضافة / مزامنة مكتبات الميزات عبر الإنترنت، مع إدارة مستقلة لمصادر اشتراك متعددة';

  @override
  String get apkRuleSubscriptionNameLabel =>
      'الاسم (اتركه فارغًا لاستخدام الرابط)';

  @override
  String get apkRuleSubscriptionUrlInvalid =>
      'رابط الاشتراك غير صالح (يلزم رابط http/https)';

  @override
  String get apkRuleSubscriptionUrlLabel =>
      'رابط الاشتراك (بصيغة ad_patterns.json)';

  @override
  String get apkRuleSubscriptionsTitle => 'اشتراكات القواعد';

  @override
  String apkRuleSyncAdded(int added) {
    return 'تمت مزامنة الاشتراك: تمت إضافة $added قاعدة جديدة';
  }

  @override
  String apkRuleSyncFailed(String error) {
    return 'فشلت المزامنة: $error';
  }

  @override
  String get apkRuleSyncNote =>
      'تتم مزامنة تعديلات القواعد تلقائيًا مع مكتبة القواعد الأصلية؛ بدّل بين التبويبات أعلاه لعرض القواعد حسب الفئة';

  @override
  String get apkRuleSyncTooltip => 'مزامنة';

  @override
  String get apkRuleSyncUpToDate =>
      'تمت مزامنة الاشتراك: مكتبة القواعد محدّثة بالفعل';

  @override
  String get apkRuleTabOverview => 'نظرة عامة';

  @override
  String get apkRuleTapHint =>
      'انقر للتبديل بين التفعيل والإيقاف · واضغط مطولًا للحذف';

  @override
  String get apkRuleVendorBaidu => 'اتحاد بايدو';

  @override
  String get apkRuleVendorBeizi => 'بيزي';

  @override
  String get apkRuleVendorJdAd => 'إعلانات JD';

  @override
  String get apkRuleVendorKuaishou => 'كوايشو';

  @override
  String get apkRuleVendorMoqi => 'موتشي';

  @override
  String get apkRuleVendorPangle => 'بانغل';

  @override
  String get apkRuleVendorSectionHint =>
      'انقر لتفعيل جميع قواعد SDK الخاصة بتلك الشركة دفعة واحدة؛ وانقر مرة أخرى لتعطيلها كلها';

  @override
  String get apkRuleVendorSectionTitle => 'تبديل سريع حسب الشركة';

  @override
  String get apkRuleVendorTencentGdt => 'تينسنت يوليانغ هوي (GDT)';

  @override
  String get apkRuleVendorXiaomi => 'شاومي';

  @override
  String get apkSemanticIndexSwitchFailed =>
      'فشل تبديل سياسة الأشجار الفرعية للفهرس الدلالي';

  @override
  String get apkSkipNoisyBody =>
      'لن يقوم الفهرس الدلالي بعد الآن بفهرسة ملفات النصوص المحلية وقوائم الكلمات المميزة ورسائل intl والشيفرة المولّدة وما شابهها، لذا سيقل حجم الفهرس ووقت بنائه.\n\nالثمن: لن تظهر هذه الملفات في البحث الدلالي؛ وعند الحاجة، امسح النص الأصلي باستخدام search scope=asm fullScan=true. بعد التبديل، سيُعاد بناء الفهرس مرة واحدة بالنطاق الجديد.';

  @override
  String get apkSkipNoisyEnable => 'تفعيل';

  @override
  String get apkSkipNoisyTitle =>
      'تخطي الأشجار الفرعية للبيانات / الشيفرة المولّدة؟';

  @override
  String get assistantEditLocalToolAgentRuntimeGuideSubtitle =>
      'تأكيد الحقن والذاكرة وكتب العالم والأدوات المفعّلة في هذه الجلسة';

  @override
  String get assistantEditLocalToolAgentRuntimeGuideTitle =>
      'قائمة قدرات التشغيل';

  @override
  String get assistantEditLocalToolApkAnalyzeWorkspaceSubtitle =>
      'تحليل تلقائي وحفظ التقرير الحالي';

  @override
  String get assistantEditLocalToolApkAnalyzeWorkspaceTitle =>
      'تحليل APK في مساحة العمل';

  @override
  String get assistantEditLocalToolApkArchiveSubtitle =>
      'تصفح الصفحات ومعاينة العناصر وقراءة شهادات التوقيع';

  @override
  String get assistantEditLocalToolApkArchiveTitle => 'متصفح ملفات APK';

  @override
  String get assistantEditLocalToolApkCleanupBuildsSubtitle =>
      'مسح ذاكرة التخزين المؤقت والمنتجات الوسيطة اليتيمة (يتطلب معاينة وتأكيدًا)';

  @override
  String get assistantEditLocalToolApkCleanupBuildsTitle => 'تنظيف المنتجات';

  @override
  String get assistantEditLocalToolApkExportReportSubtitle =>
      'حفظ تقرير التحليل الحالي في دليل العمل';

  @override
  String get assistantEditLocalToolApkExportReportTitle => 'تصدير تقرير APK';

  @override
  String get assistantEditLocalToolApkKnowledgeSubtitle =>
      'قراءة عناصر المعرفة المفعّلة حسب موضوع التوجيه';

  @override
  String get assistantEditLocalToolApkKnowledgeTitle => 'معرفة APK';

  @override
  String get assistantEditLocalToolApkListBuildsSubtitle =>
      'عرض الحزم الوسيطة المُنشأة';

  @override
  String get assistantEditLocalToolApkListBuildsTitle => 'قائمة المنتجات';

  @override
  String get assistantEditLocalToolApkListWorkspaceSubtitle =>
      'عرض ملفات APK في دليل العمل';

  @override
  String get assistantEditLocalToolApkListWorkspaceTitle =>
      'قائمة APK في مساحة العمل';

  @override
  String get assistantEditLocalToolApkNoteReadSubtitle =>
      'قراءة التعديلات بانتظار التحقق في الجلسة الحالية';

  @override
  String get assistantEditLocalToolApkNoteReadTitle => 'قراءة ملاحظات التصحيح';

  @override
  String get assistantEditLocalToolApkNoteWriteSubtitle =>
      'تسجيل استنتاجات مواقع التعديل';

  @override
  String get assistantEditLocalToolApkNoteWriteTitle => 'كتابة ملاحظات التصحيح';

  @override
  String get assistantEditLocalToolApkPatchDexStringsSubtitle =>
      'استبدال سريع لنصوص const-string وعناوين URL (يتطلب معاينة وتأكيدًا)';

  @override
  String get assistantEditLocalToolApkPatchDexStringsTitle =>
      'استبدال سلاسل DEX';

  @override
  String get assistantEditLocalToolApkPatchDexSubtitle =>
      'إفراغ الطرق أو عكسها والطوابع الزمنية وغيرها (يتطلب معاينة وتأكيدًا)';

  @override
  String get assistantEditLocalToolApkPatchDexTitle => 'تعديل DEX';

  @override
  String get assistantEditLocalToolApkPatchManifestSubtitle =>
      'تنظيف الأذونات وتعديل المكونات (يتطلب معاينة وتأكيدًا)';

  @override
  String get assistantEditLocalToolApkPatchManifestTitle => 'تعديل Manifest';

  @override
  String get assistantEditLocalToolApkPatchMemorySubtitle =>
      'مطابقة الخبرات السابقة حسب الشركة والغلاف وبصمة المحرك';

  @override
  String get assistantEditLocalToolApkPatchMemoryTitle =>
      'استرجاع خبرات التصحيح';

  @override
  String get assistantEditLocalToolApkProjectInfoSubtitle =>
      'التحقق من تطابق APK مصدر التقرير مع APK المرتبط بمساحة العمل';

  @override
  String get assistantEditLocalToolApkProjectInfoTitle => 'معلومات مشروع APK';

  @override
  String get assistantEditLocalToolApkRebuildSubtitle =>
      'إعادة بناء كاملة عبر APKEditor';

  @override
  String get assistantEditLocalToolApkRebuildTitle => 'إعادة بناء APK';

  @override
  String get assistantEditLocalToolApkRecordPatchVerificationSubtitle =>
      'تسجيل ما إذا كان التحقق من التثبيت ناجحًا أم فاشلًا';

  @override
  String get assistantEditLocalToolApkRecordPatchVerificationTitle =>
      'تسجيل نتيجة التحقق';

  @override
  String get assistantEditLocalToolApkReportSubtitle =>
      'قراءة نتيجة التحليل المحفوظة محليًا من منصة العمل عند الحاجة';

  @override
  String get assistantEditLocalToolApkReportTitle => 'قراءة تقرير APK الحالي';

  @override
  String get assistantEditLocalToolApkRulesSubtitle => 'عرض قواعد سمات APK';

  @override
  String get assistantEditLocalToolApkRulesTitle => 'مكتبة القواعد';

  @override
  String get assistantEditLocalToolApkSavePatchMemorySubtitle =>
      'بعد النجاح، سجّل الحد الأدنى من التغيير في جملة واحدة';

  @override
  String get assistantEditLocalToolApkSavePatchMemoryTitle =>
      'حفظ خبرة التصحيح';

  @override
  String get assistantEditLocalToolApkSignSubtitle => 'مفاتيح مدمجة v1/v2/v3';

  @override
  String get assistantEditLocalToolApkSignTitle => 'توقيع APK';

  @override
  String get assistantEditLocalToolApkSignatureBypassSubtitle =>
      'حقن مستقل لتوافق التوقيع (الوضع العادي / وضع الحزمة الأصلية)';

  @override
  String get assistantEditLocalToolApkSignatureBypassTitle =>
      'تجاوز التحقق من التوقيع';

  @override
  String get assistantEditLocalToolApkSkillSubtitle =>
      'قراءة تدفقات التحليل المدمجة ومراجعة القواعد وخطط التعديل';

  @override
  String get assistantEditLocalToolApkSkillTitle => 'SoLab Skill';

  @override
  String get assistantEditLocalToolApkToolMapSubtitle =>
      'قدرات جميع أدوات APK المحلية وإشارات تشغيلها';

  @override
  String get assistantEditLocalToolApkToolMapTitle => 'خريطة الأدوات';

  @override
  String get assistantEditLocalToolArtifactReadSubtitle =>
      'قراءة ملفات المنتجات في مساحة عمل المهمة (الملفات الكبيرة تحصل على رمز متابعة)';

  @override
  String get assistantEditLocalToolArtifactReadTitle => 'قراءة المنتج';

  @override
  String get assistantEditLocalToolClassOutlineSubtitle =>
      'تصفح الأصناف المُعتَّمة';

  @override
  String get assistantEditLocalToolClassOutlineTitle => 'مخطط الأصناف';

  @override
  String get assistantEditLocalToolCollectDeliverySubtitle =>
      'عرض المنتجات النهائية وحساب التجزئات وتلخيص العناصر غير المتحققة';

  @override
  String get assistantEditLocalToolCollectDeliveryTitle => 'تجهيز التسليم';

  @override
  String get assistantEditLocalToolDexSearchSubtitle =>
      'بحث DexKit لإزالة التعتيم';

  @override
  String get assistantEditLocalToolDexSearchTitle => 'بحث Dex';

  @override
  String get assistantEditLocalToolDexXrefSubtitle =>
      'من يستدعيني / ومن أستدعي';

  @override
  String get assistantEditLocalToolDexXrefTitle => 'مخطط استدعاء DEX';

  @override
  String get assistantEditLocalToolDryRunPatchSubtitle =>
      'تشغيل تجريبي لخطة مسجلة (يُمنع التعديل الحقيقي عند الفشل)';

  @override
  String get assistantEditLocalToolDryRunPatchTitle => 'الفحص قبل التعديل';

  @override
  String get assistantEditLocalToolEvidenceQuerySubtitle =>
      'البحث في الأدلة المسجلة ومصادرها حسب المستوى';

  @override
  String get assistantEditLocalToolEvidenceQueryTitle => 'استعلام الأدلة';

  @override
  String get assistantEditLocalToolFileSubtitle => 'عمليات ملفات دليل العمل';

  @override
  String get assistantEditLocalToolFileTitle => 'الملفات';

  @override
  String get assistantEditLocalToolFridaSubtitle =>
      'جلب gadget / نسخة APK محقونة (بدون روت)';

  @override
  String get assistantEditLocalToolFridaTitle => 'حقن Frida الديناميكي';

  @override
  String get assistantEditLocalToolGoalCreateSubtitle =>
      'كتابة هدف والدخول في وضع الهدف (تنفيذ بدون مراجعة)';

  @override
  String get assistantEditLocalToolGoalCreateTitle => 'إنشاء هدف';

  @override
  String get assistantEditLocalToolGoalGetSubtitle =>
      'قراءة هدف الجلسة الحالية وحالتها';

  @override
  String get assistantEditLocalToolGoalGetTitle => 'قراءة الهدف';

  @override
  String get assistantEditLocalToolGoalUpdateSubtitle =>
      'تغيير الهدف / إيقاف مؤقت / استئناف / إكمال';

  @override
  String get assistantEditLocalToolGoalUpdateTitle => 'تقديم الهدف';

  @override
  String get assistantEditLocalToolInstalledSkillsSubtitle =>
      'قراءة مهارات التعليمات الإضافية التي ثبّتها المستخدم';

  @override
  String get assistantEditLocalToolInstalledSkillsTitle => 'المهارات المثبّتة';

  @override
  String get assistantEditLocalToolJadxDecompileSubtitle =>
      'تحويل DEX إلى مصدر Java';

  @override
  String get assistantEditLocalToolJadxDecompileTitle => 'فك تجميع Jadx';

  @override
  String get assistantEditLocalToolPatchPlanSubtitle =>
      'خطة منظمة: الهدف / الإجراءات / الأساس / المعاينة / المخاطر / التراجع';

  @override
  String get assistantEditLocalToolPatchPlanTitle => 'تسجيل خطة التعديل';

  @override
  String get assistantEditLocalToolPhoneControlSubtitle =>
      'قراءة الشاشة والنقر عبر إمكانية الوصول (يتطلب إذن النظام)';

  @override
  String get assistantEditLocalToolPhoneControlTitle => 'التحكم بالهاتف';

  @override
  String get assistantEditLocalToolPlanProbesSubtitle =>
      'ترتيب المجسّات التالية حسب الأدلة الأكثر نقصًا (مع التكلفة)';

  @override
  String get assistantEditLocalToolPlanProbesTitle => 'اقتراحات المجسّات';

  @override
  String get assistantEditLocalToolRequestConfirmationSubtitle =>
      'انتظار التأكيد عند المخاطر العالية أو الهدف غير الواضح أو الأدلة المتعارضة';

  @override
  String get assistantEditLocalToolRequestConfirmationTitle =>
      'طلب تأكيد المستخدم';

  @override
  String get assistantEditLocalToolRunTaskCommandSubtitle =>
      'مجسّات برمجية لسلاسل ثابتة من الفئة B ‏(FIELD_STATE_LOCATE)';

  @override
  String get assistantEditLocalToolRunTaskCommandTitle => 'مُنفّذ أوامر المهام';

  @override
  String get assistantEditLocalToolRunWorkflowSubtitle =>
      'تشغيل سير عمل محفوظ (مُولَّد بالذكاء الاصطناعي / HTTP / تنسيق نصي)';

  @override
  String get assistantEditLocalToolRunWorkflowTitle => 'سير عمل';

  @override
  String get assistantEditLocalToolSmaliReadSubtitle =>
      'قراءة smali حسب الطريقة';

  @override
  String get assistantEditLocalToolSmaliReadTitle => 'قراءة Smali';

  @override
  String get assistantEditLocalToolSoAnalyzeSubtitle =>
      'محركات Rizin وLIEF وUnidbg';

  @override
  String get assistantEditLocalToolSoAnalyzeTitle => 'تحليل SO';

  @override
  String get assistantEditLocalToolSoPatchIntoApkSubtitle =>
      'كتابة منتجات التصحيح في APK بخطوة واحدة';

  @override
  String get assistantEditLocalToolSoPatchIntoApkTitle => 'إعادة كتابة SO';

  @override
  String get assistantEditLocalToolStringScanSubtitle => 'معلومات حساسة';

  @override
  String get assistantEditLocalToolStringScanTitle => 'فحص السلاسل';

  @override
  String get assistantEditLocalToolSubagentSubtitle =>
      'تفويض مهمة مستقلة لوكيل فرعي (بحث / مراجعة / إعادة تحقق)';

  @override
  String get assistantEditLocalToolSubagentTitle => 'وكيل فرعي';

  @override
  String get assistantEditLocalToolTaskStatusSubtitle =>
      'عرض المرحلة والميزانية المتبقية والأدلة والتعارضات المفتوحة';

  @override
  String get assistantEditLocalToolTaskStatusTitle => 'حالة المهمة';

  @override
  String get assistantEditLocalToolTaskUpdateSubtitle =>
      'طلب التقدم للمرحلة التالية (يقرر النظام ما إذا كان التقدم فعليًا حسب شروط الدخول)';

  @override
  String get assistantEditLocalToolTaskUpdateTitle => 'تقديم حالة المهمة';

  @override
  String get assistantEditLocalToolTodoReadSubtitle =>
      'قراءة قائمة مهام الجلسة الحالية';

  @override
  String get assistantEditLocalToolTodoReadTitle => 'قائمة المهام (قراءة)';

  @override
  String get assistantEditLocalToolTodoWriteSubtitle =>
      'استبدال قائمة مهام الجلسة الحالية بالكامل';

  @override
  String get assistantEditLocalToolTodoWriteTitle => 'قائمة المهام (كتابة)';

  @override
  String get assistantEditLocalToolValueCalcSubtitle =>
      'أنظمة العدّ والعمليات على البتات وترتيب البايتات والترميز/فك الترميز';

  @override
  String get assistantEditLocalToolValueCalcTitle => 'حساب رقمي';

  @override
  String get assistantEditLocalToolVerifyApkSubtitle =>
      'قابلية تحليل المنتج وSHA-256 والتوقيع وقابلية التثبيت، وما تعذّر يُوسم NOT VERIFIED';

  @override
  String get assistantEditLocalToolVerifyApkTitle => 'التحقق الهندسي';

  @override
  String get assistantEditLocalToolWorkspaceCleanupSubtitle =>
      'مسح المنتجات الوسيطة (مع الاحتفاظ بـ APK الأصلي والمنتجات النهائية)';

  @override
  String get assistantEditLocalToolWorkspaceCleanupTitle => 'تنظيف مساحة العمل';

  @override
  String get assistantEditLocalToolWorkspacePolicySubtitle =>
      'المسارات المسموح لمسها والتي تحتاج تأكيدًا';

  @override
  String get assistantEditLocalToolWorkspacePolicyTitle => 'سياسة مساحة العمل';

  @override
  String get backupCherryImportExperimentalWarning =>
      'هذه الميزة ما زالت في المرحلة التجريبية.\nحاليًا يمكنها استيراد المساعدين والمحادثات والمورّدين والملفات فقط،\nوبعض المورّدين يحتاج إلى إضافة /v1 أو /v1beta بعد عنوان baseurl. \nولضمان سلامة بياناتك، يُنصح بأخذ نسخة احتياطية قبل الاستيراد.\nهل أنت على علم بذلك وتريد المتابعة لاختيار ملف؟';

  @override
  String chatAutoRetryDelayed(int seconds, int attempt, int maxRetries) {
    return 'انقطع الاتصال؛ تُعاد المحاولة تلقائيًا بعد $seconds ثوانٍ ($attempt/$maxRetries)…';
  }

  @override
  String chatAutoRetryLimitReached(int maxRetries) {
    return 'انقطع الاتصال، وبلغت إعادة الإرسال التلقائية حدها ($maxRetries محاولات). يمكنك إعادة المحاولة يدويًا.';
  }

  @override
  String chatAutoRetrySoon(int attempt, int maxRetries) {
    return 'انقطع الاتصال؛ تُعاد المحاولة تلقائيًا الآن ($attempt/$maxRetries)…';
  }

  @override
  String get chatErrorAuth =>
      'مفتاح API غير صالح أو غير مصرّح به. تحقق من المفتاح في الإعدادات ← خدمات النماذج.';

  @override
  String get chatErrorAuthStatus =>
      'مفتاح API غير صالح أو غير مصرّح به (401). تحقق في الإعدادات ← خدمات النماذج من صحة المفتاح وأنه غير منتهي.';

  @override
  String chatErrorBadRequest(int status) {
    return 'اعتبر الخادم الطلب غير صالح ($status). الأسباب الشائعة: اسم نموذج غير مدعوم، أو النموذج لا يقبل مستوى التفكير المختار، أو السياق طويل جدًا.';
  }

  @override
  String get chatErrorForbidden =>
      'رفض الخادم الوصول (403). قد تكون صلاحيات المفتاح غير كافية، أو هناك قيود إقليمية، أو النموذج غير مفعّل.';

  @override
  String chatErrorHttp(int status) {
    return 'فشل الطلب (HTTP $status).';
  }

  @override
  String get chatErrorModelUnavailable =>
      'اسم النموذج غير متاح. اختر نموذجًا صالحًا من القائمة في الإعدادات ← خدمات النماذج.';

  @override
  String get chatErrorNotFound =>
      'الواجهة أو النموذج غير موجود (404). تحقق من Base URL (عادة يجب أن ينتهي بـ /v1) واسم النموذج.';

  @override
  String get chatErrorQuota =>
      'الرصيد غير كافٍ أو تم تقييد الطلبات. تحقق من رصيد حسابك/باقتك.';

  @override
  String get chatErrorRateLimited =>
      'الطلبات متكررة جدًا أو نفد الرصيد (429). أعد المحاولة لاحقًا، أو تحقق من الرصيد وحدود السرعة.';

  @override
  String chatErrorServer(int status) {
    return 'عطل في الخادم ($status). ليست مشكلة في إعداداتك؛ أعد المحاولة لاحقًا.';
  }

  @override
  String get chatHistoryDateFormat => 'd MMM yyyy HH:mm:ss';

  @override
  String get evidenceLevelCandidate => 'مرشح';

  @override
  String get evidenceLevelCorrelated => 'مترابط';

  @override
  String get evidenceLevelObserved => 'تمت ملاحظته';

  @override
  String get evidenceLevelVerified => 'تم التحقق منه';

  @override
  String fileUploadNeedsWorkspace(String files) {
    return 'تحتاج هذه الملفات إلى دليل عمل قبل أن يتمكن الذكاء الاصطناعي من تحليلها: $files. اضبط دليل عمل أولًا في الإعدادات ← مساحة العمل، ثم أعد المحاولة.';
  }

  @override
  String fileUploadPlacedInWorkspace(String files) {
    return 'تم وضعها في دليل العمل: $files (يمكن للذكاء الاصطناعي تحليلها مباشرة)';
  }

  @override
  String goalAutoCapReached(int maxRounds) {
    return 'بلغ التقدم التلقائي حده ($maxRounds جولات)؛ أرسل رسالة للمتابعة';
  }

  @override
  String get goalAutoDone =>
      'اكتمل الهدف، وتوقف التقدم التلقائي (أرسل رسالة للمتابعة، أو /build للخروج من وضع الهدف)';

  @override
  String goalAutoEntered(String goal) {
    return 'تم الدخول تلقائيًا إلى وضع الهدف ومتابعة التنفيذ: $goal';
  }

  @override
  String get goalAutoPaused =>
      'توقّف التقدم التلقائي في وضع الهدف مؤقتًا (أرسل رسالة بعد العودة إلى هذه المحادثة للاستئناف)';

  @override
  String get goalAutoStuck => 'تعذّر إكمال الهدف، وتوقف التقدم التلقائي';

  @override
  String get goalAutoStuckHint => '(أرسل رسالة بدليل جديد للمتابعة)';

  @override
  String goalAutoStuckReason(String reason) {
    return ': $reason';
  }

  @override
  String jsonErrorInvalidFormat(String where) {
    return 'تنسيق JSON غير صالح$where';
  }

  @override
  String jsonErrorInvalidFormatWithMessage(String where, String message) {
    return 'تنسيق JSON غير صالح$where: $message';
  }

  @override
  String jsonErrorPosition(int line, int column) {
    return '(السطر $line، العمود $column)';
  }

  @override
  String get licenseApkMultiplexingBody =>
      'يستخدم SoLab مكوّن ApkDataMultiplexing لإعادة استخدام بيانات الحزمة الأصلية والتوقيع V2/V3. ولا يحتوي المستودع الأصلي حاليًا على ملف LICENSE، لذا يُذكر المصدر هنا مع توضيح صريح، دون وصفه خطأً بأنه رخصة مفتوحة المصدر.';

  @override
  String get licenseApkMultiplexingSummary =>
      'إعادة استخدام بيانات APK والتوقيع V2/V3 · ‏L-JINBIN';

  @override
  String get licenseApkSigKillerBody =>
      'يستند SoLab إلى عرض ApkSignatureKillerEx لمبدأ إزالة MT للتحقق من التوقيع وطرق مواجهته. ولم يعد عنوان المستودع المسجَّل سابقًا يعمل، فاستُبدل بمستودع أصلي يمكن الوصول إليه. ولا يحتوي هذا المستودع حاليًا على ملف LICENSE.';

  @override
  String get licenseApkSigKillerSummary =>
      'مرجع معالجة التحقق من توقيع الحزمة الأصلية · المؤلف: L-JINBIN';

  @override
  String get licenseAssetApachePpTool => 'رخصة Apache-2.0 (PPTool)';

  @override
  String get licenseAssetGpl3Xuanxing => 'نص GPL-3.0 المرفق مع المادة المرجعية';

  @override
  String get licenseAssetMitBlutter => 'رخصة MIT (Blutter)';

  @override
  String get licenseBadgeComponentMtForum => 'سجل مصدر المكوّن · منتدى MT';

  @override
  String get licenseBadgeComponentUnlicensed =>
      'مكوّن مستخدم · بدون رخصة معلنة';

  @override
  String get licenseBadgeHistoryUnlicensed => 'شيفرة تاريخية · بدون رخصة معلنة';

  @override
  String get licenseBadgePayloadUncertain => 'حمولة مرفقة · مصدر غير محدد';

  @override
  String get licenseBadgeReferenceGpl3 => 'مادة مرجعية · مرفقة مع GPL-3.0';

  @override
  String get licenseBadgeReferenceUnlicensed => 'مرجع هندسي · بدون رخصة معلنة';

  @override
  String get licenseBlutterBody =>
      'طوَّر Worawit Wangwarunyoo (‏@worawit) أداة Blutter لتحليل منتجات Flutter Dart AOT وإنتاج مجمّعات الكائنات والتجميع والمراجع المتقاطعة ومعلومات مشابهة. وتستخدم قدرة SoLab على تحليل Flutter AOT تقنية هذا المشروع ومكوّناته.';

  @override
  String get licenseBlutterSummary => 'محرك تحليل Flutter AOT العكسي · worawit';

  @override
  String get licenseBlutterTermuxBody =>
      'إن مُشغِّل libblutter_<إصدار Dart>.so المضمّن في SoLab من إنتاج هذا الفرع: فقد نقل Blutter إلى Termux/Android (استبدال std::format بـ fmt، وطبقة توافق ICU، وتجميع متقاطع إلى arm64-v8a)، وقدّم دعم اللقطة الواحدة لـ Dart 3.13 مبكرًا. ويرث هذا الفرع رخصة MIT الأصلية، وحقوق النشر تعود إلى المؤلف الأصلي Worawit Wangwarunyoo.';

  @override
  String get licenseBlutterTermuxSummary =>
      'فرع نقل Blutter إلى Termux/Android · ‏dedshit';

  @override
  String get licenseBlutterTermuxTitle =>
      'Blutter Termux (مُشغِّل مُجمَّع مسبقًا لنظام Android)';

  @override
  String get licenseDafeiyuBody =>
      'تستخدم شخصية «السمكة السمينة الكبيرة» في النافذة العائمة لـ SoLab أصول رسوم متحركة إطارًا بإطار من dsh-dafeiyu (حركات مثل idle/thinking/success/error/dragging/poke/eat_token، أكثر من 1300 إطار)، تُوزَّع مع الحزمة بموجب رخصة MIT. والشخصية مستوحاة من إبداع ثانوي لـ DeepSeek بعنوان «فتاة الحوت · السمكة السمينة الكبيرة»، أما الأصول الثابتة المبكرة ذات المناظر الثلاثة فمصدرها 1190fasheqi/dafeiyu-pet (لم تعد تُوزَّع مع الحزمة، وتُذكر هنا كملاحظة مصدر فقط).';

  @override
  String get licenseDafeiyuSummary =>
      'أصول رسوم متحركة للنافذة العائمة · QCYTSN';

  @override
  String get licenseDpatchBody =>
      'تُحمل الحمولة اللازمة لوضع DPatch مع الحزمة كما هي، وذلك لأغراض تدقيق المصدر والتوافق فقط. وقد جاءت هذه المادة من الإنترنت، ولم تقدَّم معها روابط أصلية قابلة لإعادة الإنتاج ولا معلومات عن المؤلف ولا رخصة — وهذا مجرد إعلان عن المصدر، دون ادعاء حقوق النشر ودون الإشارة إلى الحصول على إذن إعادة توزيع. وقبل النشر العلني لأي ملف ثنائي يحتوي هذه الحمولة، يجب الحصول على إذن صاحب الحقوق، أو استبدالها بتنفيذ يحمل رخصة واضحة.';

  @override
  String get licenseDpatchSummary =>
      'الحمولة اللازمة لتوافق التوقيع (وضع DPatch)';

  @override
  String get licenseDpatchTitle =>
      'حمولة DPatch ‏(pandora_loader.dex / libpandora.so)';

  @override
  String get licenseFlutterToolBody =>
      'انطلاقًا من أداة تحليل Flutter الأصلية للهاتف، أعاد SoLab بناء مطابقة الإصدارات وجدولة المُشغِّل المعزول والتخزين المؤقت للنتائج وفهارس مجمّع الكائنات والسلاسل والدوال؛ وعندما يتعذر على Blutter استعادة جسم دالة، يعود تلقائيًا إلى التفكيك الأصلي، وتُدمج عمليات التحديد والتحقق وإعادة كتابة libapp.so في مساحة العمل الموحدة. وكود Blutter الأصلي مرخَّص بـ MIT؛ أما مصادر تطبيق التغليف والمُشغِّل المُجمَّع مسبقًا فما زالت مسجَّلة بشكل منفصل.';

  @override
  String get licenseFlutterToolSummary =>
      'تغليف Blutter للهاتف · com.ayue.flutter';

  @override
  String get licenseFlutterToolTitle => 'أداة تحليل Flutter (تغليف Blutter)';

  @override
  String get licenseKelivoBody =>
      'يستند الإطار الأساسي لـ SoLab في محادثات الذكاء الاصطناعي والوصول متعدد النماذج والمساعدين والرسائل إلى Kelivo. ورخصة مستودع Kelivo الحالي هي AGPL-3.0.';

  @override
  String get licenseKelivoSummary =>
      'إطار محادثة الذكاء الاصطناعي الأصلي · Chevey339';

  @override
  String get licenseLinkAgpl30 => 'رخصة AGPL-3.0';

  @override
  String get licenseLinkGithubAnimationAssets =>
      'شيفرة GitHub المصدرية (أصول الرسوم المتحركة)';

  @override
  String get licenseLinkGithubSource => 'شيفرة GitHub المصدرية';

  @override
  String get licenseLinkMit => 'رخصة MIT';

  @override
  String get licenseLinkMtForumPost => 'موضوع منتدى MT';

  @override
  String get licenseLinkMtForumProject => 'موضوع المشروع في منتدى MT';

  @override
  String get licenseLinkOfficialWebsite => 'الموقع الرسمي';

  @override
  String get licenseLinkOriginalCharacterProject =>
      'المشروع الأصلي للشخصية (مصدر المناظر الثلاثة)';

  @override
  String get licenseLinkUpstreamBlutter => 'المستودع الأصلي (worawit/blutter)';

  @override
  String get licenseMermaidBody =>
      'عندما يعرض SoLab مخططات Mermaid، يوزّع مع الحزمة منتج البناء المضغوط الخاص بـ mermaid ‏(assets/mermaid.min.js)، وذلك بموجب رخصة MIT الأصلية.';

  @override
  String get licenseMermaidSummary =>
      'عرض المخططات داخل التطبيق (assets/mermaid.min.js) · ‏mermaid-js';

  @override
  String get licensePpToolBody =>
      'تستخدم أداة PPTool إزاحات مجمّع الكائنات لتحديد عناوين تحميل كائنات Dart في libapp.so. ويعتمد SoLab عليها كمرجع هندسي لنهج تحديد مراجع مجمّع الكائنات.';

  @override
  String get licensePpToolSummary => 'تحديد مراجع مجمّع كائنات Dart · ‏Kirlif';

  @override
  String get licenseSectionComponents => 'المكوّنات المستخدمة فعليًا';

  @override
  String get licenseSectionHistoryReference => 'المراجع التاريخية والهندسية';

  @override
  String get licenseSectionProjectUpstream => 'هذا المشروع والمشاريع الأصلية';

  @override
  String get licenseSolabBody =>
      'طُوِّر SoLab بواسطة Chooseu من Coolapk (منتدى MT: ‏يونغ شيان جوشي)، استكمالًا لمشروع Kelivo. يُنشر كود المشروع بموجب رخصة GNU Affero العامة الإصدار 3.0، ونص الرخصة الكامل موجود في ملف LICENSE في جذر الشيفرة المصدرية.\n\nتبقى المكوّنات الخارجية خاضعة لرخصها الخاصة؛ والمواد المستخدمة كمرجع تاريخي أو هندسي فقط، أو التي لا تحمل رخصة معلنة، تُشار إليها بشكل منفصل، ولا تحصل تلقائيًا على إذن إعادة التوزيع لمجرد أن SoLab يستخدم AGPL-3.0.';

  @override
  String get licenseSolabSummary =>
      'هذا المشروع · ‏Chooseu من Coolapk / ‏يونغ شيان جوشي من منتدى MT';

  @override
  String get licenseSomcpBody =>
      'اعتمد SoLab على نهج SOMCP في تجميع بوابة MCP ومحركات الهندسة العكسية. ورخصة المستودع العام الحالي لـ SOMCP هي AGPL-3.0؛ وقد صُحِّحت الملاحظات السابقة التي كانت تصفها بأنها GPL-3.0.';

  @override
  String get licenseSomcpSummary =>
      'مرجع تجميع بوابة MCP ومحركات الهندسة العكسية · sjlz';

  @override
  String get licenseXiaonaipingBody =>
      'يُعد مشروع «شيونايبينغ» أحد المصادر التاريخية لقدرات SoLab في أدوات APK. ويُذكر الآن موضوع المشروع في منتدى MT كمصدر دقيق، بدلًا من الربط بمستودع GitHub خاطئ.';

  @override
  String get licenseXiaonaipingSummary =>
      'مشروع تاريخي لأدوات APK · مصدره منتدى MT';

  @override
  String get licenseXuanxingBody =>
      'اعتمد SoLab على تنظيم الأدوات وممارسات بوابة MCP الهندسية الواردة في مواد الشيفرة المحلية «شوانشينغ نيهه». وتُرفق هذه المادة بنص GPL-3.0، لكن ملاحظاتها تصف SOMCP بأنها GPL-3.0؛ بينما المستودع العام الحالي لـ SOMCP هو AGPL-3.0 فعليًا، لذا يُدرجان بشكل منفصل، ولا يُستخدم نص GPL هذا بديلًا عن رخصة SOMCP.';

  @override
  String get licenseXuanxingSummary =>
      'مرجع هندسي لتجميع أدوات الهندسة العكسية وبوابة MCP';

  @override
  String get markdownCodeLabel => 'كود';

  @override
  String get mcpAddressCopied => 'تم نسخ عنوان الاتصال';

  @override
  String get mcpAddressLan => 'الشبكة المحلية';

  @override
  String get mcpAddressLocal => 'هذا الجهاز';

  @override
  String mcpAgentStopFailed(String error) {
    return 'تعذّر إيقاف مهام الوكيل: $error';
  }

  @override
  String get mcpAllowSubagents => 'السماح بالوكلاء الفرعيين';

  @override
  String get mcpAuthDisableConfirm =>
      'بعد الإيقاف، يمكن لأجهزة نفس الشبكة المحلية الوصول إلى واجهة أدوات MCP على هذا الجهاز دون رمز. هل تريد الإيقاف؟';

  @override
  String get mcpAuthDisableConfirmWord => 'تعطيل';

  @override
  String get mcpAuthDisableTypePrompt =>
      'للتأكيد، اكتب كلمة التأكيد الظاهرة أدناه في الحقل.';

  @override
  String get mcpAuthNoAuthBanner =>
      'خادم MCP يعمل الآن دون حماية وصول على الشبكة المحلية — يمكن لأي جهاز في الشبكة استخدام أدوات هذا الجهاز دون رمز.';

  @override
  String get mcpAuthOff => 'حماية الوصول غير مفعّلة';

  @override
  String get mcpAuthOn => 'حماية الوصول مفعّلة';

  @override
  String get mcpAuthOpenDetail => 'يمكن لأجهزة الشبكة المحلية الاتصال مباشرة';

  @override
  String get mcpAuthOpenNote => 'يمكن لعملاء الشبكة المحلية الاتصال مباشرة';

  @override
  String get mcpAuthRequiredDetail => 'يلزم رمز وصول للاتصال';

  @override
  String mcpAvailableAddresses(int count) {
    return '$count من العناوين المتاحة';
  }

  @override
  String get mcpBatteryOptimizationWarning =>
      'لم يتم استثناء تحسين البطارية: قد يجمّد النظام التطبيق في الخلفية، مما يعطّل أدوات MCP';

  @override
  String get mcpHostIdleLockNote =>
      'أثناء تشغيل الخدمة يبقى قفل Wi-Fi وقفل الإيقاظ ممسوكين حتى بلا عملاء متصلين، لتبقى الخدمة قابلة للوصول من الشبكة المحلية؛ هذا يستهلك بطارية إضافية. أوقف الخدمة عند عدم الحاجة إليها.';

  @override
  String mcpClientsAndPort(int sessions, int port) {
    return '$sessions من العملاء · المنفذ $port';
  }

  @override
  String get mcpConnectionGuideTitle => 'دليل الاتصال';

  @override
  String get mcpConnectionInfo => 'معلومات الاتصال';

  @override
  String get mcpExitConfirm => 'خروج';

  @override
  String get mcpExitConfirmBody =>
      'سيؤدي الخروج إلى إغلاق واجهة الأدوات على الجهاز فورًا وقطع اتصال الذكاء الاصطناعي الخارجي المتصل. هل تريد الخروج؟';

  @override
  String get mcpExitHint =>
      'بعد الخروج ستعود إلى استخدام التطبيق، وسيتم قطع اتصال الذكاء الاصطناعي الخارجي';

  @override
  String get mcpExitMode => 'الخروج من وضع MCP';

  @override
  String mcpExternalClientsConnected(int sessions) {
    return 'اتصل $sessions من العملاء الخارجيين · أدوات الوكيل داخل التطبيق متوقفة مؤقتًا';
  }

  @override
  String get mcpGuideDesktop => 'الحاسوب';

  @override
  String get mcpGuideThreeSteps => 'الاتصال في ثلاث خطوات';

  @override
  String get mcpHostBoundaryModify => 'تعديل';

  @override
  String get mcpHostBoundaryNote =>
      '«قراءة فقط» تخفي أدوات التعديل (التصحيح وإعادة البناء والتوقيع وتجاوز التوقيع) عن عملاء MCP وتمنع تنفيذها؛ و«تعديل» يسمح بها كما هو اليوم. يسري التغيير فورًا ويُحفظ بعد إعادة التشغيل.';

  @override
  String get mcpHostBoundaryRead => 'قراءة فقط';

  @override
  String get mcpHostBoundaryTitle => 'حدّ التعديل لعملاء MCP';

  @override
  String get mcpHostEnableLabel => 'تفعيل خادم أدوات MCP';

  @override
  String get mcpHostEnabledLabel => 'خادم أدوات MCP مفعّل';

  @override
  String get mcpHostGuideStep1 =>
      'صل الحاسوب وهذا الجهاز بالشبكة المحلية نفسها (نقطة اتصال الهاتف تعمل أيضًا)';

  @override
  String get mcpHostGuideStep2 =>
      'في عميل مثل Claude Code أو Cursor، أضف خادم MCP واستخدم أي عنوان من معلومات الاتصال أدناه';

  @override
  String get mcpHostGuideStep3 =>
      'عند تفعيل حماية الوصول، أدخل أيضًا رمز الوصول من قسم «الأمان»';

  @override
  String get mcpHostIdleDetail => 'وكيل الجهاز متاح بشكل طبيعي';

  @override
  String get mcpHostRunning => 'خادم الأدوات يعمل';

  @override
  String get mcpHostRunningDetail =>
      'الخدمة تعمل؛ أدوات الوكيل داخل التطبيق متوقفة مؤقتًا';

  @override
  String get mcpHostSheetDesc =>
      'عند التفعيل، يفتح التطبيق صفحة MCP بملء الشاشة ويمكن للذكاء الاصطناعي الخارجي استدعاء جميع الأدوات.';

  @override
  String get mcpHostStopped => 'الخدمة متوقفة';

  @override
  String get mcpHostStoppedHint => 'اخرج ثم تحقق من المنفذ وأعد تشغيله';

  @override
  String get mcpJsonConfigTitle => 'إعداد JSON';

  @override
  String get mcpJsonDiscardBody =>
      'تعديلاتك الحالية غير محفوظة بعد، وسيؤدي الإغلاق إلى فقدانها.';

  @override
  String get mcpJsonDiscardButton => 'تجاهل';

  @override
  String get mcpJsonDiscardTitle => 'تجاهل التغييرات غير المحفوظة؟';

  @override
  String mcpJsonImportFailed(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String get mcpJsonSaveConfirmBody =>
      'سيستبدل JSON الحالي إعداد خادم MCP على الجهاز بالكامل.';

  @override
  String get mcpJsonSaveConfirmTitle => 'حفظ الإعداد بالكامل؟';

  @override
  String get mcpKeepAliveStartFailed =>
      'تعذّر بدء الإبقاء على الخلفية، ولم يتم تفعيل وضع MCP';

  @override
  String mcpNoOnlineClients(String time) {
    return 'لا يوجد عملاء متصلون (آخر طلب $time) · أدوات الوكيل داخل التطبيق متوقفة مؤقتًا';
  }

  @override
  String get mcpOperatorConventions => 'اتفاقيات العمل';

  @override
  String get mcpAllowOutsideRead => 'السماح بالقراءة خارج مساحة العمل';

  @override
  String get mcpAllowOutsideReadNote =>
      'تحذير: عند تفعيل «السماح بالقراءة خارج مساحة العمل» يستطيع أي عميل MCP متصل أن يقرأ بأدوات القراءة أي ملف خارج مساحة العمل، مثل التنزيلات والتخزين المشترك. وهو مغلق افتراضيًا: تبقى القراءة داخل مساحة العمل ومناطقها فقط. لا تفتحه إلا لحاجة محددة، وأغلقه بعدها.';

  @override
  String get mcpAllowDeviceTools => 'السماح بأدوات الجهاز';

  @override
  String get mcpAllowCalendarTools => 'السماح بالتقويم والتذكيرات';

  @override
  String get mcpAllowApkInstall => 'السماح بتثبيت APK';

  @override
  String get mcpSensitiveToolsNote =>
      'تحذير: مفاتيح «السماح بأدوات الجهاز» و«السماح بالتقويم والتذكيرات» و«السماح بتثبيت APK» تتيح لأي عميل MCP متصل استعمال الحافظة والموقع ووقت الشاشة وملخص الصحة، أو كتابة أحداث وتذكيرات، أو تثبيت APK على الجهاز. وهي مغلقة افتراضيًا. أما التحكم بالهاتف فممنوع دائمًا عبر MCP ولا مفتاح له. لا تفتح أيًا منها إلا لحاجة محددة، وأغلقه بعدها.';

  @override
  String get mcpWorkspaceLabel => 'مساحة عمل MCP';

  @override
  String get mcpWorkspaceNote =>
      'تعمل أدوات MCP داخل مساحة العمل المختارة هنا. الافتراضي هو مساحة العمل الافتراضية، ولا يتغير شيء حتى تختار غيرها. إذا اخترت مساحة معزولة رُفضت مسارات الملفات وAPK خارجها وحُفظت ذكريات MCP باسمها. يسري التبديل على الاستدعاء التالي دون إعادة تشغيل. وإذا حُذفت المساحة المختارة عاد MCP إلى الافتراضية وظهر تنبيه هنا.';

  @override
  String get mcpWorkspaceIsolatedCaption => 'معزولة: تُرفض المسارات خارجها';

  @override
  String mcpPortOnly(int port) {
    return 'المنفذ $port';
  }

  @override
  String get mcpPortRangeError =>
      'يجب أن يكون المنفذ عددًا صحيحًا بين 1024 و65535';

  @override
  String get mcpQuotaToolsNote =>
      'عند تفعيل «السماح بالوكلاء الفرعيين»، يمكن لعملاء MCP استدعاء subagent وrun_workflow — وهما يستهلكان حصة النموذج المُعدّة على هذا الجهاز (الرموز المميزة في تطبيقك). وعند تفعيل «اتفاقيات العمل»، تُضاف إلى التعليمات المُرسلة عند الاتصال اتفاقية لمنصة العمل: التنفيذ المباشر ضمن النطاق المصرّح به، وذكر التجاوز مرة واحدة مع تقديم بديل، والتسليم مع مسارات المخرجات وأدلة الإيصال. وإيقافهما يبقيهما كما هما.';

  @override
  String get mcpSecuritySection => 'الأمان';

  @override
  String get mcpServiceNotRunning => 'الخدمة غير مشغلة، ولا توجد عناوين متاحة';

  @override
  String get mcpTokenCopied => 'تم نسخ رمز الوصول';

  @override
  String get mcpTokenRegenerateHint =>
      'سيتوقف الرمز القديم عن العمل فورًا، ويجب على العملاء إدخال الرمز الجديد';

  @override
  String get mcpTokenRegenerateLabel => 'إعادة إنشاء الرمز';

  @override
  String get mcpTokenRegenerated =>
      'تم إنشاء رمز وصول جديد، وأصبح الرمز القديم غير صالح';

  @override
  String get mcpTokenRotateBody =>
      'سيتوقف الرمز القديم عن العمل فورًا، ويجب على كل عميل متصل أو مُعد إدخال الرمز الجديد.';

  @override
  String get mcpTokenRotateTitle => 'إعادة إنشاء رمز الوصول؟';

  @override
  String get mcpToolPermissions => 'أذونات الأدوات';

  @override
  String get mcpUsageTitle => 'كيفية الاستخدام';

  @override
  String get mcpWaitingExternalClient =>
      'بانتظار اتصال عميل ذكاء اصطناعي خارجي · أدوات الوكيل داخل التطبيق متوقفة مؤقتًا';

  @override
  String memoryApkNotesCount(int count) {
    return '$count نقاط تعديل';
  }

  @override
  String get memoryApkOutcomeUnverified => 'غير موثَّق';

  @override
  String get memoryApkOutcomeVerifiedFailure => 'فاشل وموثَّق';

  @override
  String get memoryApkOutcomeVerifiedSuccess => 'ناجح وموثَّق';

  @override
  String memoryApkPitfall(String pitfall) {
    return 'فخ: $pitfall';
  }

  @override
  String memoryApkTargetsCount(int count) {
    return '$count نقاط تعديل';
  }

  @override
  String get memoryFilterApkGroup => 'ذكريات APK';

  @override
  String get memoryFilterApkGroupDetail =>
      'ذكريات APK (خبرة · ملاحظات · إخفاقات)';

  @override
  String get memoryTypeApkExperience => 'خبرة APK';

  @override
  String get memoryTypeApkFailure => 'إخفاقات APK';

  @override
  String get memoryTypeApkNote => 'ملاحظات APK';

  @override
  String get mobileBackgroundModeAgent => 'وضع الوكيل';

  @override
  String get mobileBackgroundModeMcp => 'وضع MCP';

  @override
  String get notificationChannelBackgroundGenerationDescription =>
      'يُعلمك عندما يُكمل SoLab توليد ردّ المحادثة في الخلفية';

  @override
  String get notificationChannelBackgroundGenerationName =>
      'توليد SoLab في الخلفية';

  @override
  String get providerDetailApiRoute => 'مسار API';

  @override
  String get providerDetailMaruCodeDescription =>
      'واجهة API صغيرة يديرها المجتمع وتقدم أحيانًا عروضًا مجانية، بمجموعة حسابات خاصة بها، توفر أساسًا نماذج رائدة مثل Codex وClaude Code وGPT Image. تدعم بروتوكول WebSocket، بأسعار معلنة بوضوح (Codex 0.25x وCC 1.5x) وسعر صرف شفاف (1:1)، ويحصل المستخدمون الجدد على دولارين عند التسجيل.';

  @override
  String get providerDetailOfficialWebsite => 'الموقع الرسمي: ';

  @override
  String get providerDetailSiliconFlowFreeModelNote =>
      'نماذج SiliconFlow المجانية مدمجة بالفعل، ولا حاجة إلى مفتاح API. وللحصول على نماذج أقوى، اطلب مفتاح API الخاص بك وأعدّده هنا.';

  @override
  String get providerDetailSuixiangDescription =>
      'خدمة ترحيل API موثوقة وفعالة توفر Claude وCodex وGemini وغيرها. تركز على الخصوصية — بلا بيع للبيانات وبلا تخفيف للنماذج، وشحن الرصيد بنسبة 1:1، والدفع حسب الاستخدام. تكرار متعدد الخطوط، وتعافٍ من الكوارث عبر المناطق، وتبديل تلقائي عند الأعطال، فلا تنقطع تدفقات SSE الطويلة.';

  @override
  String get providerDetailTensdaqDescription =>
      'منصة AI MaaS ثورية تعتمد المزايدة، تحدد الأسعار فيها قوى العرض والطلب في السوق، وداعًا للأسعار الثابتة المرتفعة.';

  @override
  String get providersPageSuixiangName => 'محطة ترحيل Suixiang AI';

  @override
  String get quickPhraseScopeCurrentAssistant => 'المساعد الحالي';

  @override
  String get quickPhraseScopeGlobal => 'عام';

  @override
  String get sessionModeBuildSubtitle => 'تُعتمَد الأدوات وفق إعدادات كل أداة';

  @override
  String get sessionModeBuildTitle => 'عادي';

  @override
  String get sessionModeGoalSubtitle =>
      'تقدّم نحو الهدف باستقلالية (دون الحاجة إلى موافقة)';

  @override
  String get sessionModeGoalTitle => 'هدف';

  @override
  String get sessionModePlanSubtitle =>
      'أعدّ خطة خطوة بخطوة أولًا، ثم نفّذ بعد التأكيد';

  @override
  String get sessionModePlanTitle => 'خطة';

  @override
  String sessionModeTokenLabel(String mode) {
    return 'وضع $mode';
  }

  @override
  String get sherpaModelParaformerDescription =>
      'الصينية أولًا مع دعم الإنجليزية البسيطة، التنزيل ≈ 78 م.ب.';

  @override
  String get sherpaModelParaformerName => 'نموذج Paraformer الصيني الصغير';

  @override
  String get sherpaModelSenseVoiceDescription =>
      'يدعم الصينية والإنجليزية والكانتونية واليابانية والكورية، التنزيل ≈ 166 م.ب.';

  @override
  String get sherpaModelSenseVoiceName => 'نموذج SenseVoice int8 متعدد اللغات';

  @override
  String get sherpaModelZipformerDescription =>
      'تعرّف متدفق ثنائي اللغة صيني–إنجليزي، التنزيل ≈ 347 م.ب.';

  @override
  String get sherpaModelZipformerName =>
      'نموذج Zipformer الصيني–الإنجليزي للجوال';

  @override
  String get slashCommandClearDone =>
      'تم مسح لقطات الأدوات ورموز المعاينة لهذه الجلسة';

  @override
  String get slashCommandClearNotSupported => 'هذه الصفحة لا تدعم مسح السياق';

  @override
  String get slashCommandClearSubtitle =>
      'امسح لقطات الأدوات ورموز المعاينة لهذه الجلسة، مع الاحتفاظ بسجل المحادثة';

  @override
  String get slashCommandClearTitle => 'مسح سياق الجلسة';

  @override
  String get slashCommandDismissNotice => 'أخفِ هذا التنبيه';

  @override
  String slashCommandFailed(String command, String error) {
    return 'فشل تنفيذ /$command: $error';
  }

  @override
  String slashCommandGoalCleared(String goal) {
    return 'تم مسح الهدف والخروج من وضع الهدف: $goal';
  }

  @override
  String slashCommandGoalEnteredNoSend(String goal) {
    return 'تم الدخول إلى وضع الهدف (دون موافقة): $goal؛ هذه الصفحة لا ترسل تلقائيًا، والهدف محفوظ';
  }

  @override
  String slashCommandGoalEnteredSent(String goal) {
    return 'تم الدخول إلى وضع الهدف وإرسال الهدف كرسالة: $goal';
  }

  @override
  String get slashCommandGoalNeedsText =>
      'وضع الهدف يحتاج إلى نص هدف: اكتب /goal <الهدف>';

  @override
  String get slashCommandGoalNoGoalToClear =>
      'لم يُعيَّن هدف لهذه الجلسة، فلا شيء لمسحه (أرسل /goal <الهدف> للدخول إلى وضع الهدف)';

  @override
  String slashCommandGoalResumed(String goal) {
    return 'تم تفعيل وضع الهدف مع الاحتفاظ بالهدف الحالي: $goal (أرسل /goal <هدف جديد> لاستبداله، أو /goal clear لمسحه)';
  }

  @override
  String get slashCommandHelpNotice =>
      'اكتب / لاختيار أمر؛ أوامر الأوضاع تغيّر مجموعة الأدوات في الجولات التالية.';

  @override
  String get slashCommandHelpSubtitle => 'اعرض جميع أوامر الشرطة المائلة';

  @override
  String get slashCommandHelpTitle => 'مساعدة';

  @override
  String get slashCommandListSeparator => '، ';

  @override
  String get slashCommandMoreIndicator => ' إلخ';

  @override
  String get slashCommandPlanSwitched =>
      'تم التبديل إلى وضع الخطة: بحث فقط، وإعداد خطة خطوة بخطوة، دون المساس بالمخرجات';

  @override
  String get slashCommandReviewStarted => 'تم طلب المراجعة';

  @override
  String get slashCommandReviewSubtitle =>
      'راجع دليل العمل الحالي وأحدث المخرجات';

  @override
  String get slashCommandReviewTitle => 'مراجعة';

  @override
  String slashCommandRunning(String command) {
    return 'جارٍ تنفيذ /$command…';
  }

  @override
  String get slashCommandSendNotSupported =>
      'هذه الصفحة لا تدعم إرسال الرسائل مباشرة';

  @override
  String slashCommandSkillRequested(String name) {
    return 'تم طلب استخدام المهارة: $name';
  }

  @override
  String get slashCommandSkillSubtitle =>
      '/skill <اسم المهارة> — ليتبع المساعد طريقة تلك المهارة';

  @override
  String get slashCommandSkillTitle => 'استخدام مهارة';

  @override
  String get slashCommandSkillUsage =>
      'الاستخدام: /skill <اسم المهارة> (أو اكتب / واختر من اللوحة)';

  @override
  String get slashCommandSkillsNotSupported =>
      'هذه الصفحة لا تدعم فتح لوحة المهارات';

  @override
  String get slashCommandSkillsOpened => 'تم فتح لوحة المهارات';

  @override
  String get slashCommandSkillsSubtitle => 'افتح لوحة المهارات';

  @override
  String get slashCommandSkillsTitle => 'المهارات';

  @override
  String slashCommandSubagentDone(String agent) {
    return 'أكمل الوكيل الفرعي \"$agent\"';
  }

  @override
  String slashCommandSubagentDoneWithSteps(
    String agent,
    int steps,
    String tools,
  ) {
    return 'أكمل الوكيل الفرعي \"$agent\" ($steps خطوات$tools)';
  }

  @override
  String slashCommandSubagentFailed(String error) {
    return 'فشل إرسال الوكيل الفرعي: $error';
  }

  @override
  String get slashCommandSubagentFailedGeneric => 'لم يُكمل الوكيل الفرعي عمله';

  @override
  String slashCommandSubagentIncomplete(String message, String hint) {
    return 'الوكيل الفرعي لم يُكمل: $message$hint';
  }

  @override
  String slashCommandSubagentNoConclusion(String head) {
    return '$head: لم يقدّم خلاصة';
  }

  @override
  String get slashCommandSubagentNotSupported =>
      'هذه الصفحة لا تدعم إرسال الوكلاء الفرعيين';

  @override
  String get slashCommandSubagentSubtitle =>
      '/subagent [agent] <المهمة> — ليقوم نموذج مستقل بالبحث أو المراجعة';

  @override
  String get slashCommandSubagentTitle => 'إرسال وكيل فرعي';

  @override
  String slashCommandSubagentToolsUsed(String tools, String more) {
    return '، مستخدمًا $tools$more';
  }

  @override
  String get slashCommandSubagentUnstructured =>
      'عاد الوكيل الفرعي (نتيجة غير منظمة)';

  @override
  String get slashCommandSubagentUsage =>
      'الاستخدام: /subagent [agent] <المهمة> (بدون وكيل يُستخدم general المدمج)';

  @override
  String slashCommandSubagentWithPreview(String head, String preview) {
    return '$head: $preview';
  }

  @override
  String slashCommandSwitchToModeTitle(String modeTitle) {
    return 'التبديل إلى وضع $modeTitle';
  }

  @override
  String slashCommandSwitchedNoSend(String modeTitle) {
    return 'تم التبديل إلى وضع $modeTitle؛ هذه الصفحة لا ترسل تلقائيًا، والنص باقٍ في مربع الإدخال';
  }

  @override
  String slashCommandSwitchedToMode(String modeTitle, String modeSubtitle) {
    return 'تم التبديل إلى وضع $modeTitle ($modeSubtitle)';
  }

  @override
  String slashCommandSwitchedWithMessage(String modeTitle) {
    return 'تم التبديل إلى وضع $modeTitle وإرسال النص التالي كرسالة';
  }

  @override
  String get slashCommandTeamStarted => 'تم إطلاق فريق الخبراء';

  @override
  String get slashCommandTeamSubtitle =>
      '/team <المهمة> — فريق خبراء (تحليل ← تنفيذ ← تحقق) يتعاون لإنجازها';

  @override
  String get slashCommandTeamTitle => 'فريق الخبراء';

  @override
  String get slashCommandTeamUsage =>
      'الاستخدام: /team <المهمة> (يستخدم فريق الخبراء الجاهز: بحث/تحليل ← تنفيذ ← تحقق)';

  @override
  String get slashCommandTodoRequested => 'تم طلب تحديث قائمة المهام';

  @override
  String get slashCommandTodoSubtitle =>
      'اطلب من المساعد صيانة قائمة المهام الحالية بأدوات المهام';

  @override
  String get slashCommandTodoTitle => 'قائمة المهام';

  @override
  String get slashPaletteSearchHint =>
      'اكتب للبحث في الأوامر أو المهارات أو الوكلاء الفرعيين';

  @override
  String get slashPaletteTitle => 'الأوامر';

  @override
  String get subagentMemberAnalyze => 'التحليل';

  @override
  String get subagentMemberImplement => 'التنفيذ';

  @override
  String get subagentMemberModify => 'التعديل';

  @override
  String get subagentMemberResearch => 'البحث';

  @override
  String get subagentMemberReview => 'المراجعة';

  @override
  String get subagentPresetAnalyze => 'تحليل عكسي';

  @override
  String get subagentPresetImplement => 'تنفيذ';

  @override
  String get subagentPresetPatch => 'تصحيح';

  @override
  String get subagentPresetResearch => 'بحث';

  @override
  String get subagentPresetReview => 'مراجعة';

  @override
  String get subagentTeamApkName => 'فريق خبراء الهندسة العكسية';

  @override
  String get subagentTeamDevName => 'فريق خبراء التطوير';

  @override
  String subagentTeamWaitsFor(String names) {
    return '(بانتظار $names)';
  }

  @override
  String get subagentsEnabledSkillsHint =>
      'مثال: so-lab، com.example.pack، مفصولة بفواصل';

  @override
  String get subagentsEnabledSkillsLabel => 'المهارات المفعّلة (اختياري)';

  @override
  String get subagentsEnabledSkillsNote =>
      'إذا حدّدتَ مهارات، تُذكر بالاسم في موجّه هذا الوكيل الفرعي وتُمنح أدوات قراءة المهارات (get_solab_skill / get_installed_skills)؛ واتركه فارغًا لعدم تفعيل أي مهارة. المهارات مجرد اقتراحات لسير العمل، ولا تتجاوز حدود القراءة فقط أو الموافقة.';

  @override
  String get taskStatusAnalyzed => 'تم التحليل';

  @override
  String get taskStatusBuilt => 'تمت إعادة البناء';

  @override
  String get taskStatusCreated => 'تم الإنشاء';

  @override
  String get taskStatusDelivered => 'تم التسليم';

  @override
  String get taskStatusDryRunVerified => 'تم التحقق من الخطة';

  @override
  String get taskStatusFailedRecoverable => 'فشل (قابل للاسترداد)';

  @override
  String get taskStatusFailedTerminal => 'فشل (غير قابل للاسترداد)';

  @override
  String get taskStatusLocated => 'تم التحديد';

  @override
  String get taskStatusModified => 'تم التعديل';

  @override
  String get taskStatusPaused => 'متوقف مؤقتًا';

  @override
  String get taskStatusPlanned => 'تم وضع الخطة';

  @override
  String get taskStatusPrepared => 'جاهز';

  @override
  String get taskStatusSigned => 'تم التوقيع';

  @override
  String get taskStatusVerified => 'تم التحقق';

  @override
  String get taskStatusWaitingConfirmation => 'بانتظار التأكيد';

  @override
  String get themePaletteBlue => 'أزرق أثيري';

  @override
  String get themePaletteCustom => 'مخصص';

  @override
  String get themePaletteDefault => 'أخضر داكن وذهبي';

  @override
  String get themePaletteDocTheme => 'أخضر نعناعي';

  @override
  String get themePaletteGreen => 'أخضر الخيزران';

  @override
  String get themePaletteMonochrome => 'رمادي ورقي';

  @override
  String get themePalettePurple => 'بنفسجي الغسق';

  @override
  String get themePaletteSmokyRose => 'وردي ضبابي';

  @override
  String get themePaletteTerracotta => 'أحمر طيني';

  @override
  String get themePaletteYellow => 'ذهبي كهرماني';

  @override
  String get workflowAiNodeNeedsModel =>
      'تحتاج عقد الذكاء الاصطناعي إلى نموذج: لم يتم تعيين نموذج للمساعد الحالي ولا النموذج الافتراضي العام. اختر نموذج محادثة للمساعد أولًا.';

  @override
  String get workflowCommandNotWired =>
      'تحتاج عقد الأوامر إلى بيئة عزل (sandbox) غير موصولة بعد (ستتوفر في دفعة لاحقة)';

  @override
  String workflowConditionJudged(String output) {
    return 'الحكم $output (تم تمرير نص المصدر كما هو إلى المراحل التالية)';
  }

  @override
  String get workflowEditorClosed => 'تم إغلاق المحرر، ولا يمكن متابعة التوليد';

  @override
  String get workflowEditorNoModel =>
      'لا يوجد نموذج متاح: لم يتم تعيين نموذج محادثة للمساعد ولا النموذج الافتراضي العام. اختر نموذجًا للمساعد الحالي (أو عيّن نموذجًا افتراضيًا).';

  @override
  String get workflowEngineRunCancelled => 'تم إلغاء التشغيل';

  @override
  String workflowGenerateFailed(String error) {
    return 'فشل التوليد: $error';
  }

  @override
  String get workflowGenerateFailedGeneric => 'فشل التوليد';

  @override
  String get workflowGenerationIncomplete =>
      'بنية سير العمل غير مكتملة (لا تحتوي على عقد)';

  @override
  String get workflowGenerationJsonNotObject =>
      'JSON الخاص بسير العمل ليس كائنًا';

  @override
  String get workflowGenerationJsonParseFailed =>
      'تعذّر تحليل JSON الخاص بسير العمل';

  @override
  String get workflowGenerationNoJson =>
      'لم يتم العثور على تعريف سير عمل بصيغة JSON في مخرجات النموذج';

  @override
  String workflowGenerationRetrying(int attempt, int maxRetries) {
    return 'اضطراب في الشبكة، جارٍ إعادة المحاولة ($attempt/$maxRetries)…';
  }

  @override
  String workflowGenerationValidationFailed(String message) {
    return 'فشل التحقق من سير العمل المُولَّد: $message';
  }

  @override
  String workflowHttpInvalidUrl(String url) {
    return 'رابط HTTP غير صالح: $url';
  }

  @override
  String get workflowHttpNoUrl => 'عقدة HTTP لا تحتوي على URL مُعد';

  @override
  String get workflowNoModelAvailable => 'لا يوجد نموذج محادثة متاح حاليًا';

  @override
  String workflowStepLimitExceeded(int maxSteps) {
    return 'تجاوز تنفيذ العقد حد $maxSteps من الخطوات وتم إيقافه (تحقق مما إذا كان المخطط يحتوي على حلقة أو تفرع مفرط)';
  }

  @override
  String workflowValidationCommandNotWired(String nodeName) {
    return '«$nodeName» عقدة أوامر وتحتاج إلى بيئة عزل (sandbox) غير موصولة في البيئة الحالية';
  }

  @override
  String workflowValidationConditionNoBranch(String nodeName) {
    return 'عقدة الشرط «$nodeName» لم يتم توصيل مخرجها true أو false، وسيتوقف التدفق هنا';
  }

  @override
  String workflowValidationCycle(String name) {
    return 'يوجد حلقة في سير العمل: $name تعود إلى نفسها';
  }

  @override
  String workflowValidationDuplicateNodeId(String id) {
    return 'معرّف العقدة مكرر: $id';
  }

  @override
  String workflowValidationEdgeUnknownNode(String edgeId, String nodeId) {
    return 'يربط الخط $edgeId عقدة غير موجودة ($nodeId)';
  }

  @override
  String get workflowValidationEmptyGraph => 'لا توجد أي عقد في سير العمل';

  @override
  String workflowValidationMissingConfig(String nodeName, String configKey) {
    return '«$nodeName» لم يتم تعبئة «$configKey» فيها بعد';
  }

  @override
  String get workflowValidationMissingStart => 'سير العمل يفتقد عقدة «البداية»';

  @override
  String workflowValidationMultipleStart(int count) {
    return 'توجد $count من عقد «البداية»، وستشغّل كل منها سلسلتها الخاصة';
  }

  @override
  String workflowValidationNoInputPort(String nodeName, String port) {
    return 'العقدة «$nodeName» لا تملك منفذ إدخال $port';
  }

  @override
  String workflowValidationNoOutputPort(String nodeName, String port) {
    return 'العقدة «$nodeName» لا تملك منفذ إخراج $port';
  }

  @override
  String workflowValidationSelfEdge(String edgeId, String nodeName) {
    return 'يربط الخط $edgeId العقدة «$nodeName» بنفسها';
  }

  @override
  String workflowValidationUnreachableNode(String nodeName) {
    return 'لا يمكن الوصول إلى «$nodeName» من عقدة البداية، ولن تُنفَّذ عند التشغيل';
  }

  @override
  String get workspaceEnvDependencyBinutilsTitle => 'تحليل الثنائيات';

  @override
  String get workspaceEnvDependencyBuildDetail =>
      '‏GCC · ‏G++ · ‏make (نحو 300MB، للوحدات الأصلية وأدوات C الصغيرة)';

  @override
  String get workspaceEnvDependencyBuildTitle => 'التجميع المحلي';

  @override
  String get workspaceEnvDependencyJavaDetail =>
      '‏java · ‏javac (نحو 200MB، لبناء JVM/Gradle)';

  @override
  String get workspaceEnvDependencySearchTitle => 'البحث في الكود';

  @override
  String workspaceEnvRootfsMissing(String path) {
    return 'دليل rootfs غير موجود:\n$path\nيرجى تثبيت بيئة Linux أو إعادة تثبيتها من «البيئة» أعلاه أولًا.';
  }

  @override
  String get workspaceSettingsApkSection => 'إعدادات APK';

  @override
  String get workspaceSettingsApkWorkbenchSettings => 'إعدادات منصة عمل APK';

  @override
  String get workspaceSettingsApkWorkbenchSubtitle =>
      'تجاوز التوقيع الافتراضي · ‏FieldRefs · مكتبة القواعد · تنظيم الذاكرة';

  @override
  String get workspacesPageAppPrivateDirUnset =>
      'الدليل الخاص بالتطبيق (غير محدد)';

  @override
  String get workspacesPageMountLinuxEnv => 'تحميل بيئة Linux (وضع الحماية)';

  @override
  String get workspacesPageWorkDirLabel => 'دليل العمل';

  @override
  String get urlGuardUnsupportedScheme => 'يُسمح فقط بروابط http و https';

  @override
  String get urlGuardMissingHost => 'الرابط لا يحتوي على اسم مضيف';

  @override
  String urlGuardBlockedHost(String host) {
    return 'الوصول إلى المضيف المحلي أو الداخلي محظور: $host';
  }

  @override
  String urlGuardUnresolvableHost(String host) {
    return 'تعذّرت ترجمة اسم المضيف: $host';
  }

  @override
  String urlGuardNonPublicAddress(String address) {
    return 'الوصول إلى عنوان غير عام محظور: $address';
  }

  @override
  String get urlGuardRedirectDowngrade =>
      'إعادة التوجيه من https إلى http محظورة';

  @override
  String workflowHttpTooManyRedirects(int count) {
    return 'تجاوزت إعادة توجيه HTTP الحد الأقصى ($count)';
  }

  @override
  String get userErrorUnexpected => 'حدث خطأ غير متوقع';

  @override
  String get userErrorNetwork => 'تعذّر الاتصال بالشبكة';

  @override
  String get userErrorTimeout => 'انتهت مهلة العملية';

  @override
  String get userErrorFileAccess => 'تعذّر الوصول إلى الملف';

  @override
  String get userErrorInvalidData => 'البيانات غير صالحة أو تالفة';

  @override
  String get userErrorDetails => 'التفاصيل';

  @override
  String get toolDisplayDenied => 'رفضتَ تنفيذ هذه الأداة';

  @override
  String get toolDisplayApprovalUnavailable =>
      'لا توجد قناة موافقة متاحة لهذا الطلب';

  @override
  String get toolDisplayAskCancelled => 'أُلغي طلب السؤال';

  @override
  String get toolDisplaySubagentAborted => 'أوقفتَ تشغيل الوكيل الفرعي';

  @override
  String get toolDisplayMemoryEmpty => 'محتوى الذاكرة لا يمكن أن يكون فارغًا';

  @override
  String get toolDisplayCancelled => 'أُلغيت العملية';

  @override
  String get toolDisplayFailed => 'فشلت الأداة';
}
