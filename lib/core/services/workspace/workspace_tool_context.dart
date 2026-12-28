import 'dart:io';

import 'package:path/path.dart' as p;

import '../../models/workspace.dart';
import '../../models/workspace_binding.dart';
import 'workspace_paths.dart';
import 'workspace_runtime.dart';

/// Which surface issued a workspace tool call.
///
/// Containment for read tools is a property of the surface, not only of
/// the workspace mode: an in-app (direct) caller may read outside the
/// workspace zones, but a LAN MCP client must not reach shared storage
/// just because the default workspace happens to be direct/non-sandboxed
/// (audit MCP C1). The default is [inApp] so every existing construction
/// site keeps today's behavior; the MCP server tags its context [mcp].
enum ToolCallerSurface { inApp, mcp }

class WorkspaceToolContext {
  const WorkspaceToolContext({
    required this.workspace,
    required this.binding,
    required this.paths,
    required this.sessionDir,
    required this.outputsDir,
    this.conversationId,
    this.runtimeStatus,
    this.runtimeRegistered = false,
    this.skillsOnly = false,
    this.callerSurface = ToolCallerSurface.inApp,
    this.allowOutsideZoneRead = false,
    this.failedMounts = const {},
  });

  /// Sandboxed `read_file` over `/skills` when no workspace is bound.
  factory WorkspaceToolContext.skillsOnly({
    required String skillsHostDir,
    String? conversationId,
  }) {
    final placeholder = p.join(
      Directory.systemTemp.path,
      'kelivo-skills-only-unused',
    );
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return WorkspaceToolContext(
      workspace: Workspace(
        id: 'skills-only',
        name: '',
        kind: WorkspaceKind.managed,
        createdAt: epoch,
        updatedAt: epoch,
      ),
      binding: const WorkspaceBinding(),
      paths: WorkspacePaths.sandboxed(
        workspaceHostRoot: placeholder,
        sessionHostDir: placeholder,
        skillsHostDir: skillsHostDir,
      ),
      sessionDir: Directory(placeholder),
      outputsDir: Directory(p.join(placeholder, 'outputs')),
      conversationId: conversationId,
      skillsOnly: true,
    );
  }

  final Workspace workspace;
  final WorkspaceBinding binding;
  final WorkspacePaths paths;
  final Directory sessionDir;
  final Directory outputsDir;
  final String? conversationId;
  final RuntimeStatus? runtimeStatus;
  final bool runtimeRegistered;
  final bool skillsOnly;

  /// Surface that issued the call; see [ToolCallerSurface].
  final ToolCallerSurface callerSurface;

  /// Explicit opt-in (Settings -> MCP Server, default off) letting an MCP
  /// caller read outside the workspace zones, restoring the pre-C1 direct
  /// behavior. Only meaningful when [callerSurface] is
  /// [ToolCallerSurface.mcp]; it never punches through a sandboxed
  /// workspace, whose outside denial stands regardless.
  final bool allowOutsideZoneRead;

  /// E-m18: guest path -> error for external mounts that failed to
  /// activate, so tool errors under them can name the mount failure
  /// instead of a generic invalid_cwd/outside-zone message.
  final Map<String, String> failedMounts;

  /// True when read tools must refuse `zone == outside` for this caller
  /// even though the workspace itself is not sandboxed.
  bool get outsideZoneReadDenied =>
      callerSurface == ToolCallerSurface.mcp && !allowOutsideZoneRead;

  WorkspaceToolContext copyWith({
    ToolCallerSurface? callerSurface,
    bool? allowOutsideZoneRead,
  }) {
    return WorkspaceToolContext(
      workspace: workspace,
      binding: binding,
      paths: paths,
      sessionDir: sessionDir,
      outputsDir: outputsDir,
      conversationId: conversationId,
      runtimeStatus: runtimeStatus,
      runtimeRegistered: runtimeRegistered,
      skillsOnly: skillsOnly,
      callerSurface: callerSurface ?? this.callerSurface,
      allowOutsideZoneRead: allowOutsideZoneRead ?? this.allowOutsideZoneRead,
      failedMounts: failedMounts,
    );
  }

  String get cwd {
    final raw = binding.cwd.isNotEmpty ? binding.cwd : workspace.defaultCwd;
    return paths.normalizeCwd(raw.isEmpty ? null : raw);
  }
}
