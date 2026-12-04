import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/goal_tools.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/chat/runtime_tools.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/subagent_registry.dart';
import 'package:solab/features/runtime/artifact_store.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/models/task_event.dart';
import 'package:solab/features/runtime/runtime_bridge.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 2026-11-24 审计修复的回归用例（C1/C2/C3/M1/M2/M3/C5/C6/M6/M7/M16）。
///
/// 2026-11-24（v111）：路由工具与轨道层已整体删除，本文件里经由路由断言
/// 的部分随功能一并删除；只保留边界层、证据门、交付与运行时等现存行为的断言。
///
/// - Fix 1：随路由层整体删除（阿拉伯语关键词路由、任务延续判定均无存活 API）。
/// - Fix 2：变更授权只有一把尺子——只读边界拦住 file / apk_note_write / 安装
///   与签名命令；计划模式的文档豁免只在边界未设只读时生效。
/// - Fix 3：分析门按「分析事实」放行（读类工具也算）；交付清单认台账；
///   Verified 只认工程 + 行为双通过；卡住的推进如实回给模型。
void main() {
  group('Fix 2：变更授权一把尺子', () {
    test('只读边界拦住 file 与 apk_note_write', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(policy.denyReason('file')?['error'], 'boundary_readonly');
      expect(policy.denyReason('apk_note_write')?['error'], 'boundary_readonly');
      expect(policy.denyReason('dex_search'), isNull);
      final defs = [
        {'function': {'name': 'dex_search'}},
        {'function': {'name': 'file'}},
        {'function': {'name': 'apk_note_write'}},
        {'function': {'name': 'patch_apk_dex_methods'}},
      ];
      final kept = policy.filterDefinitions(defs);
      expect(
        kept.map((d) => (d['function'] as Map)['name']),
        ['dex_search'],
      );
    });

    test('只读边界拦住 run_task_command 的安装与签名命令，放行读探针', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(
        policy.denyReason('run_task_command', {
          'command': 'VERIFY_ARTIFACT',
          'install': true,
        })?['error'],
        'boundary_readonly',
      );
      expect(
        policy.denyReason('run_task_command', {
          'command': 'SIGN_CURRENT_APK',
        })?['error'],
        'boundary_readonly',
      );
      expect(
        policy.denyReason('run_task_command', {
          'command': 'SIGNATURE_BYPASS',
        })?['error'],
        'boundary_readonly',
      );
      expect(
        policy.denyReason('run_task_command', {
          'command': 'ANALYZE_CURRENT_APK',
        }),
        isNull,
      );
      expect(
        policy.denyReason('run_task_command', {
          'command': 'VERIFY_ARTIFACT',
        }),
        isNull,
      );
    });

    test('计划模式 + 边界未设只读：file 豁免仍可用', () {
      const policy = SessionModePolicy(mode: SessionMode.plan);
      expect(policy.denyReason('file'), isNull);
      expect(policy.denyReason('apk_note_write'), isNull);
      // 其余变更工具在 plan 下仍拦。
      expect(
        policy.denyReason('patch_apk_dex_methods')?['error'],
        'plan_mode_readonly',
      );
      final defs = [
        {'function': {'name': 'file'}},
        {'function': {'name': 'patch_apk_dex_methods'}},
      ];
      final kept = policy.filterDefinitions(defs);
      expect(
        kept.map((d) => (d['function'] as Map)['name']),
        ['file'],
      );
    });

    test('计划模式 + 边界只读：豁免不生效，file 也拦', () {
      const policy = SessionModePolicy(
        mode: SessionMode.plan,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(policy.denyReason('file')?['error'], 'boundary_readonly');
    });
  });

  group('Fix 3：证据门与交付', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    late Directory temp;
    late TaskRuntime runtime;
    late TaskSession session;
    var seq = 0;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final savedBackgroundPrune = TaskSession.backgroundPruneEnabled;
      TaskSession.backgroundPruneEnabled = false;
      addTearDown(() {
        TaskSession.backgroundPruneEnabled = savedBackgroundPrune;
      });
      temp = await Directory.systemTemp.createTemp('audit_2026_11_24_');
      runtime = TaskRuntime(
        store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
        idFactory: () => 'id${seq++}',
      );
      session = TaskSession(runtime);
    });

    tearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });

    Future<Task> makeTask() async {
      final apk = File(p.join(temp.path, 'app.apk'));
      await apk.writeAsBytes(const [1, 2, 3, 4]);
      final task = await session.ensureTask(
        scopeKey: 's',
        goal: 'أزل تحقق pairip',
        apkPath: apk.path,
      );
      expect(task, isNotNull);
      return task!;
    }

    test('分析门接受 dex_search，不再卡在 Prepared', () async {
      final task = await makeTask();
      await runtime.store.appendEvent(
        TaskEvent(
          id: 'evt_dex_search',
          taskId: task.id,
          type: TaskEventType.toolCalled,
          phase: task.phase.id,
          payload: const {'tool': 'dex_search'},
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      final advanced = await runtime.advance(
        task.id,
        TaskStatus.analyzed,
        reason: 'dex_search read the verification chain',
      );
      expect(advanced.status, TaskStatus.analyzed);
    });

    test('分析门拒绝时说清缺什么（而非一句含糊的拒绝）', () async {
      final task = await makeTask();
      try {
        await runtime.advance(
          task.id,
          TaskStatus.analyzed,
          reason: 'nothing ran yet',
        );
        fail('没有分析事件时必须拒绝推进');
      } on AdvanceRejection catch (e) {
        expect(e.reason, contains('No basic analysis has run yet'));
        expect(e.reason, contains('dex_search'));
        expect(e.reason, contains(task.id));
      }
    });

    test('collect_delivery 列出台账产物：output/ 为空也能交付', () async {
      final task = await makeTask();
      // 产物落在 output/ 之外、只登记在台账（签名工具的常见落点）。
      final signed = File(p.join(temp.path, 'demo_signed.apk'));
      await signed.writeAsBytes(const [9, 9, 9, 9]);
      await runtime.artifacts.register(
        taskId: task.id,
        kind: ArtifactKind.signedApk,
        path: signed.path,
      );
      final text = await RuntimeTools.handle(
        'collect_delivery',
        const <String, dynamic>{},
        session: session,
        scopeKey: 's',
      );
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['ok'], isTrue, reason: json.toString());
      final data = json['data'] as Map<String, dynamic>;
      final artifacts = data['artifacts'] as List;
      expect(artifacts, hasLength(1));
      expect(artifacts.single['kind'], ArtifactKind.signedApk);
      expect(data['ledgerArtifactsCount'], 1);
    });

    test('卡住的推进如实回给模型（statusAdvance）', () async {
      final bridge = RuntimeBridge(runtimeOverride: runtime);
      final apkPath = p.join(temp.path, 'app.apk');
      await File(apkPath).writeAsBytes(const [1, 2, 3, 4]);
      await bridge.session.ensureTask(
        scopeKey: 'scope-m6',
        goal: 'أزل تحقق pairip',
        apkPath: apkPath,
      );
      // apk_sign 想跳到 Signed，但分析门（Analyzed）一件分析都没跑过。
      final output = await bridge.wrapOrRun(
        tool: 'apk_sign',
        args: const {'path': 'demo.apk'},
        scopeKey: 'scope-m6',
        apkPath: apkPath,
        run: () async => jsonEncode(<String, dynamic>{
          'ok': true,
          'signedPath': 'demo_signed.apk',
        }),
      );
      expect(output, isNotNull);
      final decoded = jsonDecode(output!) as Map<String, dynamic>;
      final statusAdvance = decoded['statusAdvance'] as Map<String, dynamic>?;
      expect(statusAdvance, isNotNull, reason: output);
      expect(statusAdvance!['attempted'], 'Signed');
      expect(statusAdvance['stoppedAt'], 'Prepared');
      expect(statusAdvance['blockedAt'], 'Analyzed');
      expect(
        statusAdvance['reason'] as String,
        contains('No basic analysis has run yet'),
      );
    });
  });

  group('Fix 4：其余审计项（C4/C7/M1-MCP/M4-已删/M8/M16 + 次要项；M5/M15 随路由删除）', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    Map<String, dynamic> definitionsFor(
      Assistant assistant, {
      bool supportsTools = true,
    }) {
      final definitions = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: supportsTools,
      );
      return <String, dynamic>{
        for (final item in definitions)
          ((item['function'] as Map)['name'] as String): item['function'] as Map,
      };
    }

    test('C4：subagent schema 用真 slug，不再出现展示名', () {
      final functions = definitionsFor(
        Assistant(
          id: 'c4-test',
          name: 'C4 Test',
          localToolIds: const <String>[LocalToolNames.subagent],
          subagentTeamsEnabled: true,
        ),
      );
      final subagentFn = functions[LocalToolNames.subagent]!;
      final props =
          (subagentFn['parameters'] as Map)['properties'] as Map<String, dynamic>;
      final agentEnum = (props['agent'] as Map)['enum'] as List;
      expect(agentEnum, containsAll(<String>['analyst', 'patcher', 'verifier']));
      expect(agentEnum, isNot(contains('reverse analyst')));
      expect(agentEnum, isNot(contains('patch executor')));
      expect(agentEnum, isNot(contains('repack reviewer')));
      final members = props['members'] as Map;
      final memberAgent =
          ((members['items'] as Map)['properties'] as Map)['agent'] as Map;
      expect(
        memberAgent['enum'] as List,
        containsAll(<String>['analyst', 'patcher', 'verifier']),
      );
      // 旧展示名仍被接受为别名——学过旧名字的模型不断链。
      expect(SubAgentRegistry.legacySlugAliases['reverse analyst'], 'analyst');
      expect(SubAgentRegistry.legacySlugAliases['patch executor'], 'patcher');
      expect(SubAgentRegistry.legacySlugAliases['repack reviewer'], 'verifier');
    });

    test('C7：开发助手不再要求简体中文回复', () {
      expect(
        BuiltinDevAssistant.systemPromptCore,
        contains('the language the user is using'),
      );
      expect(BuiltinDevAssistant.systemPromptCore, isNot(contains('简体中文')));
    });

    // 2026-11-24（v111）：M5（轨道名归一化 + 未知轨道回报）与 M15
    // （边界文案出现在各路由上）随路由层整体删除——两者都只能经由路由
    // 载荷断言，无现存 API 可改写。边界本身的硬限制仍由 Fix 2 组与
    // session_mode_boundary_test 覆盖。

    test('M8（已拆除）：子代理循环无上限——无默认超时，schema 不暴露 timeoutMs/maxSteps', () {
      // 用户定案 2026-12-04 取代了 M8 的 10 分钟默认超时：循环无上限，
      // schema 不再暴露这两个参数，定义里也没有默认上限字段。
      final functions = definitionsFor(
        Assistant(
          id: 'm8-test',
          name: 'M8 Test',
          localToolIds: const <String>[LocalToolNames.subagent],
          subagentTeamsEnabled: true,
        ),
      );
      final props =
          ((functions[LocalToolNames.subagent]!['parameters'] as Map)['properties']
              as Map<String, dynamic>);
      expect(props.containsKey('timeoutMs'), isFalse);
      expect(props.containsKey('maxSteps'), isFalse);
    });

    test('M1-MCP：mcp-host 走同一套边界策略源', () async {
      expect(WorkspaceToolsService.mcpHostConversationId, 'mcp-host');
      SessionModeRuntime.setBoundary(
        'mcp-host',
        ApkExecutionMode.analyzeOnly,
      );
      try {
        final policy = SessionModeRuntime.policyFor('mcp-host');
        expect(policy.boundary, ApkExecutionMode.analyzeOnly);
        final kept = policy.filterDefinitions(<Map<String, dynamic>>[
          {
            'function': {'name': 'dex_search'},
          },
          {
            'function': {'name': 'patch_apk_dex_methods'},
          },
        ]);
        expect(
          kept.map((item) => (item['function'] as Map)['name']),
          contains('dex_search'),
        );
        expect(
          kept.map((item) => (item['function'] as Map)['name']),
          isNot(contains('patch_apk_dex_methods')),
        );
      } finally {
        SessionModeRuntime.reset('mcp-host');
      }
    });

    test('M16：keep=true 的死条目也会被剪掉（文件已在台账外消失）', () async {
      final temp = await Directory.systemTemp.createTemp('audit_m16_');
      try {
        final missing = p.join(temp.path, 'gone.apk');
        await ApkWorkspaceBindingService.replaceBuilds(<Map<String, dynamic>>[
          {
            'output': missing,
            'keep': true,
            'signed': true,
            'source': 'orig.apk',
          },
        ]);
        final pruned =
            await ApkWorkspaceBindingService.pruneMissingArtifacts();
        expect(pruned['builds'], 1);
        final builds = await ApkWorkspaceBindingService.readBuilds();
        expect(builds, isEmpty);
      } finally {
        try {
          await temp.delete(recursive: true);
        } catch (_) {}
      }
    });

    // 2026-11-24（v111）：「菜单被滤空时给原因」与「专项审查名与轨道定义
    // 不漂移」两项随路由层整体删除（断言对象轨道菜单 / 选择提示 /
    // 专项审查已不存在）。

    test('次要项：启动预载恢复已存边界 + 清除回自动', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        SessionModeStore.apkBoundaryKey,
        jsonEncode(<String, String>{'conv-preload': 'analyzeOnly'}),
      );
      await SessionModeStore().preloadIntoRuntime();
      try {
        expect(
          SessionModeRuntime.boundaryFor('conv-preload'),
          ApkExecutionMode.analyzeOnly,
        );
        await SessionModeStore().setBoundary('conv-preload', null);
        expect(
          await SessionModeStore().boundaryOf('conv-preload'),
          isNull,
        );
      } finally {
        SessionModeRuntime.reset('conv-preload');
        await prefs.remove(SessionModeStore.apkBoundaryKey);
      }
    });

    test('次要项：dryRun 描述说清它仍算一次修改', () {
      final functions = definitionsFor(
        Assistant(
          id: 'dryrun-test',
          name: 'DryRun Test',
          localToolIds: const <String>[LocalToolNames.apkPatchDex],
        ),
      );
      final props =
          ((functions[LocalToolNames.apkPatchDex]!['parameters'] as Map)['properties']
              as Map<String, dynamic>);
      expect(
        (props['dryRun'] as Map)['description'] as String,
        contains('counts as starting a modification'),
      );
    });

    test('次要项：create_goal 让模型在回复里明说模式切换', () async {
      final raw = await GoalTools().handle(
        LocalToolNames.goalCreate,
        <String, dynamic>{'objective': 'أزل تحقق pairip من التطبيق'},
        conversationId: 'goal-surface-1',
      );
      final json = jsonDecode(raw) as Map<String, dynamic>;
      expect(json['created'], isTrue);
      expect(json['note'] as String, contains('Tell the user'));
      expect(json['note'] as String, contains('without per-step approval'));
      SessionModeRuntime.reset('goal-surface-1');
    });
  });
}
