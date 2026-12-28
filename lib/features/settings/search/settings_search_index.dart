import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../l10n/app_localizations.dart';
// ignore: unused_import -- CI regenerates l10n from ARB, shadowing hand getters; local needs it.
import '../../../l10n/app_localizations_theme_settings.dart';
import '../../../l10n/app_localizations_en.dart';
import '../../../l10n/app_localizations_zh.dart';

enum SettingsSearchDestination {
  display,
  colorMode,
  theme,
  themeAdvanced,
  chatDisplay,
  rendering,
  behavior,
  image,
  messageStyle,
  autoRetry,
  haptics,
  background,
  phoneControl,
  assistant,
  providers,
  defaultModel,
  search,
  tts,
  mcp,
  workspace,
  skills,
  quickPhrases,
  instructionInjection,
  worldBook,
  subagents,
  memory,
  networkProxy,
  backup,
  storage,
  scheduledTasks,
  hotkeys,
  stats,
  toolSchemas,
  logs,
  about,
}

extension SettingsSearchDestinationDetails on SettingsSearchDestination {
  String title(AppLocalizations l) => switch (this) {
    SettingsSearchDestination.display => l.settingsPageDisplay,
    SettingsSearchDestination.colorMode => l.settingsPageColorMode,
    SettingsSearchDestination.theme => l.displaySettingsPageThemeSettingsTitle,
    SettingsSearchDestination.themeAdvanced => l.themeAdvancedSettingsPageTitle,
    SettingsSearchDestination.chatDisplay =>
      l.displaySettingsPageChatItemDisplayTitle,
    SettingsSearchDestination.rendering =>
      l.displaySettingsPageRenderingSettingsTitle,
    SettingsSearchDestination.behavior =>
      l.displaySettingsPageBehaviorStartupTitle,
    SettingsSearchDestination.image => l.imageSettingsPageTitle,
    SettingsSearchDestination.messageStyle => l.messageStyleSettingsPageTitle,
    SettingsSearchDestination.autoRetry => l.settingsPageAutoRetry,
    SettingsSearchDestination.haptics =>
      l.displaySettingsPageHapticsSettingsTitle,
    SettingsSearchDestination.background => l.backgroundSettingsTitle,
    SettingsSearchDestination.phoneControl => l.phoneControlTitle,
    SettingsSearchDestination.assistant => l.settingsPageAssistant,
    SettingsSearchDestination.providers => l.settingsPageProviders,
    SettingsSearchDestination.defaultModel => l.settingsPageDefaultModel,
    SettingsSearchDestination.search => l.settingsPageSearch,
    SettingsSearchDestination.tts => l.settingsPageTts,
    SettingsSearchDestination.mcp => l.settingsPageMcp,
    SettingsSearchDestination.workspace => l.settingsPageWorkspace,
    SettingsSearchDestination.skills => l.settingsPageSkills,
    SettingsSearchDestination.quickPhrases => l.settingsPageQuickPhrase,
    SettingsSearchDestination.instructionInjection =>
      l.settingsPageInstructionInjection,
    SettingsSearchDestination.worldBook => l.settingsPageWorldBook,
    SettingsSearchDestination.subagents => l.settingsPageSubagents,
    SettingsSearchDestination.memory => l.settingsPageMemory,
    SettingsSearchDestination.networkProxy => l.settingsPageNetworkProxy,
    SettingsSearchDestination.backup => l.settingsPageBackup,
    SettingsSearchDestination.storage => l.settingsPageChatStorage,
    SettingsSearchDestination.scheduledTasks => l.scheduledTasksTitle,
    SettingsSearchDestination.hotkeys => l.settingsPageHotkeys,
    SettingsSearchDestination.stats => l.settingsPageStatistics,
    SettingsSearchDestination.toolSchemas => l.toolSchemaSettingsPageTitle,
    SettingsSearchDestination.logs => l.settingsPageLogs,
    SettingsSearchDestination.about => l.settingsPageAbout,
  };

  IconData get icon => switch (this) {
    SettingsSearchDestination.display => LucideIcons.monitor,
    SettingsSearchDestination.colorMode => LucideIcons.sunMoon,
    SettingsSearchDestination.theme => LucideIcons.palette,
    SettingsSearchDestination.themeAdvanced => LucideIcons.layers,
    SettingsSearchDestination.subagents => LucideIcons.bot,
    SettingsSearchDestination.chatDisplay => LucideIcons.messageCircle,
    SettingsSearchDestination.rendering => LucideIcons.textInitial,
    SettingsSearchDestination.behavior => LucideIcons.settings2,
    SettingsSearchDestination.image => LucideIcons.image,
    SettingsSearchDestination.messageStyle => LucideIcons.messageSquare,
    SettingsSearchDestination.autoRetry => LucideIcons.refreshCw,
    SettingsSearchDestination.haptics => LucideIcons.vibrate,
    SettingsSearchDestination.background => LucideIcons.activity,
    SettingsSearchDestination.phoneControl => LucideIcons.smartphone,
    SettingsSearchDestination.assistant => LucideIcons.bot,
    SettingsSearchDestination.providers => LucideIcons.boxes,
    SettingsSearchDestination.defaultModel => LucideIcons.heart,
    SettingsSearchDestination.search => LucideIcons.globe,
    SettingsSearchDestination.tts => LucideIcons.volume2,
    SettingsSearchDestination.mcp => LucideIcons.terminal,
    SettingsSearchDestination.workspace => LucideIcons.folderCode,
    SettingsSearchDestination.skills => LucideIcons.wandSparkles,
    SettingsSearchDestination.quickPhrases => LucideIcons.zap,
    SettingsSearchDestination.instructionInjection => LucideIcons.layers,
    SettingsSearchDestination.worldBook => LucideIcons.bookOpen,
    SettingsSearchDestination.memory => LucideIcons.brain,
    SettingsSearchDestination.networkProxy => LucideIcons.ethernetPort,
    SettingsSearchDestination.backup => LucideIcons.database,
    SettingsSearchDestination.storage => LucideIcons.hardDrive,
    SettingsSearchDestination.scheduledTasks => LucideIcons.clock,
    SettingsSearchDestination.hotkeys => LucideIcons.keyboard,
    SettingsSearchDestination.stats => LucideIcons.chartColumnBig,
    SettingsSearchDestination.toolSchemas => LucideIcons.wrench,
    SettingsSearchDestination.logs => LucideIcons.fileText,
    SettingsSearchDestination.about => LucideIcons.info,
  };

  bool get isDisplaySection => switch (this) {
    SettingsSearchDestination.theme ||
    SettingsSearchDestination.themeAdvanced ||
    SettingsSearchDestination.chatDisplay ||
    SettingsSearchDestination.rendering ||
    SettingsSearchDestination.behavior ||
    SettingsSearchDestination.image ||
    SettingsSearchDestination.messageStyle ||
    SettingsSearchDestination.autoRetry ||
    SettingsSearchDestination.haptics ||
    SettingsSearchDestination.background => true,
    _ => false,
  };
}

class SettingsSearchItem {
  SettingsSearchItem({
    required this.id,
    required this.title,
    required this.path,
    required this.destination,
    required this.targetLabel,
    required List<String> alternateTitles,
    required String keywords,
  }) : _title = _normalize(title),
       _alternateTitles = alternateTitles.map(_normalize).toList(),
       _path = _normalize(path.join(' ')),
       _keywords = _normalize(keywords);

  final String id;
  final String title;
  final List<String> path;
  final SettingsSearchDestination destination;
  final String? targetLabel;
  final String _title;
  final List<String> _alternateTitles;
  final String _path;
  final String _keywords;

  IconData get icon => destination.icon;

  int _score(String query, List<String> tokens) {
    var score = _title == query
        ? 1000
        : _title.startsWith(query)
        ? 500
        : 0;
    for (final token in tokens) {
      if (_title.contains(token)) {
        score += 100;
      } else if (_alternateTitles.any((title) => title.contains(token))) {
        score += 70;
      } else if (_keywords.contains(token)) {
        score += 30;
      } else if (_path.contains(token)) {
        score += 10;
      } else {
        return 0;
      }
    }
    return score;
  }
}

/// Small, immutable, in-memory index. Normalize translations once per locale /
/// availability change; typing only scans strings, never providers or widgets.
class SettingsSearchIndex {
  SettingsSearchIndex(
    AppLocalizations l, {
    required TargetPlatform platform,
    bool logsEnabled = false,
    bool dynamicColorSupported = false,
  }) {
    final desktop = switch (platform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      _ => false,
    };
    final en = AppLocalizationsEn();
    final zh = AppLocalizationsZh();
    final hant = AppLocalizationsZhHant();
    final items = <SettingsSearchItem>[];
    void add(
      String id,
      SettingsSearchDestination destination,
      String Function(AppLocalizations) title, {
      String keywords = '',
      bool page = false,
      String? targetLabel,
    }) {
      final path = <String>[
        l.settingsPageTitle,
        if (destination.isDisplaySection ||
            (desktop && destination == SettingsSearchDestination.colorMode))
          l.settingsPageDisplay,
        if (!desktop && destination == SettingsSearchDestination.themeAdvanced)
          l.displaySettingsPageThemeSettingsTitle,
        if (!page) destination.title(l),
      ];
      items.add(
        SettingsSearchItem(
          id: id,
          title: title(l),
          path: path,
          destination: destination,
          targetLabel: targetLabel ?? (page ? null : title(l)),
          alternateTitles: [title(en), title(zh), title(hant)],
          keywords: keywords,
        ),
      );
    }

    add(
      'display',
      SettingsSearchDestination.display,
      (l) => l.settingsPageDisplay,
      page: true,
      keywords: 'display appearance 显示 顯示 外观 外觀 عرض مظهر',
    );
    add(
      'colorMode',
      SettingsSearchDestination.colorMode,
      (l) => l.settingsPageColorMode,
      page: true,
      keywords:
          'dark light system night 黑暗 深色 暗黑 浅色 夜间 夜間 داكن فاتح نظام ليلي الوضع الليلي',
      targetLabel: desktop ? l.settingsPageColorMode : null,
    );
    add(
      'theme',
      SettingsSearchDestination.theme,
      (l) => l.displaySettingsPageThemeSettingsTitle,
      page: true,
      keywords:
          'theme color palette accent 主题 主題 颜色 顏色 配色 自定义 自訂 سمة لون لوحة ألوان تمييز',
      targetLabel: desktop ? l.displaySettingsPageThemeColorTitle : null,
    );
    add(
      'themeAdvanced',
      SettingsSearchDestination.themeAdvanced,
      (l) => l.themeAdvancedSettingsPageTitle,
      page: true,
      keywords: 'layered surface 分层 分層 高级 高級 طبقات سطح متقدم',
      targetLabel: desktop
          ? l.themeAdvancedSettingsPageUseLayeredSurfacesTitle
          : null,
    );
    add(
      'chatDisplay',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageChatItemDisplayTitle,
      page: true,
      keywords:
          'avatar timestamp token 聊天 头像 頭像 时间戳 時間戳 صورة رمزية طابع زمني رمز',
      targetLabel: desktop ? l.displaySettingsPageChatItemDisplayTitle : null,
    );
    add(
      'rendering',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageRenderingSettingsTitle,
      page: true,
      keywords:
          'markdown latex math formula 渲染 数学 數學 公式 代码 代碼 ماركداون لاتكس رياضيات معادلة كود',
      targetLabel: desktop ? l.displaySettingsPageRenderingSettingsTitle : null,
    );
    add(
      'behavior',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageBehaviorStartupTitle,
      page: true,
      keywords: 'startup behavior 启动 啟動 行为 行為 折叠 摺疊 بدء التشغيل سلوك طي',
      targetLabel: desktop ? l.displaySettingsPageBehaviorStartupTitle : null,
    );
    add(
      'image',
      SettingsSearchDestination.image,
      (l) => l.imageSettingsPageTitle,
      page: true,
      keywords: 'image compress quality 图片 圖片 压缩 壓縮 画质 畫質 صورة ضغط جودة',
      targetLabel: desktop ? l.imageSettingsPageTitle : null,
    );
    add(
      'messageStyle',
      SettingsSearchDestination.messageStyle,
      (l) => l.messageStyleSettingsPageTitle,
      page: true,
      keywords:
          'bubble frosted blur glass 气泡 氣泡 毛玻璃 圆角 圓角 消息样式 فقاعة زجاج مصنفر ضبابي زوايا مستديرة نمط الرسائل',
    );
    add(
      'autoRetry',
      SettingsSearchDestination.autoRetry,
      (l) => l.settingsPageAutoRetry,
      page: true,
      keywords:
          'retry timeout error 自动重试 自動重試 失败 失敗 网络 网络错误 إعادة المحاولة مهلة خطأ شبكة',
    );
    if (!desktop) {
      add(
        'haptics',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsSettingsTitle,
        page: true,
        keywords: 'haptic vibration 震动 振动 震動 触感 觸感 اهتزاز لمس',
      );
    }
    if (!desktop) {
      add(
        'background',
        SettingsSearchDestination.background,
        (l) => l.backgroundSettingsTitle,
        page: true,
        keywords:
            'background keep alive notification live activity 后台 後台 保活 灵动岛 靈動島 خلفية إبقاء حي إشعار نشاط مباشر',
      );
    }
    add(
      'assistant',
      SettingsSearchDestination.assistant,
      (l) => l.settingsPageAssistant,
      page: true,
      keywords:
          'assistant system prompt temperature top p 人设 人設 系统提示词 系統提示詞 助手 مساعد موجه نظام شخصية حرارة',
    );
    add(
      'providers',
      SettingsSearchDestination.providers,
      (l) => l.settingsPageProviders,
      page: true,
      keywords:
          'provider api key url base endpoint oauth openai claude gemini deepseek 服务商 服務商 供应商 供應商 接口 密钥 密鑰 模型 مزود مفتاح واجهة برمجة رابط نقطة نهاية نموذج',
    );
    add(
      'defaultModel',
      SettingsSearchDestination.defaultModel,
      (l) => l.settingsPageDefaultModel,
      page: true,
      keywords:
          'default model title summary translate ocr compression suggestion 默认 預設 模型 标题 標題 总结 總結 翻译 翻譯 识图 識圖 压缩 壓縮 建议 建議 افتراضي نموذج عنوان ملخص ترجمة تعرف ضغط اقتراح',
    );
    add(
      'search',
      SettingsSearchDestination.search,
      (l) => l.settingsPageSearch,
      page: true,
      keywords:
          'web internet tavily exa brave bing google search 联网 聯網 搜索 搜尋 引擎 ويب إنترنت بحث محرك',
    );
    add(
      'tts',
      SettingsSearchDestination.tts,
      (l) => l.settingsPageTts,
      page: true,
      keywords:
          'tts asr stt speech voice audio recognition whisper 语音 語音 朗读 朗讀 识别 識別 声音 聲音 转文字 تحويل نص إلى كلام كلام صوت قراءة تعرف تحويل كلام إلى نص',
    );
    add(
      'mcp',
      SettingsSearchDestination.mcp,
      (l) => l.settingsPageMcp,
      page: true,
      keywords: 'mcp server tools sse stdio streamable 工具 服务器 伺服器 خادم أدوات',
    );
    add(
      'workspace',
      SettingsSearchDestination.workspace,
      (l) => l.settingsPageWorkspace,
      page: true,
      keywords:
          'workspace sandbox file terminal shell python 工作区 工作區 文件 沙箱 终端 終端 مساحة عمل صندوق رمل ملف طرفية بايثون',
    );
    add(
      'skills',
      SettingsSearchDestination.skills,
      (l) => l.settingsPageSkills,
      page: true,
      keywords: 'skills 技能 مهارات',
    );
    add(
      'quickPhrases',
      SettingsSearchDestination.quickPhrases,
      (l) => l.settingsPageQuickPhrase,
      page: true,
      keywords: 'quick phrase 快捷短语 快捷短語 常用语 常用語 عبارات سريعة شائعة',
    );
    add(
      'instructionInjection',
      SettingsSearchDestination.instructionInjection,
      (l) => l.settingsPageInstructionInjection,
      page: true,
      keywords: 'prompt injection 提示词 提示詞 指令 注入 موجه تعليمات حقن',
    );
    add(
      'worldBook',
      SettingsSearchDestination.worldBook,
      (l) => l.settingsPageWorldBook,
      page: true,
      keywords: 'world book lorebook 世界书 世界書 知识 知識 角色 كتاب العالم معرفة شخصية',
    );
    add(
      'subagents',
      SettingsSearchDestination.subagents,
      (l) => l.settingsPageSubagents,
      page: true,
      keywords:
          'subagent subagents 子代理 子智能体 子智慧體 派发 派發 调研 審核 复核 وكلاء فرعيون إرسال مراجعة تدقيق',
    );
    add(
      'memory',
      SettingsSearchDestination.memory,
      (l) => l.settingsPageMemory,
      page: true,
      keywords: 'memory remember 记忆 記憶 长期 長期 ذاكرة تذكر طويلة',
    );
    if (!kIsWeb && platform == TargetPlatform.android) {
      add(
        'phoneControl',
        SettingsSearchDestination.phoneControl,
        (l) => l.phoneControlTitle,
        page: true,
        keywords:
            'phone control accessibility 手机控制 手機控制 无障碍 無障礙 تحكم بالهاتف إمكانية وصول',
      );
    }
    add(
      'networkProxy',
      SettingsSearchDestination.networkProxy,
      (l) => l.settingsPageNetworkProxy,
      page: true,
      keywords: 'network proxy socks http 网络 網路 代理 端口 埠 شبكة وكيل منفذ',
    );
    add(
      'backup',
      SettingsSearchDestination.backup,
      (l) => l.settingsPageBackup,
      page: true,
      keywords:
          'backup restore export import webdav s3 cloud sync 备份 備份 恢复 還原 导入 匯入 导出 匯出 同步 快照 نسخ احتياطي استعادة تصدير استيراد سحابة مزامنة لقطة',
    );
    if (!desktop) {
      add(
        'storage',
        SettingsSearchDestination.storage,
        (l) => l.settingsPageChatStorage,
        page: true,
        keywords:
            'storage cache cleanup database 存储 儲存 缓存 快取 空间 空間 清理 数据库 資料庫 تخزين ذاكرة مؤقتة تنظيف قاعدة بيانات مساحة',
      );
    }
    if (desktop ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS) {
      add(
        'scheduledTasks',
        SettingsSearchDestination.scheduledTasks,
        (l) => l.scheduledTasksTitle,
        page: true,
        keywords:
            'scheduled timer alarm cron 定时 定時 计划 排程 任务 任務 مجدول مؤقت منبه مهام',
      );
    }
    if (desktop) {
      add(
        'hotkeys',
        SettingsSearchDestination.hotkeys,
        (l) => l.settingsPageHotkeys,
        page: true,
        keywords: 'hotkey shortcut 快捷键 快捷鍵 热键 熱鍵 اختصار لوحة مفاتيح',
      );
    }
    add(
      'stats',
      SettingsSearchDestination.stats,
      (l) => l.settingsPageStatistics,
      page: true,
      keywords: 'statistics token usage 统计 統計 用量 消耗 إحصائيات رموز استهلاك',
    );
    add(
      'toolSchemas',
      SettingsSearchDestination.toolSchemas,
      (l) => l.toolSchemaSettingsPageTitle,
      page: true,
      keywords: 'tool schema json 工具 参数 參數 定义 定義 أداة مخطط معامل تعريف',
    );
    if (!desktop && logsEnabled) {
      add(
        'logs',
        SettingsSearchDestination.logs,
        (l) => l.settingsPageLogs,
        page: true,
        keywords:
            'log debug request flutter context 日志 日誌 调试 偵錯 请求 請求 سجل تصحيح طلب',
      );
    }
    add(
      'about',
      SettingsSearchDestination.about,
      (l) => l.settingsPageAbout,
      page: true,
      keywords: 'about version update 关于 關於 版本 更新 حول إصدار تحديث',
    );

    // Display rows share their localized labels with the navigation anchors.
    add(
      'displaySettingsPageLanguageTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageLanguageTitle,
      keywords:
          'language locale chinese english 语言 語言 中文 英文 简体 简中 繁体 繁中 لغة عربي عربية إنجليزي صيني مبسط تقليدي',
    );
    add(
      'displaySettingsPageAppFontTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageAppFontTitle,
      keywords: 'font typeface 字体 字型 系统字体 خط نوع الخط خط النظام',
      targetLabel: desktop ? l.desktopFontAppLabel : null,
    );
    add(
      'displaySettingsPageCodeFontTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageCodeFontTitle,
      keywords: 'monospace font 等宽 等寬 代码字体 خط أحادي المسافة كود',
      targetLabel: desktop ? l.desktopFontCodeLabel : null,
    );
    add(
      'displaySettingsPageChatFontSizeTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageChatFontSizeTitle,
      keywords: 'font size text scale 字号 字號 文字大小 字体大小 حجم الخط نص',
    );
    add(
      'displaySettingsPageAutoScrollIdleTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageAutoScrollIdleTitle,
      keywords: 'auto scroll 自动滚动 自動捲動 延迟 延遲 تمرير تلقائي تأخير',
    );
    add(
      'displaySettingsPageChatBackgroundMaskTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageChatBackgroundMaskTitle,
      keywords:
          'background wallpaper opacity 背景 壁纸 壁紙 蒙版 透明度 خلفية ورق جدران شفافية قناع',
    );
    add(
      'displaySettingsPageChatInputBackgroundOpacityTitle',
      SettingsSearchDestination.display,
      (l) => l.displaySettingsPageChatInputBackgroundOpacityTitle,
      keywords: 'chat input opacity transparency شفافية مربع الإدخال خلفية',
    );
    add(
      'displaySettingsPageShowUserAvatarTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowUserAvatarTitle,
      keywords: 'user avatar صورة المستخدم الرمزية',
    );
    add(
      'displaySettingsPageShowUserNameTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowUserNameTitle,
      keywords: 'user name اسم المستخدم',
    );
    add(
      'displaySettingsPageShowUserTimestampTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowUserTimestampTitle,
      keywords: 'user timestamp وقت المستخدم التوقيت',
    );
    add(
      'displaySettingsPageShowUserMessageActionsTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowUserMessageActionsTitle,
      keywords: 'message actions إجراءات الرسالة أزرار',
    );
    add(
      'displaySettingsPageChatModelIconTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageChatModelIconTitle,
      keywords: 'model icon أيقونة النموذج',
    );
    add(
      'displaySettingsPageUseNewAssistantAvatarUxTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageUseNewAssistantAvatarUxTitle,
      keywords: 'assistant avatar ux صورة المساعد تجربة',
    );
    add(
      'displaySettingsPageShowModelNameTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowModelNameTitle,
      keywords: 'model name اسم النموذج',
    );
    add(
      'displaySettingsPageShowModelTimestampTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowModelTimestampTitle,
      keywords: 'model timestamp وقت النموذج',
    );
    add(
      'displaySettingsPageShowProviderInChatMessageTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowProviderInChatMessageTitle,
      keywords: 'provider name مزود الخدمة المزود',
    );
    add(
      'displaySettingsPageShowTokenStatsTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowTokenStatsTitle,
      keywords: 'token usage 令牌 消耗 用量 رموز استهلاك',
    );
    add(
      'displaySettingsPageShowTotalTokensTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowTotalTokensTitle,
      keywords:
          'token usage total API finish 累计 整轮 消耗 用量 رموز إجمالي تراكمي استهلاك',
    );
    add(
      'displaySettingsPageShowThinkingCardsTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowThinkingCardsTitle,
      keywords: 'thinking cards بطاقات التفكير الاستدلال',
    );
    add(
      'displaySettingsPageShowToolCardsTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowToolCardsTitle,
      keywords: 'tool cards بطاقات الأدوات',
    );
    add(
      'displaySettingsPageShowProducedFilesTitle',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsPageShowProducedFilesTitle,
      keywords: 'produced files الملفات المنتجة المخرجات',
    );
    add(
      'displaySettingsShowReasoningLevelBadge',
      SettingsSearchDestination.chatDisplay,
      (l) => l.displaySettingsShowReasoningLevelBadge,
      keywords: 'reasoning badge شارة مستوى الاستدلال التفكير',
    );
    add(
      'displaySettingsPageEnableDollarLatexTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageEnableDollarLatexTitle,
      keywords: 'latex dollar 美元符号 公式 لاتكس دولار معادلة',
    );
    add(
      'displaySettingsPageEnableMathTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageEnableMathTitle,
      keywords: 'math latex formulas رياضيات معادلات صيغ',
    );
    add(
      'displaySettingsPageEnableUserMarkdownTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageEnableUserMarkdownTitle,
      keywords: 'user markdown ماركداون المستخدم تنسيق',
    );
    add(
      'displaySettingsPageEnableReasoningMarkdownTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageEnableReasoningMarkdownTitle,
      keywords: 'reasoning markdown ماركداون التفكير الاستدلال',
    );
    add(
      'displaySettingsPageEnableAssistantMarkdownTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageEnableAssistantMarkdownTitle,
      keywords: 'assistant markdown ماركداون المساعد تنسيق',
    );
    add(
      'displaySettingsPageAutoCollapseCodeBlockTitle',
      SettingsSearchDestination.rendering,
      (l) => l.displaySettingsPageAutoCollapseCodeBlockTitle,
      keywords: 'code block threshold lines 代码块 折叠 行数 كتلة كود طي عدد الأسطر',
    );
    if (!desktop) {
      add(
        'displaySettingsPageMobileCodeBlockWrapTitle',
        SettingsSearchDestination.rendering,
        (l) => l.displaySettingsPageMobileCodeBlockWrapTitle,
        keywords: 'code wrap التفاف الكود كتلة برمجية',
      );
    }
    add(
      'displaySettingsPageAutoCollapseThinkingTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageAutoCollapseThinkingTitle,
      keywords: 'collapse thinking طي التفكير تصغير',
    );
    add(
      'displaySettingsPageCollapseThinkingStepsTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageCollapseThinkingStepsTitle,
      keywords: 'collapse steps طي خطوات التفكير',
    );
    add(
      'displaySettingsPageShowToolResultSummaryTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageShowToolResultSummaryTitle,
      keywords: 'tool result summary ملخص نتيجة الأداة',
    );
    add(
      'displaySettingsPageHideToolResultImagesTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageHideToolResultImagesTitle,
      keywords: 'tool image 工具 图片 隐藏 أداة صورة إخفاء',
    );
    add(
      'displaySettingsPageInsertSuggestionOnlyTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageInsertSuggestionOnlyTitle,
      keywords: 'insert suggestion إدراج الاقتراح فقط',
    );
    add(
      'displaySettingsPageCollapseLongUserMessagesTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageCollapseLongUserMessagesTitle,
      keywords:
          'collapse long message threshold 长消息 长文本 折叠 طي رسائل طويلة نص طويل',
    );
    add(
      'displaySettingsPageRegenerateDeleteTrailingMessagesTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageRegenerateDeleteTrailingMessagesTitle,
      keywords: 'regenerate delete إعادة توليد حذف الرسائل التالية',
    );
    add(
      'displaySettingsPageShowRegenerateConfirmDialogTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageShowRegenerateConfirmDialogTitle,
      keywords: 'regenerate confirm تأكيد إعادة التوليد',
    );
    add(
      'displaySettingsPageForkKeepMessageVersionsTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageForkKeepMessageVersionsTitle,
      keywords: 'fork versions تفرع نسخ الرسائل إصدارات',
    );
    add(
      'displaySettingsPageEditAssistantKeepThinkingToolCardsTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageEditAssistantKeepThinkingToolCardsTitle,
      keywords: 'edit keep cards تحرير الاحتفاظ ببطاقات التفكير والأدوات',
    );
    add(
      'displaySettingsPageShowUpdatesTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageShowUpdatesTitle,
      keywords: 'updates notifications التحديثات إشعارات',
    );
    if (!desktop) {
      add(
        'displaySettingsPageKeepScreenOnDuringGenerationTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageKeepScreenOnDuringGenerationTitle,
        keywords: 'keep screen on إبقاء الشاشة مضيئة التوليد',
      );
    }
    add(
      'displaySettingsPageMessageNavButtonsTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageMessageNavButtonsTitle,
      keywords: 'navigation buttons أزرار التنقل بين الرسائل',
    );
    add(
      'displaySettingsPageShowChatListDateTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageShowChatListDateTitle,
      keywords: 'chat list date تاريخ قائمة المحادثات',
    );
    if (!desktop) {
      add(
        'displaySettingsPageKeepSidebarOpenOnAssistantTapTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageKeepSidebarOpenOnAssistantTapTitle,
        keywords: 'sidebar assistant الشريط الجانبي المساعد مفتوح',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageKeepSidebarOpenOnTopicTapTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageKeepSidebarOpenOnTopicTapTitle,
        keywords: 'sidebar topic الشريط الجانبي الموضوع مفتوح',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle',
        SettingsSearchDestination.behavior,
        (l) =>
            l.displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle,
      );
    }
    add(
      'displaySettingsPageNewChatOnAssistantSwitchTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageNewChatOnAssistantSwitchTitle,
      keywords: 'new chat assistant switch محادثة جديدة تبديل المساعد',
    );
    add(
      'displaySettingsPageNewChatAfterDeleteTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageNewChatAfterDeleteTitle,
      keywords: 'new chat delete محادثة جديدة بعد الحذف',
    );
    add(
      'displaySettingsPageNewChatOnLaunchTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageNewChatOnLaunchTitle,
      keywords: 'new chat launch محادثة جديدة عند التشغيل البدء',
    );
    if (!desktop) {
      add(
        'displaySettingsPageEnterToSendTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageEnterToSendTitle,
        keywords: 'enter send إدخال إرسال Enter',
      );
    }
    add(
      'displaySettingsPageLongPasteAsFileTitle',
      SettingsSearchDestination.behavior,
      (l) => l.displaySettingsPageLongPasteAsFileTitle,
      keywords: 'paste clipboard threshold 粘贴 貼上 长文本 长文 لصق حافظة نص طويل',
    );
    if (!desktop) {
      add(
        'displaySettingsPageHapticsGlobalTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsGlobalTitle,
        keywords: 'haptics global اهتزاز عام لمس',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageHapticsIosSwitchTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsIosSwitchTitle,
        keywords: 'haptics switch اهتزاز المفتاح التبديل',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageHapticsOnSidebarTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsOnSidebarTitle,
        keywords: 'haptics sidebar اهتزاز الشريط الجانبي',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageHapticsOnListItemTapTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsOnListItemTapTitle,
        keywords: 'haptics list tap اهتزاز النقر عنصر القائمة',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageHapticsOnCardTapTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsOnCardTapTitle,
        keywords: 'haptics card tap اهتزاز النقر بطاقة',
      );
    }
    if (!desktop) {
      add(
        'displaySettingsPageHapticsOnGenerateTitle',
        SettingsSearchDestination.haptics,
        (l) => l.displaySettingsPageHapticsOnGenerateTitle,
        keywords: 'haptics generate اهتزاز التوليد',
      );
    }

    add(
      'themeSettingsPageUsePureBackgroundTitle',
      SettingsSearchDestination.theme,
      (l) => l.themeSettingsPageUsePureBackgroundTitle,
      keywords: 'pure background خلفية نقية صافية',
    );
    if (!desktop &&
        platform == TargetPlatform.android &&
        dynamicColorSupported) {
      add(
        'themeSettingsPageUseDynamicColorTitle',
        SettingsSearchDestination.theme,
        (l) => l.themeSettingsPageUseDynamicColorTitle,
        keywords: 'dynamic color material you لون ديناميكي',
      );
    }
    if (!desktop && platform == TargetPlatform.android) {
      add(
        'themeSettingsPageImmersiveModeTitle',
        SettingsSearchDestination.theme,
        (l) => l.themeSettingsPageImmersiveModeTitle,
        keywords: 'immersive fullscreen وضع غامر ملء الشاشة',
      );
    }
    add(
      'themeAdvancedSettingsPageUseLayeredSurfacesTitle',
      SettingsSearchDestination.themeAdvanced,
      (l) => l.themeAdvancedSettingsPageUseLayeredSurfacesTitle,
      keywords: 'layered surfaces أسطح طبقات',
    );
    add(
      'themeAdvancedSettingsPageUseLayeredSheetTilesTitle',
      SettingsSearchDestination.themeAdvanced,
      (l) => l.themeAdvancedSettingsPageUseLayeredSheetTilesTitle,
      keywords: 'layered sheet tiles بلاطات أوراق طبقات',
    );
    if (desktop) {
      add(
        'desktopDisplaySettingsTopicPositionTitle',
        SettingsSearchDestination.display,
        (l) => l.desktopDisplaySettingsTopicPositionTitle,
        keywords: 'topic position موضع الموضوع سطح المكتب',
      );
    }
    if (!kIsWeb && platform == TargetPlatform.linux) {
      add(
        'linuxHideTitleBarTitle',
        SettingsSearchDestination.display,
        (l) => l.linuxHideTitleBarTitle,
        keywords: 'linux title bar شريط العنوان لينكس إخفاء',
      );
    }
    if (desktop) {
      add(
        'displaySettingsPageTrayShowTrayTitle',
        SettingsSearchDestination.display,
        (l) => l.displaySettingsPageTrayShowTrayTitle,
        keywords: 'tray icon أيقونة علبة النظام درج',
      );
    }
    if (desktop) {
      add(
        'displaySettingsPageTrayMinimizeOnCloseTitle',
        SettingsSearchDestination.display,
        (l) => l.displaySettingsPageTrayMinimizeOnCloseTitle,
        keywords: 'tray minimize تصغير عند الإغلاق علبة',
      );
    }
    if (desktop) {
      add(
        'desktopShowProviderInModelCapsule',
        SettingsSearchDestination.display,
        (l) => l.desktopShowProviderInModelCapsule,
        keywords: 'provider capsule كبسولة النموذج المزود',
      );
    }
    if (desktop) {
      add(
        'displaySettingsPageAutoSwitchTopicsTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageAutoSwitchTopicsTitle,
        keywords: 'auto switch topics تبديل المواضيع تلقائي',
      );
    }
    if (desktop) {
      add(
        'displaySettingsPageSendShortcutTitle',
        SettingsSearchDestination.behavior,
        (l) => l.displaySettingsPageSendShortcutTitle,
        keywords: 'send shortcut اختصار الإرسال لوحة المفاتيح',
      );
    }
    if (desktop) {
      add(
        'displaySettingsPageAutoScrollEnableTitle',
        SettingsSearchDestination.display,
        (l) => l.displaySettingsPageAutoScrollEnableTitle,
        keywords: 'auto scroll تمرير تلقائي',
      );
    }

    entries = List.unmodifiable(items);
    suggestions = List.unmodifiable([
      for (final id in [
        'providers',
        'theme',
        'displaySettingsPageLanguageTitle',
        'displaySettingsPageChatFontSizeTitle',
        'backup',
        'tts',
      ])
        items.firstWhere((item) => item.id == id),
    ]);
  }

  late final List<SettingsSearchItem> entries;
  late final List<SettingsSearchItem> suggestions;

  List<SettingsSearchItem> search(String text) {
    final query = _normalize(text);
    if (query.isEmpty) return const [];
    final tokens = query.split(' ').toSet().toList();
    final matches = <({SettingsSearchItem item, int score, int order})>[];
    for (var i = 0; i < entries.length; i++) {
      final score = entries[i]._score(query, tokens);
      if (score > 0) matches.add((item: entries[i], score: score, order: i));
    }
    matches.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : a.order.compareTo(b.order);
    });
    return [for (final match in matches) match.item];
  }
}

final _separators = RegExp(r'[\s\-_/·,，。:：]+');

String _normalize(String text) => String.fromCharCodes(
  text.runes.map(
    (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
  ),
).toLowerCase().replaceAll(_separators, ' ').trim();
