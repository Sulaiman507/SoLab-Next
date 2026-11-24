import '../../../core/services/local_tools/local_tool_names.dart';
import '../../../utils/keyword_match.dart';
import 'apk_agent_policy.dart';

/// 根据用户目标选择最小的 APK 分析分区和工具集合。
class ApkTaskRouter {
  const ApkTaskRouter._();

  /// 全部轨道的定义（关键词组 + 技能 + 工具面 + 知识主题）——单一来源。
  ///
  /// 关键词只决定「建议」：模型可凭 route 返回的 trackMenu 自选任意轨道
  /// （route 的 track 参数）。新增轨道时只改这里一处——建议、菜单、覆盖
  /// 守卫三处同源，不再各自复制关键词组。
  static const List<_ApkTrackDef> _trackDefs = <_ApkTrackDef>[
    _ApkTrackDef(
      name: 'Ad handling',
      skill: 'apk_ad_review',
      sections: ['decision', 'ads', 'components'],
      tools: [
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.dexXref,
        LocalToolNames.smaliRead,
        LocalToolNames.soAnalyze,
        LocalToolNames.apkPatchDex,
        LocalToolNames.apkPatchDexStrings,
        LocalToolNames.apkPatchManifest,
        LocalToolNames.runTaskCommand,
      ],
      keywords: [
        'ads',
        'ad',
        'banner',
        'Splash',
        'splash',
        'rewarded',
        'interstitial',
        'Feed',
        'Native ads',
        'advert',
        'native ad',
        '广告',
        '开屏',
        '信息流',
        '原生广告',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'إعلانات',
        'إعلان',
        'بانر',
        'شاشة البداية',
        'إعلان مكافأة',
        'إعلان بيني',
        'إعلانات أصلية',
        'إزالة الإعلانات',
        'احذف الإعلانات',
      ],
      knowledgeTopics: ['广告', '定位', '工具'],
    ),
    _ApkTrackDef(
      name: 'Premium & detection',
      skill: 'apk_change_plan',
      sections: ['decision', 'ads'],
      tools: [
        LocalToolNames.apkReport,
        LocalToolNames.apkAnalyzeWorkspace,
        // B 类固定链入口：字段状态定位（FIELD_STATE_LOCATE）是本轨道
        // 的首选执行路径——此前 preferredTools 从不含它，端内 Agent
        // 点名也不注入（复测实测 5 轮 unknown_function）。
        LocalToolNames.runTaskCommand,
        LocalToolNames.soAnalyze,
      ],
      keywords: [
        'Premium',
        'Benefits',
        'vip',
        'svip',
        'premium',
        'member',
        'membership',
        'pro',
        'Subscription',
        'subscription',
        'Expiry',
        'Expired',
        'expiry',
        'lifetime',
        '会员',
        '权益',
        '订阅',
        '到期',
        '过期',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'عضوية',
        'عضو مميز',
        'برو',
        'اشتراك',
        'انتهاء الاشتراك',
        'مدى الحياة',
        'فتح العضوية',
        'التحقق من العضوية',
      ],
      knowledgeTopics: ['会员', '检测', '定位'],
    ),
    _ApkTrackDef(
      name: 'Packet capture & network detection',
      skill: 'apk_change_plan',
      sections: ['decision'],
      tools: [LocalToolNames.apkReport, LocalToolNames.soAnalyze],
      keywords: [
        'Packet capture',
        'Proxy',
        'Certificate',
        'MITM',
        'vpn',
        'proxy',
        'pinning',
        'mitm',
        'ssl',
        'tls',
        'certificate',
        '抓包',
        '代理',
        '证书',
        '中间人',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'التقاط الحزم',
        'التقاط الشبكة',
        'وكيل',
        'شهادة',
        'هجوم الوسيط',
        'تثبيت الشهادة',
        'بروكسي',
        'شبكة',
      ],
      knowledgeTopics: ['抓包', '代理', '证书', '定位'],
    ),
    _ApkTrackDef(
      name: 'Crypto implementation review',
      sections: ['decision'],
      tools: [
        LocalToolNames.soAnalyze,
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.dexXref,
      ],
      keywords: [
        'Encryption',
        'Decryption',
        'crypto',
        'cipher',
        'aes',
        'rsa',
        'Signature verification',
        '加密',
        '解密',
        '签名校验',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'تشفير',
        'فك التشفير',
        'شفرة',
        'التحقق من التوقيع',
        'خوارزمية',
      ],
      knowledgeTopics: ['加密', '解密', 'JNI', '定位'],
    ),
    _ApkTrackDef(
      name: 'Environment & screen policy review',
      sections: ['decision', 'components'],
      tools: [
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.dexXref,
        LocalToolNames.smaliRead,
        LocalToolNames.soAnalyze,
      ],
      keywords: [
        'vpn',
        'Proxy detection',
        'Emulator',
        'Virtual machine',
        'Device detection',
        'Screenshot',
        'Screen recording',
        'screen capture',
        'media projection',
        '代理检测',
        '模拟器',
        '虚拟机',
        '设备检测',
        '截屏',
        '录屏',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'كشف الوكيل',
        'محاكي',
        'جهاز وهمي',
        'كشف الجهاز',
        'لقطة شاشة',
        'تسجيل الشاشة',
        'التقاط الشاشة',
      ],
      knowledgeTopics: ['设备检测', '屏幕策略', '定位'],
    ),
    _ApkTrackDef(
      name: 'UI & login flow review',
      sections: ['decision', 'components'],
      tools: [
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.dexXref,
        LocalToolNames.smaliRead,
      ],
      keywords: [
        'Announcement',
        'Popup',
        'Update',
        'Login',
        'Login page',
        'Forced update',
        'dialog',
        'update',
        'login',
        '公告',
        '弹窗',
        '更新',
        '登录',
        '登录页',
        '强制更新',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'إشعار',
        'نافذة منبثقة',
        'تحديث',
        'تسجيل الدخول',
        'صفحة الدخول',
        'تحديث إجباري',
        'تسجيل دخول',
      ],
      knowledgeTopics: ['公告', '弹窗', '更新', '登录', '定位'],
    ),
    _ApkTrackDef(
      name: 'Hardening & runtime payload review',
      sections: ['summary', 'files'],
      tools: [
        LocalToolNames.apkAnalyzeWorkspace,
        LocalToolNames.soAnalyze,
        LocalToolNames.dexSearch,
        LocalToolNames.file,
      ],
      keywords: [
        'Unpacking',
        'Hardening',
        'Packer',
        'packer',
        'packed',
        'unpack',
        'shell',
        '脱壳',
        '加固',
        '壳',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'فك التغليف',
        'تحصين',
        'تغليف',
        'حماية',
        'تحميل ديناميكي',
      ],
      knowledgeTopics: ['加固壳', '动态加载', 'SO', '定位'],
    ),
    _ApkTrackDef(
      name: 'Components & permissions',
      skill: 'apk_permission_review',
      sections: ['decision', 'permissions', 'components'],
      tools: [LocalToolNames.apkPatchManifest],
      keywords: [
        'Permissions',
        'Components',
        'manifest',
        'Export',
        '权限',
        '组件',
        '导出',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'أذونات',
        'صلاحيات',
        'مكونات',
        'البيان',
        'تصدير',
      ],
      knowledgeTopics: ['权限', '组件', '修改计划'],
    ),
    _ApkTrackDef(
      name: 'APK slimming',
      skill: 'apk_cleanup_review',
      sections: ['decision', 'files'],
      tools: [
        LocalToolNames.file,
        LocalToolNames.apkRebuild,
        LocalToolNames.apkSign,
      ],
      keywords: [
        'Slimming',
        'Size',
        'abi',
        'Resources',
        '精简',
        '瘦身',
        '体积',
        '资源',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'تصغير',
        'تقليص الحجم',
        'حجم التطبيق',
        'الموارد',
        'تقليص',
      ],
      knowledgeTopics: ['精简', '引用分析', 'SO'],
    ),
    _ApkTrackDef(
      name: 'Signature & verification',
      skill: 'apk_verify_patch',
      sections: ['summary', 'components'],
      tools: [
        LocalToolNames.apkReport,
        LocalToolNames.apkSignatureBypass,
        LocalToolNames.apkSign,
        LocalToolNames.runTaskCommand,
      ],
      keywords: [
        'Signature',
        'Install',
        'Crash',
        'Launch',
        '签名',
        '安装',
        '闪退',
        '崩溃',
        '启动',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'توقيع',
        'تثبيت',
        'تعطل',
        'انهيار',
        'ينهار',
        'عند الفتح',
        'عند الإقلاع',
        'تحقق',
        'إزالة التحقق',
        'تجاوز التحقق',
        'فحص التوقيع',
        'توقيع غير صالح',
      ],
      knowledgeTopics: ['签名', '验证', '加固', '去签'],
    ),
    _ApkTrackDef(
      name: 'Reverse engineering & obfuscation locating',
      skill: 'apk_reverse_playbook',
      sections: ['decision'],
      tools: [
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.smaliRead,
        LocalToolNames.dexXref,
        LocalToolNames.jadxDecompile,
        LocalToolNames.stringScan,
        // 字段状态定位固定链入口（同「会员与检测」轨道：缺失会让端内
        // Agent 永远收不到 B 类链声明）。
        LocalToolNames.runTaskCommand,
      ],
      keywords: [
        'Reverse engineering',
        'Decompilation',
        'Obfuscation',
        'Code locating',
        'Method locating',
        'Field locating',
        'reverse',
        'decompile',
        'obfuscation',
        '逆向',
        '反编译',
        '混淆',
        '代码定位',
        '方法定位',
        '字段定位',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'هندسة عكسية',
        'تفكيك',
        'فك التجميع',
        'تعمية',
        'تشويش',
        'تحديد الكود',
        'تحديد الدوال',
        'تحديد الحقول',
        'عكسي',
      ],
      knowledgeTopics: ['逆向', '混淆', '定位'],
    ),
    // —— 非 APK 轨道（兑现 runtime guide 承诺的六类意图路由）——
    // 关键词刻意收窄：'so'/'dart' 等裸短词会误匹配英文子串，一律用带边界
    // 的 token（.so 后缀/中文词），宁可少命中交给基础分析兜底也不误路由。
    _ApkTrackDef(
      name: 'SO analysis',
      // 2026-09-14：SO 轨道此前无技能绑定——三个 SO 方法论技能（符号恢复/
      // 结构体恢复/模拟执行预验证）来自 reverse-skills（MIT）改写，作为
      // 轨道默认技能激活；正文按需 get_solab_skill 读取。
      skills: [
        'apk_symbol_recovery',
        'apk_struct_recovery',
        'apk_emulation_verify',
      ],
      sections: <String>[],
      tools: [
        LocalToolNames.soAnalyze,
        // SO 补丁写回工具：so_analyze 的写侧对应物，漏推荐会让 SO 修改
        // 意图永远拿不到工具声明（tier2 覆盖守卫拦截项）。
        LocalToolNames.soPatchIntoApk,
        // Frida 动态插桩：registry 已声明它属于 soAnalysis/dexNative 轨
        // （local_tool_registry.dart:391），但首选工具里一直没有它 —— 又是
        // 一个 tier2 覆盖缺口：不推荐则端内 Agent 永远收不到 frida 的声明
        // （与 run_task_command 事故同型，2026-09-29 覆盖守卫实测捕获）。
        LocalToolNames.frida,
      ],
      keywords: [
        '.so',
        'SO file',
        'SO library',
        'native',
        'elf',
        'Dynamic library',
        'so文件',
        'so库',
        '动态库',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'ملف so',
        'مكتبة so',
        'مكتبة ديناميكية',
        'مكتبة أصلية',
      ],
      knowledgeTopics: ['SO', 'Rizin', '定位'],
    ),
    _ApkTrackDef(
      name: 'Flutter reverse engineering',
      skill: 'apk_flutter_locate',
      sections: <String>[],
      tools: [LocalToolNames.soAnalyze],
      keywords: ['flutter', 'libapp', 'blutter'],
      knowledgeTopics: ['Flutter', 'Blutter', 'SO'],
    ),
    _ApkTrackDef(
      name: 'File operations',
      sections: <String>[],
      tools: [LocalToolNames.file],
      keywords: [
        'File management',
        'File operations',
        'extract',
        'compress',
        'zip',
        'Working directory',
        '文件管理',
        '文件操作',
        '解压',
        '压缩',
        '工作目录',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'فلاتر',
        'دارت',
        // 阿拉伯语关键词（2026-11-24 审计 C1）。
        'إدارة الملفات',
        'عمليات الملفات',
        'فك الضغط',
        'ضغط',
        'مجلد العمل',
        'تصدير',
        'ملفات',
      ],
      knowledgeTopics: ['文件', '工作目录'],
    ),
  ];

  /// 基础分析兜底轨道（无关键词命中时用；也在菜单里，可自选）。
  static const _ApkTrackDef _basicAnalysisDef = _ApkTrackDef(
    name: 'Basic analysis',
    skill: 'apk_base_analysis',
    sections: ['decision'],
    tools: [LocalToolNames.apkReport],
    keywords: <String>[],
    knowledgeTopics: ['分析', '定位', '工具'],
  );

  /// 全部轨道菜单（供模型自选；顺序与定义顺序一致，末尾是基础分析兜底）。
  static List<Map<String, dynamic>> _trackMenu() => <Map<String, dynamic>>[
    for (final def in _trackDefs) def.toMap(),
    _basicAnalysisDef.toMap(),
  ];

  /// 按精确名找轨道（不区分大小写、忽略首尾空白）；对不上返回 null。
  // 2026-11-24 审计 M5：统一 &/and 与空白再比对——'Premium and detection'
  // 与 'Premium & detection' 是同一轨道；此前只有精确匹配，模型一写错
  // 就静默回落到关键字建议而不自知。
  static String _normalizeTrackName(String name) => name
      .trim()
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static _ApkTrackDef? _findTrack(String name) {
    final wanted = _normalizeTrackName(name);
    if (wanted.isEmpty) return null;
    for (final def in _trackDefs) {
      if (_normalizeTrackName(def.name) == wanted) return def;
    }
    if (_normalizeTrackName(_basicAnalysisDef.name) == wanted) {
      return _basicAnalysisDef;
    }
    return null;
  }

  static Map<String, dynamic> route(
    String goal, {
    String? track,
    ApkExecutionMode? boundaryOverride,
  }) {
    final query = goal.trim().toLowerCase();
    // 边界按钮一旦设定就压过关键字判定；未设定时走原来的 executionModeFor。
    final executionMode =
        boundaryOverride ?? ApkAgentPolicy.executionModeFor(goal);

    // 模型自选轨道：名字对上就直接用该轨道，关键字建议不再参与；
    // 名字对不上时回落到关键字建议（不报错、不空转）。
    final selected = _findTrack(track ?? '');
    final List<Map<String, dynamic>> tracks;
    final String trackSelection;
    if (selected != null) {
      tracks = <Map<String, dynamic>>[selected.toMap()];
      trackSelection = 'model';
    } else {
      final suggested = <Map<String, dynamic>>[];
      for (final def in _trackDefs) {
        if (_containsAny(query, def.keywords)) suggested.add(def.toMap());
      }
      if (suggested.isEmpty) suggested.add(_basicAnalysisDef.toMap());
      tracks = suggested;
      trackSelection = 'suggested';
    }

    return {
      'goal': goal,
      'executionMode': executionMode.name,
      'allowedBoundary': switch (executionMode) {
        ApkExecutionMode.reportOnly => 'Read only existing facts and output a report; do not start any modification or artifact flow.',
        // F-47（2026-10-04）：这里只陈述**授权**，不断言工具面事实——写工具
        // 实际都已下发且带完整 schema（真机 v8 D12：同轮 get_solab_tool_map
        // (filter=write) 列出 11 个写工具全 declaredNow:true），旧文案「未下发」
        // 会让人误答「我现在没有改包工具」。能力清单以 get_solab_tool_map 为
        // 单一事实源。
        // 2026-11-24 审计 M1：未设边界时不写「not authorized」——路由本身
        // 不执行该限制，真正的授权属于边界按钮；此处只陈述目标范围。
        ApkExecutionMode.analyzeOnly =>
          boundaryOverride != null
              ? 'This conversation is read-only by the user\'s boundary setting: only analyze and output conclusions; do not preview or execute any modification. Write tools (write-back/signing/signature bypass) are not declared to you. To modify the package, the user must switch the APK boundary to modify with the boundary button above the input; do not try to escalate by re-running route_task.'
              : 'This goal is analysis mode: only analyze and output conclusions; do not preview or execute any modification.'
                  'Write tools are declared to you, but this goal does not ask for modification — to modify, re-run route_task with a goal that mentions modification/writing/backfill/repackaging/signing.',
        ApkExecutionMode.modify => 'You may perform the modifications the user explicitly requested, based on evidence, and produce artifacts.',
      },
      'tracks': tracks,
      'trackSelection': trackSelection,
      // 2026-11-24 审计 M5：track 指名但查无此轨道时明确告知模型——
      // 此前静默回落到关键字建议，模型无从知道它要的轨道不存在。
      if (track != null &&
          track.trim().isNotEmpty &&
          selected == null)
        'trackUnknown': track.trim(),
      'trackMenu': _trackMenu(),
      'trackChoiceNote':
          'The tracks above are a keyword suggestion, not a decision. Judge them against the goal yourself: if the suggestion fits, proceed; if another track in trackMenu fits the goal better, re-call route_task with track=<exact track name> and follow that track\'s tools and skills instead. Do not follow a mismatched suggestion.',
      'executiveSummary':
          'Candidate directions for this run: ${tracks.map((track) => track['name']).join(', ')}. Directions and tools are not in a fixed order; the most discriminating evidence in the current artifacts decides the next step.',
      'actionPlan': [
        for (final track in tracks)
          {
            'name': track['name'],
            'skill': track['skill'],
            'reportSections': track['reportSections'],
            'preferredTools': track['preferredTools'],
            'knowledgeTopics': track['knowledgeTopics'],
          },
      ],
      'confirmMode': 'batch',
      'decisionPolicy': {
        'version': ApkAgentPolicy.version,
        'mode': 'evidence_driven_composition',
        'rules': [
          'Break the goal into falsifiable hypotheses; each time pick the cheapest tool that best discriminates between hypotheses; preferredTools are only candidates, not a mandatory chain.',
          'DEX, Flutter, native, resources, and existing artifacts can each start and finish independently, or be combined freely; call route_task first unless the goal already contains an exact locator (qualifiedId, VA, or file path), in which case verify it directly without re-running prerequisite flows.',
          'One direct piece of evidence settles it: the target function body or field data flow clearly expresses the target behavior. Without direct evidence, cross-confirm with two independent indirect sources.',
          'Only keep reading new results when they can change the conclusion, candidate ranking, or patch approach; otherwise stop exploring.',
        ],
      },
      'evidenceRoutes': [
        {
          'name': 'String or resource anchors',
          'canStartAlone': true,
          // 2026-11-24 审计次要项：工具列表只写裸工具名；调用形态放
          // exampleCalls（此前 'so_analyze(search/xref)' 不是工具名，
          // 且 xref 根本不是 so_analyze 的动作——用 rz_xrefs）。
          'tools': [
            LocalToolNames.dexSearch,
            LocalToolNames.stringScan,
            LocalToolNames.soAnalyze,
          ],
          'exampleCalls': [
            'so_analyze(action="search")',
            'so_analyze(action="rz_xrefs")',
          ],
          'produces': ['String users', 'Object pool offsets', 'Resource-to-code references'],
        },
        {
          'name': 'Structure & data flow',
          'canStartAlone': true,
          'tools': [
            LocalToolNames.classOutline,
            LocalToolNames.dexXref,
            'analyzer_find_field_usage',
            LocalToolNames.smaliRead,
          ],
          'produces': ['Field readers/writers', 'Call relationships', 'Return types & real branches'],
        },
        {
          'name': 'Flutter & native semantics',
          'canStartAlone': true,
          // 2026-11-24 审计次要项：同上——只写裸工具名。
          'tools': [LocalToolNames.soAnalyze],
          'produces': ['Function VA', 'Field read/write chains', 'Constant evidence', 'Object pool references', 'Callers'],
        },
        {
          'name': 'Artifact or comparison diffs',
          'canStartAlone': true,
          'tools': [LocalToolNames.file, LocalToolNames.apkReport],
          'produces': ['Current artifact facts', 'Version differences', 'Existing precise locators'],
        },
      ],
      'antiObfuscationPolicy': [
        'Names are only weak clues; short class names, anonymous closures, and same-named functions must be distinguished by file, function address, signature, field shape, and call site.',
        'When a name search fails, switch to string usage, resource IDs, constants, return types, field READ/WRITE, call graphs, or object-pool references; do not keep rewording the same keyword.',
        'Different tools produce different projections of the same program; their text need not match. First map the identities of APK entries, DEX qualifiedIds, ELF VAs, and Dart functionVas, then compare behavior.',
      ],
      'conflictPolicy': [
        'The function body or field data flow of the current file outranks cached reports and name rules.',
        'Evidence from a precise locator outranks package names, SDK names, and keyword hits.',
        'When two strong pieces of evidence conflict, keep both hypotheses and pick a third independent observation; never force a decision by majority vote or fixed preference.',
        'When old artifacts conflict with the current APK, check fingerprints and versions first; do not mistake different builds for a logic contradiction.',
      ],
      'executionOrder': [
        'route_task only provides candidate evidence routes and does not lock execution order; if the user or existing artifacts already give a precise locator, start directly with the matching verification tool.',
        'When context is insufficient, read the smallest report section; when partial evidence already exists, do not re-run analyze_apk_workspace just for formal completeness.',
        'Any evidence route can run alone; only combine it with another independent route when the result does not discriminate between hypotheses.',
        'A Blutter report can be reused directly; when REPORT_NOT_READY, locate first and only analyze when no successful index exists. Cache rules only avoid recomputation; they do not restrict evidence routes.',
        'Before writing, preview only the selected tools; when the user has authorized a precise modification, complete it in one call with dryRun=true+applyAfterPreview=true. For a pure preview, call the returned applyArguments as-is; do not repeat dryRun.',
        'The delivery chain is one pass: analyze -> modify -> sign -> finished artifact; intermediate packages are auto-cleaned once signing lands. If a modification is ineffective, patch directly on top of the previous finished artifact (it is the new base): do not re-run analyze_apk_workspace, do not redo signature compatibility, and do not restart from the original package.',
      ],
      'performanceRule':
          'By default return only the conclusion, locators, key evidence, and the next action that could discriminate between hypotheses. Read tool descriptions on demand; paginate long lists only when the user explicitly asks for an export. About ${ApkAgentPolicy.maxEvidenceTokens} tokens of result text is an anti-runaway cap, not a step budget to use up.',
      'requiredRunStats': ['Tool call count', 'Result token estimate', 'Time spent', 'Final conclusion'],
      if (tracks.any((track) => track['name'] == 'Ad handling') &&
          tracks.any((track) => track['name'] == 'Premium & detection'))
        'dualTargetPolicy': {
          'shared': [
            LocalToolNames.routeTask,
            LocalToolNames.apkProjectInfo,
            LocalToolNames.apkReport,
            'One Blutter analyze/index per APK',
          ],
          // 2026-11-24 审计次要项：调用形态不是工具名——放 exampleCalls。
          'sharedExampleCalls': [
            'get_current_apk_report(section="decision")',
          ],
          'separate': ['Premium locate/verify', 'Ads locate/verify'],
          'merge': 'Merge verified changes within the same SO/DEX into a single build/write-back/sign.',
        },
      'resourceFlow': [
        'Instruction injection is provided automatically by the app; stable memory and past conversations are read via runtime tools by task relevance.',
        'The APK world book and user-installed skills are read proactively via get_apk_knowledge/get_installed_skills using knowledgeTopics.',
        'The world book stores reusable knowledge and flows; it is not copied to other storage and is not auto-injected in full. Skills only add explanation; they do not change tool permissions or confirmation boundaries.',
        'Reports and tool results are the current facts of the APK; only call single-point locating when evidence is missing.',
      ],
      'repackPolicy': [
        'Merge all same-kind DEX modifications into a single patch_apk_dex_methods call.',
        'File operations only handle confirmed targets inside the current working directory.',
        'Manifest, DEX, and SO operations keep separate previews; they do not auto-chain into an output APK after execution.',
        'When premium and ads both hit the same SO/DEX, share one analysis and merge the verified changes to avoid repeated builds and signing.',
      ],
    };
  }

  /// 词边界规则见 [containsAnyKeyword]（T4.2：三个路由器共用一份实现，
  /// 不再各自复制这段正则）。
  static bool _containsAny(String text, List<String> values) =>
      containsAnyKeyword(text, values);
}

/// 单条轨道的完整定义（关键词组 + 技能 + 工具面 + 知识主题）。
///
/// 关键词只决定「建议」：模型可凭 route 返回的 trackMenu 自选任意轨道
/// （route 的 track 参数）。新增轨道时只改这里一处——建议、菜单、覆盖
/// 守卫三处同源，不再各自复制关键词组。
class _ApkTrackDef {
  const _ApkTrackDef({
    required this.name,
    this.skill,
    this.skills = const <String>[],
    required this.sections,
    required this.tools,
    required this.keywords,
    required this.knowledgeTopics,
  });

  final String name;
  final String? skill;
  final List<String> skills;
  final List<String> sections;
  final List<String> tools;
  final List<String> keywords;
  final List<String> knowledgeTopics;

  /// 与旧 add() 完全一致的轨道条目形状（tracks / trackMenu 共用）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    if (skill != null) 'skill': skill,
    if (skills.isNotEmpty) 'skills': skills,
    'reportSections': sections,
    'preferredTools': tools,
    'knowledgeTopics': knowledgeTopics,
  };
}
