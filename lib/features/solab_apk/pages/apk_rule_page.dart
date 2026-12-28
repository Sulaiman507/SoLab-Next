import 'package:solab/core/database/app_database.dart';
import '../../../shared/widgets/snackbar.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/theme/app_font_weights.dart';
import 'package:solab/theme/app_semantic_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/services/chat/chat_service.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/settings_section.dart';
import '../../../l10n/app_localizations.dart';
import '../services/apk_rule_service.dart';

/// SoLab APK 规则库工作台二级页（Tab 版）。
///
/// 结构：概览（统计 + 订阅 + 厂商开关）+ 每类规则一个滑动 Tab。
/// 规则列表默认收起——只有切到对应分类 Tab 才展示该类规则；
/// 整行可点切换启用（触感 + 按压反馈），长按删除。
/// 订阅/删除等操作错误的用户可读文案。
///
/// 原本是订阅页的私有静态方法；删除规则也要给失败原因，故提为文件级函数
/// （2026-09-29，顺带避免两处各写一份）。
String _friendlyError(AppLocalizations l10n, Object error) {
  final text = error.toString();
  if (text.contains('subscription_url_invalid')) {
    return l10n.apkRuleSubscriptionUrlInvalid;
  }
  if (text.contains('rules_json_shape')) {
    return l10n.apkRuleSubscriptionBadFormat;
  }
  if (text.contains('rules_json_empty')) return l10n.apkRuleSubscriptionEmpty;
  if (text.contains('匹配内容不能为空')) return l10n.apkRulePatternEmpty;
  if (text.contains('HttpException')) return l10n.apkRuleNetworkFailed(text);
  if (text.contains('TimeoutException')) return l10n.apkRuleRequestTimeout;
  return text;
}

class ApkRulePage extends StatefulWidget {
  const ApkRulePage({super.key});

  @override
  State<ApkRulePage> createState() => _ApkRulePageState();
}

class _ApkRulePageState extends State<ApkRulePage> {
  ApkRuleService? _service;
  bool _seeding = true;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final repository = context.read<ChatService>().chatRepositoryOrNull;
    if (repository == null) {
      _seeding = false;
      return;
    }
    final service = ApkRuleService(repository);
    _service = service;
    service.removeLegacyDefaultSubscription();
    service.ensureSeedIfNeeded().whenComplete(() {
      if (mounted) setState(() => _seeding = false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _addRule() async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    if (service == null) return;
    final form = await showModalBottomSheet<_RuleFormResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddRuleSheet(),
    );
    if (form == null || !mounted) return;
    try {
      await service.addRule(
        category: form.category,
        name: form.name,
        pattern: form.pattern,
        risk: form.risk,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleAdded,
        type: NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleAddFailed(_friendlyError(l10n, error)),
        type: NotificationType.error,
      );
    }
  }

  Future<void> _importJson() async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    if (service == null) return;
    final controller = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(l10n.apkRuleImportJsonTitle),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            maxLines: 10,
            decoration: InputDecoration(
              hintText: l10n.apkRuleImportJsonHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.apkCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(l10n.apkRuleImportAction),
          ),
        ],
      ),
    );
    controller.dispose();
    if (pasted == null || pasted.trim().isEmpty || !mounted) return;
    try {
      final added = await service.importJson(pasted);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleImportDone(added),
        type: NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleImportFailed(_friendlyError(l10n, error)),
        type: NotificationType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    final categories = ApkRuleService.categoryKeys;
    return DefaultTabController(
      length: 1 + categories.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.apkRulePageTitle),
          actions: [
            IconButton(
              icon: const Icon(Lucide.Plus),
              tooltip: l10n.apkRuleAddTitle,
              onPressed: service == null ? null : _addRule,
            ),
            IconButton(
              icon: const Icon(Lucide.Upload),
              tooltip: l10n.apkRuleImportTooltip,
              onPressed: service == null ? null : _importJson,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: cs.outlineVariant.withValues(alpha: 0.3),
            labelColor: cs.primary,
            unselectedLabelColor: cs.onSurfaceVariant,
            indicatorColor: cs.primary,
            tabs: [
              Tab(text: l10n.apkRuleTabOverview),
              for (final category in categories)
                Tab(text: ApkRuleService.categoryLabel(l10n, category)),
            ],
          ),
        ),
        body: service == null
            ? Center(
                child: Text(
                  l10n.apkRuleDbNotReady,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              )
            : _seeding
            ? const Center(child: CircularProgressIndicator())
            : StreamBuilder<List<ModifyRuleRow>>(
                stream: service.watchAllRules(),
                builder: (context, snapshot) {
                  final rules = snapshot.data ?? const <ModifyRuleRow>[];
                  return TabBarView(
                    children: [
                      _OverviewTab(service: service, rules: rules),
                      for (final category in categories)
                        _CategoryTab(
                          service: service,
                          category: category,
                          rules: rules,
                          searchController: _searchController,
                          onConfirmDelete: _confirmDelete,
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Future<void> _confirmDelete(ModifyRuleRow rule) async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    if (service == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(l10n.apkRuleDeleteTitle),
        content: Text(l10n.apkRuleDeleteConfirm(rule.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.apkCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.apkRuleDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await service.deleteRule(rule.id);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleDeleted(rule.name),
        type: NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleDeleteFailed(_friendlyError(l10n, error)),
        type: NotificationType.error,
      );
    }
  }
}

// --- 概览 Tab：统计 + 订阅 + 厂商 ---

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.service, required this.rules});

  final ApkRuleService service;
  final List<ModifyRuleRow> rules;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final enabledCount = rules.where((rule) => rule.enabled).length;
    final usedCategories = rules.map((rule) => rule.category).toSet().length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // 统计
        SettingsSectionCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  _StatBlock(
                    label: l10n.apkRuleStatTotal,
                    value: '${rules.length}',
                    color: cs.primary,
                  ),
                  _StatBlock(
                    label: l10n.apkRuleStatEnabled,
                    value: '$enabledCount',
                    color: context.appColors.success,
                  ),
                  _StatBlock(
                    label: l10n.apkRuleStatCategories,
                    value: '$usedCategories',
                    color: cs.tertiary,
                  ),
                ],
              ),
            ),
            settingsSectionDivider(context),
            SettingsActionRow(
              icon: Lucide.cloudDownload,
              label: l10n.apkRuleSubscriptionManage,
              detailText: l10n.apkRuleSubscriptionManageDetail,
              trailing: const Icon(Lucide.ChevronRight, size: 18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ApkRuleSubscriptionPage(service: service),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _VendorSection(service: service, rules: rules),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l10n.apkRuleSyncNote,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatBlock extends StatelessWidget {
  const _StatBlock({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: AppFontWeights.semibold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

// --- 订阅管理（独立页面） ---

/// 规则订阅独立页：多订阅源增删改查、手动同步。
class ApkRuleSubscriptionPage extends StatefulWidget {
  const ApkRuleSubscriptionPage({super.key, required this.service});

  final ApkRuleService service;

  @override
  State<ApkRuleSubscriptionPage> createState() =>
      _ApkRuleSubscriptionPageState();
}

class _ApkRuleSubscriptionPageState extends State<ApkRuleSubscriptionPage> {
  String? _syncingId;

  Future<void> _sync(RuleSubscriptionRow row) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _syncingId = row.id);
    try {
      final added = await widget.service.refreshSubscription(row.id);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: added > 0
            ? l10n.apkRuleSyncAdded(added)
            : l10n.apkRuleSyncUpToDate,
        type: NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleSyncFailed(_friendlyError(l10n, error)),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _syncingId = null);
    }
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(l10n.apkRuleAddSubscriptionTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: l10n.apkRuleSubscriptionNameLabel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlController,
              decoration: InputDecoration(
                labelText: l10n.apkRuleSubscriptionUrlLabel,
                hintText: 'https://example.com/ad_patterns.json',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.apkCancel),
          ),
          FilledButton(
            onPressed: () {
              if (urlController.text.trim().isEmpty) return;
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(l10n.apkRuleAddAction),
          ),
        ],
      ),
    );
    if (ok != true) {
      nameController.dispose();
      urlController.dispose();
      return;
    }
    try {
      final row = await widget.service.addSubscription(
        name: nameController.text,
        url: urlController.text,
      );
      if (mounted) await _sync(row);
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.apkRuleAddSubscriptionFailed(_friendlyError(l10n, error)),
        type: NotificationType.error,
      );
    } finally {
      nameController.dispose();
      urlController.dispose();
    }
  }

  Future<void> _delete(RuleSubscriptionRow row) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(l10n.apkRuleDeleteSubscriptionTitle),
        content: Text(l10n.apkRuleDeleteSubscriptionConfirm(row.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.apkCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.apkRuleDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.service.deleteSubscription(row.id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.apkRuleSubscriptionsTitle)),
      floatingActionButton: FloatingActionButton(
        onPressed: _add,
        child: const Icon(Lucide.Plus),
      ),
      body: StreamBuilder<List<RuleSubscriptionRow>>(
        stream: widget.service.watchSubscriptions(),
        builder: (context, snapshot) {
          final subs = snapshot.data ?? const <RuleSubscriptionRow>[];
          if (subs.isEmpty) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                SettingsSectionCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            Lucide.cloudDownload,
                            size: 36,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.apkRuleNoSubscriptions,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: AppFontWeights.medium,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.apkRuleNoSubscriptionsHint,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: cs.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: subs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) => SettingsSectionCard(
              children: [
                _SubscriptionTile(
                  row: subs[index],
                  syncing: _syncingId == subs[index].id,
                  onSync: () => _sync(subs[index]),
                  onToggle: (value) => widget.service.setSubscriptionEnabled(
                    subs[index].id,
                    enabled: value,
                  ),
                  onDelete: () => _delete(subs[index]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({
    required this.row,
    required this.syncing,
    required this.onSync,
    required this.onToggle,
    required this.onDelete,
  });

  final RuleSubscriptionRow row;
  final bool syncing;
  final VoidCallback onSync;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  static String _fmt(DateTime time) {
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final syncLabel = row.lastSyncAt == null
        ? l10n.apkRuleNeverSynced
        : l10n.apkRuleLastSync(row.lastRuleCount, _fmt(row.lastSyncAt!));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: AppFontWeights.medium,
                    color: row.enabled ? cs.onSurface : cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  row.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  syncLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          if (syncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: Icon(Lucide.RefreshCw, size: 18, color: cs.primary),
              tooltip: l10n.apkRuleSyncTooltip,
              onPressed: onSync,
            ),
          IconButton(
            icon: Icon(Lucide.Trash, size: 18, color: cs.error),
            tooltip: l10n.apkRuleDeleteSubscriptionTitle,
            onPressed: onDelete,
          ),
          IosSwitch(value: row.enabled, onChanged: onToggle),
        ],
      ),
    );
  }
}

// --- 厂商快速开关 ---

class _VendorSection extends StatelessWidget {
  const _VendorSection({required this.service, required this.rules});

  final ApkRuleService service;
  final List<ModifyRuleRow> rules;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return SettingsSectionCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(
            children: [
              Icon(Lucide.Box, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.apkRuleVendorSectionTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: AppFontWeights.semibold,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            l10n.apkRuleVendorSectionHint,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final vendor in ApkRuleService.vendors.keys)
                _VendorChip(
                  label: ApkRuleService.vendorLabel(l10n, vendor),
                  patterns: ApkRuleService.vendors[vendor]!,
                  rules: rules,
                  onTap: () => service.setVendorEnabled(
                    vendor,
                    enabled: !_allEnabled(
                      rules,
                      ApkRuleService.vendors[vendor]!,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static bool _allEnabled(
    List<ModifyRuleRow> rules,
    List<String> vendorPatterns,
  ) {
    final matching = rules
        .where(
          (rule) => vendorPatterns.contains(ApkRuleService.patternOf(rule)),
        )
        .toList(growable: false);
    return matching.isNotEmpty && matching.every((rule) => rule.enabled);
  }
}

class _VendorChip extends StatelessWidget {
  const _VendorChip({
    required this.label,
    required this.patterns,
    required this.rules,
    required this.onTap,
  });

  final String label;
  final List<String> patterns;
  final List<ModifyRuleRow> rules;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final matching = rules
        .where((rule) => patterns.contains(ApkRuleService.patternOf(rule)))
        .toList(growable: false);
    final enabledCount = matching.where((rule) => rule.enabled).length;
    // 选中态跟「启用状态」走：全启用=选中，部分启用=半选，全停用=未选。
    final allEnabled = matching.isNotEmpty && enabledCount == matching.length;
    final someEnabled = enabledCount > 0 && !allEnabled;
    final color = allEnabled
        ? cs.primary
        : someEnabled
        ? cs.tertiary
        : cs.onSurfaceVariant;
    return IosCardPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: allEnabled || someEnabled ? color : cs.outlineVariant,
        width: allEnabled || someEnabled ? 1.2 : 0.8,
      ),
      baseColor: allEnabled
          ? color.withValues(alpha: 0.18)
          : someEnabled
          ? color.withValues(alpha: 0.14)
          : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            allEnabled ? Lucide.Check : Lucide.circleDot,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            matching.isEmpty
                ? label
                : '$label $enabledCount/${matching.length}',
            style: TextStyle(
              fontSize: 12.5,
              color: color,
              fontWeight: allEnabled ? AppFontWeights.semibold : null,
            ),
          ),
        ],
      ),
    );
  }
}

// --- 分类规则 Tab ---

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.service,
    required this.category,
    required this.rules,
    required this.searchController,
    required this.onConfirmDelete,
  });

  final ApkRuleService service;
  final String category;
  final List<ModifyRuleRow> rules;
  final TextEditingController searchController;
  final void Function(ModifyRuleRow rule) onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final categoryRules = rules
        .where((rule) => rule.category == category)
        .toList(growable: false);
    final allEnabled =
        categoryRules.isNotEmpty && categoryRules.every((rule) => rule.enabled);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: searchController,
                  builder: (context, value, _) => TextField(
                    controller: searchController,
                    onChanged: (_) {},
                    decoration: InputDecoration(
                      hintText: l10n.apkRuleSearchHint(
                        ApkRuleService.categoryLabel(l10n, category),
                      ),
                      prefixIcon: const Icon(Lucide.Search),
                      suffixIcon: value.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Lucide.CircleX),
                              onPressed: searchController.clear,
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      isDense: true,
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: categoryRules.isEmpty
                    ? null
                    : () => service.setRulesEnabled(
                        categoryRules.map((rule) => rule.id).toList(),
                        enabled: !allEnabled,
                      ),
                icon: Icon(
                  allEnabled ? Lucide.CircleX : Lucide.CheckCircle,
                  size: 16,
                  color: categoryRules.isEmpty
                      ? null
                      : (allEnabled ? cs.onSurfaceVariant : cs.primary),
                ),
                label: Text(
                  allEnabled ? l10n.apkRuleDeselectAll : l10n.apkRuleSelectAll,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: categoryRules.isEmpty ? null : cs.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (categoryRules.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.apkRuleTapHint,
                style: TextStyle(
                  fontSize: 11.5,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
        Expanded(
          // 结果必须随输入即时刷新：这里监听搜索框 controller。
          // 此前用 Builder 只在构建时读一次 text，输入后列表不会重建，
          // 表现为"搜索框能打字但列表一条不变"（2026-09-29 修复）。
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: searchController,
            builder: (context, searchValue, _) {
              final query = searchValue.text.trim().toLowerCase();
              final filtered = rules
                  .where(
                    (rule) =>
                        rule.category == category &&
                        (query.isEmpty ||
                            rule.name.toLowerCase().contains(query) ||
                            (ApkRuleService.patternOf(rule) ?? '')
                                .toLowerCase()
                                .contains(query)),
                  )
                  .toList(growable: false);
              if (filtered.isEmpty) {
                return Center(
                  child: Text(
                    query.isEmpty
                        ? l10n.apkRuleEmptyCategory
                        : l10n.apkRuleNoMatch(query),
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.5),
                      fontSize: 13,
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                itemCount: filtered.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RuleTile(
                    rule: filtered[index],
                    onToggle: () => service.setRuleEnabled(
                      filtered[index].id,
                      enabled: !filtered[index].enabled,
                    ),
                    onLongPress: () => onConfirmDelete(filtered[index]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 规则行：整行可点切换启用（按压反馈 + 触感），长按删除。
/// 启用态：主题色对勾 + 正常文字；停用态：灰圈 + 弱化文字。
class _RuleTile extends StatelessWidget {
  const _RuleTile({
    required this.rule,
    required this.onToggle,
    required this.onLongPress,
  });

  final ModifyRuleRow rule;
  final VoidCallback onToggle;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final risk = rule.risk;
    final riskColor = switch (risk) {
      'high' => cs.error,
      'medium' => context.appColors.warning,
      _ => context.appColors.success,
    };
    return IosCardPress(
      onTap: onToggle,
      onLongPress: onLongPress,
      pressedScale: 0.98,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: rule.enabled
            ? cs.primary.withValues(alpha: 0.55)
            : cs.outlineVariant.withValues(alpha: 0.5),
      ),
      baseColor: rule.enabled
          ? cs.primary.withValues(alpha: 0.10)
          : context.appColors.surfaceCard,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          Icon(
            rule.enabled ? Lucide.CheckCircle : Lucide.circleDot,
            size: 18,
            color: rule.enabled ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: AppFontWeights.medium,
                    color: rule.enabled
                        ? cs.onSurface
                        : cs.onSurface.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      switch (rule.source) {
                        'seed' => l10n.apkRuleSourceSeed,
                        'import' => l10n.apkRuleSourceImport,
                        'subscription' => l10n.apkRuleSourceSubscription,
                        _ => l10n.apkRuleSourceCustom,
                      },
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: riskColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(switch (risk) {
                        'high' => l10n.apkRuleRiskHigh,
                        'medium' => l10n.apkRuleRiskMedium,
                        _ => l10n.apkRuleRiskLow,
                      }, style: TextStyle(fontSize: 10, color: riskColor)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IosSwitch(value: rule.enabled, onChanged: (_) => onToggle()),
        ],
      ),
    );
  }
}

// --- 新增规则弹窗 ---

class _RuleFormResult {
  const _RuleFormResult({
    required this.category,
    required this.name,
    required this.pattern,
    required this.risk,
  });

  final String category;
  final String name;
  final String pattern;
  final String risk;
}

class _AddRuleSheet extends StatefulWidget {
  const _AddRuleSheet();

  @override
  State<_AddRuleSheet> createState() => _AddRuleSheetState();
}

class _AddRuleSheetState extends State<_AddRuleSheet> {
  final _nameController = TextEditingController();
  final _patternController = TextEditingController();
  String _category = 'sdk_packages';
  String _risk = 'low';

  /// 匹配内容为空的字段级提示（点保存毫无反应最容易被当成"按钮坏了"）。
  String? _patternError;

  @override
  void dispose() {
    _nameController.dispose();
    _patternController.dispose();
    super.dispose();
  }

  void _submit() {
    final pattern = _patternController.text.trim();
    if (pattern.isEmpty) {
      setState(
        () => _patternError = AppLocalizations.of(
          context,
        )!.apkRulePatternRequired,
      );
      return;
    }
    Navigator.of(context).pop(
      _RuleFormResult(
        category: _category,
        name: _nameController.text.trim(),
        pattern: pattern,
        risk: _risk,
      ),
    );
  }

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    isDense: true,
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 标题区（与其他弹窗统一）
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.apkRuleAddTitle,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: AppFontWeights.semibold,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.apkRuleAddSubtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 14),
                SettingsSectionCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration: _field(l10n.apkRuleCategoryLabel),
                            items: [
                              for (final category
                                  in ApkRuleService.categoryKeys)
                                DropdownMenuItem(
                                  value: category,
                                  child: Text(
                                    ApkRuleService.categoryLabel(
                                      l10n,
                                      category,
                                    ),
                                  ),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _category = value ?? _category),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _patternController,
                            // 用户开始输入即清掉提示。
                            onChanged: (_) {
                              if (_patternError != null) {
                                setState(() => _patternError = null);
                              }
                            },
                            decoration: _field(
                              l10n.apkRulePatternLabel,
                            ).copyWith(errorText: _patternError),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nameController,
                            decoration: _field(l10n.apkRuleNameLabel),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: _risk,
                            decoration: _field(l10n.apkRuleRiskLabel),
                            items: [
                              DropdownMenuItem(
                                value: 'low',
                                child: Text(l10n.apkRuleRiskLow),
                              ),
                              DropdownMenuItem(
                                value: 'medium',
                                child: Text(l10n.apkRuleRiskMedium),
                              ),
                              DropdownMenuItem(
                                value: 'high',
                                child: Text(l10n.apkRuleRiskHigh),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _risk = value ?? _risk),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(l10n.apkRuleSaveAction),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
