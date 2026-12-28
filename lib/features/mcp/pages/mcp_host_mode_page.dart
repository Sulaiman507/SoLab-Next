import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/models/workspace.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/services/android_background.dart';
import '../../../core/services/mcp_server/mcp_http_server.dart';
import '../../../features/home/services/session_mode.dart';
import '../../workspace/widgets/workspace_picker.dart';
import '../../../features/solab_apk/services/apk_agent_policy.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import 'package:solab/theme/app_semantic_colors.dart';

class McpHostModeGate extends StatelessWidget {
  const McpHostModeGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SettingsProvider>().mcpServerEnabled) return child;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
      // 本页挂在 MaterialApp.builder 层（Navigator 之上），从这里的 context
      // 弹出 bottom sheet / snackbar 会落在页面**下面**（看不见 → 表现为"点了没反应"）。
      // 给它自己的 Navigator + ScaffoldMessenger：弹层与提示都渲染在本页之上。
      child: ScaffoldMessenger(
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: 'mcp-host-mode'),
            builder: (_) => const McpHostModePage(),
          ),
        ),
      ),
    );
  }
}

/// 「三步完成连接」文案（原页面内联的长指引，收敛进「连接指引」弹层）。
List<String> _guideSteps(AppLocalizations l10n) => <String>[
  l10n.mcpHostGuideStep1,
  l10n.mcpHostGuideStep2,
  l10n.mcpHostGuideStep3,
];

void _copyText(BuildContext context, String value, String message) {
  Clipboard.setData(ClipboardData(text: value));
  // 反馈统一走项目标准的 showAppSnackBar（图标 + 类型配色），不用裸 SnackBar。
  showAppSnackBar(context, message: message);
}

/// 重新生成 MCP 访问令牌：确认后旧令牌**立即失效**，所有客户端需重填。
///
/// 为什么必须显式轮换：`setMcpServerAuthEnabled` 只负责开关，重新打开时会
/// **复用**已存在的令牌（`_mcpServerToken.isEmpty ? 生成 : 旧值`），所以关闭再
/// 打开拿到的还是同一个令牌——一旦令牌被截图/日志泄漏，用户没有任何补救路径。
/// 服务端在每次请求时实时读 `_token`，但持有者是单例，轮换后必须再 configure
/// 一次，否则正在跑的服务仍在用旧值。
///
/// 抽成顶层函数（而不是页面的私有方法）是为了让 widget 测试能直接驱动。
Future<bool> rotateMcpServerToken(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final settings = context.read<SettingsProvider>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(l10n.mcpTokenRotateTitle),
      content: Text(l10n.mcpTokenRotateBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.mcpPageCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.mcpServerRegenerateToken),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  await settings.regenerateMcpServerToken();
  McpHttpServer.instance.configure(token: settings.mcpServerToken);
  if (context.mounted) {
    showAppSnackBar(context, message: l10n.mcpTokenRegenerated);
  }
  return true;
}

/// 客户端活动时间（HH:mm:ss）。只用于"最近一次请求"这类自证信息，
/// 不做日期推断——跨天的会话本来就该在页面刷新时重看。
String _formatClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}:'
    '${time.second.toString().padLeft(2, '0')}';

/// 连接指引弹层：三步完成连接 / 连接地址 / JSON 配置（等宽字体 + 复制）/ 使用说明。
/// MCP 页与 MCP 全屏模式页共用同一条一行入口，长指引不再铺在页面上。
Future<void> showMcpConnectionGuideSheet(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final guideSteps = _guideSteps(l10n);
  final settings = context.read<SettingsProvider>();
  final server = McpHttpServer.instance;
  final running = server.isRunning;
  final urls = running ? server.lanUrls : const <String>[];
  final token = settings.mcpServerToken;
  final address = urls.isEmpty ? '' : (urls.length > 1 ? urls[1] : urls.first);
  final headers = token.isEmpty
      ? ''
      : ',\n      "headers": {"Authorization": "Bearer $token"}';
  final json =
      '{\n'
      '  "mcpServers": {\n'
      '    "solab": {\n'
      '      "type": "http",\n'
      '      "url": "$address"$headers\n'
      '    }\n'
      '  }\n'
      '}';
  await showFormSheet<void>(
    context,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      final textTheme = Theme.of(ctx).textTheme;
      return FormSheet(
        title: l10n.mcpConnectionGuideTitle,
        children: [
          SizedBox(
            width: double.infinity,
            child: IosSectionHeader(text: l10n.mcpGuideThreeSteps, first: true),
          ),
          SectionCard(
            padding: EdgeInsets.zero,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < guideSteps.length; i++) ...[
                if (i > 0) const IosRowDivider(indent: 44),
                _GuideStepRow(index: i + 1, text: guideSteps[i]),
              ],
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: IosSectionHeader(text: l10n.mcpServerUrlsLabel),
          ),
          SectionCard(
            padding: EdgeInsets.zero,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: running
                ? [
                    for (var i = 0; i < urls.length; i++) ...[
                      if (i > 0) const IosRowDivider(),
                      _HostAddressRow(
                        icon: i == 0 ? Lucide.Smartphone : Lucide.Globe,
                        label: i == 0
                            ? l10n.mcpAddressLocal
                            : l10n.mcpAddressLan,
                        value: urls[i],
                        onCopy: () =>
                            _copyText(ctx, urls[i], l10n.mcpAddressCopied),
                      ),
                    ],
                  ]
                : <Widget>[
                    _HostNoticeRow(
                      icon: Lucide.TriangleAlert,
                      text: l10n.mcpServiceNotRunning,
                      destructive: true,
                    ),
                  ],
          ),
          SizedBox(
            width: double.infinity,
            child: IosSectionHeader(text: l10n.mcpJsonConfigTitle),
          ),
          SectionCard(
            padding: EdgeInsets.zero,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: running
                ? [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      child: Text(
                        json,
                        style: textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          height: 1.5,
                        ),
                      ),
                    ),
                    const IosRowDivider(indent: 12),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: IosTileButton(
                        icon: Lucide.Copy,
                        label: l10n.mcpServerCopyToken,
                        backgroundColor: cs.primary,
                        onTap: () => _copyText(ctx, json, l10n.mcpServerCopied),
                      ),
                    ),
                  ]
                : <Widget>[
                    _HostNoticeRow(
                      icon: Lucide.TriangleAlert,
                      text: l10n.mcpServiceNotRunning,
                      destructive: true,
                    ),
                  ],
          ),
          SizedBox(
            width: double.infinity,
            child: IosSectionHeader(text: l10n.mcpUsageTitle),
          ),
          SectionCard(
            padding: EdgeInsets.zero,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  l10n.mcpServerSheetDesc,
                  style: textTheme.bodySmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.8),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      );
    },
  );
}

/// MCP 全屏模式页：顶部状态卡（状态 / 连接信息 / 连接指引一行入口），
/// 中部连接地址与访问令牌，底部常驻「退出 MCP 模式」（主操作不随长页面滚动）。
class McpHostModePage extends StatelessWidget {
  const McpHostModePage({super.key});

  Future<void> _exit(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    await McpHttpServer.instance.stop();
    await settings.setMcpServerEnabled(false);
    if (Platform.isAndroid &&
        settings.androidBackgroundChatMode == AndroidBackgroundChatMode.off &&
        !AndroidBackgroundManager.hasActiveGenerationHold) {
      try {
        await AndroidBackgroundManager.setEnabled(false);
      } catch (_) {}
    } else if (Platform.isAndroid) {
      await AndroidBackgroundManager.setEnabled(
        true,
        networkRequired: AndroidBackgroundManager.hasActiveGenerationHold,
      );
    }
    if (Platform.isAndroid) {
      // 保活通知的文案带运行时模式前缀；退出 MCP 模式后 FGS 仍在跑时必须
      // 刷新一次，否则常驻通知还写着「MCP 模式」。
      await AndroidBackgroundManager.refreshNotification();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final server = McpHttpServer.instance;
    return ListenableBuilder(
      listenable: server,
      builder: (context, _) {
        final running = server.isRunning;
        final urls = server.lanUrls;
        final authOn = server.authRequired;
        // 2026-09-21 修：过去用 sseSessionCount，只数 legacy GET /sse 会话；
        // 现代客户端走 Streamable HTTP（POST /mcp，无状态）不计入 → 页面永远
        // 显示 0 个客户端，用户据此判断"没连上"。
        final sessions = server.activeClientCount;
        final lastActivity = server.lastClientActivityAt;
        final statusColor = running ? context.appColors.success : cs.error;
        return Scaffold(
          backgroundColor: cs.surface,
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                // m3：无鉴权运行时的常驻警告——服务在跑且鉴权关着时一直挂在页顶。
                if (running && !authOn) ...[
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: cs.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Lucide.TriangleAlert, size: 18, color: cs.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.mcpAuthNoAuthBanner,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: cs.onErrorContainer,
                                  height: 1.4,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // 状态卡：状态 / 连接信息 / 连接指引（一行入口 → 弹层）
                SectionCard(
                  variant: SectionCardVariant.emphasized,
                  padding: EdgeInsets.zero,
                  children: [
                    IosNavRow(
                      icon: running ? Lucide.Network : Lucide.TriangleAlert,
                      iconColor: statusColor,
                      label: l10n.mcpServerTitle,
                      labelWeight: AppFontWeights.medium,
                      subtitle: running
                          ? l10n.mcpHostRunning
                          : l10n.mcpHostStopped,
                    ),
                    const IosRowDivider(),
                    IosNavRow(
                      icon: Lucide.Activity,
                      label: l10n.mcpConnectionInfo,
                      detailText: running
                          ? l10n.mcpClientsAndPort(sessions, server.port)
                          : l10n.mcpPortOnly(server.port),
                    ),
                    const IosRowDivider(),
                    IosNavRow(
                      icon: Lucide.BookOpen,
                      iconColor: cs.primary,
                      label: l10n.mcpConnectionGuideTitle,
                      labelWeight: AppFontWeights.medium,
                      subtitle: l10n.mcpGuideDesktop,
                      onTap: () =>
                          unawaited(showMcpConnectionGuideSheet(context)),
                    ),
                  ],
                ),
                IosSectionFooter(
                  text: !running
                      ? l10n.mcpHostStoppedHint
                      : sessions > 0
                      ? l10n.mcpExternalClientsConnected(sessions)
                      // 没连上时给出可自证的信息：最近一次请求时间。用户让电脑端
                      // 发一次调用就能看到它跳字——比"等待连接"这句静止的文案有
                      // 用得多（2026-09-21 用户反馈"是否已连接没有任何效果"）。
                      : lastActivity == null
                      ? l10n.mcpWaitingExternalClient
                      : l10n.mcpNoOnlineClients(_formatClock(lastActivity)),
                ),
                // c-m6: document the idle wake/Wi-Fi lock trade-off.
                if (running) IosSectionFooter(text: l10n.mcpHostIdleLockNote),
                const SizedBox(height: 18),
                // 连接地址
                IosSectionHeader(
                  text: running
                      ? l10n.mcpAvailableAddresses(urls.length)
                      : l10n.mcpServerUrlsLabel,
                ),
                SectionCard(
                  padding: EdgeInsets.zero,
                  children: running
                      ? [
                          for (var i = 0; i < urls.length; i++) ...[
                            if (i > 0) const IosRowDivider(),
                            _HostAddressRow(
                              icon: i == 0 ? Lucide.Smartphone : Lucide.Globe,
                              label: i == 0
                                  ? l10n.mcpAddressLocal
                                  : l10n.mcpAddressLan,
                              value: urls[i],
                              onCopy: () => _copyText(
                                context,
                                urls[i],
                                l10n.mcpAddressCopied,
                              ),
                            ),
                          ],
                        ]
                      : <Widget>[
                          _HostNoticeRow(
                            icon: Lucide.TriangleAlert,
                            text: l10n.mcpServiceNotRunning,
                            destructive: true,
                          ),
                        ],
                ),
                IosSectionHeader(text: l10n.mcpSecuritySection),
                // 访问保护 / 访问令牌
                SectionCard(
                  padding: EdgeInsets.zero,
                  children: [
                    IosNavRow(
                      icon: authOn ? Lucide.ShieldCheck : Lucide.Shield,
                      iconColor: authOn ? context.appColors.success : null,
                      label: authOn ? l10n.mcpAuthOn : l10n.mcpAuthOff,
                      labelWeight: AppFontWeights.medium,
                      subtitle: authOn ? null : l10n.mcpAuthOpenNote,
                    ),
                    if (authOn) ...[
                      const IosRowDivider(),
                      IosNavRow(
                        icon: Lucide.KeyRound,
                        label: l10n.mcpServerTokenLabel,
                        // 令牌不减位数（安全不动），显示用一行掩码：
                        // 完整值点按即复制，JSON 配置弹层里也有全文。
                        subtitle: _maskToken(settings.mcpServerToken),
                        subtitleMaxLines: 1,
                        trailing: Icon(
                          Lucide.Copy,
                          size: 17,
                          color: cs.onSurfaceVariant,
                        ),
                        onTap: () => _copyText(
                          context,
                          settings.mcpServerToken,
                          l10n.mcpTokenCopied,
                        ),
                      ),
                      const IosRowDivider(),
                      // 泄漏补救路径：令牌一旦生成就再也不会变，必须给用户一个
                      // 「换掉它」的入口（旧令牌立即失效）。
                      IosNavRow(
                        icon: Lucide.RefreshCw,
                        label: l10n.mcpTokenRegenerateLabel,
                        subtitle: l10n.mcpTokenRegenerateHint,
                        onTap: () => unawaited(rotateMcpServerToken(context)),
                      ),
                    ],
                  ],
                ),
                IosSectionHeader(text: l10n.mcpToolPermissions),
                SectionCard(
                  padding: EdgeInsets.zero,
                  children: [
                    // Audit B-M2: server-side workspace selector. The
                    // default workspace is the default selection (zero
                    // behavior change); picking an isolated workspace
                    // engages the isolation gate on the MCP surface.
                    // A stale selection (workspace deleted) falls back
                    // to the default at resolution time and is shown
                    // here instead of being silently kept.
                    Builder(
                      builder: (context) {
                        final workspaces = context.watch<WorkspaceProvider?>();
                        final selectedId = settings.mcpServerWorkspaceId;
                        final selected = selectedId == null
                            ? workspaces?.byId(Workspace.defaultId)
                            : workspaces?.byId(selectedId);
                        final stale =
                            selectedId != null &&
                            workspaces != null &&
                            selected == null;
                        return IosNavRow(
                          key: const ValueKey('mcp-workspace-selector'),
                          icon: Lucide.FolderCode,
                          label: l10n.mcpWorkspaceLabel,
                          subtitle: stale
                              ? l10n.workspaceFilesMissingWorkspace
                              : selected?.name,
                          caption: (selected?.isolated ?? false)
                              ? l10n.mcpWorkspaceIsolatedCaption
                              : null,
                          trailing: Icon(
                            Lucide.ChevronsUpDown,
                            size: 17,
                            color: cs.onSurfaceVariant,
                          ),
                          onTap: workspaces == null
                              ? null
                              : () async {
                                  await workspaces.loaded;
                                  if (!context.mounted) return;
                                  final chosen =
                                      await pickWorkspaceForConversation(
                                        context,
                                        selectedId:
                                            selectedId ?? Workspace.defaultId,
                                      );
                                  if (chosen == null || !context.mounted) {
                                    return;
                                  }
                                  await context
                                      .read<SettingsProvider>()
                                      .setMcpServerWorkspaceId(
                                        chosen.isDefault ? null : chosen.id,
                                      );
                                },
                        );
                      },
                    ),
                    const IosRowDivider(),
                    // 用户 2026-10-06：MCP 可能是别的工具在调，而子代理/AI 工作流
                    // 花的是本机 App 里的模型额度——默认不允许，要显式打开。
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-allow-quota-tools'),
                      label: l10n.mcpAllowSubagents,
                      value: settings.mcpServerAllowQuotaTools,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerAllowQuotaTools(v),
                      ),
                    ),
                    const IosRowDivider(),
                    // 用户 2026-10-06：与端内逆向助手同一份「作业约定」，
                    // 打开后随 initialize 的 instructions 下发给 MCP 客户端。
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-operator-conventions'),
                      label: l10n.mcpOperatorConventions,
                      value: settings.mcpServerOperatorConventions,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerOperatorConventions(v),
                      ),
                    ),
                    const IosRowDivider(),
                    // Audit MCP C1: outside-workspace reads over LAN are
                    // opt-in, default off; the warning sits in the
                    // footer note below.
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-allow-outside-read'),
                      label: l10n.mcpAllowOutsideRead,
                      value: settings.mcpServerAllowOutsideRead,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerAllowOutsideRead(v),
                      ),
                    ),
                    const IosRowDivider(),
                    // Audit MCP C2: sensitive tools are opt-in per
                    // category, default off; phone_control has no switch
                    // (never allowed over MCP). Warning in the footer.
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-allow-device-tools'),
                      label: l10n.mcpAllowDeviceTools,
                      value: settings.mcpServerAllowDeviceTools,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerAllowDeviceTools(v),
                      ),
                    ),
                    const IosRowDivider(),
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-allow-calendar-tools'),
                      label: l10n.mcpAllowCalendarTools,
                      value: settings.mcpServerAllowCalendarTools,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerAllowCalendarTools(v),
                      ),
                    ),
                    const IosRowDivider(),
                    FormSheetSwitchRow(
                      key: const ValueKey('mcp-allow-apk-install'),
                      label: l10n.mcpAllowApkInstall,
                      value: settings.mcpServerAllowApkInstall,
                      onChanged: (v) => unawaited(
                        context
                            .read<SettingsProvider>()
                            .setMcpServerAllowApkInstall(v),
                      ),
                    ),
                  ],
                ),
                IosSectionFooter(text: l10n.mcpWorkspaceNote),
                IosSectionFooter(text: l10n.mcpQuotaToolsNote),
                IosSectionFooter(text: l10n.mcpAllowOutsideReadNote),
                IosSectionFooter(text: l10n.mcpSensitiveToolsNote),
                // 2026-11-24 审计 M1 修复：mcp-host 边界开关——此前策略恒为默认
                // modify 且无处可改；现在这里是唯一入口，默认 تعديل（与今天一致）。
                // 切换后立即生效（tools/list 与执行拦截同读运行时策略）并持久化，
                // 重启后由启动预载恢复；读 SessionModeRuntime.revision 跟进变化。
                ValueListenableBuilder<int>(
                  valueListenable: SessionModeRuntime.revision,
                  builder: (context, _, _) {
                    final boundary = server.mcpHostBoundary;
                    final readOnly = boundary != ApkExecutionMode.modify;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        IosSectionHeader(text: l10n.mcpHostBoundaryTitle),
                        SectionCard(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _McpBoundaryChip(
                                    label: l10n.mcpHostBoundaryRead,
                                    icon: Lucide.Eye,
                                    selected: readOnly,
                                    onTap: () => unawaited(
                                      server.setMcpHostBoundary(
                                        ApkExecutionMode.analyzeOnly,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _McpBoundaryChip(
                                    label: l10n.mcpHostBoundaryModify,
                                    icon: Lucide.Pencil,
                                    selected: !readOnly,
                                    onTap: () => unawaited(
                                      server.setMcpHostBoundary(
                                        ApkExecutionMode.modify,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        IosSectionFooter(text: l10n.mcpHostBoundaryNote),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          // 主操作常驻底部：退出无需在长页面里滚动。
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Lucide.CircleStop, size: 18),
                    label: Text(l10n.mcpExitMode),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          scrollable: true,
                          title: Text(l10n.mcpExitMode),
                          content: Text(l10n.mcpExitConfirmBody),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dctx).pop(false),
                              child: Text(l10n.mcpPageCancel),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(dctx).pop(true),
                              child: Text(l10n.mcpExitConfirm),
                            ),
                          ],
                        ),
                      );
                      if (ok != true || !context.mounted) return;
                      await _exit(context);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.mcpExitHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// MCP 边界选项片：选中态用主色填充描边，未选中态只描边（与输入框边界行同一样式）。
class _McpBoundaryChip extends StatelessWidget {
  const _McpBoundaryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outline.withValues(alpha: 0.40),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 指引步骤：圆形序号 + 可换行的说明（分享行的 label 只支持单行，长句会被截断）。
class _GuideStepRow extends StatelessWidget {
  const _GuideStepRow({required this.index, required this.text});

  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$index',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.primary,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.9),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一条连接地址：名称 + 可换行的地址值 + 复制。
class _HostAddressRow extends StatelessWidget {
  const _HostAddressRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosNavRow(
      icon: icon,
      label: label,
      subtitle: value,
      subtitleMaxLines: null,
      trailing: Icon(Lucide.Copy, size: 17, color: cs.onSurfaceVariant),
      onTap: onCopy,
    );
  }
}

/// 状态提示行（无操作）。
class _HostNoticeRow extends StatelessWidget {
  const _HostNoticeRow({
    required this.icon,
    required this.text,
    this.destructive = false,
  });

  final IconData icon;
  final String text;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosNavRow(
      icon: icon,
      iconColor: destructive ? cs.error : null,
      label: text,
    );
  }
}

/// 令牌显示掩码：前 10 + … + 后 6（一行放得下），完整值靠复制/JSON 配置。
String _maskToken(String token) {
  final trimmed = token.trim();
  if (trimmed.isEmpty) return trimmed;
  if (trimmed.length <= 8) {
    return List<String>.filled(trimmed.length, '•').join();
  }
  final short = trimmed.length <= 18;
  final head = short ? 4 : 10;
  final tail = short ? 4 : 6;
  return '${trimmed.substring(0, head)}…${trimmed.substring(trimmed.length - tail)}';
}
