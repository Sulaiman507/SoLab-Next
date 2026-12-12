import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/workspace/project_scope.dart';
import 'package:solab/features/chat/runtime_tools.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 报告 2-9 / 2-10 守护（台账与路径根这一类缺陷）。
///
/// - `patch_plan` 已落库但状态推进被拒时，**必须**把 patchId 交回调用方，否则
///   `dry_run_patch` 无法引用，登记链路名存实亡；
/// - `artifact_read` 的根必须包含**绑定的工作目录**，不能只认任务运行时工作区
///   （两处「工作区」同名不同物，过去按文档读产物一律 NOT_FOUND）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory workDir;
  late TaskRuntime runtime;
  late TaskSession session;
  late bool savedBackgroundPrune;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    savedBackgroundPrune = TaskSession.backgroundPruneEnabled;
    TaskSession.backgroundPruneEnabled = false;
    temp = await Directory.systemTemp.createTemp('runtime_ledger_');
    workDir = await Directory.systemTemp.createTemp('bound_work_');
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
    );
    session = TaskSession(runtime);
    await ApkWorkspaceBindingService.setWorkDir(workDir.path);
  });

  tearDown(() async {
    TaskSession.backgroundPruneEnabled = savedBackgroundPrune;
    await ApkWorkspaceBindingService.clearWorkDir();
    for (final dir in <Directory>[temp, workDir]) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
  });

  Future<Task> createTask() async {
    final apk = File(p.join(temp.path, 'demo.apk'));
    await apk.writeAsBytes(const <int>[1, 2, 3]);
    final created = await session.ensureTask(
      scopeKey: 's',
      goal: '验证台账与路径根',
      apkPath: apk.path,
    );
    expect(created, isNotNull);
    return created!;
  }

  test('patch_plan：状态推进被拒也要回传 patchId（可直接用于 dry_run_patch）', () async {
    await createTask();
    final text = await RuntimeTools.handle(
      'patch_plan',
      const <String, dynamic>{
        'targetArtifact': 'demo.apk',
        'operation': 'patch_dex_string',
        'reason': '把会员判定改成恒真',
      },
      session: session,
      scopeKey: 's',
    );
    final json = jsonDecode(text) as Map<String, dynamic>;

    // 无论 ok 与否，patchId 都必须拿到——这是本用例的核心契约。
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    final patchId = data['patchId']?.toString() ?? '';
    expect(
      patchId,
      isNotEmpty,
      reason: '推进被拒也必须回传 patchId，实际返回：$json',
    );
    expect(patchId, startsWith('patch_'));
    // 被拒的路径要带可自纠信息。
    if (json['ok'] != true) {
      expect(json['errors'], isNotNull);
      expect(data['registered'], isTrue);
      expect(data['advanceRejected'], isTrue);
    }
  });

  test('artifact_read：相对路径能读到**绑定的工作目录**里的产物', () async {
    await createTask();
    final artifact = File(p.join(workDir.path, '日记_v1.apk'));
    await artifact.writeAsString('PATCHED');

    final text = await RuntimeTools.handle(
      'artifact_read',
      const <String, dynamic>{'path': '日记_v1.apk'},
      session: session,
      scopeKey: 's',
    );
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['ok'], isTrue, reason: json.toString());
    final data = json['data'] as Map<String, dynamic>;
    expect(data['rootKind'], 'workDir');
    expect(data['resolvedPath'], artifact.path);
    expect(data['text'], 'PATCHED');
    // 2-23：分页单位必须显式声明（artifact_read 是**字节**），limit 生效值也回显。
    final page = data['page'] as Map<String, dynamic>;
    expect(page['unit'], 'bytes');
    expect(page['offset'], 0);
    expect(data['limit'], isNotNull);
    expect(page['total'], 7);
    expect(page['hasMore'], isFalse);
  });

  test('artifact_read：找不到时列出搜索过的根（两个工作区都告诉调用方）', () async {
    await createTask();
    final text = await RuntimeTools.handle(
      'artifact_read',
      const <String, dynamic>{'path': '不存在的产物.apk'},
      session: session,
      scopeKey: 's',
    );
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['ok'], isFalse);
    final data = json['data'] as Map<String, dynamic>;
    final roots = (data['searchedRoots'] as List).cast<String>();
    expect(roots, contains(workDir.path));
    expect(roots.length, greaterThanOrEqualTo(2), reason: '绑定工作目录 + 任务工作区');
  });

  test('artifact_read：任务运行时工作区里的产物仍然读得到（兼容 input/…）', () async {
    final task = await createTask();
    final input = File(p.join(task.workspacePath, 'input', 'demo.apk'));
    await input.parent.create(recursive: true);
    await input.writeAsString('ORIGINAL');

    final text = await RuntimeTools.handle(
      'artifact_read',
      const <String, dynamic>{'path': 'input/demo.apk'},
      session: session,
      scopeKey: 's',
    );
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['ok'], isTrue, reason: json.toString());
    expect((json['data'] as Map<String, dynamic>)['rootKind'], 'taskWorkspace');
  });

  group('A4 artifact_read isolation (audit)', () {
    String errorCode(Map<String, dynamic> json) {
      final errors = json['errors'] as List? ?? const [];
      if (errors.isEmpty) return '';
      return (errors.first as Map)['code']?.toString() ?? '';
    }

    Future<Map<String, dynamic>> readIsolated(
      Map<String, dynamic> args,
    ) async {
      final text = await ProjectScope.run(
        'ws-a',
        workDir.path,
        () => RuntimeTools.handle(
          'artifact_read',
          args,
          session: session,
          scopeKey: 's',
        ),
        force: true,
        isolated: true,
      );
      return jsonDecode(text) as Map<String, dynamic>;
    }

    test('isolated: symlink inside the root pointing outside is refused', () async {
      await createTask();
      final secret = File(p.join(temp.path, 'secret.txt'));
      await secret.writeAsString('SECRET');
      final link = Link(p.join(workDir.path, 'link.txt'));
      await link.create(secret.path);

      final json = await readIsolated(
        <String, dynamic>{'path': link.path},
      );
      expect(json['ok'], isFalse, reason: json.toString());
      expect(errorCode(json), 'PATH_ESCAPE');
      expect(jsonEncode(json), isNot(contains('SECRET')));
    });

    test('isolated: task workspace files are not readable', () async {
      final task = await createTask();
      final inTaskWs = File(p.join(task.workspacePath, 'task-only.txt'));
      await inTaskWs.writeAsString('TASKSECRET');

      final json = await readIsolated(
        const <String, dynamic>{'path': 'task-only.txt'},
      );
      expect(json['ok'], isFalse, reason: json.toString());
      expect(errorCode(json), 'NOT_FOUND');
      expect(jsonEncode(json), isNot(contains('TASKSECRET')));
    });

    test('non-isolated: symlink reads through (behavior unchanged)', () async {
      await createTask();
      final secret = File(p.join(temp.path, 'secret2.txt'));
      await secret.writeAsString('SECRET');
      final link = Link(p.join(workDir.path, 'link2.txt'));
      await link.create(secret.path);

      final text = await RuntimeTools.handle(
        'artifact_read',
        <String, dynamic>{'path': link.path},
        session: session,
        scopeKey: 's',
      );
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['ok'], isTrue, reason: json.toString());
      expect((json['data'] as Map<String, dynamic>)['text'], 'SECRET');
    });
  });
}
