import 'dart:convert';

import '../../../core/services/local_tools/local_tool_names.dart';

/// Direct Command 2.0（蓝图 v2.1 §5.2）：Task-level 程序预分流。
///
/// 「程序负责调度，LLM 负责判断」：对用户消息里的**明确单动作**（A 类），
/// 由纯规则（零 LLM）解析出 Task Command——首轮唯一业务工具 + 固定参数 +
/// 系统注入指令——LLM 只负责发出该次调用并如实转述结果，不再自拟
/// route_task → report → notes → memory → tool_map 准备链。
///
/// 边界：
/// - 只接 A 类；命中不了返回 null，完全走原路径（C 类行为不回退）。
/// - dryRun / confirm / previewToken / already-signed 拦截等安全纪律全部
///   留在工具 handler 内，本分流不绕过、不代填 confirm。
/// - 匹配极保守：短祈使句 + 显式动词 + 反问/分析类否定词一票否决。
class ApkTaskCommandMatch {
  const ApkTaskCommandMatch({
    required this.command,
    required this.tool,
    required this.args,
    required this.directive,
  });

  /// Task Command 名（蓝图首批 A 类：SIGN_CURRENT_APK / CLEAN_WORKSPACE /
  /// ANALYZE_CURRENT_APK / SIGNATURE_BYPASS / SO_ANALYZE_ONCE）。
  final String command;

  /// 首轮唯一业务工具（LocalToolNames 常量）。
  final String tool;

  /// 预解析参数（模型原样传递，不自拟）。
  final Map<String, Object?> args;

  /// `<apk_task_command>` 系统注入全文。
  final String directive;
}

/// 分类命中结果：命令名 + 按命令提取的参数。
class _Hit {
  const _Hit(
    this.command, {
    this.mode,
    this.aggressive = false,
    this.soPath,
    this.field,
    this.className,
    this.qid,
    this.semantic,
    this.install = false,
  });

  final String command;
  final String? mode;
  final bool aggressive;
  final String? soPath;

  /// B 类（FIELD_STATE_LOCATE）提取的目标。
  final String? field;
  final String? className;
  final String? qid;

  /// B 类（FIELD_CANDIDATE_MINE）：语义挖掘原文（链内自行展开关键词）。
  final String? semantic;

  /// VERIFY_ARTIFACT：是否附带设备侧安装（R9）。
  final bool install;
}

class ApkTaskCommandDispatcher {
  const ApkTaskCommandDispatcher._();

  /// 快速预检（纯同步、零 IO）：命中返回命令名；调用方据此再去取
  /// resumeState 并调用 [resolve]。未命中时调用方零额外开销。
  static String? quickMatch(String userText) => _classify(userText)?.command;

  /// 完整解析：命令 + 首轮工具 + 固定参数 + 注入指令。
  ///
  /// [resumeState] 须为会话作用域内的 `ApkWorkspaceBindingService
  /// .taskResumeState()` 结果。解析不出可执行前提（如去签找不到未改原包）
  /// 时返回 null，回落常规路径。
  static ApkTaskCommandMatch? resolve(
    String userText,
    Map<String, dynamic> resumeState,
  ) {
    final hit = _classify(userText);
    if (hit == null) return null;
    switch (hit.command) {
      case 'FIELD_STATE_LOCATE':
        return _match(
          command: hit.command,
          tool: LocalToolNames.runTaskCommand,
          args: <String, Object?>{
            'command': 'FIELD_STATE_LOCATE',
            if (hit.qid != null) 'fieldLocator': hit.qid!,
            'field': hit.field ?? '',
            if (hit.className != null) 'className': hit.className!,
            'apkPath': (resumeState['activeApk'] ?? '').toString(),
          },
          extra: 'This command is a fixed class-B chain: in one call the program completes FIELD_USAGE → '
              'WRITE_FIELD first → METHOD_BODY (authoritative writer smali) → caller summary,'
              'Do not split into multiple probe calls, and do not call route_task first.\n'
              'On ok: judge only from evidence and llmJudgment'
              '(supports / refutes / needs verification) + primary locator + uncertainties; report status Located.\n'
              'On failureReason=NO_WRITER: report honestly "readers only, no writer",'
              'pick the next step from nextActions instead of running more probes of the same kind.\n'
              'If apkPath is missing or the workdir is unset, the tool returns a structured error; relay it as-is.',
        );
      case 'FIELD_CANDIDATE_MINE':
        return _match(
          command: hit.command,
          tool: LocalToolNames.runTaskCommand,
          args: <String, Object?>{
            'command': 'FIELD_CANDIDATE_MINE',
            'semantic': hit.semantic ?? '',
            'apkPath': (resumeState['activeApk'] ?? '').toString(),
          },
          extra: 'This command is a fixed class-B chain: in one call the program completes keyword expansion → '
              'DexKit field-name/string dual probes → candidate-class aggregation → class_outline field'
              'enumeration → modifiability scoring, producing fieldCandidates[]. Do not split into multiple probe'
              'calls, and do not call route_task first.\n'
              'On non-empty fieldCandidates: summarize the top 3-5 by score/form'
              '(fieldLocator + form + scoring basis), ask the user to confirm the target, then use '
              'FIELD_STATE_LOCATE to dig deeper; do not modify any field this round.\n'
              'On failureReason=NO_CANDIDATES / DEX_SEARCH_FAILED: report as-is;'
              'suggest the user add a more specific semantic description (member name / UI text).\n'
              'In a Flutter app (flutterApp.detected=true) business fields live in libapp.so,'
              'so empty DEX candidates are normal; say so and suggest so_analyze blutter instead.',
        );
      case 'VERIFY_ARTIFACT':
        return _match(
          command: hit.command,
          tool: LocalToolNames.runTaskCommand,
          args: <String, Object?>{
            'command': 'VERIFY_ARTIFACT',
            'apkPath': (resumeState['activeApk'] ?? '').toString(),
            if (hit.install) 'install': true,
          },
          extra:
              'Complete three checks programmatically in one call: artifact exists → lineage correct (artifact index / active chain) → '
              'signature valid (built-in ApkVerifier, R7). Do not split into multiple calls.\n'
              '${hit.install ? 'After all three checks PASS, the system install is launched automatically: the system confirmation page appears,'
                  'and the user approves it manually; only an install SUCCESS may be called Verified.\n' : ''}'
              'verdict=PASS: report "Signed, signature check passed" with the certificate fingerprint;\n'
              'failureReason=ARTIFACT_MISSING / SIGNATURE_INVALID / '
              'failureReason=ARTIFACT_MISSING / SIGNATURE_INVALID / LINEAGE_UNTRACKED / INSTALL_*: report as-is; nextActions are the user\'s call.\n'
              'Status wording: if install was not requested or has not finished, report only Signed (pending on-device verification);'
              'only deviceInstall=SUCCESS may be called Verified (R9).',
        );
      case 'SIGN_CURRENT_APK':
        // 不预填路径：由 handler 解析当前连续修改链目标，其「已签名成品
        // 需 confirm」防呆保持生效（真机实测教训）。
        return _match(
          command: hit.command,
          tool: LocalToolNames.apkSign,
          args: const <String, Object?>{},
          extra: 'The target is the activeApk of the current continuous modification chain (resolved by the tool itself; do not pass a path).\n'
              'On already_signed_confirm_required: the target is already a signed artifact;'
              'ask the user first, and only add confirm=true in the next round after the user agrees to re-sign.',
        );
      case 'SIGNATURE_BYPASS':
        // 铁律：去签必须作用于未改原包。activeArtifact 存在时按
        // rootSource → source 优先级回溯原包；无链路时用 activeApk 本身。
        final artifact = resumeState['activeArtifact'];
        String originalPath = '';
        if (artifact is Map) {
          final root = (artifact['rootSource'] ?? '').toString().trim();
          final source = (artifact['source'] ?? '').toString().trim();
          if (root.isNotEmpty) originalPath = root;
          if (originalPath.isEmpty && source.isNotEmpty) originalPath = source;
        }
        if (originalPath.isEmpty) {
          originalPath = (resumeState['activeApk'] ?? '').toString().trim();
        }
        if (originalPath.isEmpty) return null;
        return _match(
          command: hit.command,
          tool: LocalToolNames.apkSignatureBypass,
          args: <String, Object?>{
            'apkPath': originalPath,
            if (hit.mode != null) 'mode': hit.mode!,
          },
          extra: 'apkPath is already fixed by the program to the unmodified original package; do not change it.\n'
              'When mode is not passed, the workbench default is used; on signature_bypass_disabled, '
              'relay it as-is and ask the user to pick a bypass plan in the workbench — do not guess mode.\n'
              'On ok with outputPath: continue with ${LocalToolNames.apkSign}'
              '(path=outputPath) to finish the sign-and-deliver chain before reporting;'
              'A dpatch artifact\'s outputPath is the only input for later modifications (decision policy #9).',
        );
      case 'CLEAN_WORKSPACE':
        // 删除动作纪律：dryRun 预览 → 相同参数 + applyAfterPreview +
        // previewToken 执行，两步都保留（本分流不代填确认）。
        return _match(
          command: hit.command,
          tool: LocalToolNames.apkCleanupBuilds,
          args: <String, Object?>{
            'dryRun': true,
            if (hit.aggressive) 'aggressive': true,
          },
          extra: 'This first call is fixed to dryRun=true, only to get the cleanup preview and previewToken.\n'
              'Then immediately issue a second call with the same arguments + applyAfterPreview=true + '
              'previewToken=<returned value> to execute; never delete by skipping the preview.\n'
              'Report the number of cleaned entries and the freed size.',
        );
      case 'SO_ANALYZE_ONCE':
        return _match(
          command: hit.command,
          tool: LocalToolNames.soAnalyze,
          args: <String, Object?>{'action': 'overview', 'path': hit.soPath},
          extra: 'path is parsed by the program from the user message (relative to the workdir; the tool resolves it'
              'and opens a temporary workspace).\nSummarize the SO overview in one sentence after it returns: architecture / JNI export surface / '
              'entropy and hardening-difficulty score / attack-surface highlights. Deeper evidence is for the user to request next round.',
        );
      case 'ANALYZE_CURRENT_APK':
        return _match(
          command: hit.command,
          tool: LocalToolNames.apkAnalyzeWorkspace,
          args: const <String, Object?>{},
          extra: 'Without fileName: the tool resolves the current target itself via the workspace resumable chain.\n'
              'On ok → one-sentence status conclusion (Analyzed) with adSdkMatches / '
              'flutterDetected / reportFreshness summary; on failure → relay the structured error as-is.',
        );
      default:
        return null;
    }
  }

  // ---- 内部：匹配规则 -----------------------------------------------------

  /// 疑问 / 探讨 / 多目标一票否决：A 类只接祈使句。
  /// （patch 用词边界：避免否决 dpatch 本身。）
  static final RegExp _rejectRe = RegExp(
    r'找到|定位|修改|补丁|\bpatch\b|在哪|哪个|哪些|怎么|如何|为什么|什么|'
    r'对比|区别|报告|建议|思路|方案|流程|步骤|教程|吗|呢|？|\?|'
    // 阿拉伯语疑问/探讨词（2026-11-24 审计 C1）。
    r'أين|كيف|لماذا|ماذا|ما هو|ما هي|هل|قارن|الفرق|تقرير|اقتراح|فكرة|خطة|خطوات|شرح',
    caseSensitive: false,
  );

  static _Hit? _classify(String userText) {
    final t = userText.trim();
    if (t.isEmpty || t.length > 40) return null;

    // 0) B 类：明确目标 + 明确动作（字段状态定位）。先于 A 类否定词判定
    //    （'找到 X 的写入点' 含 '找到'）。缺字段或类目标时回落 C 类。
    if (RegExp(r'写入点|写入方|谁写入|哪里写|在哪里写|نقطة الكتابة|من يكتب|أين يكتب|موضع الكتابة').hasMatch(t)) {
      final qid = RegExp(
        r'L[\w/$-]+;->[\w$<>]+:[\w/$;\[]+',
      ).firstMatch(t)?.group(0);
      String? field;
      String? className;
      if (qid != null) {
        field = RegExp(r'->([\w$<>]+):').firstMatch(qid)?.group(1);
        className = RegExp(r'^L([\w/$-]+);').firstMatch(qid)?.group(1);
      } else {
        const stop = {
          'apk', 'so', 'dex', 'smali', 'ok', 'dp', 'dpatch', 'vip', 'svip',
          'ad', 'sdk', 'ui', 'id', 'url', 'http', 'https', 'api', 'json',
          'xml', 'flag', 'jni', 'vm',
        };
        for (final tok in RegExp(r'[A-Za-z_][A-Za-z0-9_]*').allMatches(t)) {
          final s = tok.group(0)!;
          if (stop.contains(s.toLowerCase())) continue;
          if (field == null && RegExp(r'^[a-z_]').hasMatch(s)) field = s;
          if (className == null &&
              RegExp(r'^[A-Z]').hasMatch(s) &&
              s.length >= 3) {
            className = s;
          }
          if (field != null && className != null) break;
        }
      }
      if (field != null && (qid != null || className != null)) {
        return _Hit(
          'FIELD_STATE_LOCATE',
          field: field,
          className: className,
          qid: qid,
        );
      }
      return null;
    }

    // 0b) B 类（FIELD_CANDIDATE_MINE）：语义字段候选挖掘。用户不指定具体
    //     字段名、只给语义（「哪些字段可能控制会员」）——先于 _rejectRe
    //     判定（'哪些' 在此语义下属挖掘触发词而非一票否决项）。
    if (RegExp(r'字段|حقل|حقول').hasMatch(t) &&
        RegExp(r'候选|挖掘|哪些|可能|相关|定位|找|识别|مرشح|استخرج|محتمل|ذات صلة|حدد|ابحث|تعرف').hasMatch(t)) {
      return _Hit('FIELD_CANDIDATE_MINE', semantic: t);
    }

    if (_rejectRe.hasMatch(t)) return null;
    // 1) 产物验证（VERIFY_ARTIFACT 固定链）。先于签名判定：'验证签名'
    //    含 '签名'，但意图是检查而非重签。文本含安装意图时附带设备侧安装。
    if (RegExp(r'验证|校验|检查|验签|تحقق|افحص|تأكد').hasMatch(t) &&
        RegExp(r'产物|成品|签名|安装包|apk|منتج|مخرجات|توقيع|حزمة', caseSensitive: false).hasMatch(t)) {
      return _Hit(
        'VERIFY_ARTIFACT',
        install: RegExp(r'安装|装上|装进去|ثبّت|ركّب').hasMatch(t),
      );
    }
    // 2) 去签（先于签名：'去签名' 含 '签名'）。
    if (RegExp(r'去签|过签|dpatch|أزل التوقيع|إزالة التوقيع|تجاوز التوقيع|تجاوز التحقق', caseSensitive: false).hasMatch(t)) {
      String? mode;
      if (RegExp(r'dpatch|dp\s?签', caseSensitive: false).hasMatch(t)) {
        mode = 'dpatch';
      } else if (t.contains('原包') || t.contains('الأصلي') || t.contains('الأصلية')) {
        mode = 'original_apk';
      } else if (t.contains('普通') || t.contains('عادي')) {
        mode = 'normal';
      }
      return _Hit('SIGNATURE_BYPASS', mode: mode);
    }
    // 2) 签名。
    if (RegExp(r'签名|签一下|签个名|وقّع|وقّعها|توقيع').hasMatch(t)) {
      return _Hit('SIGN_CURRENT_APK');
    }
    // 3) SO 单次分析（先于整包分析：文本含 .so 指向）。
    final so =
        RegExp(r'[A-Za-z0-9_\-+.]+\.so\b', caseSensitive: false).firstMatch(t);
    if (so != null && RegExp(r'分析|解析|看一下|看看|حلّل|افحص|اعرض').hasMatch(t)) {
      return _Hit('SO_ANALYZE_ONCE', soPath: so.group(0));
    }
    // 4) 清理工作目录 / 产物。
    if (RegExp(r'清理|清空|نظّف|امسح').hasMatch(t) &&
        RegExp(r'目录|工作区|产物|缓存|中间包|مجلد|مساحة العمل|مخرجات|ذاكرة مؤقتة|ملفات وسيطة').hasMatch(t)) {
      return _Hit(
        'CLEAN_WORKSPACE',
        aggressive: RegExp(r'彻底|深度|全部|تماماً|بعمق|الكل').hasMatch(t),
      );
    }
    // 4b) 安装意图（VERIFY_ARTIFACT + install=true：先三项检查再系统安装，
    //     安装由用户在系统确认页人工同意）。排除名词'安装包'所在的分析/
    //     清理/去签句式。
    if (RegExp(r'安装|装上|装进去|ثبّت|ركّب').hasMatch(t) &&
        !RegExp(r'卸载|清理|清空|分析|定位|找到|去签|签名|校验|验证|إلغاء التثبيت|تنظيف|تحليل|تحديد|إزالة التوقيع|توقيع|تحقق').hasMatch(t)) {
      return _Hit('VERIFY_ARTIFACT', install: true);
    }
    // 5) 整包分析（需显式对象词，避免 '分析一下' 这类模糊句误命中）。
    if (RegExp(r'分析|حلّل').hasMatch(t) &&
        RegExp(r'apk|安装包|当前|工作区|重新|حزمة|الحالي|مساحة العمل|أعد', caseSensitive: false).hasMatch(t)) {
      return _Hit('ANALYZE_CURRENT_APK');
    }
    return null;
  }

  static ApkTaskCommandMatch _match({
    required String command,
    required String tool,
    required Map<String, Object?> args,
    String extra = '',
  }) {
    return ApkTaskCommandMatch(
      command: command,
      tool: tool,
      args: args,
      directive:
          '<apk_task_command command="$command" tool="$tool">\n'
          'This round\'s user message was pre-routed by the program into Task Command $command'
          '(Direct Command 2.0, class-A explicit single action).\n'
          'Call tool $tool directly in the first round, passing the arguments as-is: ${jsonEncode(args)}\n'
          'No route_task / get_current_apk_report / apk_note_read / '
          'get_apk_patch_memory / get_solab_tool_map or any other preparation round;'
          'do not call ask_user_input_v0 to ask how to proceed.\n'
          '$extra\n'
          'Reporting wording: only report real states such as Analyzed / Located / dryRun\'d / Modified / '
          'Signed / Verified; on failure, relay the structured error and '
          'nextActions as-is — never guess or sugar-coat.\n'
          '</apk_task_command>',
    );
  }
}
