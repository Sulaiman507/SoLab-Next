import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/chat/widgets/tool_step_ui.dart';
import 'package:solab/l10n/app_localizations.dart';

/// 工具步骤族化反馈（2026-10-04）：族归类 / 人话标题 / 一行结果摘要 / 状态 /
/// 连续同族聚合计划。渲染与高度估算共用这里的规则，所以这些是行为契约。
void main() {
  group('族归类（对齐 dsh ToolRowVariant / ZCode renderer family）', () {
    test('workspace 工具各归各族', () {
      expect(toolStepFamilyOf('shell', const {}), ToolStepFamily.shell);
      expect(toolStepFamilyOf('read_file', const {}), ToolStepFamily.read);
      expect(toolStepFamilyOf('write_file', const {}), ToolStepFamily.write);
      expect(toolStepFamilyOf('edit_file', const {}), ToolStepFamily.edit);
      expect(toolStepFamilyOf('grep', const {}), ToolStepFamily.search);
      expect(toolStepFamilyOf('glob', const {}), ToolStepFamily.search);
      expect(toolStepFamilyOf('list_dir', const {}), ToolStepFamily.search);
    });

    test('统一 file 工具按 action 分族', () {
      expect(
        toolStepFamilyOf('file', const {'action': 'read'}),
        ToolStepFamily.read,
      );
      expect(
        toolStepFamilyOf('file', const {'action': 'list'}),
        ToolStepFamily.read,
      );
      expect(
        toolStepFamilyOf('file', const {'action': 'write'}),
        ToolStepFamily.write,
      );
      expect(
        toolStepFamilyOf('file', const {'action': 'replace'}),
        ToolStepFamily.search,
      );
      expect(
        toolStepFamilyOf('file', const {'action': 'grep'}),
        ToolStepFamily.search,
      );
      expect(
        toolStepFamilyOf('file', const {'action': 'mkdir'}),
        ToolStepFamily.write,
      );
    });

    test('agent 工具归到语义族', () {
      expect(toolStepFamilyOf('todo_write', const {}), ToolStepFamily.todo);
      expect(toolStepFamilyOf('todo_read', const {}), ToolStepFamily.todo);
      expect(toolStepFamilyOf('task_status', const {}), ToolStepFamily.task);
      expect(toolStepFamilyOf('run_task_command', const {}), ToolStepFamily.task);
      expect(toolStepFamilyOf('create_goal', const {}), ToolStepFamily.goal);
      expect(toolStepFamilyOf('memory_read', const {}), ToolStepFamily.memory);
      expect(
        toolStepFamilyOf('collect_delivery', const {}),
        ToolStepFamily.delivery,
      );
      expect(
        toolStepFamilyOf('dex_xref', const {}),
        ToolStepFamily.apk,
      );
      expect(toolStepFamilyOf('subagent', const {}), ToolStepFamily.subagent);
    });

    test('未知工具回落 other（不猜、不聚合）', () {
      expect(toolStepFamilyOf('some_mcp_tool', const {}), ToolStepFamily.other);
      expect(toolStepFamilyOf('search', const {}), ToolStepFamily.other);
      expect(
        toolStepFamilyGroupsConsecutive(ToolStepFamily.other),
        isFalse,
      );
    });

    test('只聚合高重复的族（ZCode 出厂配置：Explore/Terminal 开，Changes 关）', () {
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.read), isTrue);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.search), isTrue);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.shell), isTrue);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.edit), isFalse);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.write), isFalse);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.memory), isFalse);
      expect(toolStepFamilyGroupsConsecutive(ToolStepFamily.todo), isFalse);
    });

    test('workspace 工具不聚合（它们有自己的富卡片，聚起来等于把它藏了）', () {
      expect(toolStepGroupableFamily('read_file', const {'path': 'a'}), isNull);
      expect(toolStepGroupableFamily('grep', const {'pattern': 'a'}), isNull);
      expect(toolStepGroupableFamily('shell', const {'command': 'ls'}), isNull);
      expect(toolStepGroupableFamily('write_file', const {}), isNull);
      expect(toolStepGroupableFamily('list_dir', const {}), isNull);
      // 统一 file 工具（非 workspace）的读/搜仍可聚合。
      expect(
        toolStepGroupableFamily('file', const {'action': 'read'}),
        ToolStepFamily.read,
      );
      expect(
        toolStepGroupableFamily('file', const {'action': 'grep'}),
        ToolStepFamily.search,
      );
      // 语义各不相同的族一律不聚合。
      expect(toolStepGroupableFamily('memory_read', const {}), isNull);
      expect(toolStepGroupableFamily('todo_write', const {}), isNull);
    });
  });

  group('不倒原始 JSON', () {
    test('JSON 判定', () {
      expect(toolStepLooksLikeJson('{"ok":true}'), isTrue);
      expect(toolStepLooksLikeJson('  [1,2]'), isTrue);
      expect(toolStepLooksLikeJson('文件已过期'), isFalse);
      expect(toolStepLooksLikeJson(''), isFalse);
    });
  });

  group('连续同族聚合计划', () {
    test('≥2 个同族才成组，单个不聚合', () {
      final single = planToolStepGroups(const [ToolStepFamily.read]);
      expect(single.groups, isEmpty);
      expect(single.hidden, isEmpty);

      final run = planToolStepGroups(const [
        ToolStepFamily.read,
        ToolStepFamily.read,
        ToolStepFamily.read,
      ]);
      expect(run.groups.keys, <int>[0]);
      expect(run.groups[0], <int>[0, 1, 2]);
      expect(run.hidden, <int>{1, 2});
    });

    test('不同族 / 思考步骤（null）都切断连续段', () {
      final mixed = planToolStepGroups(const [
        ToolStepFamily.read,
        ToolStepFamily.search,
        ToolStepFamily.read,
      ]);
      expect(mixed.groups, isEmpty);

      final broken = planToolStepGroups(const [
        ToolStepFamily.shell,
        null,
        ToolStepFamily.shell,
      ]);
      expect(broken.groups, isEmpty);
    });

    test('不参与聚合的族不吞掉相邻的同族段', () {
      final plan = planToolStepGroups(const [
        ToolStepFamily.memory,
        ToolStepFamily.memory,
        ToolStepFamily.read,
        ToolStepFamily.read,
      ]);
      expect(plan.groups.keys, <int>[2]);
      expect(plan.hidden, <int>{3});
    });
  });

  group('状态与失败首行', () {
    test('loading 即运行中；结果 JSON 的 ok/error 是权威判据', () {
      expect(
        toolStepStatusOf(loading: true, result: null),
        ToolStepStatus.running,
      );
      expect(
        toolStepStatusOf(loading: false, result: '{"ok":true}'),
        ToolStepStatus.ok,
      );
      expect(
        toolStepStatusOf(loading: false, result: '{"ok":false,"error":"boom"}'),
        ToolStepStatus.failed,
      );
      expect(
        toolStepStatusOf(
          loading: false,
          result: '{"ok":false,"error":"interrupted"}',
        ),
        ToolStepStatus.stopped,
      );
      // 非 JSON 结果（子代理结论 / 纯文本工具）按成功处理。
      expect(
        toolStepStatusOf(loading: false, result: '子代理结论'),
        ToolStepStatus.ok,
      );
    });

    test('失败首行取 message / error', () {
      expect(
        toolStepErrorLine('{"ok":false,"error":"stale","message":"文件已过期"}'),
        '文件已过期',
      );
      expect(
        toolStepErrorLine('{"ok":false,"error":"stale_read"}'),
        'stale_read',
      );
      expect(toolStepErrorLine('{"ok":true}'), isNull);
    });
  });

  group('写入 / 编辑的 +/- 统计', () {
    test('从参数推导（edit 的 old/new）', () {
      final stat = toolStepDiffStat(const {
        'old_string': 'a\nb',
        'new_string': 'a\nb\nc',
      }, null);
      expect(stat?.added, 3);
      expect(stat?.removed, 2);
    });

    test('有落盘 diff 时优先用真实统计', () {
      final stat = toolStepDiffStat(const {
        'old_string': 'a',
        'new_string': 'b',
      }, const {
        'diffs': [
          {'added': 7, 'removed': 3},
        ],
      });
      expect(stat?.added, 7);
      expect(stat?.removed, 3);
    });

    test('diff 行数上限与渲染一致（6 行）', () {
      final args = <String, dynamic>{
        'old_string': List.filled(10, 'old').join('\n'),
        'new_string': List.filled(10, 'new').join('\n'),
      };
      expect(toolStepDiffLines(args).length, 6);
      expect(
        estimateToolStepBlockLines(
          family: ToolStepFamily.edit,
          arguments: args,
          result: null,
        ),
        6,
      );
    });
  });

  group('待办清单块', () {
    test('解析 todos 并给出完成度', () {
      final result = jsonEncode({
        'ok': true,
        'todos': [
          {'text': 'A', 'status': 'done'},
          {'text': 'B', 'status': 'in_progress'},
          {'text': 'C', 'status': 'pending'},
        ],
      });
      final items = ToolStepTodoList.parse(result);
      expect(items.length, 3);
      expect(
        estimateToolStepBlockLines(
          family: ToolStepFamily.todo,
          arguments: const {},
          result: result,
        ),
        3,
      );
    });

    test('非法结构返回空（不抛）', () {
      expect(ToolStepTodoList.parse('not json'), isEmpty);
      expect(ToolStepTodoList.parse('{"ok":true}'), isEmpty);
    });
  });

  group('人话标题 / 摘要 / 类型化块行数（需要 l10n）', () {
    late AppLocalizations l10n;

    Future<void> pumpL10n(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }

    testWidgets('标题就是工具自己的名字（不自造族名）', (tester) async {
      await pumpL10n(tester);
      // 用户 2026-10-04：「调用工具，你就显示调用工具的名称啊，你全部都显示什么
      // 分析、什么分析、不要这个字段行不行」。
      expect(
        toolStepFallbackTitle(l10n, 'analyze_apk_workspace', isResult: false),
        contains('analyze_apk_workspace'),
      );
      expect(
        toolStepFallbackTitle(l10n, 'task_status', isResult: true),
        contains('task_status'),
      );
      expect(
        toolStepFallbackTitle(l10n, 'task_status', isResult: false),
        isNot(contains('分析')),
      );
      expect(
        toolStepSubject(ToolStepFamily.read, const {
          'path': r'D:\proj\lib\a.dart',
        }),
        'a.dart',
      );
      expect(
        toolStepSubject(ToolStepFamily.shell, const {'command': 'ls -la'}),
        'ls -la',
      );
      expect(
        toolStepSubject(ToolStepFamily.search, const {'pattern': 'TODO'}),
        'TODO',
      );
    });

    testWidgets('一行摘要按族派生', (tester) async {
      await pumpL10n(tester);
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.edit,
          args: const {'old_string': 'a', 'new_string': 'b\nc'},
          result: null,
          l10n: l10n,
        ),
        '+2 −1',
      );
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.read,
          args: const {},
          result: jsonEncode({'ok': true, 'totalLines': 42}),
          l10n: l10n,
        ),
        l10n.toolStepLines(42),
      );
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.search,
          args: const {},
          result: jsonEncode({
            'ok': true,
            'matches': [1, 2, 3],
          }),
          l10n: l10n,
        ),
        l10n.toolStepMatches(3),
      );
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.todo,
          args: const {},
          result: jsonEncode({
            'ok': true,
            'counts': {'done': 2, 'pending': 3},
          }),
          l10n: l10n,
        ),
        l10n.toolStepTodos(2, 5),
      );
      // 未知族退回结果首行（旧行为），但不猜多余内容。
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.other,
          args: const {},
          result: 'LIVE-A\nsecond line',
          l10n: l10n,
        ),
        'LIVE-A',
      );
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.other,
          args: const {},
          result: '',
          l10n: l10n,
        ),
        isNull,
      );
    });

    testWidgets('原始 JSON 绝不进聊天行；机器状态词不当摘要', (tester) async {
      await pumpL10n(tester);
      // 真机实测（用户 2026-10-04 截图）：apk 族把结果 JSON 倒进了聊天行。
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.apk,
          args: const {},
          result: '{"ok":true,"bound":true,"workDirectory":"/data/user/0/x"}',
          l10n: l10n,
        ),
        isNull,
      );
      // task_status 失败时行内只剩一个 "error"，等于没说。
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.task,
          args: const {},
          result: '{"ok":false,"status":"error","tool":"task_status"}',
          l10n: l10n,
        ),
        isNull,
      );
      // 有人话字段时优先用它。
      expect(
        toolStepResultSummary(
          family: ToolStepFamily.task,
          args: const {},
          result: '{"ok":true,"summary":"已确认绑定"}',
          l10n: l10n,
        ),
        '已确认绑定',
      );
      expect(
        toolStepTextBody('{"ok":true,"content":"{}"}'),
        isNull,
        reason: '正文是 JSON 时不渲染（结构化结果只走详情面板）',
      );
      expect(
        toolStepTextBody('{"ok":true,"content":"line1\\nline2"}'),
        'line1\nline2',
      );
    });
  });
}
