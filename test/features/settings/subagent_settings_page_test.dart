import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/agent_capability_policy.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/home/services/subagent_team.dart';
import 'package:solab/features/settings/pages/subagent_settings_page.dart';
import 'package:solab/l10n/app_localizations.dart';

import '../../support/business_test_harness.dart';

/// 子代理管理页（用户 2026-09-28 反馈：页面要和其他设置页同一套、功能要够用，
/// 而且**文案必须对得上功能**）。
///
/// 钉住：四段结构（怎么用 / 能力对照 / 内置三组 / 专家团 + 自定义）、内置角色
/// 按域分组、能力数字与真实授予一致、编辑器预填与校验、删除改存储。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations l10n;
  late AssistantProvider assistants;

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.dragUntilVisible(
      finder,
      find.byType(Scrollable).first,
      const Offset(0, -140),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Map<String, Object> storage = const <String, Object>{},
  }) async {
    assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(localInitial: storage),
    );
    await assistants.ensureDefaults(null);
    await tester.pumpWidget(
      ChangeNotifierProvider<AssistantProvider>.value(
        value: assistants,
        child: MaterialApp(
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const SubagentsSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    final label = MaterialLocalizations.of(
      tester.element(find.byType(Scaffold).first),
    ).saveButtonLabel;
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    l10n = await AppLocalizations.delegate.load(const Locale('zh'));
  });

  tearDown(() {
    assistants.dispose();
  });

  testWidgets('列表页：怎么用 / 能力对照 / 内置按域分组 / 专家团 都在', (tester) async {
    await pumpPage(tester);

    expect(find.text(l10n.subagentsUsageTitle), findsOneWidget);
    expect(find.textContaining('/subagent <'), findsOneWidget);
    expect(find.textContaining('/team <'), findsOneWidget);
    expect(find.text(l10n.subagentsUsageRules), findsOneWidget);

    // 能力对照：页面顶部新增「AI 能力开关」段后它在首屏之外，先滚过去。
    await scrollTo(tester, find.textContaining(l10n.subagentsCapabilityTitle));
    expect(find.textContaining(l10n.subagentsCapabilityTitle), findsOneWidget);
    final allowed = assistants.currentAssistant!.localToolIds.toSet();
    final readCount = SubAgentRegistry.toolNamesFor(<SubAgentCategory>{
      SubAgentCategory.read,
    }, allowed: allowed).length;
    expect(find.text(l10n.subagentsToolsGranted(readCount)), findsWidgets);

    // 内置按域分组：逆向域三个角色。
    await scrollTo(tester, find.text('analyst'));
    for (final definition in SubAgentRegistry.builtIns.where(
      (item) => item.domain == SubAgentDomain.apk,
    )) {
      expect(
        find.text(definition.name),
        findsOneWidget,
        reason: definition.name,
      );
    }

    // 专家团：两条预置链都在，并给出成员顺序。
    await scrollTo(tester, find.text(l10n.subagentsSectionTeams));
    for (final team in SubAgentTeamRegistry.builtIns) {
      // 页面渲染的是本地化团名（subagent_settings_page.dart 的
      // _teamDisplayName），不是注册表里的英文原名——按页面实际显示的断言。
      final displayName = switch (team.id) {
        'dev-team' => l10n.subagentTeamDevName,
        'apk-team' => l10n.subagentTeamApkName,
        _ => team.name,
      };
      expect(find.text(displayName), findsOneWidget);
    }
    expect(find.textContaining('调研'), findsWidgets);
  });

  testWidgets('AI 能力开关：五个开关都在，切换后写回助手', (tester) async {
    await pumpPage(tester);

    expect(find.byType(SwitchListTile), findsNWidgets(5));
    expect(find.text(l10n.subagentsSwitchSubagentTitle), findsOneWidget);
    expect(find.text(l10n.subagentsSwitchTeamsTitle), findsOneWidget);
    expect(find.text(l10n.subagentsSwitchTodoTitle), findsOneWidget);
    expect(find.text(l10n.subagentsSwitchSkillsTitle), findsOneWidget);
    expect(find.text(l10n.subagentsSwitchVerifyTitle), findsOneWidget);

    final before = assistants.currentAssistant!;
    expect(AgentCapabilityPolicy.enabled(before, AgentCapability.todo), isTrue);

    await tester.tap(
      find.widgetWithText(SwitchListTile, l10n.subagentsSwitchTodoTitle),
    );
    await tester.pumpAndSettle();
    expect(assistants.currentAssistant!.agentCapabilities['todo'], isFalse);
    expect(
      AgentCapabilityPolicy.enabled(
        assistants.currentAssistant,
        AgentCapability.todo,
      ),
      isFalse,
    );

    await tester.tap(
      find.widgetWithText(SwitchListTile, l10n.subagentsSwitchSkillsTitle),
    );
    await tester.pumpAndSettle();
    expect(assistants.currentAssistant!.agentCapabilities['skills'], isFalse);
  });

  testWidgets('内置角色详情：列出当前助手实际会授予的工具', (tester) async {
    await pumpPage(tester);
    await scrollTo(tester, find.text('researcher'));
    await tester.tap(find.text('researcher'));
    await tester.pumpAndSettle();
    expect(find.textContaining(l10n.subagentsGrantedNow), findsOneWidget);
    expect(find.textContaining(l10n.subagentsBuiltInNote), findsOneWidget);
  });

  testWidgets('编辑器：角色预设填提示词与类别，保存后落库', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip(l10n.subagentsAdd));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, l10n.subagentsName),
      '代码考古',
    );
    await tester.pump();
    await scrollTo(tester, find.text('实现'));
    await tester.tap(find.text('实现'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('implementation subagent'),
      findsOneWidget,
      reason: '预设要把提示词填进输入框',
    );

    await tapSave(tester);
    final saved = (await SubAgentRegistry().all())
        .where((definition) => !definition.builtIn)
        .toList(growable: false);
    expect(saved, hasLength(1));
    expect(saved.single.name, '代码考古');
    expect(saved.single.slug, '代码考古');
    expect(
      saved.single.categories,
      containsAll(<SubAgentCategory>[
        SubAgentCategory.read,
        SubAgentCategory.write,
      ]),
    );
    await scrollTo(tester, find.text('代码考古'));
    expect(find.text('代码考古'), findsOneWidget);
  });

  testWidgets('编辑器：启用的技能能填能存（此前这个字段只有模型、没有入口）', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip(l10n.subagentsAdd));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, l10n.subagentsName),
      '带技能的角色',
    );
    await tester.pump();
    await scrollTo(tester, find.widgetWithText(TextField, '启用的技能（可留空）'));
    await tester.enterText(
      find.widgetWithText(TextField, '启用的技能（可留空）'),
      'so-lab，com.demo.pack',
    );
    await tester.pump();

    await tapSave(tester);
    final saved = (await SubAgentRegistry().all())
        .where((definition) => !definition.builtIn)
        .toList(growable: false);
    expect(saved, hasLength(1));
    expect(
      saved.single.enabledSkills,
      containsAll(<String>['so-lab', 'com.demo.pack']),
      reason: '中英文逗号都要能当分隔符',
    );
    expect(
      SubAgentRegistry.toolNamesFor(
        saved.single.categories,
        skills: saved.single.enabledSkills,
      ),
      containsAll(<String>[LocalToolNames.apkSkill, LocalToolNames.installedSkills]),
      reason: '启用的技能要真的带来技能读取工具',
    );
  });

  testWidgets('校验：空名称、重复标识、越界预算都拦在编辑器里', (tester) async {
    // 注意：createBusinessTestPreferences 会重设 mock 存储，所以种子数据必须
    // 通过它的 localInitial 注入，不能先写 prefs 再建 Provider。
    await pumpPage(
      tester,
      storage: <String, Object>{
        SubAgentRegistry.prefsKey: jsonEncode(<Map<String, dynamic>>[
          const SubAgentDefinition(
            id: 'sub-existing',
            name: '调研员',
            description: '占位',
            categories: <SubAgentCategory>{SubAgentCategory.read},
          ).toJson(),
        ]),
      },
    );

    await tester.tap(find.byTooltip(l10n.subagentsAdd));
    await tester.pumpAndSettle();

    await tapSave(tester);
    expect(find.text(l10n.subagentsValidationName), findsOneWidget);
    expect(
      find.byType(SubagentEditorPage),
      findsOneWidget,
      reason: '校验不过不该退出编辑器',
    );

    await tester.enterText(
      find.widgetWithText(TextField, l10n.subagentsName),
      '调研员',
    );
    await tester.pump();
    await tapSave(tester);
    expect(find.text(l10n.subagentsSlugTaken), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, l10n.subagentsName),
      '新子代理',
    );
    await tester.pump();
    // 用户定案 2026-12-04：步数/超时字段已从编辑器拆除——名字合法即应保存
    // 成功并退出编辑器，不再有预算校验。
    await tapSave(tester);
    expect(find.byType(SubagentEditorPage), findsNothing);
    // 保存后列表要经一次异步重读才出现新行，先滚过去（与角色预设测试同款）。
    await scrollTo(tester, find.text('新子代理'));
    expect(find.text('新子代理'), findsOneWidget);
  });

  testWidgets('删除：确认后从列表与存储里一起消失（内置不可删）', (tester) async {
    await pumpPage(
      tester,
      storage: <String, Object>{
        SubAgentRegistry.prefsKey: jsonEncode(<Map<String, dynamic>>[
          const SubAgentDefinition(
            id: 'sub-x',
            name: '临时子代理',
            description: '待删',
            categories: <SubAgentCategory>{SubAgentCategory.read},
          ).toJson(),
        ]),
      },
    );
    await scrollTo(tester, find.text('临时子代理'));
    expect(find.text('临时子代理'), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.subagentsDelete));
    await tester.pumpAndSettle();
    expect(find.text(l10n.subagentsDeleteConfirmTitle), findsOneWidget);
    await tester.tap(find.text(l10n.subagentsDelete));
    await tester.pumpAndSettle();

    expect(find.text('临时子代理'), findsNothing);
    final remaining = await SubAgentRegistry().all();
    expect(remaining.where((definition) => !definition.builtIn), isEmpty);
    // 内置角色仍在（不受删除影响）。
    expect(
      remaining.where((definition) => definition.builtIn).length,
      greaterThan(3),
    );
  });
}
