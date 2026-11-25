import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/chat_message.dart';
import 'package:solab/core/utils/token_format.dart';
import 'package:solab/features/chat/widgets/solab_chat_usage_bar.dart';
import 'package:solab/features/home/services/context_usage_service.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/context_usage_details.dart';
import 'package:solab/shared/widgets/context_usage_ring.dart';

/// 输入框下方统计 dock：计数对齐 DSH 标准，组件复用我们自己的环与图谱卡片。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ChatMessage message({int? totalTokens, int? promptTokens, int? cachedTokens}) =>
      ChatMessage(
        id: 'm${totalTokens ?? 0}-${promptTokens ?? 0}',
        role: 'assistant',
        conversationId: 'c',
        content: 'x',
        totalTokens: totalTokens,
        promptTokens: promptTokens,
        cachedTokens: cachedTokens,
      );

  ContextUsageSnapshot snapshot(int used, int? window) => ContextUsageSnapshot(
    state: ContextUsageState.exact,
    buckets: const ContextUsageBuckets(history: 40),
    usedTokens: used,
    contextWindow: window,
    conversationId: 'c',
    revision: 1,
    providerKey: 'p',
    modelId: 'm',
    assistantId: null,
    computedAt: DateTime.utc(2026),
  );

  Widget harness(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  test('token 计数走 DSH 标准（K/M、≥100 取整、否则 1 位小数）', () {
    expect(formatTokenCount(0), '0');
    expect(formatTokenCount(517), '517');
    expect(formatTokenCount(1200), '1.2K');
    expect(formatTokenCount(12200), '12.2K');
    expect(formatTokenCount(100000), '100K');
    expect(formatTokenCount(517000), '517K');
    expect(formatTokenCount(1200000), '1.2M');
    expect(formatTokenCount(541000000), '541M');
  });

  test('cumulativeTokens 累加所有消息的总量', () {
    expect(cumulativeTokens(const <ChatMessage>[]), 0);
    expect(
      cumulativeTokens(<ChatMessage>[
        message(totalTokens: 100),
        message(totalTokens: 250),
        message(totalTokens: null),
      ]),
      350,
    );
  });

  test('缓存命中率：最新一条没报缓存字段 = 未知（不画假 0%）', () {
    // prompt 有值但 cachedTokens 缺失（供应商未上报）：返回 null 而不是 0。
    expect(
      cacheHitLabel(<ChatMessage>[
        message(totalTokens: 10, promptTokens: 1000),
      ]),
      isNull,
    );
    // 有历史缓存数据也不回退到旧消息充当「当前」。
    expect(
      cacheHitLabel(<ChatMessage>[
        message(totalTokens: 10, promptTokens: 1000, cachedTokens: 960),
        message(totalTokens: 10, promptTokens: 1200),
      ]),
      isNull,
      reason: '最新一轮未知时，旧一轮的 96% 不能冒充当前值',
    );
    // 显式报 0 才是真的 0%。
    expect(
      cacheHitLabel(<ChatMessage>[
        message(totalTokens: 10, promptTokens: 1000, cachedTokens: 0),
      ]),
      '0',
    );
  });

  test('缓存命中率：0.1% 精度，部分命中绝不显示 100', () {
    expect(cacheHitLabel(const <ChatMessage>[]), isNull);
    expect(cacheHitLabel(<ChatMessage>[message(totalTokens: 10)]), isNull);
    expect(
      cacheHitLabel(<ChatMessage>[
        message(promptTokens: 1000, cachedTokens: 997),
      ]),
      '99.7',
    );
    expect(
      cacheHitLabel(<ChatMessage>[
        message(promptTokens: 1000, cachedTokens: 999),
      ]),
      '99.9',
    );
    expect(
      cacheHitLabel(<ChatMessage>[
        message(promptTokens: 1000, cachedTokens: 1000),
      ]),
      '100',
    );
    expect(
      cacheHitPercent(<ChatMessage>[
        message(promptTokens: 1000, cachedTokens: 997),
      ]),
      99,
    );
  });

  test('上下文占用百分比：无窗口为 null，其余夹到 0-100', () {
    expect(contextUsedPercent(null), isNull);
    expect(contextUsedPercent(snapshot(10, null)), isNull);
    expect(contextUsedPercent(snapshot(40, 100)), 40);
    expect(contextUsedPercent(snapshot(200, 100)), 100);
    expect(contextUsedPercent(snapshot(0, 0)), isNull);
  });

  testWidgets('渲染：环 + 百分比 + 读数连成一组居中，dock 里不再有进度条', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: <ChatMessage>[
            message(totalTokens: 1200, promptTokens: 1000, cachedTokens: 997),
          ],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 三个口径一起显示（用户 2026-10-03 定稿）：当前上下文（带窗口分母）+
    // 累计 + 缓存命中——上下两处数字同源，不再「不一致」。
    expect(
      find.text('40 / 100 · total 1.2K tok · cache hit 99.7%'),
      findsOneWidget,
    );
    expect(find.text('40%'), findsOneWidget);
    expect(find.byType(ContextUsageRing), findsOneWidget);
    // dock 里没有进度条（环本身就是指示）。
    expect(find.byType(ContextUsageStackedBar), findsNothing);
    // 一组整体居中。
    expect(find.byType(Center), findsWidgets);
  });

  testWidgets('缓存命中为 0 时整段不显示（挂个 0 难看）', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: <ChatMessage>[
            message(totalTokens: 10, promptTokens: 1000, cachedTokens: 0),
          ],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('cache hit'), findsNothing);
    expect(find.textContaining('cache hit 0'), findsNothing);
    // 上下文/累计两段照常。
    expect(find.textContaining('40 / 100'), findsOneWidget);
  });

  testWidgets('点环在环的正上方弹出「只有图谱」的小卡片，再点一次关闭', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: <ChatMessage>[
            message(totalTokens: 1200, promptTokens: 1000, cachedTokens: 997),
          ],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ContextUsageRing));
    await tester.pumpAndSettle();

    // 卡片里出现图谱：**分段条 + 分桶说明都要在**（用户 2026-10-03：弹窗里这条
    // 进度条必须保留，「删了我看什么」；只有底部 dock 那条是多余的）。
    expect(find.byType(ContextUsageStackedBar), findsOneWidget);
    expect(find.byType(ContextUsageLegend), findsOneWidget);
    expect(find.text('Auto-compress'), findsNothing);
    expect(find.text('Compress Context'), findsNothing);
    expect(find.text('Clear Context'), findsNothing);

    // 再点环关闭。
    await tester.tap(find.byType(ContextUsageRing).first);
    await tester.pumpAndSettle();
    expect(find.byType(ContextUsageStackedBar), findsNothing);
  });

  testWidgets('点空白区域也关闭卡片', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: <ChatMessage>[
            message(totalTokens: 1200, promptTokens: 1000, cachedTokens: 997),
          ],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ContextUsageRing));
    await tester.pumpAndSettle();
    expect(find.byType(ContextUsageStackedBar), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(ContextUsageStackedBar), findsNothing);
  });

  testWidgets('没有对话历史时整条不显示（不占位置）', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: const <ChatMessage>[],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('tok'), findsNothing);
    expect(find.byType(ContextUsageRing), findsNothing);
  });

  testWidgets('完全没历史也没数据时同样不显示', (tester) async {
    await tester.pumpWidget(
      harness(const SolabChatUsageBar(messages: <ChatMessage>[])),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('tok'), findsNothing);
  });
  testWidgets('弹层文字不能继承 Flutter 的 error fallback 样式（黄色双下划线）', (tester) async {
    await tester.pumpWidget(
      harness(
        SolabChatUsageBar(
          messages: <ChatMessage>[
            message(totalTokens: 1200, promptTokens: 1000, cachedTokens: 997),
          ],
          snapshot: snapshot(40, 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ContextUsageRing));
    await tester.pumpAndSettle();

    // 弹层在 Overlay 里，祖先只有 WidgetsApp 的 error fallback（黄线双下划线）。
    // 卡片必须自己提供完整 DefaultTextStyle / Material，否则文字被继承成两道黄线。
    final ctx = tester.element(find.byType(ContextUsageBreakdown));
    final style = DefaultTextStyle.of(ctx).style;
    // 正常主题给的是 TextDecoration.none；fallback 是 underline + double + 黄色。
    expect(
      style.decoration ?? TextDecoration.none,
      isNot(TextDecoration.underline),
      reason: '不能继承 fallback 的下划线',
    );
    expect(style.decorationStyle, isNot(TextDecorationStyle.double));
    expect(style.decorationColor, isNot(const Color(0xFFFFFF00)));
  });
}