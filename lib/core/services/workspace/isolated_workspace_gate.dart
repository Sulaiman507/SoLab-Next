import 'package:path/path.dart' as p;

import '../local_tools/local_tool_names.dart';
import 'project_scope.dart';

/// 隔离工作区文件门禁（用户 2026-11-24）：隔离工作区内，文件/APK 工具的读写
/// 必须落在当前工作区根目录内，越界直接拒绝（返回给模型的工具错误）。
///
/// 位置：本地工具分发的唯一咽喉 [LocalToolsService.tryHandleToolCall]，在
/// 能力面拒绝之后、处理器之前。只认工作区根目录——**不认**全局工作台目录
/// （`resolutionRoots` 的多根口径在隔离工作区内不适用：全局目录在工作区外）。
///
/// **Shell（run_task_command）不在此列**：用户 2026-11-24 明确要求 Shell
/// 保持开放（「نخلي الشل مفتوح عادي」）。因此这道门禁只覆盖内置文件/APK
/// 工具，**不是**完整隔离——Shell 仍可到达应用能到达的任何路径。不要对外
/// 宣称「完全隔离」。
///
/// MCP 面：每次工具调用在 [McpHttpServer._runTool] 按默认工作区解析一次作用域
/// 并压进 zone——但默认工作区在模型层永不隔离（见 Workspace.copyWith/
/// fromJson 与 WorkspaceProvider.create 的三处强制），所以门禁在 MCP 面恒按
/// 非隔离放行（与端内默认工作区一致）。能隔离的工作区从来不是默认工作区，
/// 而 MCP 没有会话绑定、选不了别的工作区；不要在这里虚构「按客户端选工作区」。
/// zone 的实际作用在记忆面：MCP 的补丁记忆按全局处理，不再回落到上一次端内
/// 生成的活动项目（ProjectScope.activeId）。
abstract final class IsolatedWorkspaceGate {
  /// 参与门禁的文件/APK 工具（按发布名/内部名，调用方已归一到内部名）。
  /// 记忆/待办/目标/子代理/工作流/指南类工具不碰文件系统，不进门禁。
  static const Set<String> _gatedTools = {
    LocalToolNames.file,
    LocalToolNames.apkArchive,
    LocalToolNames.apkRebuild,
    LocalToolNames.apkSign,
    LocalToolNames.apkPatchDex,
    LocalToolNames.apkPatchDexStrings,
    LocalToolNames.apkPatchManifest,
    LocalToolNames.apkSignatureBypass,
    LocalToolNames.soPatchIntoApk,
    LocalToolNames.soAnalyze,
    LocalToolNames.dexSearch,
    LocalToolNames.dexXref,
    LocalToolNames.classOutline,
    LocalToolNames.smaliRead,
    LocalToolNames.jadxDecompile,
    LocalToolNames.stringScan,
    LocalToolNames.apkNoteRead,
    LocalToolNames.apkNoteWrite,
    LocalToolNames.apkAnalyzeWorkspace,
    LocalToolNames.apkReport,
    LocalToolNames.apkProjectInfo,
    LocalToolNames.apkRules,
    LocalToolNames.apkListWorkspace,
    LocalToolNames.apkListBuilds,
    LocalToolNames.apkCleanupBuilds,
    LocalToolNames.apkExportReport,
    LocalToolNames.apkPatchMemory,
    LocalToolNames.apkSavePatchMemory,
    LocalToolNames.apkRecordPatchVerification,
    LocalToolNames.frida,
    // 分析器工具（内部名；发布名 analyzer_open 等已在分发入口归一）。
    'analyzer.open',
    'analyzer.global_search',
    'analyzer.find_field_usage',
    'analyzer.analyze_business_state',
  };

  /// 可能装路径的参数键（字符串值或字符串列表）。非路径键（direction、
  /// workspaceId、locator、editSessionId 等）不在此列，不会被误拦。
  static const Set<String> _pathArgKeys = {
    'apkPath',
    'apkName',
    'path',
    'output',
    'outputApk',
    'soPath',
    'sourcePath',
    'targetPath',
    // FileOpsTool 的复制/移动目标键（安全审查 2026-12-05：此前缺失，
    // 隔离工作区内 file copy/move 的 target 可指到工作区外）。so_analyze 等
    // 工具把 target 当模式串（如 "overview"）用——相对值会拼到工作区根下、
    // 恒在界内，不会被误拦。
    'target',
    'localPath',
    'originalApkPath',
    'artifactPath',
    'lookupArtifactPath',
    'file',
    'fileName',
    'outputName',
    'outputDir',
    'includePath',
    'excludePath',
    'paths',
    'keep',
    'release',
  };

  /// 检查一次工具调用。返回 null = 放行；返回 map = 拒绝（调用方直接
  /// jsonEncode 后作为工具结果返回给模型）。
  static Map<String, dynamic>? check(
    String name,
    Map<String, dynamic> args,
  ) {
    if (!ProjectScope.currentIsolated) return null;
    if (!_gatedTools.contains(name)) return null;
    final root = ProjectScope.currentRoot;
    if (root == null || root.isEmpty) {
      // 隔离已确认但根未解析：fail-closed，宁可报错，不可静默放行。
      return <String, dynamic>{
        'ok': false,
        'error': 'isolated_workspace_root_unresolved',
        'tool': name,
        'message':
            'This workspace is isolated but its directory could not be resolved; the file operation was refused. Ask the user to open the workspace and set its directory first.',
      };
    }
    final normalizedRoot = p.normalize(root);
    for (final key in args.keys) {
      if (!_pathArgKeys.contains(key)) continue;
      final value = args[key];
      final candidates = <String>[];
      if (value is String) {
        candidates.add(value);
      } else if (value is List) {
        for (final v in value) {
          if (v is String) candidates.add(v);
        }
      } else {
        continue;
      }
      for (final raw in candidates) {
        final resolved = _resolve(raw, normalizedRoot);
        if (resolved == null) continue; // 空值：交给处理器报缺参，不由门禁拦。
        if (!_inside(normalizedRoot, resolved)) {
          return <String, dynamic>{
            'ok': false,
            'error': 'isolated_workspace_path_denied',
            'tool': name,
            'path': raw,
            'message':
                'This workspace is isolated: the model can only read and write files inside the workspace ($normalizedRoot). Path "$raw" is outside it. Copy the file into the workspace first, or use a path inside the workspace.',
          };
        }
      }
    }
    return null;
  }

  /// 路径解析：`/workspace` 别名映射到工作区根（与
  /// ApkWorkspaceBindingService.resolveZoneAlias 同口径，这里就地实现，
  /// 避免 core 层反向依赖 APK 工作台）；`/sdcard/` 归一到
  /// `/storage/emulated/0/`（与 _guardInsideWorkDir 同口径）；相对路径按
  /// 工作区根拼接；空值返回 null（交给处理器报缺参）。
  static String? _resolve(String raw, String root) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('/sdcard/')) {
      trimmed = '/storage/emulated/0/${trimmed.substring(8)}';
    }
    if (trimmed == '/workspace' || trimmed.startsWith('/workspace/')) {
      final rest = trimmed.length > '/workspace'.length
          ? trimmed.substring('/workspace'.length + 1)
          : '';
      return rest.isEmpty
          ? p.normalize(root)
          : p.normalize(p.join(root, rest));
    }
    if (trimmed.startsWith('/') || trimmed.contains(':')) {
      return p.normalize(trimmed);
    }
    return p.normalize(p.join(root, trimmed));
  }

  static bool _inside(String root, String resolved) {
    return resolved == root || p.isWithin(root, resolved);
  }

  /// 隔离工作区内，隐式解析出的候选目标是否可用（供 `_resolveLocalApkPath` 用）。
  ///
  /// 门禁只看入参——模型没写路径时解析器自己找到的目标（当前 APK、台账回退、
  /// 报告源包、工作目录单包）绕过了门禁，这里补同一道根检查（审计 C1）。
  /// 非隔离时恒 true；隔离但根未解析时 false（fail-closed，与 [check] 同口径）。
  /// 只做根包含判定，不做台账戳判定——台账条目的归属另由
  /// `_filterBuildsByWorkspace` 按 `workspaceId` 过滤。
  static bool allowsAmbientTarget(String candidate) {
    if (!ProjectScope.currentIsolated) return true;
    final root = ProjectScope.currentRoot;
    if (root == null || root.isEmpty) return false;
    final resolved = _resolve(candidate, p.normalize(root));
    if (resolved == null) return false;
    return _inside(p.normalize(root), resolved);
  }

  /// 隔离工作区内，按 `workspaceId` 过滤台账条目（审计 M-03，与
  /// `_filterBuildsByWorkspace` 同口径）：当前工作区隔离时只留打标为本工作区
  /// 的条目（未打标的旧条目不可见）；非隔离工作区不过滤；隔离但未解析出
  /// 工作区 id 时返回空集（fail-closed）。
  static List<Map<String, dynamic>> filterBuildsByWorkspace(
    List<Map<String, dynamic>> builds,
  ) {
    if (!ProjectScope.currentIsolated) return builds;
    final id = ProjectScope.currentId;
    if (id == null || id.isEmpty) return const <Map<String, dynamic>>[];
    return [
      for (final b in builds)
        if ((b['workspaceId'] as String?)?.trim() == id) b,
    ];
  }
}
