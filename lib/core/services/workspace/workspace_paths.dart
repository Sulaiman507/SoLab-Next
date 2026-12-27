import 'dart:io';

import 'package:path/path.dart' as p;

import 'workspace_runtime.dart';

/// Thrown when a model path contains NUL or `..` escapes a zone.
class PathResolutionException implements Exception {
  const PathResolutionException(this.message);

  final String message;

  @override
  String toString() => 'PathResolutionException: $message';
}

class ResolvedPath {
  const ResolvedPath({
    required this.hostPath,
    required this.modelPath,
    required this.zone,
  });

  final String hostPath;

  /// Normalized path in the runtime's model vocabulary.
  final String modelPath;
  final WorkspaceZone zone;
}

/// Maps model-visible paths to host directories in sandboxed or native mode.
class WorkspacePaths {
  WorkspacePaths.sandboxed({
    required String workspaceHostRoot,
    required String sessionHostDir,
    required String skillsHostDir,
    List<Mount> externalMounts = const [],
    this.loadExternalMounts,
  }) : sandboxed = true,
       workspaceHostRoot = _canonHost(workspaceHostRoot),
       sessionHostDir = _canonHost(sessionHostDir),
       skillsHostDir = _canonHost(skillsHostDir),
       tmpHostRoot = _sessionTmpHostRoot(sessionHostDir) {
    _externalMounts = _sanitizeExternalMounts(externalMounts);
  }

  // E-M02: direct（native）也必须携带外部挂载——shell/终端仍跑在 PRoot 里，
  // 挂载表走 runtimeMounts；过去 native 把挂载钉死为空，direct 下 /mounts
  // 整体消失，落在外部挂载里的默认 cwd 还会静默回落到 /workspace。
  WorkspacePaths.native({
    required String workspaceHostRoot,
    required String sessionHostDir,
    required String skillsHostDir,
    List<Mount> externalMounts = const [],
    this.loadExternalMounts,
  }) : sandboxed = false,
       workspaceHostRoot = _canonHost(workspaceHostRoot),
       sessionHostDir = _canonHost(sessionHostDir),
       skillsHostDir = _canonHost(skillsHostDir),
       tmpHostRoot = _sessionTmpHostRoot(sessionHostDir) {
    _externalMounts = _sanitizeExternalMounts(externalMounts);
  }

  /// 每会话独立 /tmp（审计 A3）：两个构造函数过去都把 tmpHostRoot 指向系统
  /// 临时目录——跨工作区的常驻共享通道，A 工作区写的文件 B 工作区能直接读。
  /// 现在 /tmp 落在会话目录下（tmp/），每会话一份；目录在构造时建好
  /// （canonicalize 要求路径存在）。会话目录为空时（不应发生）退回系统
  /// 临时目录，免得在当前工作目录下悄悄建出 tmp/。
  static String _sessionTmpHostRoot(String sessionHostDir) {
    if (sessionHostDir.trim().isEmpty) {
      return _canonHost(Directory.systemTemp.path);
    }
    final dir = Directory(p.join(sessionHostDir, 'tmp'));
    dir.createSync(recursive: true);
    return _canonHost(dir.path);
  }

  final bool sandboxed;
  final String workspaceHostRoot;
  final String sessionHostDir;
  final String skillsHostDir;
  final String tmpHostRoot;
  List<Mount> _externalMounts = const [];
  final Future<List<Mount>> Function()? loadExternalMounts;
  List<Mount> get externalMounts => List.unmodifiable(_externalMounts);

  Future<void> refreshExternalMounts() async {
    if (loadExternalMounts != null) {
      _externalMounts = _sanitizeExternalMounts(await loadExternalMounts!());
    }
  }

  /// E-M07: an external mount must never alias a zone root. A writable mount
  /// of the skills parent (or of app data generally) resolved through
  /// /mounts/alias as zone `external`, bypassing skills_readonly and the
  /// shell write guards; a mount of a workspace/session parent likewise
  /// reaches other conversations' roots. Such mounts are dropped here (the
  /// provider deactivates app-data/broad mounts with a visible error, and
  /// the Kotlin bind layer drops overlaps again at exec time). Overlap is
  /// checked in both directions with symlink variants, so a mount inside a
  /// zone and a mount containing a zone are both refused; mounting a plain
  /// sibling folder is unaffected.
  List<Mount> _sanitizeExternalMounts(List<Mount> mounts) {
    final zoneRoots = [
      workspaceHostRoot,
      sessionHostDir,
      skillsHostDir,
      tmpHostRoot,
    ];
    return List.unmodifiable([
      for (final mount in mounts)
        if (!zoneRoots.any(
          (root) =>
              _hostInside(root, mount.host) || _hostInside(mount.host, root),
        ))
          mount,
    ]);
  }

  bool isReadOnlyPath(String hostPath) =>
      _hostInside(skillsHostDir, hostPath) ||
      _externalMounts.any(
        (mount) => mount.readOnly && _hostInside(mount.host, hostPath),
      );

  static const String guestWorkspace = '/workspace';
  static const String guestChat = '/chat';
  static const String guestSkills = '/skills';
  static const String guestTmp = '/tmp';

  String get modelRoot => sandboxed ? guestWorkspace : workspaceHostRoot;

  String get modelSessionDir => sandboxed ? guestChat : sessionHostDir;

  String get modelSkillsDir => sandboxed ? guestSkills : skillsHostDir;

  List<Mount> get mounts => sandboxed ? _workspaceMounts : const <Mount>[];

  /// 同一批根的**运行时（ضيف）视图**。
  ///
  /// direct（native）模式下文件族直接读写宿主真实路径，但 `shell` 仍跑在 PRoot 里：
  /// PRoot 只认自己的 guest 树（/workspace、/chat…），`-w /storage/...` 在 rootfs
  /// 里根本不存在，进程会从 `/` 起步——这就是「shell 看不见工作目录」的根因。
  /// shell 侧用本视图解析 cwd，挂载表仍走 [runtimeMounts]。
  WorkspacePaths runtimeView() {
    if (sandboxed) return this;
    return WorkspacePaths.sandboxed(
      workspaceHostRoot: workspaceHostRoot,
      sessionHostDir: sessionHostDir,
      skillsHostDir: skillsHostDir,
      // E-M02: 视图必须带上同一批外部挂载，否则 guest 词表里没有 /mounts。
      externalMounts: _externalMounts,
      loadExternalMounts: loadExternalMounts,
    );
  }

  /// 把 native（宿主）cwd 翻成运行时的 guest 词表。
  ///
  /// 落在挂载根之外时回落到 [guestWorkspace]：PRoot 无法 chdir 到未挂载的树，
  /// 换到工作区根总比让命令从 `/` 起步 / 直接失败更可预期。回落本身不再
  /// 静默——需要向调用方披露时用 [runtimeCwdInfo]（E-M04）。
  String runtimeCwd(String nativeCwd) => runtimeCwdInfo(nativeCwd).cwd;

  /// [runtimeCwd] + 是否发生了回落（E-M04）。
  ///
  /// [cwd] 是本视图词表里的原始默认 cwd（native=宿主路径，sandboxed=guest
  /// 路径，均可为相对路径）。落在任一可见根之外（或 `..` 穿越）时
  /// `fellBack=true` 且 cwd 为 guest 工作区根；空输入是「未设置」，
  /// 不算回落。
  ({String cwd, bool fellBack}) runtimeCwdInfo(String? cwd) {
    if (sandboxed) return normalizeCwdInfo(cwd);
    if (cwd == null || cwd.trim().isEmpty) {
      return (cwd: guestWorkspace, fellBack: false);
    }
    final info = normalizeCwdInfo(cwd);
    if (info.fellBack) return (cwd: guestWorkspace, fellBack: true);
    // info.cwd 是宿主规范路径且落在可见根内，翻成 guest 词表不会再回落。
    return (cwd: runtimeView().toModelPath(info.cwd), fellBack: false);
  }

  /// [normalizeCwd] + 是否发生了回落（E-M04），口径与 [_normalizeCwd] 一致。
  ({String cwd, bool fellBack}) normalizeCwdInfo(String? cwd) {
    if (cwd == null || cwd.trim().isEmpty) {
      return (cwd: modelRoot, fellBack: false);
    }
    try {
      final resolved = _resolveWithBase(cwd, modelRoot);
      if (resolved.zone == WorkspaceZone.outside) {
        return (cwd: modelRoot, fellBack: true);
      }
      return (cwd: resolved.modelPath, fellBack: false);
    } on PathResolutionException {
      return (cwd: modelRoot, fellBack: true);
    }
  }

  /// 交给**运行时**（PRoot / Linux 环境）的挂载表。
  ///
  /// 与 [mounts] 只在 direct（native）模式下不同：那时 file 族直接读写宿主真实路径
  /// （工作区可见、产物取得出），但 `shell` 仍要跑在 Linux 环境里（APK 工具链的
  /// apktool/jadx/java 都在 rootfs 内）——此时若不给挂载，沙盒里连 `/workspace` 都
  /// 不存在，`shell` 直接废掉（direct 模式上线前自查发现）。
  ///
  /// 两套路径口径不会打架：`resolveZoneAlias` 把 `/workspace/x` 映射到工作区宿主根，
  /// 所以「shell 说 /workspace、file 说宿主路径」指向同一处。
  List<Mount> get runtimeMounts => sandboxed ? mounts : _workspaceMounts;

  List<Mount> get _workspaceMounts => [
    Mount(host: workspaceHostRoot, guest: guestWorkspace),
    Mount(host: sessionHostDir, guest: guestChat),
    // /skills 是**只读区**（见 [isWritableZone]：文件工具对同一路径报
    // skills_readonly）。挂载层过去一律按可写挂，于是 shell（沙盒内 root）能直接
    // 写 /skills，两条通道边界不一致——用户实测报告第 1 组。
    // 现在标成只读：Kotlin 侧 MountWriteGuards 会为 touch/tee/cp/mv/mkdir/rm/…
    // 装上按前缀拦截的包装脚本。请注意这是**best-effort**（按命令包装，不是内核级
    // 沙盒）；需要强保证时不要依赖 shell 侧。
    Mount(host: skillsHostDir, guest: guestSkills, readOnly: true),
    Mount(host: tmpHostRoot, guest: guestTmp),
    ..._externalMounts,
  ];

  /// True when a file tool may write into [zone].
  ///
  /// The skills zone is read-only in every mode. Outside the workspace is
  /// read-only in sandboxed mode; in native mode the caller's approval gate —
  /// not this predicate — decides, so [sandboxed] false reports it writable.
  /// [zoneAllowsWrite] and the tool layer's approval gate
  /// (`WorkspaceToolsService._approveWrite`) both consult this, so the rule
  /// lives in one place.
  static bool isWritableZone(WorkspaceZone zone, {bool sandboxed = true}) {
    switch (zone) {
      case WorkspaceZone.workspace:
      case WorkspaceZone.chat:
      case WorkspaceZone.tmp:
      case WorkspaceZone.external:
        return true;
      case WorkspaceZone.skills:
        return false;
      case WorkspaceZone.outside:
        return !sandboxed;
    }
  }

  /// [isWritableZone] for this path model.
  bool zoneAllowsWrite(WorkspaceZone zone) =>
      isWritableZone(zone, sandboxed: sandboxed);

  /// Default [modelRoot]. Result always stays inside a zone (falls back).
  String normalizeCwd(String? cwd) {
    return _normalizeCwd(cwd);
  }

  ResolvedPath resolve(String modelPath, {required String cwd}) {
    return _resolveWithBase(modelPath, _normalizeCwd(cwd));
  }

  /// Like [resolve], then follows symlinks and re-classifies the real path.
  Future<ResolvedPath> resolveReal(
    String modelPath, {
    required String cwd,
  }) async {
    final lexical = resolve(modelPath, cwd: cwd);
    final realHost = await resolveHostPath(lexical.hostPath);
    final zone = _classifyHost(realHost);
    if (sandboxed) {
      return ResolvedPath(
        hostPath: realHost,
        modelPath: toModelPath(realHost),
        zone: zone,
      );
    }
    return ResolvedPath(hostPath: realHost, modelPath: realHost, zone: zone);
  }

  /// Inverse of [resolve] for a host path that sits under a known root.
  String toModelPath(String hostPath) {
    if (!sandboxed) return _canonHost(hostPath);
    // E-M07: zone roots win over external mounts, so a host path inside the
    // read-only skills zone can never be re-labelled /mounts/alias.
    final workspaceRel = relativeToHostRoot(workspaceHostRoot, hostPath);
    if (workspaceRel != null) {
      return _guestJoin(guestWorkspace, workspaceRel);
    }
    // 审计 A3：tmp 嵌在会话目录下（session/tmp）——先判 tmp وإلا رجع
    // /chat/tmp/... بدل /tmp/... (same more-specific-first rule as
    // _classifyHost).
    final tmpRel = relativeToHostRoot(tmpHostRoot, hostPath);
    if (tmpRel != null) {
      return _guestJoin(guestTmp, tmpRel);
    }
    final chatRel = relativeToHostRoot(sessionHostDir, hostPath);
    if (chatRel != null) {
      return _guestJoin(guestChat, chatRel);
    }
    final skillsRel = relativeToHostRoot(skillsHostDir, hostPath);
    if (skillsRel != null) {
      return _guestJoin(guestSkills, skillsRel);
    }
    for (final mount in _externalMounts) {
      final rel = relativeToHostRoot(mount.host, hostPath);
      if (rel != null) return _guestJoin(mount.guest, rel);
    }
    return _canonHost(hostPath);
  }

  String _normalizeCwd(String? cwd) {
    if (cwd == null || cwd.isEmpty) return modelRoot;
    try {
      final resolved = _resolveWithBase(cwd, modelRoot);
      if (resolved.zone == WorkspaceZone.outside) return modelRoot;
      return resolved.modelPath;
    } on PathResolutionException {
      return modelRoot;
    }
  }

  ResolvedPath _resolveWithBase(String modelPath, String base) {
    _rejectNul(modelPath);
    _rejectNul(base);
    if (sandboxed) {
      return _resolveSandboxed(modelPath, base);
    }
    return _resolveNative(modelPath, base);
  }

  ResolvedPath _resolveSandboxed(String modelPath, String base) {
    // 宿主绝对路径落在任一挂载根内时，先翻成 guest 路径再走常规解析
    //（v7 D11 / F-24：file(action=list) 认宿主路径而 list_dir 拒同一路径，
    //  两个通用工具词表分裂）。翻不动（不在挂载内）就按原路径走，由越界
    //  判定给结构化拒绝。
    final trimmed = modelPath.trim();
    if (p.posix.isAbsolute(trimmed) &&
        (trimmed.startsWith('/data/') || trimmed.startsWith('/storage/'))) {
      final guest = toModelPath(trimmed);
      if (!guest.startsWith('/data/') && !guest.startsWith('/storage/')) {
        modelPath = guest;
      }
    }
    final raw = p.posix.isAbsolute(modelPath)
        ? modelPath
        : p.posix.join(base, modelPath);
    final intended = _classifyGuest(_lexicalAnchor(raw, posix: true));
    final normalized = p.posix.normalize(raw);
    final mapped = _mapGuest(normalized);
    // Each mount is its own path boundary, including sibling mounts.
    for (final mount in _externalMounts) {
      if (_guestRelative(_lexicalAnchor(raw, posix: true), mount.guest) !=
              null &&
          _guestRelative(normalized, mount.guest) == null) {
        throw PathResolutionException(
          'path escapes external mount: $modelPath',
        );
      }
    }
    if (mapped == null || !_hostInsideZone(intended, mapped.hostPath)) {
      throw PathResolutionException(
        'path escapes a workspace zone: $modelPath',
      );
    }
    return mapped;
  }

  ResolvedPath _resolveNative(String modelPath, String base) {
    final raw = p.isAbsolute(modelPath) ? modelPath : p.join(base, modelPath);
    final intended = _classifyHost(
      _canonHost(_lexicalAnchor(raw, posix: false)),
    );
    final canonical = _canonHost(raw);
    final zone = _classifyHost(canonical);
    if (intended == WorkspaceZone.outside) {
      if (_usesDotDot(modelPath, raw) || zone != WorkspaceZone.outside) {
        throw PathResolutionException(
          'path escapes a workspace zone: $modelPath',
        );
      }
    } else if (!_hostInsideZone(intended, canonical)) {
      throw PathResolutionException(
        'path escapes a workspace zone: $modelPath',
      );
    }
    return ResolvedPath(hostPath: canonical, modelPath: canonical, zone: zone);
  }

  /// Directory the path starts in: everything before the first `..` segment.
  static String _lexicalAnchor(String path, {required bool posix}) {
    final ctx = posix ? p.posix : p.context;
    final kept = <String>[];
    for (final part in ctx.split(path)) {
      if (part == '..') break;
      kept.add(part);
    }
    if (kept.isEmpty) return posix ? '/' : ctx.current;
    final joined = ctx.joinAll(kept);
    if (posix && joined.isEmpty) return '/';
    return joined;
  }

  WorkspaceZone _classifyGuest(String path) {
    return _mapGuest(p.posix.normalize(path))?.zone ?? WorkspaceZone.outside;
  }

  bool _hostInsideZone(WorkspaceZone zone, String hostPath) {
    switch (zone) {
      case WorkspaceZone.workspace:
        return _hostInside(workspaceHostRoot, hostPath);
      case WorkspaceZone.chat:
        return _hostInside(sessionHostDir, hostPath);
      case WorkspaceZone.skills:
        return _hostInside(skillsHostDir, hostPath);
      case WorkspaceZone.tmp:
        return _hostInside(tmpHostRoot, hostPath);
      case WorkspaceZone.external:
        return _externalMounts.any(
          (mount) => _hostInside(mount.host, hostPath),
        );
      case WorkspaceZone.outside:
        return false;
    }
  }

  ResolvedPath? _mapGuest(String normalized) {
    for (final mount in _externalMounts) {
      final rel = _guestRelative(normalized, mount.guest);
      if (rel != null) {
        return ResolvedPath(
          hostPath: _joinHost(mount.host, rel),
          modelPath: normalized,
          zone: WorkspaceZone.external,
        );
      }
    }
    final workspace = _guestRelative(normalized, guestWorkspace);
    if (workspace != null) {
      return ResolvedPath(
        hostPath: _joinHost(workspaceHostRoot, workspace),
        modelPath: normalized,
        zone: WorkspaceZone.workspace,
      );
    }
    final chat = _guestRelative(normalized, guestChat);
    if (chat != null) {
      return ResolvedPath(
        hostPath: _joinHost(sessionHostDir, chat),
        modelPath: normalized,
        zone: WorkspaceZone.chat,
      );
    }
    final skills = _guestRelative(normalized, guestSkills);
    if (skills != null) {
      return ResolvedPath(
        hostPath: _joinHost(skillsHostDir, skills),
        modelPath: normalized,
        zone: WorkspaceZone.skills,
      );
    }
    final tmp = _guestRelative(normalized, guestTmp);
    if (tmp != null) {
      return ResolvedPath(
        hostPath: _joinHost(tmpHostRoot, tmp),
        modelPath: normalized,
        zone: WorkspaceZone.tmp,
      );
    }
    return null;
  }

  /// Zone of a host path after following symlinks. Used by the read-tool
  /// traversal guard: a link inside a zone whose target lands outside
  /// every zone must not be followed by list/glob/grep walks.
  Future<WorkspaceZone> zoneOfHostPath(String hostPath) async {
    final realHost = await resolveHostPath(hostPath);
    return _classifyHost(realHost);
  }

  WorkspaceZone _classifyHost(String hostPath) {
    if (_hostInside(workspaceHostRoot, hostPath)) {
      return WorkspaceZone.workspace;
    }
    // 审计 A3：tmp 嵌在会话目录下（session/tmp），比 session 更具体——
    // 必须先判 tmp，否则会话的 tmp 文件全被误判成 chat 区。
    if (_hostInside(tmpHostRoot, hostPath)) return WorkspaceZone.tmp;
    if (_hostInside(sessionHostDir, hostPath)) return WorkspaceZone.chat;
    // E-M07: skills before external — a writable mount aliasing the skills
    // tree must not reclassify it as writable `external`.
    if (_hostInside(skillsHostDir, hostPath)) return WorkspaceZone.skills;
    if (_externalMounts.any((mount) => _hostInside(mount.host, hostPath))) {
      return WorkspaceZone.external;
    }
    return WorkspaceZone.outside;
  }

  static void _rejectNul(String value) {
    if (value.contains('\u0000')) {
      throw const PathResolutionException('path contains NUL');
    }
  }

  /// True when [a] or [b] contains a real `..` path segment.
  ///
  /// A substring test is too coarse: a legal name such as `notes..bak.txt` or
  /// a directory called `v1..v2` would be reported as an escape attempt and
  /// the user could never open it. Only a segment that is exactly `..`
  /// counts, on either separator.
  static bool _usesDotDot(String a, String b) =>
      _hasDotDotSegment(a) || _hasDotDotSegment(b);

  static bool _hasDotDotSegment(String path) {
    for (final segment in path.split(RegExp(r'[\\/]'))) {
      if (segment == '..') return true;
    }
    return false;
  }

  static String _canonHost(String path) => p.canonicalize(path);

  static String _joinHost(String root, String relative) {
    if (relative.isEmpty || relative == '.') return root;
    final posixRel = relative.replaceAll('\\', '/');
    return _canonHost(p.normalize(p.join(root, posixRel)));
  }

  static String _guestJoin(String guestRoot, String relative) {
    if (relative.isEmpty || relative == '.') return guestRoot;
    final posixRel = relative.replaceAll('\\', '/');
    return p.posix.normalize(p.posix.join(guestRoot, posixRel));
  }

  /// Relative posix path under [prefix], or null if [path] is not inside it.
  static String? _guestRelative(String path, String prefix) {
    if (path == prefix) return '';
    if (p.posix.isWithin(prefix, path)) {
      return p.posix.relative(path, from: prefix);
    }
    return null;
  }

  bool _hostInside(String root, String candidate) {
    for (final alias in _rootVariants(root)) {
      for (final cand in _rootVariants(candidate)) {
        if (p.equals(alias, cand) || p.isWithin(alias, cand)) return true;
      }
    }
    return false;
  }

  static String? relativeToHostRoot(String root, String hostPath) {
    for (final alias in _rootVariants(root)) {
      for (final cand in _rootVariants(hostPath)) {
        if (p.equals(alias, cand)) return '';
        if (p.isWithin(alias, cand)) {
          return p.relative(cand, from: alias);
        }
      }
    }
    return null;
  }

  static List<String> _rootVariants(String path) {
    final aliases = <String>{_canonHost(path)};
    try {
      aliases.add(p.canonicalize(File(path).resolveSymbolicLinksSync()));
    } on FileSystemException {
      try {
        aliases.add(p.canonicalize(Directory(path).resolveSymbolicLinksSync()));
      } on FileSystemException {
        // Path does not exist yet; lexical form is enough.
      }
    }
    return aliases.toList();
  }

  /// Follows existing symlinks, including parents of a not-yet-created file.
  static Future<String> resolveHostPath(String hostPath) async {
    try {
      if (await FileSystemEntity.isLink(hostPath)) {
        return p.canonicalize(await Link(hostPath).resolveSymbolicLinks());
      }
    } on FileSystemException {
      // Fall through to file/dir/parent walk.
    }
    try {
      if (await File(hostPath).exists()) {
        return p.canonicalize(await File(hostPath).resolveSymbolicLinks());
      }
    } on FileSystemException {
      // Continue.
    }
    try {
      if (await Directory(hostPath).exists()) {
        return p.canonicalize(await Directory(hostPath).resolveSymbolicLinks());
      }
    } on FileSystemException {
      // Continue.
    }

    final parts = <String>[];
    var current = p.normalize(hostPath);
    while (true) {
      parts.add(p.basename(current));
      final parent = p.dirname(current);
      if (parent == current) return _canonHost(hostPath);
      try {
        final realParent = await Directory(parent).resolveSymbolicLinks();
        return p.canonicalize(p.join(realParent, p.joinAll(parts.reversed)));
      } on FileSystemException {
        current = parent;
      }
    }
  }
}
