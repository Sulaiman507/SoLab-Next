import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import 'package:solab/theme/app_font_weights.dart';

/// 将服务商配置编码为可分享字符串（`ai-provider:v1:<base64(json)>`）。
///
/// 注意：base64 只是编码、不是加密，任何人都能直接解开。
/// [includeApiKey] 为 false 时生成“无密钥”分享：不携带 apiKey（OAuth
/// 则一并剥离 oauthCredentials 等登录凭证），接收方需自行填入自己的密钥；
/// 为 true 时（默认，保持旧行为）编码与原来逐字节一致。
String encodeProviderConfig(ProviderConfig cfg, {bool includeApiKey = true}) {
  if (cfg.isOAuth) {
    // OAuth 配置里真正的活凭证是 oauthCredentials（access/refresh token）
    // 而非 apiKey；无密钥分享时必须一并剥离，否则“无密钥”是假的。
    final safe = includeApiKey
        ? cfg
        : cfg.copyWith(
            apiKey: '',
            oauthCredentials: null,
            serviceAccountJson: '',
            proxyPassword: '',
          );
    final configJson = safe.toJson();
    if (!includeApiKey) {
      // copyWith 无法把 apiKeys 置空（`apiKeys ?? this.apiKeys` 会兜底回
      // 原值），直接在编码用的 JSON 里清掉，避免多密钥模式的密钥泄露。
      configJson['apiKeys'] = null;
    }
    final data = {'type': 'oauth', 'config': configJson};
    return 'ai-provider:v1:${base64Encode(utf8.encode(jsonEncode(data)))}';
  }
  String type;
  final kind = ProviderConfig.classify(cfg.id, explicitType: cfg.providerType);
  switch (kind) {
    case ProviderKind.google:
      type = 'google';
      break;
    case ProviderKind.claude:
      type = 'claude';
      break;
    case ProviderKind.openai:
      type = 'openai';
  }
  final map = <String, dynamic>{
    'type': type,
    'name': cfg.name,
  };
  // 无密钥分享时直接省略 apiKey 字段；导入端缺失时按空密钥处理（见
  // import_provider_sheet.dart 的 _decodeSingle），接收方需自行填密钥。
  if (includeApiKey) {
    map['apiKey'] = cfg.apiKey;
  }
  if (kind != ProviderKind.google) {
    map['baseUrl'] = cfg.baseUrl;
  }
  final jsonStr = jsonEncode(map);
  final b64 = base64Encode(utf8.encode(jsonStr));
  return 'ai-provider:v1:$b64';
}

Future<void> showShareProviderSheet(
  BuildContext context,
  String providerKey,
) async {
  final cs = Theme.of(context).colorScheme;
  final settings = context.read<SettingsProvider>();
  final cfg =
      settings.providerConfigs[providerKey] ??
      settings.getProviderConfig(providerKey);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cs.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      final l10n = AppLocalizations.of(ctx)!;
      // 默认无密钥分享：首次打开不携带任何凭证；只有用户主动选择
      // “包含密钥”才会编码活密钥，且该模式下始终先显示警告横幅。
      var includeKey = false;
      return StatefulBuilder(
        builder: (ctx, setState) {
          // 按当前模式重新编码，QR/文本/复制/分享始终与所选模式一致。
          final code = encodeProviderConfig(
            cfg,
            includeApiKey: includeKey,
          );
          return _ShareProviderSheetBody(
            l10n: l10n,
            cfg: cfg,
            code: code,
            includeKey: includeKey,
            onIncludeKeyChanged: (value) =>
                setState(() => includeKey = value),
            shareAnchorRect: (bctx) {
              try {
                final ro = bctx.findRenderObject();
                if (ro is RenderBox &&
                    ro.hasSize &&
                    ro.size.width > 0 &&
                    ro.size.height > 0) {
                  final origin = ro.localToGlobal(Offset.zero);
                  return origin & ro.size;
                }
              } catch (_) {}
              final size = MediaQuery.of(bctx).size;
              return Rect.fromCenter(
                center: Offset(size.width / 2, size.height / 2),
                width: 1,
                height: 1,
              );
            },
          );
        },
      );
    },
  );
}

class _ShareProviderSheetBody extends StatelessWidget {
  const _ShareProviderSheetBody({
    required this.l10n,
    required this.cfg,
    required this.code,
    required this.includeKey,
    required this.onIncludeKeyChanged,
    required this.shareAnchorRect,
  });

  final AppLocalizations l10n;
  final ProviderConfig cfg;
  final String code;
  final bool includeKey;
  final ValueChanged<bool> onIncludeKeyChanged;
  final Rect Function(BuildContext bctx) shareAnchorRect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.6,
        minChildSize: 0.4,
        builder: (c, sc) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.shareProviderSheetTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.shareProviderSheetDescription),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  controller: sc,
                  children: [
                    // 密钥开关：复制/分享/扫码之前就让用户选好模式。
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            l10n.shareProviderSheetWithoutApiKey,
                          ),
                          selected: !includeKey,
                          onSelected: (_) =>
                              onIncludeKeyChanged(false),
                        ),
                        ChoiceChip(
                          label: Text(
                            l10n.shareProviderSheetIncludeApiKey,
                          ),
                          selected: includeKey,
                          onSelected: (_) =>
                              onIncludeKeyChanged(true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // 含密钥模式下，警告横幅位于 QR/分享文本之前，复制/
                    // 分享/扫码前必然可见；无密钥模式则说明不含密钥。
                    if (includeKey)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Lucide.TriangleAlert,
                              size: 18,
                              color: cs.onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.shareProviderSheetApiKeyWarning,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.35,
                                  color: cs.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        l10n.shareProviderSheetNoKeyIncluded,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (!cfg.isOAuth)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            // Always use white background to ensure visibility in dark mode
                            color: Colors
                                .white, // color-gate: ignore (QR scannability)
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.2),
                            ),
                          ),
                          child: SizedBox.square(
                            dimension: 180,
                            child: PrettyQrView.data(
                              data: code,
                              errorCorrectLevel: QrErrorCorrectLevel.M,
                              decoration: const PrettyQrDecoration(
                                shape: PrettyQrSmoothSymbol(roundFactor: 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    // Show non-selectable text; use the copy button to copy
                    Text(
                      code,
                      style: TextStyle(fontSize: 13.5, height: 1.35),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: IosTileButton(
                      icon: Lucide.Copy,
                      label: l10n.shareProviderSheetCopyButton,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: code));
                        showAppSnackBar(
                          context,
                          message: l10n.shareProviderSheetCopiedMessage,
                          type: NotificationType.success,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: IosTileButton(
                      icon: Lucide.Share2,
                      label: l10n.shareProviderSheetShareButton,
                      onTap: () async {
                        final rect = shareAnchorRect(context);
                        await SharePlus.instance.share(
                          ShareParams(text: code, sharePositionOrigin: rect),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
