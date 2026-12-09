import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/subagent_run_monitor.dart';
import 'package:solab/features/runtime/pages/runtime_sheet.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cup;

/// 输入框上方的子代理条（2026-10-01）：子代理的一切只在这里渲染——
/// 消息列表里不包卡片；这里给成员灯 + 队列/历史弹窗入口 + 会话隔离。
Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: <LocalizationsDelegate<dynamic>>[
    ...AppLocalizations.localizationsDelegates,
    GlobalMaterialLocalizations.delegate,
    cup.GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  setUp(() => SubAgentRunMonitor.instance.clear());

  testWidgets('没有任务也没有子代理活动：整条不出现', (tester) async {
    await tester.pumpWidget(_wrap(const RuntimeStatusStrip(scopeKey: 'c1')));
    await tester.pump();
    expect(find.textContaining('子代理'), findsNothing);
  });

  testWidgets('有子代理活动：条出现，显示阶段与成员灯', (tester) async {
    await tester.pumpWidget(_wrap(const RuntimeStatusStrip(scopeKey: 'c1')));
    await tester.pump();

    SubAgentRunMonitor.instance.begin(
      id: 'r1',
      agent: 'researcher',
      label: '',
      conversationId: 'c1',
    );
    SubAgentRunMonitor.instance.updateStage('r1', 'step 8/64');
    await tester.pump();

    expect(find.textContaining('子代理'), findsOneWidget);
    expect(find.textContaining('step 8/64'), findsOneWidget);
    expect(find.byTooltip('researcher'), findsOneWidget, reason: '成员灯要能认出是谁');
  });

  testWidgets('会话隔离：别的会话的子代理不亮在本会话的条上', (tester) async {
    await tester.pumpWidget(_wrap(const RuntimeStatusStrip(scopeKey: 'c1')));
    SubAgentRunMonitor.instance.begin(
      id: 'other',
      agent: 'researcher',
      label: '',
      conversationId: 'c2',
    );
    await tester.pump();
    expect(
      find.textContaining('子代理'),
      findsNothing,
      reason: 'A 会话跑的子代理不能出现在 B 会话（用户 2026-10-01 点名）',
    );
  });

  testWidgets('跑完不消失：进 recent 后条仍在（可点开回看对话历史）', (tester) async {
    await tester.pumpWidget(_wrap(const RuntimeStatusStrip(scopeKey: 'c1')));
    SubAgentRunMonitor.instance.begin(
      id: 'r1',
      agent: 'researcher',
      label: '',
      conversationId: 'c1',
    );
    SubAgentRunMonitor.instance.finish('r1', status: 'ok');
    await tester.pump();
    expect(find.textContaining('子代理'), findsOneWidget);
  });
}
