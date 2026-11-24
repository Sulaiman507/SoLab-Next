import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/utils/token_estimator.dart';
import '../../../core/services/local_tools/local_tool_names.dart';
import 'tool_load_policy.dart';

/// route_task 返回的轨道（意图分类用）。
enum ToolTrack { flutterVip, dexNative, soAnalysis, fileOps }

/// 工具按需路由层（独立 Tool Manager，⑨⑩）。
///
/// 职责：纯规则意图分类与闲聊判定（零额外 LLM 调用，保证 Router 不烧 token）。
/// 工具声明本身由生成层按会话模式/边界过滤（filterDefinitions）与 route_task
/// 轨道决定；本文件不再做分层选集。
///
/// 2026-11-24 审计 M4：旧分层选集（ToolExpansion / resolve / Tier0-3）
/// 已是死代码（生产路径只用 isCasualText），整段删除，勿复活。
class ToolRouter {
  const ToolRouter._();

  // ---- 域名划分（②） ----

  /// 非 APK 请求的基础工具。
  ///
  /// 必须含任务分流，避免普通任务只拿到“提问/分页”两个工具后无法进入
  /// 对应能力域；纯闲聊仍由 [ToolLoadPolicy.none] 保持零工具。
  ///
  /// subagent/todo/file 常驻（用户 2026-09-29 真机实测回归）：能力策略段
  /// 按「助手配置了就承诺」生成，轻轮不挂载就会策略段与工具面脱节（模型
  /// 照提示承诺派发/建清单/写计划，实际调不到）。挂载仍与助手
  /// localToolIds 求交，没配这些工具的助手不受影响。
  static const Set<String> coreNames = <String>{
    LocalToolNames.routeTask,
    LocalToolNames.askUser,
    LocalToolNames.agentRuntimeGuide,
    LocalToolNames.apkToolMap,
    LocalToolNames.apkListWorkspace,
    LocalToolNames.apkProjectInfo,
    LocalToolNames.apkListBuilds,
    LocalToolNames.memoryRead,
    LocalToolNames.memoryUpdate,
    LocalToolNames.memorySearchProfile,
    LocalToolNames.getToolResult,
    LocalToolNames.subagent,
    LocalToolNames.todoWrite,
    LocalToolNames.todoRead,
    LocalToolNames.file,
    // run_workflow 常驻（同 subagent/todo/file）：能力策略段按「助手挂了
    // run_workflow」就注入 ## Workflows，策略段点名的调用必须真的挂上——
    // 轻轮不挂载就是教模型调用当轮不存在的工具（判据 19/25）。注册表里
    // 它是 tier0，与这里的常驻语义一致；挂载仍与助手 localToolIds 求交。
    LocalToolNames.runWorkflow,
  };

  /// 设备域（与 APK 无关的设备工具）。
  static const Set<String> deviceNames = <String>{
    LocalToolNames.timeInfo,
    LocalToolNames.clipboard,
    LocalToolNames.textToSpeech,
    LocalToolNames.screenTime,
    LocalToolNames.calendarQuery,
    LocalToolNames.calendarCreate,
  };

  /// 工作区域（APK 工作区/项目/报告相关，轻量级——不含重型分析）。
  static const Set<String> workspaceNames = <String>{
    LocalToolNames.apkReport,
    LocalToolNames.apkRules,
    LocalToolNames.apkAnalyzeWorkspace,
    LocalToolNames.apkArchive,
    LocalToolNames.apkExportReport,
    LocalToolNames.apkPatchMemory,
    LocalToolNames.apkNoteRead,
  };

  static const Set<String> _workspaceKeywords = <String>{
    'apk',
    '安装包',
    '包',
    '工作区',
    '规则',
    '报告',
    '分析',
    '查看',
    '笔记',
    '项目',
    '产物',
    'workspace',
    'report',
    'rule',
    'note',
  };

  // ---- ④ Schema 懒加载 ----

  /// 必须保留完整 parameters 的工具（参数契约严格、模型不能瞎猜）。
  ///
  /// 2026-09-13 补齐：写工具与 analyzer 高阶 API 之前被懒加载砍成空参数
  /// ——agent 面模型看不到参数名（MCP 面参数始终全量，两面不一致），
  /// 首调只能靠猜（patch_apk_dex_strings 的兄弟 apkPatchDex 在清单里，
  /// 它不在，属清单漏项而非设计）。
  static const Set<String> schemaCriticalNames = <String>{
    LocalToolNames.askUser,
    LocalToolNames.routeTask,
    LocalToolNames.apkPatchDex,
    LocalToolNames.apkPatchDexStrings,
    LocalToolNames.apkSignatureBypass,
    LocalToolNames.apkPatchManifest,
    LocalToolNames.soPatchIntoApk,
    LocalToolNames.apkRebuild,
    LocalToolNames.apkSign,
    LocalToolNames.apkCleanupBuilds,
    LocalToolNames.runTaskCommand,
    LocalToolNames.apkNoteWrite,
    LocalToolNames.memoryRead,
    LocalToolNames.memoryUpdate,
    LocalToolNames.memorySearchProfile,
    LocalToolNames.memoryEdit,
    LocalToolNames.memoryDelete,
    LocalToolNames.updateUserProfile,
    LocalToolNames.chatSearch,
    LocalToolNames.searchWeb,
    LocalToolNames.getToolResult,
    LocalToolNames.smaliRead,
    LocalToolNames.dexXref,
    LocalToolNames.classOutline,
    LocalToolNames.dexSearch,
    LocalToolNames.apkToolMap,
    LocalToolNames.soAnalyze,
    LocalToolNames.apkSkill,
    LocalToolNames.apkKnowledge,
    LocalToolNames.installedSkills,
    LocalToolNames.file,
    LocalToolNames.apkArchive,
    LocalToolNames.apkExportReport,
    LocalToolNames.apkRecordPatchVerification,
    LocalToolNames.apkSavePatchMemory,
    // analyzer 声明层输出发布名（点号名被严格网关拒绝），
    // isSchemaCritical 按声明名匹配，这里必须登记发布名。
    'analyzer_open',
    'analyzer_global_search',
    'analyzer_find_field_usage',
    'analyzer_analyze_business_state',
  };

  /// 工具是否需要携带完整 parameters（否则懒加载：只给名字+一句话）。
  static bool isSchemaCritical(String name) =>
      schemaCriticalNames.contains(name);

  // ---- ① 闲聊判定 ----

  /// 判断本条消息是否「纯闲聊」（打招呼/道谢/回应）。
  ///
  /// 保守规则：消息很短、整体匹配闲聊短语、且不含任何任务/工具信号词。
  static bool isCasualText(String text) {
    final t = text.trim();
    if (t.isEmpty || t.length > 24) return false;
    if (!RegExp(
      r'^(你好|您好|哈喽|嗨|hi|hello|hey|在吗|在不在|'
      r'谢谢|感谢|多谢|好的|收到|明白|没问题|ok|嗯|好呀|哈哈|呵呵|'
      r'再见|拜拜|早上好|中午好|晚上好|晚安|辛苦了)[!！。．~～?？，,、]?$',
      caseSensitive: false,
    ).hasMatch(t)) {
      return false;
    }
    return !RegExp(
      r'apk|文件|分析|修改|查看|搜索|查一|查下|工具|代码|安装|问题|'
      r'帮我|麻烦|请问|下载|去广告|解锁|精简|签名|工作|这个|那个',
      caseSensitive: false,
    ).hasMatch(t);
  }

  /// 意图分类（代码层，零 LLM）：是否 apk_task（而非 chat）。
  static bool _anyHit(Iterable<String> keywords, String text) =>
      keywords.any(text.contains);

  static bool isApkTaskIntent(String text) {
    final t = text.toLowerCase();
    return RegExp(
          r'apk|安装包|分析|修改|反向|逆向|反编译|vip|svip|会员|订阅|去广告|'
          r'解锁|精简|签名|脱壳|flutter|sonative|dex|smali|native|权限|启动|'
          r'flag[_\s-]?secure|截屏|录屏',
          caseSensitive: false,
        ).hasMatch(t) ||
        _anyHit(_workspaceKeywords, t);
  }

  /// 首轮按用户目标预挂最小分析轨道，避免 route_task 已成功而目标工具要等
  /// 到下一轮才出现。后续 route_task/工作区报告仍可补充或修正轨道。
  static Set<ToolTrack> inferInitialTracks(String text) {
    if (!isApkTaskIntent(text)) return const <ToolTrack>{};
    final lower = text.toLowerCase();
    final tracks = <ToolTrack>{ToolTrack.dexNative};
    if (RegExp(
      r'flutter|dart|blutter|libapp',
      caseSensitive: false,
    ).hasMatch(lower)) {
      tracks.add(ToolTrack.flutterVip);
    }
    if (RegExp(
      r'\bso\b|native|elf|libflutter|arm64|\.so',
      caseSensitive: false,
    ).hasMatch(lower)) {
      tracks.add(ToolTrack.soAnalysis);
    }
    if (RegExp(
      r'文件|资源|asset|manifest|权限|组件|目录|压缩|大小|abi',
      caseSensitive: false,
    ).hasMatch(lower)) {
      tracks.add(ToolTrack.fileOps);
    }
    return tracks;
  }

  static bool shouldResumeApkTask({
    required bool hasValidRoute,
    required String userText,
  }) => hasValidRoute && !isCasualText(userText);

  static bool isApkTaskContinuation(String text) {
    final t = text.trim();
    if (t.isEmpty || t.length > 80 || isCasualText(t)) return false;
    return RegExp(
      r'继续|接着|重试|再试|修复|修改|改好|解决|写回|打包|签名|验证|搜索|'
      r'查找|定位|执行|应用|完成|优化|替换|删除|保留|'
      // 阿拉伯语（2026-11-24 审计 C1）：أكمل/كمل/صلّحها 等。
      r'أكمل|كمل|كمّل|تابع|واصل|صلّح|أصلح|نفّذ|نفذ|أعد|صلّحها|كملها',
      caseSensitive: false,
    ).hasMatch(t);
  }

  static String? latestValidRouteResult(
    List<Map<String, dynamic>> apiMessages,
  ) {
    for (final message in apiMessages.reversed) {
      if (message['role'] != 'tool' ||
          message['name'] != LocalToolNames.routeTask) {
        continue;
      }
      final content = message['content']?.toString() ?? '';
      if (resolveTrackFromText(content) != null) return content;
    }
    return null;
  }

  /// 从 route_task 的返回文本里解析轨道（关键词兜底，支持 JSON track 字段）。
  static ToolTrack? resolveTrackFromText(String result) {
    final text = result.toLowerCase();
    final declaredTrack = RegExp(
      r'''["'](?:toolTrack|track)["']\s*:\s*["']([^"']+)["']''',
    ).firstMatch(text)?.group(1);
    switch (declaredTrack) {
      case 'flutter_vip':
      case 'fluttervip':
        return ToolTrack.flutterVip;
      case 'dex_native':
      case 'dexnative':
        return ToolTrack.dexNative;
      case 'so_analysis':
      case 'soanalysis':
        return ToolTrack.soAnalysis;
      case 'file_ops':
      case 'fileops':
        return ToolTrack.fileOps;
    }
    if (text.contains('flutter') || text.contains('blutter')) {
      return ToolTrack.flutterVip;
    }
    if (text.contains('dex') ||
        text.contains('smali') ||
        text.contains('dex_native') ||
        text.contains('反编译') ||
        text.contains('逆向')) {
      return ToolTrack.dexNative;
    }
    if (text.contains('so_') ||
        text.contains('rz_') ||
        // 词边界匹配：旧实现 text.contains('lib') 会把 clipboard_tool、
        // library 等无关文本误判进 SO 轨（2026-09-15 审核修复）。只认
        // lib*.so 文件名、libs/lib 目录与 jni 这类 SO 语境信号。
        RegExp(r'\blib[\w./-]*\.so\b|\blibs?\b|\blib/|\bjni\b').hasMatch(text) ||
        text.contains('native') ||
        text.contains('elf')) {
      return ToolTrack.soAnalysis;
    }
    if (text.contains('file') ||
        text.contains('文件') ||
        text.contains('结构') ||
        text.contains('abi') ||
        text.contains('精简') ||
        text.contains('res') ||
        text.contains('资源')) {
      return ToolTrack.fileOps;
    }
    return null;
  }
}

class ToolBudgetReport {
  const ToolBudgetReport._();

  static void report({
    required List<Map<String, dynamic>> apiMessages,
    required List<Map<String, dynamic>> tools,
    required ToolLoadPolicy policy,
  }) {
    var systemTokens = 0;
    var historyTokens = 0;
    var toolResultTokens = 0;
    var userTokens = 0;
    for (final m in apiMessages) {
      final role = (m['role'] ?? '').toString();
      final content = (m['content'] ?? '').toString();
      final tokens = estimateTokens(content);
      switch (role) {
        case 'system':
          systemTokens += tokens;
        case 'tool':
          toolResultTokens += tokens;
        case 'user':
          userTokens += tokens;
        default:
          historyTokens += tokens;
      }
    }
    final toolsTokens = estimateTokens(jsonEncode(tools));
    final total =
        systemTokens +
        toolsTokens +
        historyTokens +
        userTokens +
        toolResultTokens;
    debugPrint(
      '[TokenBudget] policy=$policy tools=${tools.length} '
      'system=$systemTokens tools=$toolsTokens history=$historyTokens '
      'user=$userTokens toolResult=$toolResultTokens total=$total',
    );
  }
}
