import '../../../core/services/local_tools/local_tool_names.dart';
import '../../../utils/keyword_match.dart';
import '../../solab_apk/services/apk_agent_policy.dart';
import '../../solab_apk/services/apk_task_router.dart';
import 'session_mode.dart';

/// 为 Agent 返回当前可用工具、知识和 Skill 的最小任务计划。
class TaskRouter {
  const TaskRouter._();

  static const _apkKeywords = <String>[
    'apk',
    'Installer package',
    'Ad removal',
    'ads',
    'Premium',
    'vip',
    'Unlock',
    'Slimming',
    'Signature',
    'dex',
    'smali',
    'Decompilation',
    'manifest',
    'Permissions',
    'Crash',
    'Encryption',
    'Decryption',
    'vpn',
    'Emulator',
    'Virtual machine',
    'Screenshot',
    'Screen recording',
    'Announcement',
    'Popup',
    'Update',
    'Login',
    'Unpacking',
    'Hardening',
  
      '安装包',
      '去广告',
      '广告',
      '会员',
      '解锁',
      '精简',
      '签名',
      '反编译',
      '权限',
      '闪退',
      '崩溃',
      '加密',
      '解密',
      '模拟器',
      '虚拟机',
      '截屏',
      '录屏',
      '公告',
      '弹窗',
      '更新',
      '登录',
      '脱壳',
      '加固',
      // 阿拉伯语关键词（2026-11-24 审计 C1）：与中英文并列。
      'حزمة',
      'تطبيق',
      'تثبيت',
      'إعلانات',
      'عضوية',
      'فتح',
      'تصغير',
      'توقيع',
      'تفكيك',
      'أذونات',
      'تعطل',
      'انهيار',
      'تشفير',
      'فك التشفير',
      'محاكي',
      'جهاز وهمي',
      'لقطة شاشة',
      'تسجيل الشاشة',
      'إشعار',
      'نافذة منبثقة',
      'تحديث',
      'تسجيل الدخول',
      'فك التغليف',
      'تحصين',
      'تحقق',
      'إزالة التحقق',
      'هندسة عكسية',
      'ملف so',
      'فلاتر',
      'مجلد العمل',
      'إزالة الإعلانات',
      'كشف',
    ];
  static const _flutterKeywords = <String>[
    'flutter',
    'dart',
    'libapp',
    'libflutter',
    'blutter',
    // 阿拉伯语关键词（2026-11-24 审计 C1）。
    'فلاتر',
    'دارت',
  ];
  static const _soKeywords = <String>[
    '.so',
    'SO file',
    'SO library',
    'native',
    'elf',
    'Dynamic library',
    'Cross-references',
    'xref',
  
      'so文件',
      'so库',
      '动态库',
      '交叉引用',
      // 阿拉伯语关键词（2026-11-24 审计 C1）。
      'ملف so',
      'مكتبة so',
      'مكتبة ديناميكية',
      'مرجع متقاطع',
      'مراجع متقاطعة',
    ];
  static const _fileKeywords = <String>[
    'File operations',
    'Working directory',
    'compress',
    'extract',
    'zip',
    'Export',
  
      '文件操作',
      '工作目录',
      '压缩',
      '解压',
      '导出',
      // 阿拉伯语关键词（2026-11-24 审计 C1）。
      'عمليات الملفات',
      'مجلد العمل',
      'ضغط',
      'فك الضغط',
      'تصدير',
      'ملفات',
    ];
  /// 2026-11-24 审计 M15：边界此前只透传给 APK 路由，SO/Flutter/文件/
  /// 闲聊路由里的工具会被 filterDefinitions 静默摘掉而无解释——所有路由
  /// 都附上同一份边界文案（与 promptHint 同源 SessionModePolicy）；
  /// APK 路由自带的更细文案优先保留，不覆盖。
  static Map<String, dynamic> _withBoundary(
    Map<String, dynamic> payload,
    ApkExecutionMode? boundaryOverride,
  ) {
    if (boundaryOverride == null) return payload;
    if (payload.containsKey('allowedBoundary')) return payload;
    return {
      ...payload,
      'allowedBoundary': boundaryOverride == ApkExecutionMode.modify
          ? SessionModePolicy.modifyBoundaryText
          : SessionModePolicy.readOnlyBoundaryText,
    };
  }

  /// 模型自选轨道（track：trackMenu 里的精确轨道名）与用户边界
  /// （boundaryOverride：按钮设定时压过关键字判定）只透传给 APK 路由；
  /// 边界文案则附到所有路由（M15），其它路由不受 track 影响。
  static Map<String, dynamic> route(
    String goal, {
    String? track,
    ApkExecutionMode? boundaryOverride,
  }) {
    final query = goal.trim();
    if (query.isEmpty) {
      return _withBoundary(
        _chatRoute('Please state the target to work on.'),
        boundaryOverride,
      );
    }
    // 特指词优先：SO/Flutter 专属词（交叉引用/xref/.so/libapp/blutter）先于泛
    // APK 词（加密/脱壳/加固 等）判定——'分析 so 的加密函数交叉引用' 含 apk
    // 泛词'加密'，但用户意图显然是 SO 分析，不应落入 _apkRoute。
    if (_containsAny(query, _soKeywords)) {
      return _withBoundary(_soRoute(), boundaryOverride);
    }
    // Flutter 前置仅对纯 Flutter 分析；flutter+会员/修改（vip 解锁意图）走
    // _apkRoute（其内部补 flutter_vip_unlock + apk_change_plan 等完整 skills）。
    final flutterPlusBusiness = _containsAny(query, _flutterKeywords) &&
        _containsAny(query, const <String>[
          'Premium',
          'vip',
          'svip',
          'premium',
          'Unlock',
          'ads',
          'Ad removal',
          'modify',
          'Level',
          '会员',
          '解锁',
          '广告',
          '去广告',
          '修改',
          '等级',
          // 阿拉伯语（2026-11-24 审计 C1）。
          'عضوية',
          'إعلانات',
          'فتح',
          'تعديل',
        ]);
    if (_containsAny(query, _flutterKeywords) && !flutterPlusBusiness) {
      return _withBoundary(_flutterRoute(query), boundaryOverride);
    }
    // 脱壳能力未接入：仅纯脱壳意图（脱壳为核心、无其他 APK 审查词如
    // 加解密/混淆/权限/签名）回 chat——「分析 APK 的加解密…和脱壳」是综合
    // 安全审查（含脱壳项但核心是 APK 分析），仍走 _apkRoute。
    final unpackOnly =
        _containsAny(query, const <String>[
          'Unpacking',
          'unpack',
          'Packer extraction',
          '脱壳',
          '壳提取',
        ]) &&
        !_containsAny(query, const <String>[
          'Crypto',
          'Encryption',
          'Obfuscation',
          'Permissions',
          'Signature',
          'ads',
          'Premium',
          'Reverse engineering',
          'Decompilation',
          'vip',
          '加解密',
          '加密',
          '混淆',
          '权限',
          '签名',
          '广告',
          '会员',
          '逆向',
          '反编译',
        ]);
    if (unpackOnly) {
      return _withBoundary(
        _chatRoute('Unpacking is not available yet. This package can still be reviewed for hardening and runtime payloads (packer traits / SO loading), but do not claim it has been unpacked.'),
        boundaryOverride,
      );
    }
    if (_containsAny(query, _apkKeywords)) {
      return _apkRoute(
        goal,
        query,
        track: track,
        boundaryOverride: boundaryOverride,
      );
    }
    if (_containsAny(query, _fileKeywords)) {
      return _withBoundary(_fileRoute(), boundaryOverride);
    }
    return _withBoundary(
      _chatRoute('Pure Q&A loads no tools; route again once the user gives an APK, SO, or working-directory target.'),
      boundaryOverride,
    );
  }

  static Map<String, dynamic> _apkRoute(
    String goal,
    String query, {
    String? track,
    ApkExecutionMode? boundaryOverride,
  }) {
    final routed = ApkTaskRouter.route(
      goal,
      track: track,
      boundaryOverride: boundaryOverride,
    );
    final tracks = (routed['tracks'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .toList(growable: false);
    final topics = <String>{'APK', '工作流', '规则'};
    final builtInSkills = <String>{};
    final trackTools = <String>{};
    for (final track in tracks) {
      final values = track['knowledgeTopics'];
      if (values is List) {
        topics.addAll(values.map((value) => value.toString()));
      }
      final skill = track['skill']?.toString();
      if (skill != null && skill.isNotEmpty) builtInSkills.add(skill);
      // 2026-09-14：轨道可携带多技能（SO 轨：符号恢复/结构恢复/模拟验证）。
      final skills = track['skills'];
      if (skills is List) {
        builtInSkills.addAll(
          skills.map((value) => value.toString()).where((s) => s.isNotEmpty),
        );
      }
      final tools = track['preferredTools'];
      if (tools is List) {
        trackTools.addAll(tools.map((value) => value.toString()));
      }
    }
    // 收尾意图（2026-09-15 真机死锁修复 C 面）：goal 是记录/提交验证/清理
    // 时，此前仍返回纯分析轨道，recommendedTools 全是读/改工具——收尾类
    // 目标没有任何轨道映射，写入三件套挂不上（route_task 两次都带不出）。
    // 收尾工具直接并入候选，Agent 拿到就能用。
    if (_containsAny(query, const <String>[
      'Record',
      'Register',
      'Verification result',
      'Submit verification',
      'Wrap-up',
      'Knowledge capture',
      'Patch memory',
      'Cleanup',
    
      '记录',
      '登记',
      '验证结果',
      '提交验证',
      '收尾',
      '沉淀',
      '补丁记忆',
      '清理',])) {
      trackTools.addAll(<String>[
        LocalToolNames.apkSavePatchMemory,
        LocalToolNames.apkRecordPatchVerification,
        LocalToolNames.apkNoteWrite,
        LocalToolNames.apkCleanupBuilds,
      ]);
    }
    final needsFeatureReview = _containsAny(query, const <String>[
      'ads',
      'Detection',
      'Permissions',
      'Components',
      'Slimming',
      'root',
      'vpn',
      'Emulator',
      'Encryption',
      'Decryption',
      'Virtual machine',
      'Screenshot',
      'Screen recording',
      'Announcement',
      'Popup',
      'Update',
      'Login',
      'Unpacking',
      'Hardening',
    
      '广告',
      '检测',
      '权限',
      '组件',
      '精简',
      '模拟器',
      '加密',
      '解密',
      '虚拟机',
      '截屏',
      '录屏',
      '公告',
      '弹窗',
      '更新',
      '登录',
      '脱壳',
      '加固',]);
    final featureAudits = _featureAudits(query);
    // Flutter 意图与通用 APK 词（会员/广告/去广告…）同时命中时，
    // 目标走 _apkRoute 而非 _flutterRoute；此处补齐 _flutterRoute 的专属
    // 推荐，避免 flutter+会员任务拿不到 flutter_vip_unlock skill。
    final flutterIntent = _containsAny(query, _flutterKeywords);
    if (flutterIntent) {
      topics.addAll(const <String>['Flutter', 'Blutter']);
      final vipIntent = _containsAny(query, const <String>[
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
      '过期',]);
      if (vipIntent) builtInSkills.add('flutter_vip_unlock');
    }
    if (routed['executionMode'] == 'modify') {
      builtInSkills.add('apk_apply_patch');
    }
    return {
      'intent': 'solab_apk',
      'track': tracks.map((track) => track['name']).join(', '),
      'knowledgeTopics': topics.toList(growable: false),
      'requiredSkills': builtInSkills.toList(growable: false),
      'recommendedTools': <String>{
        LocalToolNames.apkReport,
        ...trackTools,
      }.toList(growable: false),
      'decisionPolicy': routed['decisionPolicy'],
      'executionMode': routed['executionMode'],
      'allowedBoundary': routed['allowedBoundary'],
      // 轨道菜单与选择提示原样透传自 ApkTaskRouter：_handleRouteTask 按可用
      // 工具过滤菜单；缺少透传时模型永远看不到菜单（2026-11-24 缺陷：菜单
      // 在此被构建后丢弃）。
      'trackMenu': routed['trackMenu'],
      'trackChoiceNote': routed['trackChoiceNote'],
      // 2026-11-24 审计 M5：trackSelection 与 trackUnknown 同样透传——
      // 此前 _apkRoute 丢弃هما（与菜单缺陷同一模式），模型无法知道
      // 自己的选择被接受还是已回落到关键字建议。
      'trackSelection': routed['trackSelection'],
      if (routed['trackUnknown'] != null)
        'trackUnknown': routed['trackUnknown'],
      'evidenceRoutes': routed['evidenceRoutes'],
      'antiObfuscationPolicy': routed['antiObfuscationPolicy'],
      'conflictPolicy': routed['conflictPolicy'],
      if (featureAudits.isNotEmpty) 'featureAudits': featureAudits,
      'resourcePlan': {
        'worldBooks': 'Read relevant entries only when the world book would change the next step.',
        'installedSkills': 'Read only when an enabled user skill is relevant to the current task.',
        'builtInSkills': builtInSkills.isEmpty
            ? 'This task has no additional built-in skills.'
            : 'Read requiredSkills only when extra steps are needed.',
        'customFeatures': needsFeatureReview
            ? 'Read list_apk_rules only when the report has a rule hit.'
            : 'The rule engine participates in analysis automatically; with no hits, do not read the rule pages.',
      },
      'memoryToCheck': const <String>[LocalToolNames.apkNoteRead],
      'workflow': const <String>[
        'recommendedTools are independently combinable candidate probes, not an execution order. Call route_task first unless the goal already contains an exact locator (qualifiedId, VA, or file path), in which case verify it directly.',
        'Only run analyze_apk_workspace when the report is missing and global context is genuinely needed; do not re-run it when local evidence already discriminates between hypotheses.',
        'Each time pick only one observation that can change the candidate ranking or patch approach; direct behavioral evidence can close the case, while weak clues need independent cross-confirmation.',
        'When the user has authorized a precise modification, supported write tools complete it in one call with dryRun=true+applyAfterPreview=true.',
      ],
      'guardrails': const <String>[
        'World books, skills, and custom features provide checklists; they do not replace tool evidence from the current APK.',
        'Any write may only happen on artifacts inside the working directory.',
      ],
    };
  }

  static Map<String, dynamic> _flutterRoute(String query) => {
    'intent': 'flutter_analysis',
    'track': 'Flutter AOT analysis',
    'knowledgeTopics': const <String>['Flutter', 'Blutter', 'SO'],
    'recommendedTools': const <String>[
      LocalToolNames.apkKnowledge,
      LocalToolNames.installedSkills,
      LocalToolNames.soAnalyze,
    ],
    'requiredSkills': _containsAny(query, const <String>[
          'Premium',
          'vip',
          'ads',
          '会员',
          '广告',
          // 阿拉伯语（2026-11-24 审计 C1）。
          'عضوية',
          'إعلانات',
        ])
        ? const <String>['flutter_vip_unlock']
        : const <String>[],
    'workflow': const <String>[
      'Knowledge, skills, Blutter sub-actions, and existing artifacts can each start independently; only read content that would change the judgment.',
      'When a functionVa, pool offset, or value already exists, call the matching action directly; do not re-run a fixed chain.',
    ],
    'decisionMode': 'evidence_driven_composition',
  };

  static Map<String, dynamic> _soRoute() => {
    'intent': 'so_analysis',
    'track': 'SO analysis',
    'knowledgeTopics': const <String>['SO', '定位'],
    'recommendedTools': const <String>[
      LocalToolNames.apkKnowledge,
      LocalToolNames.installedSkills,
      LocalToolNames.soAnalyze,
    ],
    // 2026-09-14：SO 轨此前 requiredSkills 为空。三个 SO 方法论技能
    // （reverse-skills MIT 改写：符号恢复/结构体恢复/模拟执行预验证）
    // 作为轨道默认技能激活，正文按需 get_solab_skill 读取。
    'requiredSkills': const <String>[
      'apk_symbol_recovery',
      'apk_struct_recovery',
      'apk_emulation_verify',
    ],
    'workflow': const <String>[
      'When a file, VA, symbol, or reference already exists, start directly with the matching so_analyze action.',
      'When symbols are missing, use constants, strings, function boundaries, and call sites instead; do not enumerate by name.',
    ],
    'decisionMode': 'evidence_driven_composition',
  };

  static Map<String, dynamic> _fileRoute() => {
    'intent': 'file_ops',
    'track': 'Working directory file operations',
    'knowledgeTopics': const <String>['文件', '工作目录'],
    'recommendedTools': const <String>[LocalToolNames.file],
    'requiredSkills': const <String>[],
    'workflow': const <String>['First confirm the path and operation with file, then preview and confirm as the tool requires.'],
  };

  static List<Map<String, dynamic>> _featureAudits(String query) {
    final audits = <Map<String, dynamic>>[];
    if (_containsAny(query, const <String>[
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
      // 阿拉伯语（2026-11-24 审计 C1）。
      'تشفير',
      'فك التشفير',
      'التحقق من التوقيع',
    ])) {
      audits.add(const <String, dynamic>{
        'name': 'Crypto implementation review',
        'dexTerms': ['cipher', 'encrypt', 'decrypt', 'aes', 'rsa', 'key', 'iv'],
        'soActions': ['crypto_scan', 'jni_bridge'],
        'evidence': 'At least two kinds of evidence - algorithm constants, imported symbols, and call sites - must corroborate each other.',
      });
    }
    if (_containsAny(query, const <String>[
      'vpn',
      'Proxy',
      'Emulator',
      'Virtual machine',
      'Device detection',
      'Screenshot',
      'Screen recording',
      'screen capture',
      'media projection',
    
      '代理',
      '模拟器',
      '虚拟机',
      '设备检测',
      '截屏',
      '录屏',
      // 阿拉伯语（2026-11-24 审计 C1）。
      'وكيل',
      'محاكي',
      'جهاز وهمي',
      'كشف الجهاز',
      'لقطة شاشة',
      'تسجيل الشاشة',
    ])) {
      audits.add(const <String, dynamic>{
        'name': 'Environment & screen policy review',
        'dexTerms': [
          'vpn',
          'proxy',
          'emulator',
          'virtual',
          'flag_secure',
          'media_projection',
        ],
        'soActions': ['strings', 'search'],
        'evidence': 'Confirm which branch and caller the detection result actually governs; a name or string hit is only a clue.',
      });
    }
    if (_containsAny(query, const <String>[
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
      // 阿拉伯语（2026-11-24 审计 C1）。
      'إشعار',
      'نافذة منبثقة',
      'تحديث',
      'تسجيل الدخول',
      'صفحة الدخول',
      'تحديث إجباري',
    ])) {
      audits.add(const <String, dynamic>{
        'name': 'UI & login flow review',
        'dexTerms': [
          'announcement',
          'notice',
          'dialog',
          'update',
          'version',
          'login',
          'token',
        ],
        'soActions': <String>[],
        'evidence': 'Locate the real display or navigation entry, and distinguish local UI, remote config, and server-side state.',
      });
    }
    if (_containsAny(query, const <String>[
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
      // 阿拉伯语（2026-11-24 审计 C1）。
      'فك التغليف',
      'تحصين',
      'تغليف',
    ])) {
      audits.add(const <String, dynamic>{
        'name': 'Hardening & runtime payload review',
        'dexTerms': [
          'dexclassloader',
          'pathclassloader',
          'loadlibrary',
          'asset',
        ],
        'soActions': ['overview', 'read_elf', 'strings', 'jni_bridge'],
        'evidence': 'First confirm the packer, dynamic loading, and real code payload location, then decide how to analyze further.',
      });
    }
    return audits;
  }

  static Map<String, dynamic> _chatRoute(String hint) => {
    'intent': 'chat',
    'track': 'General Q&A',
    'knowledgeTopics': const <String>[],
    'recommendedTools': const <String>[],
    'requiredSkills': const <String>[],
    'workflow': const <String>[],
    'hint': hint,
    // 2026-11-24 审计 M14：闲聊路由此前是死胡同——只给提示，不给下一步。
    // 明确告诉模型：先问用户 عن الهدف، ولا يرتجل بأوامر shell قبل تسمية هدف.
    'nextActions': const <String>[
      'Ask the user (ask_user_input_v0) which APK, SO file, or working directory to work on; do not proceed with shell commands until a target is named.',
      'Re-call route_task with a goal naming the APK (or SO file / working directory) once the user answers.',
    ],
  };

  /// 词边界规则见 [containsAnyKeyword]（T4.2：此前这里是裸 `contains`，
  /// 与 ApkTaskRouter 的词边界版语义不一致）。
  static bool _containsAny(String query, List<String> keywords) =>
      containsAnyKeyword(query, keywords);
}
