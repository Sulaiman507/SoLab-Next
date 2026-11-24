import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/providers/memory_provider.dart';
import 'package:solab/core/providers/memory_provider_v2.dart';
import 'package:solab/core/services/workspace/isolated_pending_memories.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/snackbar.dart';

/// 隔离工作区待批准记忆（用户 2026-11-24）：模型在隔离工作区里请求保存的记忆
/// 先落待批准队列；用户在这里逐条批准（写入正式记忆，按工作区打标，模型可见）
/// 或拒绝（丢弃）。未批准的记忆模型不可见。
///
/// 入口：工作区列表 → 工作区「更多」菜单 → 「待批准的记忆」（仅隔离工作区显示）。
class IsolatedPendingMemoriesPage extends StatefulWidget {
  const IsolatedPendingMemoriesPage({
    super.key,
    required this.workspaceId,
    required this.workspaceName,
  });

  final String workspaceId;
  final String workspaceName;

  static Future<void> open(
    BuildContext context, {
    required String workspaceId,
    required String workspaceName,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => IsolatedPendingMemoriesPage(
          workspaceId: workspaceId,
          workspaceName: workspaceName,
        ),
      ),
    );
  }

  @override
  State<IsolatedPendingMemoriesPage> createState() =>
      _IsolatedPendingMemoriesPageState();
}

class _IsolatedPendingMemoriesPageState
    extends State<IsolatedPendingMemoriesPage> {
  List<IsolatedPendingMemory> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await IsolatedPendingMemories.list(widget.workspaceId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _approve(IsolatedPendingMemory item) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      if (item.legacy) {
        // Legacy 记忆模式：写 legacy 记忆库（按助手）。
        final mp = context.read<MemoryProvider>();
        await mp.add(
          assistantId: item.assistantId ?? '',
          content: item.content,
        );
      } else {
        // V2 记忆模式：写正式记忆库，projectId 显式打标为本工作区——
        // 批准发生在页面里（不在工具 zone 内），不能依赖 zone 打标；withProjectTag
        // 会保留已有戳，不会覆盖。
        final memoryV2 = context.read<MemoryProviderV2>();
        final type = MemoryEntry.typeFromString(item.type);
        final scope = item.scope == 'global'
            ? MemoryScope.global
            : MemoryScope.assistant;
        await memoryV2.repository.create(
          scope: scope,
          assistantId: item.assistantId,
          type: type,
          content: item.content,
          source: MemorySource.manual,
          extraJson: <String, dynamic>{'projectId': widget.workspaceId},
        );
      }
      await IsolatedPendingMemories.remove(item.id);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.isolatedPendingApproved,
        type: NotificationType.success,
      );
      await _reload();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.isolatedPendingApproveFailed(e.toString()),
        type: NotificationType.error,
      );
    }
  }

  Future<void> _reject(IsolatedPendingMemory item) async {
    final l10n = AppLocalizations.of(context)!;
    await IsolatedPendingMemories.remove(item.id);
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: l10n.isolatedPendingRejected,
      type: NotificationType.info,
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(l10n.isolatedPendingTitle(widget.workspaceName)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l10n.isolatedPendingEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final item = _items[index];
                return Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Chip(
                              label: Text(
                                MemoryEntry.typeToString(
                                  MemoryEntry.typeFromString(item.type),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                DateTime.fromMillisecondsSinceEpoch(
                                  item.createdAt,
                                ).toLocal().toString().substring(0, 16),
                                style: TextStyle(
                                  color: cs.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.content,
                          style: const TextStyle(fontSize: 15),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => _reject(item),
                              child: Text(l10n.isolatedPendingReject),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => _approve(item),
                              child: Text(l10n.isolatedPendingApprove),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
