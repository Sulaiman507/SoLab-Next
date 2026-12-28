import 'dart:async';
import '../../../shared/widgets/snackbar.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/memory_entry.dart';
import '../../../core/providers/memory_provider_v2.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/settings_section.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../../settings/pages/memory_entries_page.dart';
import 'apk_rule_page.dart';
import '../services/apk_memory_distill_service.dart';
import '../services/apk_patch_memory_service.dart';
import '../services/apk_progress_service.dart';
import '../services/apk_toolchain_service.dart';
import '../services/apk_workspace_binding_service.dart';
import '../../../core/models/reasoning_request.dart';
// ignore: unused_import -- CI regenerates l10n from ARB, shadowing hand getters; local needs it.
import '../../../l10n/app_localizations_common_actions.dart';

/// APK 工作台：工作目录管理 + 分析进度 + 补丁经验记忆入口。
class SolabApkPage extends StatefulWidget {
  const SolabApkPage({super.key});

  @override
  State<SolabApkPage> createState() => _SolabApkPageState();
}

class _SolabApkPageState extends State<SolabApkPage> {
  bool _distilling = false;
  bool _distillCancelRequested = false;
  String _signatureBypassDefault = 'dpatch';
  String _fieldRefsMode = 'auto';
  bool _skipNoisySubtrees = false;

  @override
  void initState() {
    super.initState();
    _loadWorkspace();
  }

  Future<void> _loadWorkspace() async {
    final signatureBypassDefault =
        await ApkWorkspaceBindingService.signatureBypassDefaultMode();
    final fieldRefs = await ApkToolchainService.fieldRefsIndexMode();
    final fieldRefsMode = (fieldRefs.data?['mode'] as String?) ?? 'auto';
    final skipNoisy = await ApkToolchainService.semanticIndexSkipNoisyPaths();
    final skipNoisyEnabled = (skipNoisy.data?['enabled'] as bool?) ?? false;
    if (!mounted) return;
    setState(() {
      _signatureBypassDefault = signatureBypassDefault;
      _fieldRefsMode = fieldRefsMode;
      _skipNoisySubtrees = skipNoisyEnabled;
    });
  }

  Future<void> _pickSignatureBypassDefault() async {
    final l10n = AppLocalizations.of(context)!;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.apkSignatureBypassTitle),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('off'),
            child: Text(l10n.apkSignatureBypassOff),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('normal'),
            child: Text(l10n.apkSignatureBypassNormal),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('original_apk'),
            child: Text(l10n.apkSignatureBypassOriginalApk),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('dpatch'),
            child: Text(l10n.apkSignatureBypassDpatch),
          ),
        ],
      ),
    );
    if (selected == null) return;
    await ApkWorkspaceBindingService.setSignatureBypassDefaultMode(selected);
    if (mounted) setState(() => _signatureBypassDefault = selected);
  }

  String _signatureBypassDefaultLabel(AppLocalizations l10n) =>
      switch (_signatureBypassDefault) {
        'normal' => l10n.apkSignatureBypassNormal,
        'original_apk' => l10n.apkSignatureBypassOriginalApk,
        'dpatch' => l10n.apkSignatureBypassDpatch,
        _ => l10n.apkSignatureBypassOff,
      };

  String _fieldRefsIndexLabel(AppLocalizations l10n) =>
      switch (_fieldRefsMode) {
        'on' => l10n.fieldRefsModeAlwaysIndex,
        'off' => l10n.fieldRefsModeAlwaysScan,
        _ => l10n.fieldRefsModeAuto,
      };

  /// FieldRefs 模式切换（自适应三态，2026-09-02）：auto = 自适应（默认，
  /// 冷启动扫描开工，重复查询自动建索引后切索引查询）；on = 始终预建；
  /// off = 始终扫描。用户一般无需手动切换。
  Future<void> _pickFieldRefsMode() async {
    final l10n = AppLocalizations.of(context)!;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.fieldRefsIndexModeTitle),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('auto'),
            child: Text(l10n.fieldRefsModeAutoDesc),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('on'),
            child: Text(l10n.fieldRefsModeAlwaysIndex),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('off'),
            child: Text(l10n.fieldRefsModeAlwaysScanDesc),
          ),
        ],
      ),
    );
    if (selected == null || selected == _fieldRefsMode) return;
    final res = await ApkToolchainService.fieldRefsIndexMode(mode: selected);
    if (!mounted) return;
    if (res.ok) {
      setState(
        () => _fieldRefsMode = (res.data?['mode'] as String?) ?? selected,
      );
    } else {
      _showToggleFailure(l10n.apkFieldRefsSwitchFailed, res.message);
    }
  }

  /// 语义索引是否跳过数据性/生成代码子树（B2-3，默认关闭）。
  /// 打开会让已建索引按新口径重建（体积/构建耗时下降，但被跳过的子树只能用
  /// `fullScan=true` 搜原文），所以先确认再落。
  Future<void> _toggleSkipNoisySubtrees(bool value) async {
    final l10n = AppLocalizations.of(context)!;
    if (value) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(l10n.apkSkipNoisyTitle),
          content: Text(l10n.apkSkipNoisyBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.apkCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.apkSkipNoisyEnable),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    final res = await ApkToolchainService.semanticIndexSkipNoisyPaths(
      enabled: value,
    );
    if (!mounted) return;
    if (res.ok) {
      setState(
        () => _skipNoisySubtrees = (res.data?['enabled'] as bool?) ?? value,
      );
    } else {
      _showToggleFailure(l10n.apkSemanticIndexSwitchFailed, res.message);
    }
  }

  // U-10: the SnackBar shows the localized message; the raw tool
  // envelope text is only behind the details action.
  void _showToggleFailure(String message, String? detail) {
    final l10n = AppLocalizations.of(context)!;
    final hasDetail = detail != null && detail.trim().isNotEmpty;
    showAppSnackBar(
      context,
      message: message,
      type: NotificationType.error,
      actionLabel: hasDetail ? l10n.apkDistillViewFailedTitles : null,
      onAction: hasDetail
          ? () {
              if (!mounted) return;
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(message),
                  content: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: SingleChildScrollView(child: SelectableText(detail)),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(l10n.apkCancel),
                    ),
                  ],
                ),
              );
            }
          : null,
    );
  }

  void _openPage(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _distill() async {
    final l10n = AppLocalizations.of(context)!;
    final memoryProvider = context.read<MemoryProviderV2>();
    final repo = memoryProvider.repository;
    final settings = context.read<SettingsProvider>();
    final scan = await ApkMemoryDistillService.scan(repo);
    if (!mounted) return;
    final groups = scan.groups;
    if (groups.isEmpty) {
      showAppSnackBar(
        context,
        message: _noDistillReason(l10n, scan),
        type: NotificationType.success,
      );
      return;
    }

    // 构造记忆模型回调；模型未配置时降级为确定性合并。
    Future<String> Function(String)? llmCall;
    final provKey = settings.memoryModelProvider;
    final mdlId = settings.memoryModelId;
    if (provKey != null && mdlId != null) {
      final cfg = settings.getProviderConfig(provKey);
      final reasoning = settings.memoryModelThinkingEnabled
          ? ReasoningRequest.auto
          : ReasoningRequest.off;
      llmCall = (prompt) => ChatApiService.generateText(
        config: cfg,
        modelId: mdlId,
        prompt: prompt,
        reasoning: reasoning,
      );
    }

    setState(() {
      _distilling = true;
      _distillCancelRequested = false;
    });
    // 先算出每组的合并草案（LLM 失败降级确定性合并），再交给用户预览确认。
    final drafts = <({List<MemoryEntry> group, ApkPatchMemory merged})>[];
    // 某组连降级合并都失败时此前静默消失，用户只看到组数变少。
    var skippedGroups = 0;
    for (final group in groups) {
      // Cancel takes effect between groups; an in-flight model call
      // cannot be aborted, but no further group starts after it.
      if (_distillCancelRequested) break;
      try {
        final merged = llmCall != null
            ? await ApkMemoryDistillService.distillGroupWithLlm(
                group: group,
                llmCall: llmCall,
              )
            : ApkMemoryDistillService.distillGroupDeterministic(group);
        drafts.add((group: group, merged: merged));
      } catch (_) {
        try {
          drafts.add((
            group: group,
            merged: ApkMemoryDistillService.distillGroupDeterministic(group),
          ));
        } catch (_) {
          skippedGroups++;
        }
      }
    }
    if (!mounted) return;
    final distillCancelled = _distillCancelRequested;
    setState(() {
      _distilling = false;
      _distillCancelRequested = false;
    });
    if (distillCancelled) {
      showAppSnackBar(
        context,
        message: l10n.apkDistillCancelled,
        type: NotificationType.info,
      );
      return;
    }
    if (drafts.isEmpty) {
      showAppSnackBar(
        context,
        message: l10n.apkDistillFailedEmpty,
        type: NotificationType.error,
      );
      return;
    }

    // 预览确认：逐组展示「N 条 → 合并后」，勾选后写回（归档旧条目）。
    final confirmed = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) =>
          _DistillPreviewSheet(drafts: drafts, usedLlm: llmCall != null),
    );
    if (confirmed == null || confirmed.isEmpty) return;

    var distilled = 0;
    final failedTitles = <String>[];
    for (final i in confirmed) {
      final draft = drafts[i];
      try {
        await ApkMemoryDistillService.applyDistill(
          repo: repo,
          group: draft.group,
          merged: draft.merged,
        );
        distilled++;
      } catch (e, s) {
        // 此前 catch(_){} 直接吞掉：用户只看到成功数变少，无法知道是哪几条
        // 没整理成功、也无法确认原条目是否被动过。这里落日志并列出失败项。
        FlutterLogger.log(
          '蒸馏写回失败：${draft.merged.title}：$e\n$s',
          tag: 'ApkDistill',
        );
        failedTitles.add(draft.merged.title);
      }
    }
    await memoryProvider.reloadCurrentScope();
    if (!mounted) return;
    final skipNote = skippedGroups > 0
        ? l10n.apkDistillSkippedNote(skippedGroups)
        : '';
    final message =
        (failedTitles.isEmpty
            ? l10n.apkDistillDone(distilled)
            : l10n.apkDistillDoneWithFailures(
                distilled,
                failedTitles.length,
                _summarizeTitles(l10n, failedTitles),
              )) +
        skipNote;
    // 成功也走 error 样式会让用户以为失败（2026-09-29 修复）：按失败数定类型。
    // 失败时给一个“查看详情”入口：SnackBar 只列前 3 条，全量标题在弹层里。
    showAppSnackBar(
      context,
      message: message,
      type: failedTitles.isEmpty
          ? NotificationType.success
          : NotificationType.warning,
      duration: failedTitles.isEmpty
          ? const Duration(seconds: 3)
          : const Duration(seconds: 6),
      actionLabel: failedTitles.isEmpty
          ? null
          : l10n.apkDistillViewFailedTitles,
      onAction: failedTitles.isEmpty
          ? null
          : () {
              if (!mounted) return;
              _showFailedTitlesDialog(failedTitles);
            },
    );
  }

  /// 列出全部失败的蒸馏标题（SnackBar 只列前 3 条）。
  Future<void> _showFailedTitlesDialog(List<String> titles) async {
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.apkDistillFailedTitlesDialogTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 400),
          child: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: titles.length,
              itemBuilder: (ctx, i) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(titles[i]),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.apkCancel),
          ),
        ],
      ),
    );
  }

  /// 「无需整理」要说清为什么（用户 2026-10-04：只看到一句话等于黑盒）。
  String _noDistillReason(AppLocalizations l10n, ApkDistillScan scan) {
    if (scan.activePatchCount == 0) return l10n.apkDistillNoEntries;
    final parts = <String>[
      if (scan.appsWithSingle > 0)
        l10n.apkDistillReasonSingle(scan.appsWithSingle),
      if (scan.withoutAppId > 0)
        l10n.apkDistillReasonNoAppId(scan.withoutAppId),
      if (scan.degenerate > 0) l10n.apkDistillReasonDegenerate(scan.degenerate),
    ];
    if (parts.isEmpty) return l10n.apkDistillNothingToDo;
    return l10n.apkDistillNothingToDoReasons(parts.join('；'));
  }

  /// 汇总失败条目标题：超过 3 条只列前 3 条，避免长标题把 SnackBar 撑爆。
  String _summarizeTitles(AppLocalizations l10n, List<String> titles) {
    if (titles.length <= 3) return titles.join('、');
    return l10n.apkDistillTitlesMore(titles.length, titles.take(3).join('、'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.apkSettingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 用户 2026-10-04：「原来的选择工作目录、还有它的说明文字，这个就不要了」
          // ——工作目录现在由**工作区**决定（默认工作区就是那个本地目录），
          // 这里只留 APK 专属设置。
          SettingsSectionCard(
            children: [
              SettingsActionRow(
                icon: Lucide.Shield,
                label: l10n.apkSignatureBypassTitle,
                detailText: _signatureBypassDefaultLabel(l10n),
                trailing: const Icon(Lucide.ChevronRight, size: 18),
                onTap: _pickSignatureBypassDefault,
              ),
              SettingsActionRow(
                icon: Lucide.Database,
                label: l10n.fieldRefsIndexModeTitle,
                detailText: _fieldRefsIndexLabel(l10n),
                trailing: const Icon(Lucide.ChevronRight, size: 18),
                onTap: _pickFieldRefsMode,
              ),
              SettingsActionRow(
                icon: Lucide.Filter,
                label: l10n.semanticIndexSkipNoisyLabel,
                detailText: _skipNoisySubtrees
                    ? l10n.semanticIndexSkipOn
                    : l10n.semanticIndexSkipOff,
                trailing: Switch(
                  value: _skipNoisySubtrees,
                  onChanged: _toggleSkipNoisySubtrees,
                ),
                onTap: () => _toggleSkipNoisySubtrees(!_skipNoisySubtrees),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ProgressCard(),
          const SizedBox(height: 12),
          SettingsSectionCard(
            children: [
              SettingsActionRow(
                icon: Lucide.ScanSearch,
                label: l10n.apkCustomFeaturesLabel,
                detailText: l10n.apkCustomFeaturesDetail,
                trailing: const Icon(Lucide.ChevronRight, size: 18),
                onTap: () => _openPage(const ApkRulePage()),
              ),
              SettingsActionRow(
                icon: Lucide.Bookmark,
                label: l10n.apkMemoryLabel,
                detailText: l10n.apkMemoryDetail,
                trailing: const Icon(Lucide.ChevronRight, size: 18),
                onTap: () => _openPage(const MemoryEntriesPage()),
              ),
              SettingsActionRow(
                icon: Lucide.Sparkles,
                label: l10n.apkDistillLabel,
                detailText: _distilling
                    ? l10n.apkDistillBusy
                    : l10n.apkDistillDetail,
                trailing: _distilling
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          IosIconButton(
                            icon: Lucide.X,
                            size: 18,
                            color: Theme.of(context).colorScheme.error,
                            semanticLabel: AppLocalizations.of(
                              context,
                            )!.commonCancel,
                            onTap: () =>
                                setState(() => _distillCancelRequested = true),
                          ),
                        ],
                      )
                    : const Icon(Lucide.ChevronRight, size: 18),
                onTap: _distilling ? null : _distill,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 蒸馏预览面板：逐组展示「N 条零散经验 → 合并后」，勾选确认后写回。
/// 返回选中的 draft 下标列表；取消返回 null。
class _DistillPreviewSheet extends StatefulWidget {
  const _DistillPreviewSheet({required this.drafts, required this.usedLlm});

  final List<({List<MemoryEntry> group, ApkPatchMemory merged})> drafts;
  final bool usedLlm;

  @override
  State<_DistillPreviewSheet> createState() => _DistillPreviewSheetState();
}

class _DistillPreviewSheetState extends State<_DistillPreviewSheet> {
  late final Set<int> _checked = {
    for (var i = 0; i < widget.drafts.length; i++) i,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.apkDistillPreviewTitle(widget.drafts.length),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: AppFontWeights.semibold,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      IosIconButton(
                        icon: Lucide.X,
                        color: cs.onSurface,
                        size: 20,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.usedLlm
                        ? l10n.apkDistillPreviewLlm
                        : l10n.apkDistillPreviewDeterministic,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: .6),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              // 不加 shrinkWrap：父级 Flexible 已给出有界高度，加上会让
              // ListView.builder 在布局阶段完整构建所有分组，失去懒加载。
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: widget.drafts.length,
                itemBuilder: (ctx, i) {
                  final d = widget.drafts[i];
                  final checked = _checked.contains(i);
                  return CheckboxListTile(
                    value: checked,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(
                      d.merged.title.isEmpty
                          ? l10n.apkDistillNoTitle
                          : d.merged.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.apkDistillPreviewGroup(
                            d.group.length,
                            d.merged.solution,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.3),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${d.merged.outcome} · '
                          '${((d.merged.fingerprint['vendors'] as List?) ?? const []).join('+')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withValues(alpha: .5),
                          ),
                        ),
                      ],
                    ),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _checked.add(i);
                      } else {
                        _checked.remove(i);
                      }
                    }),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _checked.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(_checked.toList()),
                      child: Text(
                        l10n.apkDistillMergeButton(
                          _checked.length,
                          widget.drafts.length,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 最近一次原生分析进度（EventChannel 'solab/progress'）。
class _ProgressCard extends StatefulWidget {
  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard> {
  @override
  void initState() {
    super.initState();
    ApkProgressService.instance.addListener(_onProgress);
  }

  @override
  void dispose() {
    ApkProgressService.instance.removeListener(_onProgress);
    super.dispose();
  }

  void _onProgress() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final progress = ApkProgressService.instance;
    if (!progress.hasProgress) return const SizedBox.shrink();
    // 原生进度从 5 起步、结束时发 100/"分析完成"（SolabChannel.kt:770；SO 引擎
    // 同理 :1756）。此前界面把任何非 0 进度都写成"分析中 N%"，收尾后仍挂着
    // "分析中 60%"，看起来像永远跑不完（2026-09-29 修复）。
    final done = progress.percent >= 100;
    // SO 引擎进度走另一条通道，此前界面从未读取（长任务看不到在动）。
    final soText = progress.hasSoProgress
        ? '${progress.soStage} ${progress.soPercent}%'
        : null;
    final text = done
        ? l10n.apkAnalysisDone(progress.stage)
        : [
            l10n.apkAnalysisProgress(progress.percent, progress.stage),
            ?soText,
          ].join('  ·  ');
    return SettingsSectionCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (done)
                Icon(Lucide.CheckCircle, size: 18, color: cs.primary)
              else
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    value: progress.percent / 100,
                    color: cs.primary,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 一次性生命周期观察者：应用回到前台（resume）时回调一次。
