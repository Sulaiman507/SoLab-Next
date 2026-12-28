import 'package:solab/core/services/sandbox/environment_dependencies.dart';
import 'package:solab/core/services/sandbox/environment_installer.dart';
import 'package:solab/core/services/sandbox/workspace_channel.dart';
import 'package:solab/features/workspace/pages/external_mounts_page.dart';
import 'package:solab/features/workspace/pages/environment_download_page.dart';
import 'package:solab/features/workspace/pages/proot_options_page.dart';
import 'package:solab/features/workspace/widgets/files/workspace_prompts.dart';
import 'package:solab/features/workspace/pages/environment_variables_page.dart';
import 'environment_dependencies_section.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/providers/environment_provider.dart';
import 'package:solab/core/services/sandbox/environment_manager.dart';
import 'package:solab/core/services/sandbox/mirror_service.dart';
import 'package:solab/core/services/sandbox/rootfs_disk_usage.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';
import 'package:solab/features/workspace/widgets/environment/environment_chrome.dart';
import 'package:solab/features/workspace/widgets/environment/environment_dialogs.dart';
import 'package:solab/features/workspace/widgets/environment/environment_keys.dart';
import 'package:solab/features/workspace/widgets/environment/environment_labels.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/features/workspace/workspace_layout.dart';
import 'package:solab/shared/utils/format_bytes.dart';
import 'package:solab/shared/widgets/animated_progress_bar.dart';
import 'package:solab/shared/widgets/ios_settings_rows.dart';
import 'package:solab/shared/widgets/ios_tile_button.dart';
import 'package:solab/shared/widgets/section_card.dart';
import 'package:solab/shared/widgets/snackbar.dart';
import 'package:solab/theme/app_font_weights.dart';
import 'package:solab/theme/app_semantic_colors.dart';

/// Embeddable environment body for the Environment page and desktop settings.
class EnvironmentPane extends StatefulWidget {
  const EnvironmentPane({super.key, this.padding, this.embedded = false});

  static const installKey = EnvironmentPaneKeys.install;
  static const cancelKey = EnvironmentPaneKeys.cancel;
  static const retryKey = EnvironmentPaneKeys.retry;
  static const acceptChecksumKey = EnvironmentPaneKeys.acceptChecksum;
  static const repairKey = EnvironmentPaneKeys.repair;
  static const resetKey = EnvironmentPaneKeys.reset;
  static const systemUpdateKey = EnvironmentPaneKeys.systemUpdate;
  static const checkUpdateKey = EnvironmentPaneKeys.checkUpdate;
  static const updateKey = EnvironmentPaneKeys.update;
  static const downloadProgressKey = EnvironmentPaneKeys.downloadProgress;
  static const detectingMirrorsKey = EnvironmentPaneKeys.detectingMirrors;
  static const restartBannerKey = EnvironmentPaneKeys.restartBanner;
  static const nativeExplanationKey = EnvironmentPaneKeys.nativeExplanation;
  static const mirrorsSectionKey = EnvironmentPaneKeys.mirrorsSection;
  static const browseKey = EnvironmentPaneKeys.browse;
  static const detectAllKey = EnvironmentPaneKeys.detectAll;
  static const sizeRowKey = EnvironmentPaneKeys.sizeRow;
  static const pathRowKey = EnvironmentPaneKeys.pathRow;
  static const sizeTimeoutKey = EnvironmentPaneKeys.sizeTimeout;
  static const infoCopyKey = EnvironmentPaneKeys.infoCopy;

  static Key detectKey(MirrorCategory category) =>
      EnvironmentPaneKeys.detect(category);

  static Key useMirrorKey(MirrorCategory category) =>
      EnvironmentPaneKeys.useMirror(category);

  /// Tests replace this to avoid [path_provider] platform-channel hangs.
  @visibleForTesting
  static Future<int?> Function()? debugDiskUsage;

  /// 容量读数应覆盖的目录：整个环境目录，而不只是 rootfs。
  ///
  /// rootfs 位于 `<env>/rootfs`（iOS 为 `<env>/alpine-rootfs`），所以环境
  /// 目录就是它的父目录。按父目录计量，中断安装遗留的 `staging/` 和残留
  /// 的 `.part` 下载才会出现在用户查看的容量里；不像 rootfs 的路径则
  /// 按原样计量，避免误量上级目录。本改动只影响读数，不改变任何删除行为。
  @visibleForTesting
  static Directory environmentUsageDir(Directory rootfsDir) {
    final name = p.basename(rootfsDir.path);
    if (name == 'rootfs' || name == 'alpine-rootfs') {
      return Directory(p.dirname(rootfsDir.path));
    }
    return rootfsDir;
  }

  /// Measurement budget. On timeout the size cell shows "—" instead of spinning.
  @visibleForTesting
  static Duration diskUsageTimeout = const Duration(seconds: 20);

  final EdgeInsetsGeometry? padding;
  final bool embedded;

  @override
  State<EnvironmentPane> createState() => _EnvironmentPaneState();
}

class _EnvironmentPaneState extends State<EnvironmentPane> {
  bool _busy = false;
  EnvironmentPhase? _lastDependenciesPhase;
  bool get _dependenciesBusy =>
      context.read<EnvironmentDependencies?>()?.busy ?? false;
  bool _checkedUpdate = false;
  int? _diskUsageBytes;
  String? _rootfsPath;
  bool _diskUsageTimedOut = false;
  bool _sizeLoading = false;
  bool _seededDisk = false;
  EnvironmentPhase? _lastDiskPhase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final runtime = context.read<WorkspaceRuntimeProvider>();
      if (runtime.lastStatus == null) {
        unawaited(runtime.refresh());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final env = context.read<EnvironmentProvider>();
    if (!_seededDisk) {
      _seededDisk = true;
      _rootfsPath = env.state.rootfsDir;
      final cached = env.cachedDiskBytes;
      if (cached != null) {
        _diskUsageBytes = cached;
      }
    }
    _maybeRefreshDisk(env.state.phase);
  }

  Future<void> _loadDiskUsage({bool force = false}) async {
    if (_sizeLoading) return;
    if (force) {
      _diskUsageTimedOut = false;
    }
    _sizeLoading = true;
    try {
      final env = context.read<EnvironmentProvider>();
      final state = env.state;
      final override = EnvironmentPane.debugDiskUsage;

      String? displayPath = state.rootfsDir;
      String? usagePath;
      if (override == null) {
        try {
          final resolved = await resolveRootfsUsageDir(
            rootfsDir: state.rootfsDir,
          ).timeout(const Duration(seconds: 2));
          // 缓存键用整个环境目录（计量范围）；路径行仍显示 rootfs 目录。
          usagePath = EnvironmentPane.environmentUsageDir(resolved).path;
          if (displayPath == null || displayPath.isEmpty) {
            displayPath = resolved.path;
          }
        } catch (_) {}
      }
      if (mounted && displayPath != null && displayPath != _rootfsPath) {
        setState(() => _rootfsPath = displayPath);
      }

      final cached = env.cachedDiskBytesFor(usagePath ?? displayPath);
      if (mounted && cached != null && _diskUsageBytes == null) {
        setState(() {
          _diskUsageBytes = cached;
          _diskUsageTimedOut = false;
        });
      }

      try {
        final bytes = override != null
            ? await override()
            : await _computeDiskUsage().timeout(
                EnvironmentPane.diskUsageTimeout,
              );
        if (!mounted) return;
        if (bytes == null) {
          if (_diskUsageBytes == null) {
            setState(() => _diskUsageTimedOut = true);
          }
          return;
        }
        setState(() {
          _diskUsageBytes = bytes;
          _diskUsageTimedOut = false;
          if (displayPath != null) _rootfsPath = displayPath;
        });
        if (override == null) {
          unawaited(
            env.setCachedDiskUsage(
              bytes: bytes,
              root: usagePath ?? displayPath,
            ),
          );
        }
      } on TimeoutException {
        if (!mounted) return;
        if (_diskUsageBytes == null) {
          setState(() => _diskUsageTimedOut = true);
        }
      }
    } catch (_) {
      // path_provider is unavailable in some tests; keep the cached value.
      if (mounted && _diskUsageBytes == null) {
        setState(() => _diskUsageTimedOut = true);
      }
    } finally {
      _sizeLoading = false;
    }
  }

  Future<int> _computeDiskUsage() async {
    final dir = await _resolveEnvironmentUsageDir().timeout(
      const Duration(seconds: 2),
    );
    final sw = Stopwatch()..start();
    final bytes = await measureDirectorySize(dir);
    debugPrint(
      'workspace disk usage: $bytes bytes in ${sw.elapsedMilliseconds}ms '
      'path=${dir.path}',
    );
    return bytes;
  }

  /// 解析容量计量目录：先解析 rootfs 目录，再取整个环境目录（含 staging/
  /// 下载残留），而不是只量 rootfs 本身。
  Future<Directory> _resolveEnvironmentUsageDir() async {
    final rootfsDir = context.read<EnvironmentProvider>().state.rootfsDir;
    final dir = await resolveRootfsUsageDir(rootfsDir: rootfsDir);
    return EnvironmentPane.environmentUsageDir(dir);
  }

  void _maybeRefreshDisk(EnvironmentPhase phase) {
    if (_lastDiskPhase == phase) return;
    _lastDiskPhase = phase;
    if (phase == EnvironmentPhase.ready ||
        phase == EnvironmentPhase.notInstalled) {
      unawaited(_loadDiskUsage(force: true));
    }
  }

  Future<void> _refreshRuntime() async {
    if (!mounted) return;
    await context.read<WorkspaceRuntimeProvider>().refresh();
  }

  Future<void> _install() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null || _busy || _dependenciesBusy) return;
    setState(() => _busy = true);
    try {
      if (manager is EnvironmentInstaller) {
        final confirmed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) =>
                EnvironmentDownloadPage(installer: manager, install: true),
          ),
        );
        if (confirmed != true || !mounted) return;
        if (await manager.rootfsDir.exists()) {
          if (!mounted) return;
          final l10n = AppLocalizations.of(context)!;
          final replace = await showWorkspaceConfirm(
            context: context,
            title: l10n.workspaceEnvReplaceSystem,
            message: l10n.workspaceEnvReplaceSystemHint,
            confirmLabel: l10n.workspaceEnvReplaceSystem,
            destructive: true,
          );
          if (!replace || !mounted) return;
        }
      }
      // E-m09: a false return means another operation is running.
      if (!await manager.install()) {
        if (mounted) {
          showAppSnackBar(
            context,
            message: AppLocalizations.of(context)!.workspaceEnvBusyAlready,
            type: NotificationType.warning,
          );
        }
        return;
      }
      await _refreshRuntime();
      if (!mounted) return;
      // E-m01: kept-ready failure is in lastFailureCode now.
      if (manager is EnvironmentInstaller &&
          manager.env.state.phase == EnvironmentPhase.ready &&
          manager.env.state.lastFailureCode != null) {
        showAppSnackBar(
          context,
          message: workspaceEnvErrorMessage(
            AppLocalizations.of(context)!,
            manager.env.state.lastFailureCode,
          ),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// E-M10: explicit user confirmation is the only way a corroborated
  /// rolling-checksum refresh is accepted; then install retries from
  /// the retained archive against the newly accepted pin.
  Future<void> _acceptChecksum() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null || _busy || _dependenciesBusy) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showWorkspaceConfirm(
      context: context,
      title: l10n.workspaceEnvAcceptChecksumTitle,
      message: l10n.workspaceEnvAcceptChecksumHint,
      confirmLabel: l10n.workspaceEnvAcceptChecksum,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      if (!await manager.acceptChecksumRefresh()) return;
      await manager.install();
      await _refreshRuntime();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null) return;
    await manager.cancel();
  }

  Future<void> _repair() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null || _busy || _dependenciesBusy) return;
    setState(() => _busy = true);
    try {
      if (!await manager.repair() && mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.workspaceEnvBusyAlready,
          type: NotificationType.warning,
        );
      }
      await _refreshRuntime();
    } catch (e) {
      // E-m07
      if (mounted) {
        showAppSnackBar(context, message: '$e', type: NotificationType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _systemUpdate() async {
    final dependencies = context.read<EnvironmentDependencies?>();
    if (dependencies == null ||
        !dependencies.supportsPackages ||
        _busy ||
        _dependenciesBusy) {
      return;
    }
    final confirmed = await confirmSystemUpdate(
      context,
      command: dependencies.systemUpdateCommand,
    );
    if (!confirmed || !mounted) return;
    // Start the upgrade first (it sets systemUpdating synchronously), so
    // the dialog opens already showing the running state.
    unawaited(dependencies.updateSystem());
    if (!dependencies.systemUpdating) return;
    await showSystemUpdateDialog(context, dependencies);
    if (mounted) unawaited(_refreshRuntime());
  }

  Future<void> _reset() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null || _busy || _dependenciesBusy) return;
    final confirmed = await confirmEnvironmentReset(context);
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final env = context.read<EnvironmentProvider>();
    try {
      await manager.reset();
      unawaited(env.clearCachedDiskUsage());
      await _refreshRuntime();
      if (mounted) {
        setState(() {
          _diskUsageBytes = null;
          _diskUsageTimedOut = false;
        });
        unawaited(_loadDiskUsage(force: true));
      }
    } catch (e) {
      // E-m07
      if (mounted) {
        showAppSnackBar(context, message: '$e', type: NotificationType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkForUpdate() async {
    final manager = context.read<EnvironmentManager?>();
    if (manager == null || _busy || _dependenciesBusy) return;
    final available = context
        .read<EnvironmentProvider>()
        .state
        .availableVersion;
    if (available != null && available.isNotEmpty) {
      await _install();
      return;
    }
    setState(() => _busy = true);
    try {
      final found = await manager.checkForUpdate();
      if (!mounted) return;
      setState(() => _checkedUpdate = true);
      if (!found) {
        // E-m04: rolling installs cannot be proven up to date.
        final rolling =
            context.read<EnvironmentProvider>().state.version == 'rolling';
        showAppSnackBar(
          context,
          message: rolling
              ? AppLocalizations.of(context)!.workspaceEnvRollingUnknown
              : AppLocalizations.of(context)!.workspaceEnvUpToDate,
          type: NotificationType.info,
        );
      }
    } catch (e) {
      // E-m07
      if (mounted) {
        showAppSnackBar(context, message: '$e', type: NotificationType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyPath(String path) async {
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.workspaceEnvPathCopied,
      type: NotificationType.success,
    );
  }

  Future<void> _detectAll() async {
    final mirrors = context.read<MirrorService?>();
    final manager = context.read<EnvironmentManager?>();
    if (mirrors == null || manager == null || _busy) return;
    await runDetectFastMirrors(
      context: context,
      mirrors: mirrors,
      categories: manager.mirrorCategories,
    );
  }

  @override
  Widget build(BuildContext context) {
    final environment = context.watch<EnvironmentProvider>();
    final dependencies = context.watch<EnvironmentDependencies?>();
    if (dependencies != null &&
        _lastDependenciesPhase != environment.state.phase) {
      _lastDependenciesPhase = environment.state.phase;
      if (environment.state.phase == EnvironmentPhase.ready) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(dependencies.refresh());
        });
      }
    }
    context.watch<WorkspaceRuntimeProvider>();
    context.watch<EnvironmentManager?>();
    context.watch<MirrorService?>();
    final padding = widget.padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 16);
    final children = workspaceEnvIsDesktopTarget()
        ? _nativeChildren()
        : _sandboxChildren();
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
    }
    return ListView(padding: padding, children: children);
  }

  List<Widget> _nativeChildren() {
    final l10n = AppLocalizations.of(context)!;
    final shell = workspaceEnvNativeShellPath();
    return [
      _StatusCard(
        diskUsageBytes: null,
        rootfsPath: shell,
        desktopNative: true,
        onCopyPath: () => unawaited(_copyPath(shell)),
      ),
      KeyedSubtree(
        key: EnvironmentPane.nativeExplanationKey,
        child: IosSectionFooter(text: l10n.workspaceEnvNativeExplanation),
      ),
      IosSectionFooter(text: l10n.workspaceEnvNativeUnsandboxed),
      ..._variablesSection(),
    ];
  }

  List<Widget> _sandboxChildren() {
    final l10n = AppLocalizations.of(context)!;
    final state = context.watch<EnvironmentProvider>().state;
    context.watch<WorkspaceRuntimeProvider>();
    final manager = context.watch<EnvironmentManager?>();
    final dependencies = context.watch<EnvironmentDependencies?>();
    final busy = _busy || (dependencies?.busy ?? false);
    final ready = state.phase == EnvironmentPhase.ready;
    final showBrowse = ready && !workspaceEnvIsDesktopTarget();
    final showExternalMounts = WorkspaceChannel.isSupportedPlatform;
    final showMirrors = ready && manager != null;
    final showActions =
        manager != null &&
        (ready ||
            state.phase == EnvironmentPhase.needsRestart ||
            state.phase == EnvironmentPhase.error);

    return [
      _StatusCard(
        diskUsageBytes: _diskUsageBytes,
        diskUsageTimedOut: _diskUsageTimedOut,
        rootfsPath: _rootfsPath,
        busy: busy,
        onInstall: () => unawaited(_install()),
        onCancel: () => unawaited(_cancel()),
        onRetry: () => unawaited(_install()),
        onAcceptChecksum: () => unawaited(_acceptChecksum()),
        onCopyPath: _rootfsPath == null
            ? null
            : () => unawaited(_copyPath(_rootfsPath!)),
      ),
      if (showBrowse || showExternalMounts) ...[
        IosSectionHeader(text: l10n.workspaceEnvBrowseSection),
        SectionCard(
          children: [
            if (showBrowse)
              KeyedSubtree(
                key: EnvironmentPane.browseKey,
                child: IosNavRow(
                  icon: Lucide.HardDrive,
                  label: l10n.workspaceEnvBrowseFiles,
                  subtitle: l10n.workspaceEnvBrowseFilesDetail,
                  onTap: () => unawaited(openRootfsBrowserPage(context)),
                ),
              ),
            if (showBrowse && showExternalMounts) const IosRowDivider(),
            if (showExternalMounts)
              IosNavRow(
                icon: Lucide.FolderOpen,
                label: l10n.workspaceExternalMount,
                subtitle: l10n.workspaceExternalMountSubtitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ExternalMountsPage(),
                  ),
                ),
              ),
          ],
        ),
      ],
      if (showMirrors)
        _MirrorsSection(
          busy: busy,
          onDetectAll: () => unawaited(_detectAll()),
          onOpenCategory: (category) =>
              unawaited(openMirrorPage(context, category: category)),
        ),
      if (dependencies != null && dependencies.supportsPackages)
        EnvironmentDependenciesSection(
          service: dependencies,
          enabled: ready && !_busy,
        ),
      ..._variablesSection(),
      if (showActions) ...[
        IosSectionHeader(text: l10n.workspaceEnvActionsSection),
        SectionCard(
          children: [
            if (ready) ...[
              KeyedSubtree(
                key: EnvironmentPane.repairKey,
                child: IosNavRow(
                  icon: Lucide.Wrench,
                  label: l10n.workspaceEnvRepair,
                  subtitle: l10n.workspaceEnvRepairDetail,
                  trailing: const SizedBox.shrink(),
                  onTap: busy ? null : () => unawaited(_repair()),
                ),
              ),
              const IosRowDivider(),
              KeyedSubtree(
                key: EnvironmentPane.checkUpdateKey,
                child: KeyedSubtree(
                  key:
                      state.availableVersion != null &&
                          state.availableVersion!.isNotEmpty
                      ? EnvironmentPane.updateKey
                      : const ValueKey<String>('workspace-env-check-only'),
                  child: IosNavRow(
                    icon: Lucide.RotateCcw,
                    label: l10n.workspaceEnvCheckForUpdate,
                    subtitle: _updateDetail(l10n, state),
                    trailing: const SizedBox.shrink(),
                    onTap: busy ? null : () => unawaited(_checkForUpdate()),
                  ),
                ),
              ),
              if (dependencies != null && dependencies.supportsPackages) ...[
                const IosRowDivider(),
                KeyedSubtree(
                  key: EnvironmentPane.systemUpdateKey,
                  child: IosNavRow(
                    icon: Lucide.RefreshCw,
                    label: l10n.workspaceEnvSystemUpdate,
                    subtitle: dependencies.systemUpdateCommand,
                    trailing: const SizedBox.shrink(),
                    onTap: busy ? null : () => unawaited(_systemUpdate()),
                  ),
                ),
              ],
              const IosRowDivider(),
            ],
            KeyedSubtree(
              key: EnvironmentPane.resetKey,
              child: IosNavRow(
                icon: Lucide.Trash2,
                label: l10n.workspaceEnvReset,
                destructive: true,
                trailing: const SizedBox.shrink(),
                onTap: busy ? null : () => unawaited(_reset()),
              ),
            ),
          ],
        ),
      ],
      if (manager is EnvironmentInstaller) ...[
        IosSectionHeader(text: l10n.workspaceEnvSystemImage),
        SectionCard(
          children: [
            IosNavRow(
              key: const ValueKey('environment-download-source'),
              icon: Lucide.Download,
              label: ready
                  ? l10n.workspaceEnvReplaceSystem
                  : l10n.workspaceEnvSystemImage,
              subtitle: environmentDownloadSourceLabel(
                l10n,
                context.watch<EnvironmentProvider>().downloadSource,
              ),
              onTap: busy ? null : () => unawaited(_install()),
            ),
            const IosRowDivider(),
            IosNavRow(
              key: const ValueKey('environment-proot-options'),
              icon: Lucide.Terminal,
              label: l10n.workspaceEnvProotOptions,
              onTap: busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProotOptionsPage(),
                      ),
                    ),
            ),
          ],
        ),
      ],
      IosSectionFooter(text: l10n.workspaceEnvInfoBody),
    ];
  }

  List<Widget> _variablesSection() {
    final l10n = AppLocalizations.of(context)!;
    return [
      IosSectionHeader(text: l10n.workspaceEnvVariablesTitle),
      SectionCard(
        children: [
          IosNavRow(
            key: const ValueKey('environment-variables-entry'),
            icon: Lucide.KeyRound,
            label: l10n.workspaceEnvVariablesTitle,
            subtitle: l10n.workspaceEnvVariablesEntryDetail,
            onTap: () => openEnvironmentVariablesPage(context),
          ),
        ],
      ),
    ];
  }

  String? _updateDetail(AppLocalizations l10n, EnvironmentState state) {
    final available = state.availableVersion;
    if (available != null && available.isNotEmpty) {
      return l10n.workspaceEnvUpdateAvailableShort(available);
    }
    if (_checkedUpdate) return l10n.workspaceEnvUpdateCurrent;
    return null;
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    this.diskUsageBytes,
    this.diskUsageTimedOut = false,
    this.rootfsPath,
    this.desktopNative = false,
    this.busy = false,
    this.onInstall,
    this.onCancel,
    this.onRetry,
    this.onAcceptChecksum,
    this.onCopyPath,
  });

  final int? diskUsageBytes;
  final bool diskUsageTimedOut;
  final String? rootfsPath;
  final bool desktopNative;
  final bool busy;
  final VoidCallback? onInstall;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onAcceptChecksum;
  final VoidCallback? onCopyPath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final env = context.watch<EnvironmentProvider>();
    final runtime = context.watch<WorkspaceRuntimeProvider>();
    final state = env.state;
    final status = runtime.lastStatus;
    final engine = workspaceEnvEngineLabel(
      l10n: l10n,
      state: state,
      status: status,
    );
    final icon = workspaceEnvEngineIcon(
      state: state,
      status: status,
      desktopNative: desktopNative,
    );

    final installing =
        state.phase == EnvironmentPhase.downloading ||
        state.phase == EnvironmentPhase.verifying ||
        state.phase == EnvironmentPhase.extracting ||
        state.phase == EnvironmentPhase.patching;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosSectionHeader(text: l10n.workspaceEnvTitle, first: true),
        SectionCard(
          children: [
            IosNavRow(
              icon: icon,
              label: engine,
              subtitle: desktopNative
                  ? null
                  : workspaceEnvPhaseLabel(l10n, state.phase),
              trailing: const SizedBox.shrink(),
            ),
            if (desktopNative) ...[
              const IosRowDivider(),
              EnvironmentMetricRow(
                label: l10n.workspaceEnvPathLabel,
                onTap: onCopyPath,
                value: Text(
                  workspaceEnvMiddleTruncate(rootfsPath ?? ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: cs.onSurface,
                  ),
                ),
              ),
            ] else if (state.phase == EnvironmentPhase.notInstalled)
              _NotInstalledBody(busy: busy, onInstall: onInstall)
            else if (installing)
              _InstallingBody(state: state, onCancel: onCancel)
            else if (state.phase == EnvironmentPhase.error ||
                (state.phase == EnvironmentPhase.ready &&
                    state.lastFailureCode ==
                        EnvironmentError.checksumRefreshAvailable))
              _ErrorBody(
                state: state,
                busy: busy,
                onRetry: onRetry,
                onAcceptChecksum: onAcceptChecksum,
              )
            else if (state.phase == EnvironmentPhase.needsRestart)
              const _RestartBanner()
            else ...[
              const IosRowDivider(),
              EnvironmentMetricRow(
                label: l10n.workspaceEnvStatusLabel,
                value: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.workspaceEnvStatusInstalled,
                      style: TextStyle(fontSize: 14, color: cs.onSurface),
                    ),
                    const SizedBox(width: 6),
                    Icon(Lucide.Check, size: 16, color: colors.success),
                  ],
                ),
              ),
              const IosRowDivider(),
              KeyedSubtree(
                key: EnvironmentPane.sizeRowKey,
                child: EnvironmentMetricRow(
                  label: l10n.workspaceEnvSizeLabel,
                  value: _sizeValue(context, l10n, cs),
                ),
              ),
              if (useDesktopWorkspaceLayout(context) &&
                  rootfsPath != null &&
                  rootfsPath!.isNotEmpty) ...[
                const IosRowDivider(),
                KeyedSubtree(
                  key: EnvironmentPane.pathRowKey,
                  child: EnvironmentMetricRow(
                    label: l10n.workspaceEnvPathLabel,
                    onTap: onCopyPath,
                    value: Text(
                      workspaceEnvMiddleTruncate(rootfsPath!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
              if (state.installedAt != null) ...[
                const IosRowDivider(),
                EnvironmentMetricRow(
                  label: l10n.workspaceEnvInstalledAtLabel,
                  value: Text(
                    workspaceEnvRelativeTime(l10n, state.installedAt!),
                    style: TextStyle(fontSize: 14, color: cs.onSurface),
                  ),
                ),
              ],
              if (state.arch != null && state.arch!.isNotEmpty) ...[
                const IosRowDivider(),
                EnvironmentMetricRow(
                  label: l10n.workspaceEnvArchLabel,
                  value: Text(
                    state.version != null && state.version!.isNotEmpty
                        ? l10n.workspaceEnvArchVersion(
                            state.arch!,
                            workspaceEnvDisplayVersion(
                              state.version,
                              fallback: state.version!,
                            ),
                          )
                        : state.arch!,
                    style: TextStyle(fontSize: 14, color: cs.onSurface),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 8),
          ],
        ),
      ],
    );
  }

  Widget _sizeValue(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
  ) {
    if (diskUsageBytes != null) {
      return Text(
        formatBytes(diskUsageBytes!),
        style: TextStyle(fontSize: 14, color: cs.onSurface),
      );
    }
    if (diskUsageTimedOut) {
      return Tooltip(
        message: l10n.workspaceEnvSizeTimeout,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '—',
              key: EnvironmentPane.sizeTimeoutKey,
              style: TextStyle(fontSize: 14, color: cs.onSurface),
            ),
            Text(
              l10n.workspaceEnvSizeTimeout,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      );
    }
    return const EnvironmentInlineSpinner();
  }
}

class _NotInstalledBody extends StatelessWidget {
  const _NotInstalledBody({required this.busy, required this.onInstall});

  final bool busy;
  final VoidCallback? onInstall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.workspaceEnvInstallDescription,
            style: TextStyle(
              fontSize: 14,
              height: 1.35,
              color: cs.onSurface.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            defaultTargetPlatform == TargetPlatform.iOS
                ? l10n.workspaceEnvInstallSubtitleIos
                : l10n.workspaceEnvInstallSubtitleAndroid,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 12),
          KeyedSubtree(
            key: EnvironmentPane.installKey,
            child: IosTileButton(
              icon: Lucide.Download,
              label: l10n.workspaceEnvInstallEnvironment,
              backgroundColor: cs.primary,
              enabled: !busy && onInstall != null,
              onTap: onInstall ?? () {},
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallingBody extends StatelessWidget {
  const _InstallingBody({required this.state, required this.onCancel});

  final EnvironmentState state;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final phase = workspaceEnvPhaseLabel(l10n, state.phase);
    final downloaded = state.bytesDownloaded;
    final total = state.bytesTotal;
    final showBytes = downloaded != null && total != null && total > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedProgressBar(fraction: workspaceEnvProgressFraction(state)),
          const SizedBox(height: 8),
          Text(
            key: EnvironmentPane.downloadProgressKey,
            showBytes
                ? l10n.workspaceEnvDownloadLine(
                    formatBytes(downloaded),
                    formatBytes(total),
                    phase,
                  )
                : phase,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (state.phase == EnvironmentPhase.downloading &&
              onCancel != null) ...[
            const SizedBox(height: 12),
            KeyedSubtree(
              key: EnvironmentPane.cancelKey,
              child: IosTileButton(
                icon: Lucide.X,
                label: l10n.workspaceEnvCancel,
                onTap: onCancel!,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({
    required this.state,
    required this.busy,
    required this.onRetry,
    this.onAcceptChecksum,
  });

  final EnvironmentState state;
  final bool busy;
  final VoidCallback? onRetry;
  final VoidCallback? onAcceptChecksum;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            workspaceEnvErrorMessage(
              l10n,
              state.errorMessage ?? state.lastFailureCode,
            ),
            style: TextStyle(fontSize: 14, height: 1.35, color: cs.error),
          ),
          if (state.errorDetails != null && state.errorDetails!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              l10n.workspaceEnvErrorDetailsLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                state.errorDetails!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontFamily: 'monospace',
                  color: cs.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ),
          ],
          if (workspaceEnvIsInsufficientDisk(
            state.errorMessage ?? state.lastFailureCode,
          )) ...[
            const SizedBox(height: 8),
            Text(
              l10n.workspaceEnvErrorInsufficientDiskHint,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
          if (state.errorMessage == EnvironmentError.checksumRefreshAvailable ||
              state.lastFailureCode ==
                  EnvironmentError.checksumRefreshAvailable) ...[
            const SizedBox(height: 12),
            KeyedSubtree(
              key: EnvironmentPane.acceptChecksumKey,
              child: IosTileButton(
                icon: Lucide.ShieldCheck,
                label: l10n.workspaceEnvAcceptChecksum,
                backgroundColor: cs.error,
                enabled: !busy && onAcceptChecksum != null,
                onTap: onAcceptChecksum ?? () {},
              ),
            ),
          ],
          const SizedBox(height: 12),
          KeyedSubtree(
            key: EnvironmentPane.retryKey,
            child: IosTileButton(
              icon: Lucide.RotateCcw,
              label: l10n.workspaceEnvRetry,
              backgroundColor: cs.primary,
              enabled: !busy && onRetry != null,
              onTap: onRetry ?? () {},
            ),
          ),
        ],
      ),
    );
  }
}

class _RestartBanner extends StatelessWidget {
  const _RestartBanner();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    return Padding(
      key: EnvironmentPane.restartBannerKey,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceFill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Icon(Lucide.TriangleAlert, size: 18, color: colors.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.workspaceEnvRestartDoneBanner,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: AppFontWeights.medium,
                    color: colors.onWarningContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: const Duration(milliseconds: 180));
  }
}

class _MirrorsSection extends StatelessWidget {
  const _MirrorsSection({
    required this.busy,
    required this.onDetectAll,
    required this.onOpenCategory,
  });

  final bool busy;
  final VoidCallback onDetectAll;
  final ValueChanged<MirrorCategory> onOpenCategory;

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<EnvironmentManager?>();
    if (manager == null) return const SizedBox.shrink();
    final categories = manager.mirrorCategories.toList();
    final l10n = AppLocalizations.of(context)!;
    final env = context.watch<EnvironmentProvider>();

    return Column(
      key: EnvironmentPane.mirrorsSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosSectionHeader(text: l10n.workspaceEnvMirrorsSection),
        SectionCard(
          children: [
            KeyedSubtree(
              key: EnvironmentPane.detectAllKey,
              child: IosNavRow(
                icon: Lucide.Gauge,
                label: l10n.workspaceEnvDetectFastMirrors,
                trailing: const SizedBox.shrink(),
                onTap: busy ? null : onDetectAll,
              ),
            ),
            for (final category in categories) ...[
              const IosRowDivider(),
              KeyedSubtree(
                key: EnvironmentPane.detectKey(category),
                child: IosNavRow(
                  icon: _categoryIcon(category),
                  label: workspaceEnvCategoryLabel(l10n, category),
                  detailText: workspaceEnvSelectionLabel(
                    l10n,
                    env.mirrors[category],
                    category: category,
                  ),
                  onTap: busy ? null : () => onOpenCategory(category),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  IconData _categoryIcon(MirrorCategory category) {
    switch (category) {
      case MirrorCategory.apk:
      case MirrorCategory.apt:
      case MirrorCategory.pacman:
        return Lucide.Package;
      case MirrorCategory.pip:
        return Lucide.Braces;
      case MirrorCategory.npm:
        return Lucide.Boxes;
    }
  }
}
