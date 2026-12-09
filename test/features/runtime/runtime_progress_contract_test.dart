import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/features/chat/runtime_tools.dart';
import 'package:solab/features/runtime/models/evidence.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/runtime/tool_bridge.dart';

/// 进度档位与观测数据面的契约回归（2026-09-15 真机反馈）。
///
/// 用户实测三个症状：「修改的时候没有跳到相应档位」「弹窗里没有数据」
/// 「内容不详细」。根因全部落在**写面判定**与**证据登记面**上，这里把
/// 判定钉死，防止再漂移。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late TaskRuntime runtime;
  var seq = 0;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('runtime_progress_');
    final source = File(p.join(temp.path, 'app.apk'));
    await source.writeAsBytes(const [1, 2, 3, 4]);
    runtime = TaskRuntime(
      store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
      idFactory: () => 'id${seq++}',
    );
  });

  tearDown(() async {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  Future<String> makeTask() async {
    final t = await runtime.createTask(
      goal: '进度契约',
      inputApk: p.join(temp.path, 'app.apk'),
    );
    return t.id;
  }

  group('写面判定（决定「修改」档与预览登记）', () {
    test('apk_archive 是只读浏览，不算落地修改', () {
      // 四个动作全是只读：此前被无条件当成写 → 每浏览一次 APK 就多一条
      // 假改动，进度条跳「预览」、预览分区凭空多内容。
      for (final action in const ['list', 'read', 'strings', 'certificates']) {
        expect(
          TaskSession.isLandedWrite('apk_archive', {'action': action}),
          isFalse,
          reason: 'action=$action 是只读浏览，不得登记成修改',
        );
      }
    });

    test('file 的写动作按 dryRun 语义判定，目录辅助动作不算', () {
      // 服务端缺省 dryRun=true 的动作：显式 false 才是真写。
      expect(TaskSession.isLandedWrite('file', {'action': 'write'}), isFalse);
      expect(
        TaskSession.isLandedWrite('file', {'action': 'write', 'dryRun': false}),
        isTrue,
      );
      // replace（grep 写模式）服务端缺省直接执行。
      expect(TaskSession.isLandedWrite('file', {'action': 'replace'}), isTrue);
      expect(
        TaskSession.isLandedWrite(
          'file',
          {'action': 'replace', 'dryRun': true},
        ),
        isFalse,
      );
      // mkdir 落盘但改的是目录结构不是内容，既有约定：不算「改了什么」。
      expect(TaskSession.isLandedWrite('file', {'action': 'mkdir'}), isFalse);
      // 只读动作永远不算。
      expect(TaskSession.isLandedWrite('file', {'action': 'read'}), isFalse);
      expect(TaskSession.isLandedWrite('file', {'action': 'list'}), isFalse);
    });

    test('5 个专用写工具的纯 dryRun 不落地，applyAfterPreview 才算', () {
      for (final tool in const [
        'patch_apk_dex_methods',
        'patch_apk_dex_strings',
        'patch_apk_manifest',
        'signature_bypass',
        'so_patch_into_apk',
      ]) {
        expect(TaskSession.isLandedWrite(tool, const {'dryRun': true}),
            isFalse, reason: tool);
        expect(
          TaskSession.isLandedWrite(
              tool, const {'dryRun': true, 'applyAfterPreview': true}),
          isTrue,
          reason: tool,
        );
      }
    });

    test('so_analyze 只有写动作算落地，build 也计入', () {
      for (final action in const ['edit_hex', 'edit_asm', 'edit_symbol', 'build']) {
        expect(TaskSession.isLandedWrite('so_analyze', {'action': action}),
            isTrue,
            reason: action);
      }
      // 读动作不算。
      expect(TaskSession.isLandedWrite('so_analyze', {'action': 'disasm'}),
          isFalse);
      // 纯预演不算。
      expect(
        TaskSession.isLandedWrite(
            'so_analyze', const {'action': 'edit_asm', 'dryRun': true}),
        isFalse,
      );
    });

    test('run_task_command 只有报出产物路径才算修改', () {
      expect(TaskSession.isLandedWrite('run_task_command', const {}), isFalse);
      expect(
        TaskSession.isLandedWrite('run_task_command', const {}, data: const {
          'outputPath': '/ws/out.apk',
        }),
        isTrue,
      );
      // signedPath / outputApk 同样是产物证据。
      expect(
        TaskSession.isLandedWrite('run_task_command', const {}, data: const {
          'signedPath': '/ws/signed.apk',
        }),
        isTrue,
      );
    });
  });

  group('进度档位（用户抱怨的核心：跳不到相应档位）', () {

  });

  group('乐观档位叠加（执行中的临时抢位）', () {


  });

  group('执行期的乐观档位判定（桥里按工具+参数算）', () {

  });

  group('状态推进工具名归一', () {
    test('analyzer 内部名与发布名都认（主力定位路径不得卡状态机）', () {
      // 运行时看到的是内部名（点号形式）；此前只列发布名 → 恒不命中，
      // 任务状态卡在「已分析」不动。
      expect(TaskSession.advanceTargetFor('analyzer.find_field_usage'),
          TaskStatus.located);
      expect(TaskSession.advanceTargetFor('analyzer_find_field_usage'),
          TaskStatus.located);
      // 普通定位工具照旧。
      expect(TaskSession.advanceTargetFor('dex_xref'), TaskStatus.located);
      expect(TaskSession.advanceTargetFor('smali_read'), TaskStatus.located);
    });
  });

  group('analyzer 证据登记（弹层证据分区的数据源）', () {
    Future<List<Evidence>> invoke(
      String tool,
      Map<String, dynamic> args,
      Map<String, dynamic> payload,
    ) async {
      final taskId = await makeTask();
      final bridge = ToolBridge(runtime);
      final env = await bridge.invoke(
        taskId: taskId,
        tool: tool,
        args: args,
        run: () async => jsonEncode({'ok': true, ...payload}),
      );
      expect(env.ok, isTrue);
      return runtime.evidence.load(taskId);
    }

    test('global_search 命中登记候选证据，claim 带命中内容', () async {
      for (final name in const [
        'analyzer.global_search',
        'analyzer_global_search',
      ]) {
        final list = await invoke(name, const {'query': 'vip'}, {
          'summary': 'dex_search(auto) 命中 2 个方法 / 1 个类',
          'stop_reason': 'hits',
          'primary_candidates': [
            {'locator': 'dex_method:Lcom/a;->isVip()Z', 'score': 0.6},
          ],
          'evidence_graph': {
            'matches': [
              {'locator': 'dex_method:Lcom/a;->isVip()Z'},
            ],
          },
        });
        expect(list, hasLength(1), reason: name);
        expect(list.first.level, EvidenceLevel.candidate);
        expect(list.first.type, 'STRING');
        expect(list.first.claim, contains('isVip'));
        expect(list.first.createdAt, greaterThan(0));
      }
    });

    test('字段消费点登记 Observed（与 field_xref 同档）', () async {
      final list =
          await invoke('analyzer.find_field_usage', const {'fieldLocator': 'dex_field:Lcom/a;->vip:Z'}, {
        'summary': '字段的权威写入方是 Lcom/a;->setVip(Z)V；2 读 1 写',
        'stop_reason': 'writer_confirmed',
        'primary_candidates': [
          {'locator': 'Lcom/a;->setVip(Z)V', 'score': 0.95},
        ],
      });
      expect(list, hasLength(1));
      expect(list.first.level, EvidenceLevel.observed);
      expect(list.first.type, 'FIELD_USAGE');
      // relations 里带上「关于什么」（fieldLocator 参数）——证据行的定位信息。
      expect(list.first.relations.first['target'], contains('vip'));
    });

    test('空手而归不登记：no_hit / no_refs / unbound 都是语义闸门', () async {
      for (final stop in const [
        'no_hit',
        'no_hit_unbound',
        'no_refs',
        'no_refs_unbound',
      ]) {
        final list = await invoke('analyzer.global_search',
            const {'query': 'nothing'}, {
          'summary': '未命中',
          'stop_reason': stop,
          'primary_candidates': const <Object>[],
        });
        expect(list, isEmpty, reason: '$stop 不得登记成证据（否则台账造假）');
      }
    });

    test('business_state 仅在确认写入方/读侧语义时登记', () async {
      final confirmed = await invoke(
        'analyzer.analyze_business_state',
        const {'targetKeyword': 'vip'},
        {
          'summary': 'vip 状态字段：1 写 3 读',
          'stop_reason': 'writer_confirmed',
          'primary_candidates': [
            {'locator': 'Lcom/a;->setVip(Z)V', 'score': 0.95},
          ],
        },
      );
      expect(confirmed, hasLength(1));
      expect(confirmed.first.level, EvidenceLevel.observed);

      final missing = await invoke(
        'analyzer.analyze_business_state',
        const {'targetKeyword': 'vip'},
        {'summary': '无消费点', 'stop_reason': 'no_consumers'},
      );
      expect(missing, isEmpty);
    });
  });

  group('工具耗时可观测（性能定位的数据面）', () {
    test('成功调用的耗时写进 toolCalled 事件', () async {
      // 2026-09-16 审核：sw 一直在计时并塞进 ToolMeta，但从没人把它落进事件流，
      // 于是「哪个工具慢」在数据里查不到，只能靠体感猜。
      final taskId = await makeTask();
      final bridge = ToolBridge(runtime);
      await bridge.invoke(
        taskId: taskId,
        tool: 'dex_search',
        args: const {'keyword': 'vip'},
        run: () async {
          await Future<void>.delayed(const Duration(milliseconds: 12));
          return jsonEncode({'ok': true, 'hitCount': 1});
        },
      );
      final events = await runtime.store.loadEvents(taskId);
      final called = events.firstWhere((e) => e.type == 'tool.called');
      final ms = called.payload['durationMs'];
      expect(ms, isNotNull, reason: '耗时必须入账，否则无法定位慢工具');
      expect(ms as int, greaterThanOrEqualTo(10));
    });

    test('失败调用的耗时同样入账（慢的往往正是失败的那些）', () async {
      final taskId = await makeTask();
      final bridge = ToolBridge(runtime);
      await bridge.invoke(
        taskId: taskId,
        tool: 'dex_search',
        args: const {},
        run: () async => throw StateError('boom'),
      );
      final events = await runtime.store.loadEvents(taskId);
      final failed = events.firstWhere((e) => e.type == 'tool.failed');
      expect(failed.payload['durationMs'], isNotNull);
      expect(failed.payload['errorCode'], 'TOOL_EXCEPTION');
    });

    test('指标汇总出最慢工具与工具总耗时（让慢工具在数据里可见）', () async {
      // 2026-09-18：durationMs 写进事件流后仍无消费方，性能优化只能靠体感猜。
      // 这里把聚合钉住——task_status 会带上最慢工具与慢调用数。
      final taskId = await makeTask();
      final bridge = ToolBridge(runtime);
      await bridge.invoke(
        taskId: taskId,
        tool: 'so_analyze',
        args: const {'action': 'overview'},
        run: () async {
          await Future<void>.delayed(const Duration(milliseconds: 12));
          return jsonEncode({'ok': true});
        },
      );
      final metrics = await runtime.metrics.collect(taskId);
      expect(metrics.slowestTool, 'so_analyze');
      expect(metrics.slowestToolMs, greaterThanOrEqualTo(10));
      expect(metrics.toolTimeMs, greaterThanOrEqualTo(10));
      // 12ms 属正常量级，不该被算成「慢调用」
      expect(metrics.slowToolCalls, 0);
      final json = metrics.toJson();
      expect(json['slowestTool'], 'so_analyze');
      expect(json['toolTimeMs'], isNotNull);
    });

    test('没有耗时数据时不产出慢工具字段（不用占位数字充数）', () async {
      final taskId = await makeTask();
      final metrics = await runtime.metrics.collect(taskId);
      expect(metrics.slowestTool, isNull);
      expect(metrics.toolTimeMs, 0);
      expect(metrics.toJson().containsKey('slowestTool'), isFalse);
    });
  });

  group('预览条目「改的是哪」', () {
    test('数组形态的写参数能解析出目标（不再只剩工具名）', () {
      expect(
        RuntimeTools.patchTargetOf(const {
          'classMethods': ['Lcom/a;->isVip()Z', 'Lcom/b;->isVip()Z'],
        }),
        // 2026-11-24：拼接符在中文扫荡后由顿号改为逗号，旧中文断言恒不匹配。
        'Lcom/a;->isVip()Z, Lcom/b;->isVip()Z',
      );
      // 超出两条写「等 N 处」。
      expect(
        RuntimeTools.patchTargetOf(const {
          'trueMethods': ['a', 'b', 'c'],
        }),
        'a, b and 3 more places',
      );
      expect(
        RuntimeTools.patchTargetOf(const {
          'removeComponents': ['com.ad.AdActivity'],
        }),
        'com.ad.AdActivity',
      );
    });

    test('replacements 映射说清替换内容，字符串键优先', () {
      expect(
        RuntimeTools.patchTargetOf(const {
          'replacements': {'https://old/api': 'https://new/api'},
        }),
        'https://old/api → https://new/api',
      );
      // 显式目标键优先于数组。
      expect(
        RuntimeTools.patchTargetOf(const {
          'qualifiedId': 'Lcom/a;->isVip()Z',
          'classMethods': ['ignored'],
        }),
        'Lcom/a;->isVip()Z',
      );
      // 完全没有目标信息时退回文件名。
      expect(
        RuntimeTools.patchTargetOf(const {'path': '/ws/decode/AndroidManifest.xml'}),
        'AndroidManifest.xml',
      );
    });

    test('patchReason 组合出「动作 · 目标」的可读依据', () {
      final reason = RuntimeTools.patchReason(const {
        'action': 'edit_asm',
        'edits': [
          {'va': 1},
          {'va': 2},
        ],
        'locator': 'so_symbol:foo',
      });
      expect(reason, contains('edit_asm'));
      expect(reason, contains('so_symbol:foo'));
      // 2026-11-24：文案在中文扫荡后改为英文，旧中文断言恒不匹配。
      expect(reason, contains('2 changes'));
    });
  });
}
