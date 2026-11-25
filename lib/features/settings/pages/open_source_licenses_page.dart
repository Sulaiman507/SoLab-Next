import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';

import 'package:solab/theme/app_semantic_colors.dart';
import 'package:solab/theme/app_font_weights.dart';

import '../../../shared/widgets/ios_tactile.dart';

/// 本项目、实际组件与历史参考材料的许可证及来源声明。
/// 未声明许可证的材料只展示来源，不视为已获再分发授权。
/// 点击卡片展开完整声明与协议全文，再点收起。
class OpenSourceLicensesPage extends StatefulWidget {
  const OpenSourceLicensesPage({super.key});

  @override
  State<OpenSourceLicensesPage> createState() => _OpenSourceLicensesPageState();
}

class _LicenseLink {
  const _LicenseLink(this.label, this.url);
  final String label;
  final String url;
}

class _LicenseEntry {
  const _LicenseEntry({
    required this.title,
    required this.badge,
    required this.summary,
    this.body,
    this.links = const [],
    this.asset,
    this.assetLabel,
  });

  final String title;
  final String badge;
  final String summary;
  final String? body;
  final List<_LicenseLink> links;
  final String? asset;
  final String? assetLabel;
}

List<_LicenseEntry> _projectEntries(AppLocalizations l10n) => <_LicenseEntry>[
  _LicenseEntry(
    title: 'SoLab',
    badge: 'AGPL-3.0',
    summary: l10n.licenseSolabSummary,
    body: l10n.licenseSolabBody,
  ),
  _LicenseEntry(
    title: 'Kelivo',
    badge: 'AGPL-3.0',
    summary: l10n.licenseKelivoSummary,
    body: l10n.licenseKelivoBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkOfficialWebsite,
        'https://kelivo.psycheas.top/',
      ),
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/Chevey339/kelivo',
      ),
      _LicenseLink(
        l10n.licenseLinkAgpl30,
        'https://github.com/Chevey339/kelivo/blob/master/LICENSE',
      ),
    ],
  ),
];

List<_LicenseEntry> _componentEntries(AppLocalizations l10n) => <_LicenseEntry>[
  _LicenseEntry(
    title: 'SOMCP',
    badge: 'AGPL-3.0',
    summary: l10n.licenseSomcpSummary,
    body: l10n.licenseSomcpBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/bilieebiliee1-design/SOMCP',
      ),
      _LicenseLink(
        l10n.licenseLinkAgpl30,
        'https://github.com/bilieebiliee1-design/SOMCP/blob/main/LICENSE',
      ),
    ],
  ),
  _LicenseEntry(
    title: 'Blutter（B(l)utter）',
    badge: 'MIT',
    summary: l10n.licenseBlutterSummary,
    body: l10n.licenseBlutterBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/worawit/blutter',
      ),
      _LicenseLink(
        l10n.licenseLinkMit,
        'https://github.com/worawit/blutter/blob/main/LICENSE',
      ),
    ],
    asset: 'assets/licenses/blutter_mit.txt',
    assetLabel: l10n.licenseAssetMitBlutter,
  ),
  _LicenseEntry(
    title: l10n.licenseBlutterTermuxTitle,
    badge: 'MIT',
    summary: l10n.licenseBlutterTermuxSummary,
    body: l10n.licenseBlutterTermuxBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/dedshit/blutter-termux',
      ),
      _LicenseLink(
        l10n.licenseLinkMit,
        'https://github.com/dedshit/blutter-termux/blob/main/LICENSE',
      ),
      _LicenseLink(
        l10n.licenseLinkUpstreamBlutter,
        'https://github.com/worawit/blutter',
      ),
    ],
    asset: 'assets/licenses/blutter_mit.txt',
    assetLabel: l10n.licenseAssetMitBlutter,
  ),
  _LicenseEntry(
    title: 'PPTool-2.0',
    badge: 'Apache-2.0',
    summary: l10n.licensePpToolSummary,
    body: l10n.licensePpToolBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/Kirlif/PPTool',
      ),
    ],
    asset: 'assets/licenses/pptool_apache2.txt',
    assetLabel: l10n.licenseAssetApachePpTool,
  ),
  _LicenseEntry(
    title: 'dsh-dafeiyu（大肥鱼桌宠素材）',
    badge: 'MIT',
    summary: l10n.licenseDafeiyuSummary,
    body: l10n.licenseDafeiyuBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubAnimationAssets,
        'https://github.com/QCYTSN/dsh-dafeiyu',
      ),
      _LicenseLink(
        l10n.licenseLinkMit,
        'https://github.com/QCYTSN/dsh-dafeiyu/blob/main/LICENSE',
      ),
      _LicenseLink(
        l10n.licenseLinkOriginalCharacterProject,
        'https://github.com/1190fasheqi/dafeiyu-pet',
      ),
    ],
  ),
  _LicenseEntry(
    title: 'ApkDataMultiplexing',
    badge: l10n.licenseBadgeComponentUnlicensed,
    summary: l10n.licenseApkMultiplexingSummary,
    body: l10n.licenseApkMultiplexingBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/L-JINBIN/ApkDataMultiplexing',
      ),
    ],
  ),
  _LicenseEntry(
    title: 'mermaid.js',
    badge: 'MIT',
    summary: l10n.licenseMermaidSummary,
    body: l10n.licenseMermaidBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/mermaid-js/mermaid',
      ),
      _LicenseLink(
        l10n.licenseLinkMit,
        'https://github.com/mermaid-js/mermaid/blob/develop/LICENSE',
      ),
    ],
  ),
];

List<_LicenseEntry> _referenceEntries(AppLocalizations l10n) => <_LicenseEntry>[
  _LicenseEntry(
    title: '小奶瓶项目',
    badge: l10n.licenseBadgeHistoryUnlicensed,
    summary: l10n.licenseXiaonaipingSummary,
    body: l10n.licenseXiaonaipingBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkMtForumProject,
        'https://bbs.binmt.cc/thread-171312-1-1.html',
      ),
    ],
  ),
  _LicenseEntry(
    title: 'ApkSignatureKillerEx',
    badge: l10n.licenseBadgeReferenceUnlicensed,
    summary: l10n.licenseApkSigKillerSummary,
    body: l10n.licenseApkSigKillerBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkGithubSource,
        'https://github.com/L-JINBIN/ApkSignatureKillerEx',
      ),
    ],
  ),
  _LicenseEntry(
    title: '玄星逆核（XuanXing NieHe）',
    badge: l10n.licenseBadgeReferenceGpl3,
    summary: l10n.licenseXuanxingSummary,
    body: l10n.licenseXuanxingBody,
    asset: 'assets/licenses/xuanxingniehe_gpl3.txt',
    assetLabel: l10n.licenseAssetGpl3Xuanxing,
  ),
  _LicenseEntry(
    title: l10n.licenseDpatchTitle,
    badge: l10n.licenseBadgePayloadUncertain,
    summary: l10n.licenseDpatchSummary,
    body: l10n.licenseDpatchBody,
  ),
  _LicenseEntry(
    title: l10n.licenseFlutterToolTitle,
    badge: l10n.licenseBadgeComponentMtForum,
    summary: l10n.licenseFlutterToolSummary,
    body: l10n.licenseFlutterToolBody,
    links: [
      _LicenseLink(
        l10n.licenseLinkMtForumPost,
        'https://bbs.binmt.cc/thread-168571-1-1.html',
      ),
    ],
    asset: 'assets/licenses/blutter_mit.txt',
    assetLabel: l10n.licenseAssetMitBlutter,
  ),
];

class _OpenSourceLicensesPageState extends State<OpenSourceLicensesPage> {
  final Map<String, String> _texts = {};
  Future<void>? _loadFuture;
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _loadFuture = _loadAll();
  }

  static const _licenseAssets = <String>{
    'assets/licenses/blutter_mit.txt',
    'assets/licenses/pptool_apache2.txt',
    'assets/licenses/xuanxingniehe_gpl3.txt',
  };

  Future<void> _loadAll() async {
    for (final asset in _licenseAssets) {
      if (_texts.containsKey(asset)) continue;
      _texts[asset] = await rootBundle.loadString(asset);
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projectEntries = _projectEntries(l10n);
    final componentEntries = _componentEntries(l10n);
    final referenceEntries = _referenceEntries(l10n);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutPageOpenSourceLicenses)),
      body: FutureBuilder<void>(
        future: _loadFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _sectionHeader(context, l10n.licenseSectionProjectUpstream),
              for (int i = 0; i < projectEntries.length; i++) ...[
                _LicenseCard(
                  entry: projectEntries[i],
                  text: _texts[projectEntries[i].asset],
                  expanded: _expanded.contains('p$i'),
                  onToggle: () => setState(() {
                    if (!_expanded.add('p$i')) _expanded.remove('p$i');
                  }),
                  onOpenUrl: _openUrl,
                ),
                if (i != projectEntries.length - 1) const SizedBox(height: 12),
              ],
              const SizedBox(height: 24),
              _sectionHeader(context, l10n.licenseSectionComponents),
              for (int i = 0; i < componentEntries.length; i++) ...[
                _LicenseCard(
                  entry: componentEntries[i],
                  text: _texts[componentEntries[i].asset],
                  expanded: _expanded.contains('c$i'),
                  onToggle: () => setState(() {
                    if (!_expanded.add('c$i')) _expanded.remove('c$i');
                  }),
                  onOpenUrl: _openUrl,
                ),
                if (i != componentEntries.length - 1)
                  const SizedBox(height: 12),
              ],
              const SizedBox(height: 24),
              _sectionHeader(context, l10n.licenseSectionHistoryReference),
              for (int i = 0; i < referenceEntries.length; i++) ...[
                _LicenseCard(
                  entry: referenceEntries[i],
                  text: _texts[referenceEntries[i].asset],
                  expanded: _expanded.contains('r$i'),
                  onToggle: () => setState(() {
                    if (!_expanded.add('r$i')) _expanded.remove('r$i');
                  }),
                  onOpenUrl: _openUrl,
                ),
                if (i != referenceEntries.length - 1)
                  const SizedBox(height: 12),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: AppFontWeights.semibold,
          color: cs.onSurface.withValues(alpha: 0.6),
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _LicenseCard extends StatelessWidget {
  const _LicenseCard({
    required this.entry,
    required this.text,
    required this.expanded,
    required this.onToggle,
    required this.onOpenUrl,
  });

  final _LicenseEntry entry;
  final String? text;
  final bool expanded;
  final VoidCallback onToggle;
  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = context.appColors.surfaceCard;
    // IosCardPress 提供整卡按压反馈（变色 + 轻微缩放），修复点击无反馈问题。
    return IosCardPress(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(16),
      baseColor: bg,
      pressedBlendStrength: 0.5,
      border: Border.all(
        color: cs.outlineVariant.withValues(alpha: isDark ? 0.08 : 0.06),
        width: 0.6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: AppFontWeights.semibold,
                                color: cs.onSurface.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              entry.badge,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.primary,
                                fontWeight: AppFontWeights.semibold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        entry.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Lucide.ChevronDown,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (entry.body != null) ...[
                          SelectableText(
                            entry.body!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.6,
                              color: cs.onSurface.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                        if (entry.links.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final link in entry.links)
                                _LinkChip(
                                  label: link.label,
                                  onTap: () => onOpenUrl(link.url),
                                ),
                            ],
                          ),
                        ],
                        if (text != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.assetLabel ?? '',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: AppFontWeights.semibold,
                                    color: cs.onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Clipboard.setData(
                                  ClipboardData(text: text!),
                                ),
                                child: Icon(
                                  Lucide.Copy,
                                  size: 15,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(maxHeight: 300),
                            decoration: BoxDecoration(
                              color: cs.onSurface.withValues(
                                alpha: isDark ? 0.06 : 0.035,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(12),
                              child: SelectableText(
                                text!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.5,
                                  color: cs.onSurface.withValues(alpha: 0.65),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosCardPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      baseColor: cs.primary.withValues(alpha: 0.08),
      border: Border.all(color: cs.primary.withValues(alpha: 0.25), width: 0.6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Lucide.ExternalLink, size: 13, color: cs.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: cs.primary,
              fontWeight: AppFontWeights.medium,
            ),
          ),
        ],
      ),
    );
  }
}
