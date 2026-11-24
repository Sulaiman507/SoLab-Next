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
import 'package:solab/features/home/services/task_router.dart';
import 'package:solab/features/home/services/tool_router.dart';
import 'package:solab/features/runtime/artifact_store.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/models/task_event.dart';
import 'package:solab/features/runtime/runtime_bridge.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';
import 'package:solab/features/solab_apk/services/apk_task_router.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 2026-11-24 审计前三项修复的回归用例（C1/C2/C3/M1/M2/M3/C5/C6/M6/M7/M16）。
///
/// - Fix 1：阿拉伯语目标必须走到 APK 轨道 + 修改模式；纯问答不再把模型推向 shell。
/// - Fix 2：变更授权只有一把尺子——只读边界拦住 file / apk_note_write / 安装
///   与签名命令；计划模式的文档豁免只在边界未设只读时生效。
/// - Fix 3：分析门按「分析事实」放行（读类工具也算）；交付清单认台账；
///   Verified 只认工程 + 行为双通过；卡住的推进如实回给模型。
void main() {
  group('Fix 1：阿拉伯语目标路由', () {
    test('احذف الإعلانات → Ad handling + modify', () {
      final result = ApkTaskRouter.route('احذف الإعلانات من التطبيق');
      final tracks = List<Map<String, dynamic>>.from(result['tracks'] as List);
      expect(
        tracks.map((track) => track['name']),
        contains('Ad handling'),
      );
      expect(result['executionMode'], 'modify');
    });

    test('أزل تحقق pairip → Signature & verification', () {
      final result = ApkTaskRouter.route('أزل تحقق pairip');
      final tracks = List<Map<String, dynamic>>.from(result['tracks'] as List);
      expect(
        tracks.map((track) => track['name']),
        contains('Signature & verification'),
      );
    });

    test('TaskRouter：阿拉伯语去广告目标走到 solab_apk', () {
      final r = TaskRouter.route('احذف الإعلانات من التطبيق');
      expect(r['intent'], 'solab_apk');
      expect(
        (r['recommendedTools'] as List),
        contains('patch_apk_dex_methods'),
      );
    });

    test('TaskRouter：阿拉伯语纯问答不再建议 shell', () {
      final r = TaskRouter.route('ما هو الذكاء الاصطناعي؟');
      expect(r['intent'], 'chat');
      final nextActions = (r['nextActions'] as List).join('\n');
      // 旧文案是命令式「Proceed with … shell」；新文案只在禁止句里提到 shell。
      expect(nextActions, isNot(contains('Proceed with')));
      expect(nextActions, isNot(contains('use shell')));
      expect(nextActions, contains('Ask the user'));
      expect(nextActions, contains('do not proceed with shell commands'));
    });

    test('ToolRouter：阿拉伯语继续算作任务延续', () {
      expect(ToolRouter.isApkTaskContinuation('أكمل'), isTrue);
      expect(ToolRouter.isApkTaskContinuation('كملها'), isTrue);
      expect(ToolRouter.isApkTaskContinuation('تابع'), isTrue);
    });
  });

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

  group('Fix 4：其余审计项（C4/C7/M1-MCP/M4-已删/M5/M8/M15/M16 + 次要项）', () {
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

    test('M5：轨道名归一化 + 未知轨道如实回 report', () {
      final normalized = ApkTaskRouter.route(
        'احذف الإعلانات',
        track: '  Ad   Handling ',
      );
      final tracks = List<Map<String, dynamic>>.from(normalized['tracks'] as List);
      expect(tracks, hasLength(1));
      expect(tracks.single['name'], 'Ad handling');
      expect(normalized['trackSelection'], 'model');

      final unknown = ApkTaskRouter.route('احذف الإعلانات', track: 'No Such Track');
      expect(unknown['trackUnknown'], 'No Such Track');
      expect(unknown['trackSelection'], 'suggested');

      // TaskRouter 不再丢 trackUnknown（与 trackMenu 旧 bug 同一模式）。
      final viaTaskRouter = TaskRouter.route(
        'احذف الإعلانات',
        track: 'No Such Track',
      );
      expect(viaTaskRouter['trackUnknown'], 'No Such Track');
    });

    test('M15：边界文案出现在 SO 路由上，不只 APK 路由', () {
      final readOnly = TaskRouter.route(
        '分析 so 的加密函数交叉引用',
        boundaryOverride: ApkExecutionMode.analyzeOnly,
      );
      expect(readOnly['intent'], 'so_analysis');
      expect(
        readOnly['allowedBoundary'] as String,
        contains('READ-ONLY'),
      );
      final modify = TaskRouter.route(
        '分析 so 的加密函数交叉引用',
        boundaryOverride: ApkExecutionMode.modify,
      );
      expect(
        modify['allowedBoundary'] as String,
        contains('modifications the user explicitly requested'),
      );
      final noOverride = TaskRouter.route('分析 so 的加密函数交叉引用');
      expect(noOverride.containsKey('allowedBoundary'), isFalse);
    });

    test('M8：子代理默认超时 10 分钟，且 schema 暴露 timeoutMs/maxSteps', () {
      expect(SubAgentDefinition.defaultTimeoutMs, 600000);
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
      expect(props.containsKey('timeoutMs'), isTrue);
      expect(props.containsKey('maxSteps'), isTrue);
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

    test('次要项：菜单被滤空时给原因并撤掉选菜单的提示', () async {
      final raw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.routeTask,
        <String, dynamic>{'goal': 'احذف الإعلانات من التطبيق'},
        Assistant(
          id: 'empty-menu-test',
          name: 'Empty Menu Test',
          localToolIds: const <String>[LocalToolNames.routeTask],
        ),
        conversationId: 'empty-menu-test',
      );
      expect(raw, isNotNull);
      final payload = jsonDecode(raw!) as Map<String, dynamic>;
      expect(payload['trackMenu'], isEmpty);
      expect(payload['trackMenuEmptyReason'], contains('boundary/mode'));
      expect(payload.containsKey('trackChoiceNote'), isFalse);
    });

    test('次要项：专项审查名与轨道定义不漂移', () {
      final route = TaskRouter.route(
        '分析 APK 的加解密、VPN 和虚拟机检测、截屏录屏、公告弹窗更新、登录和脱壳',
      );
      final audits = route['featureAudits'] as List<dynamic>;
      final menu = route['trackMenu'] as List<dynamic>;
      final menuNames = <String>{
        for (final entry in menu) (entry as Map)['name'].toString(),
      };
      expect(audits, isNotEmpty);
      for (final audit in audits) {
        expect(
          menuNames,
          contains(audit['name']),
          reason: '专项审查 ${audit['name']} 必须在轨道菜单里有同名轨道',
        );
      }
    });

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
