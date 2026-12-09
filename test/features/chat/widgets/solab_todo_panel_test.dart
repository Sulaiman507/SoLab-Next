import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/providers/settings_provider.dart';

import 'package:solab/features/chat/widgets/solab_todo_panel.dart';
import 'package:solab/features/home/services/todo_store.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 会话任务清单面板：空不渲染、默认折叠、计数省略 0 段、写入后自动出现。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const conversation = 'c-todo-panel';

  Widget harness(Widget child) => MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TodoStore.revision.value = 0;
  });

  testWidgets('清单为空 → 完全不渲染（不占位置）', (tester) async {
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Task list'), findsNothing);
  });

  testWidgets('有清单 → 默认折叠：只有标题与分状态计数，条目不可见', (tester) async {
    await TodoStore().write(conversation, const <TodoItem>[
      TodoItem(text: '定位广告 SDK', status: TodoStatus.done),
      TodoItem(text: '写补丁', status: TodoStatus.inProgress),
      TodoItem(text: '签名验证', status: TodoStatus.pending),
    ]);
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Task list'), findsOneWidget);
    expect(find.text('1 done · 1 active · 1 pending'), findsOneWidget);
    expect(find.text('定位广告 SDK'), findsNothing, reason: '默认折叠');
  });

  testWidgets('点击标题展开 → 逐条显示；再点收回', (tester) async {
    await TodoStore().write(conversation, const <TodoItem>[
      TodoItem(text: '定位广告 SDK', status: TodoStatus.done),
      TodoItem(text: '写补丁', status: TodoStatus.inProgress),
    ]);
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Task list'));
    await tester.pumpAndSettle();
    expect(find.text('定位广告 SDK'), findsOneWidget);
    expect(find.text('写补丁'), findsOneWidget);
    // 完成项划线。
    final doneText = tester.widget<Text>(find.text('定位广告 SDK'));
    expect(doneText.style?.decoration, TextDecoration.lineThrough);

    await tester.tap(find.text('Task list'));
    await tester.pumpAndSettle();
    expect(find.text('定位广告 SDK'), findsNothing);
  });

  testWidgets('计数省略 0 段', (tester) async {
    await TodoStore().write(conversation, const <TodoItem>[
      TodoItem(text: '只有一个进行中', status: TodoStatus.inProgress),
    ]);
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 active'), findsOneWidget);
  });

  testWidgets('todo_write 落地（revision 自增）后面板自动出现', (tester) async {
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Task list'), findsNothing);

    // 模拟 agent 调用 todo_write：写入 + 广播。
    await TodoStore().write(conversation, const <TodoItem>[
      TodoItem(text: '新任务', status: TodoStatus.pending),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Task list'), findsOneWidget, reason: '写入后必须自动出现');
    expect(find.text('1 pending'), findsOneWidget);
  });

  testWidgets('清单按会话隔离；没有会话 id 不渲染', (tester) async {
    await TodoStore().write('other', const <TodoItem>[
      TodoItem(text: '别的会话', status: TodoStatus.pending),
    ]);
    await tester.pumpWidget(
      harness(const SolabTodoPanel(conversationId: conversation)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Task list'), findsNothing);

    await tester.pumpWidget(harness(const SolabTodoPanel(conversationId: '')));
    await tester.pumpAndSettle();
    expect(find.text('Task list'), findsNothing);
  });
}
