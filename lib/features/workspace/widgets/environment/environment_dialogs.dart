import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/providers/environment_provider.dart';
import 'package:solab/core/services/sandbox/environment_dependencies.dart';
import 'package:solab/core/services/sandbox/mirror_service.dart';
import 'package:solab/features/settings/widgets/custom_theme_widgets.dart';
import 'package:solab/features/workspace/pages/mirror_page.dart';
import 'package:solab/features/workspace/pages/rootfs_browser_page.dart';
import 'package:solab/features/workspace/widgets/environment/environment_labels.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/features/workspace/workspace_layout.dart';
import 'package:solab/shared/widgets/ios_tile_button.dart';
import 'package:solab/shared/widgets/snackbar.dart';
import 'package:solab/shared/widgets/task_progress_dialog.dart';
import 'package:solab/theme/app_font_weights.dart';
import 'package:provider/provider.dart';

abstract final class EnvironmentDialogKeys {
  static const resetConfirm = ValueKey<String>('workspace-env-reset-confirm');
  static const resetCancel = ValueKey<String>('workspace-env-reset-cancel');
  static const systemUpdateConfirm =
      ValueKey<String>('workspace-env-system-update-confirm');
  static const systemUpdateCancel =
      ValueKey<String>('workspace-env-system-update-cancel');
  static const systemUpdateClose =
      ValueKey<String>('workspace-env-system-update-close');
}

/// Confirms a full-system upgrade. Shows the exact command that will run
/// so the user knows what the button does on their distro.
Future<bool> confirmSystemUpdate(
  BuildContext context, {
  required String command,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final cs = Theme.of(context).colorScheme;
  final ok = await showAppDialog<bool>(
    context,
    maxWidth: 420,
    child: Builder(
      builder: (dialogContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.workspaceEnvSystemUpdateConfirmTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.workspaceEnvSystemUpdateConfirmMessage(command),
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 16),
              IosTileButton(
                key: EnvironmentDialogKeys.systemUpdateConfirm,
                icon: Lucide.RefreshCw,
                label: l10n.workspaceEnvSystemUpdate,
                backgroundColor: cs.primary,
                onTap: () => Navigator.of(dialogContext).pop(true),
              ),
              const SizedBox(height: 8),
              IosTileButton(
                key: EnvironmentDialogKeys.systemUpdateCancel,
                icon: Lucide.X,
                label: l10n.workspaceEnvCancel,
                onTap: () => Navigator.of(dialogContext).pop(false),
              ),
            ],
          ),
        );
      },
    ),
  );
  return ok == true;
}

/// Shows the live log of a full-system upgrade. The dialog stays open
/// while the upgrade runs; Cancel stops it, Close dismisses it once it
/// finishes (success or failure). The upgrade itself lives in the
/// process-wide [EnvironmentDependencies] service, so dismissing the
/// dialog never orphans the run — cancelling is the only way to stop it.
Future<void> showSystemUpdateDialog(
  BuildContext context,
  EnvironmentDependencies service,
) {
  return showAppDialog<void>(
    context,
    maxWidth: 560,
    dismissible: false,
    child: _SystemUpdateDialog(service: service),
  );
}

class _SystemUpdateDialog extends StatefulWidget {
  const _SystemUpdateDialog({required this.service});

  final EnvironmentDependencies service;

  @override
  State<_SystemUpdateDialog> createState() => _SystemUpdateDialogState();
}

class _SystemUpdateDialogState extends State<_SystemUpdateDialog> {
  final _scrollController = ScrollController();
  bool _followTail = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      _followTail = _scrollController.position.extentAfter <= 24;
    });
    widget.service.addListener(_scrollToTail);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToTail());
  }

  @override
  void dispose() {
    widget.service.removeListener(_scrollToTail);
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTail() {
    if (!_followTail || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(
        _scrollController.position.maxScrollExtent,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final service = widget.service;
        final running = service.systemUpdating;
        final failed = !running && service.failure != null;
        final status = running
            ? l10n.workspaceEnvSystemUpdateRunning
            : failed
            ? l10n.workspaceEnvSystemUpdateFailed
            : l10n.workspaceEnvSystemUpdateDone;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.workspaceEnvSystemUpdate,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (running)
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    )
                  else
                    Icon(
                      failed ? Lucide.TriangleAlert : Lucide.Check,
                      size: 16,
                      color: failed ? cs.error : cs.primary,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      status,
                      style: const TextStyle(fontSize: 14, height: 1.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 320),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      service.log.isEmpty
                          ? l10n.workspaceEnvSystemUpdateRunning
                          : service.log,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (running)
                IosTileButton(
                  key: EnvironmentDialogKeys.systemUpdateCancel,
                  icon: Lucide.X,
                  label: l10n.workspaceEnvCancel,
                  onTap: () {
                    unawaited(service.cancel());
                    Navigator.of(context).pop();
                  },
                )
              else
                IosTileButton(
                  key: EnvironmentDialogKeys.systemUpdateClose,
                  icon: Lucide.Check,
                  label: l10n.workspaceEnvClose,
                  backgroundColor: cs.primary,
                  onTap: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        );
      },
    );
  }
}

Future<bool> confirmEnvironmentReset(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final cs = Theme.of(context).colorScheme;
  final ok = await showAppDialog<bool>(
    context,
    maxWidth: 420,
    child: Builder(
      builder: (dialogContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.workspaceEnvResetConfirmTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.workspaceEnvResetConfirmMessage,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 16),
              IosTileButton(
                key: EnvironmentDialogKeys.resetConfirm,
                icon: Lucide.Trash2,
                label: l10n.workspaceEnvReset,
                backgroundColor: cs.error,
                onTap: () => Navigator.of(dialogContext).pop(true),
              ),
              const SizedBox(height: 8),
              IosTileButton(
                key: EnvironmentDialogKeys.resetCancel,
                icon: Lucide.X,
                label: l10n.workspaceEnvCancel,
                onTap: () => Navigator.of(dialogContext).pop(false),
              ),
            ],
          ),
        );
      },
    ),
  );
  return ok == true;
}

Future<void> openMirrorPage(
  BuildContext context, {
  required MirrorCategory category,
}) {
  if (useDesktopWorkspaceLayout(context)) {
    final l10n = AppLocalizations.of(context)!;
    final height = MediaQuery.sizeOf(context).height * 0.75;
    return showAppDialog<void>(
      context,
      maxWidth: 520,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            AppDialogHeader(title: workspaceEnvCategoryLabel(l10n, category)),
            Expanded(child: MirrorPageBody(category: category)),
          ],
        ),
      ),
    );
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => MirrorPage(category: category)),
  );
}

Future<void> openRootfsBrowserPage(BuildContext context) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const RootfsBrowserPage()),
  );
}

Future<void> runDetectFastMirrors({
  required BuildContext context,
  required MirrorService mirrors,
  required Set<MirrorCategory> categories,
}) async {
  final l10n = AppLocalizations.of(context)!;
  var fraction = 0.0;
  TaskProgressOutcome outcome = TaskProgressOutcome.running;
  String phase = l10n.workspaceEnvDetectingMirrors;
  Object? error;
  var cancelled = false;
  final cancelToken = MirrorCancelToken();

  void closeDialog(BuildContext dialogContext) {
    if (!dialogContext.mounted) return;
    Navigator.of(dialogContext).pop();
  }

  await showAppDialog<void>(
    context,
    dismissible: false,
    maxWidth: 420,
    child: _DetectProgressHost(
      title: l10n.workspaceEnvDetectFastMirrors,
      cancelLabel: l10n.workspaceEnvCancel,
      acknowledgeLabel: l10n.commonClose,
      run: (onUpdate) async {
        try {
          await mirrors.autoDetectAndApplyAll(
            categories: categories,
            cancelToken: cancelToken,
            onProgress: (progress) {
              fraction = progress.fraction.clamp(0.0, 1.0);
              phase = progress.phase == MirrorDetectPhase.applying
                  ? l10n.workspaceEnvApplyingMirror(
                      workspaceEnvCategoryLabel(l10n, progress.category),
                    )
                  : workspaceEnvCategoryLabel(l10n, progress.category);
              onUpdate();
            },
          );
          if (cancelled) return;
          outcome = TaskProgressOutcome.success;
          phase = l10n.workspaceEnvMirrorsTested;
        } on MirrorCancelledException {
          cancelled = true;
        } catch (e) {
          if (cancelled) return;
          error = e;
          outcome = TaskProgressOutcome.failure;
          phase = l10n.workspaceEnvMirrorsFailed;
        }
        onUpdate();
      },
      onCancel: (dialogContext) {
        cancelled = true;
        cancelToken.cancel();
        closeDialog(dialogContext);
      },
      snapshot: () => (fraction: fraction, phase: phase, outcome: outcome),
    ),
  );

  if (!context.mounted) return;
  if (cancelled) return;
  if (error != null) {
    showAppSnackBar(
      context,
      message: l10n.workspaceEnvMirrorsFailed,
      type: NotificationType.error,
    );
    return;
  }
  final env = context.read<EnvironmentProvider>();
  final parts = <String>[];
  for (final category in categories) {
    parts.add(
      '${workspaceEnvCategoryLabel(l10n, category)}: ${workspaceEnvSelectionLabel(l10n, env.mirrors[category], category: category)}',
    );
  }
  showAppSnackBar(
    context,
    message: parts.isEmpty ? l10n.workspaceEnvMirrorsTested : parts.join(' · '),
    type: NotificationType.success,
  );
}

class _DetectProgressHost extends StatefulWidget {
  const _DetectProgressHost({
    required this.title,
    required this.cancelLabel,
    required this.acknowledgeLabel,
    required this.run,
    required this.snapshot,
    required this.onCancel,
  });

  final String title;
  final String cancelLabel;
  final String acknowledgeLabel;
  final Future<void> Function(VoidCallback onUpdate) run;
  final ({double fraction, String phase, TaskProgressOutcome outcome})
  Function()
  snapshot;
  final void Function(BuildContext dialogContext) onCancel;

  @override
  State<_DetectProgressHost> createState() => _DetectProgressHostState();
}

class _DetectProgressHostState extends State<_DetectProgressHost> {
  @override
  void initState() {
    super.initState();
    unawaited(
      widget
          .run(() {
            if (mounted) setState(() {});
          })
          .then((_) {
            if (!mounted) return;
            if (widget.snapshot().outcome == TaskProgressOutcome.success) {
              Navigator.of(context).pop();
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot();
    return TaskProgressDialogCard(
      title: widget.title,
      phaseLabel: snap.phase,
      fraction: snap.fraction,
      phaseIcon: Lucide.Gauge,
      cancellable: snap.outcome == TaskProgressOutcome.running,
      cancelLabel: widget.cancelLabel,
      acknowledgeLabel: widget.acknowledgeLabel,
      outcome: snap.outcome,
      onCancel: () => widget.onCancel(context),
      onAcknowledge: () => Navigator.of(context).pop(),
    );
  }
}
