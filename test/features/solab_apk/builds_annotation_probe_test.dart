import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// 产物台账标注的探测预算与语义（2026-09-29）。
///
/// 背景：产物列表（上限 50 条）此前逐条 await File.exists()——每条要探测
/// output / input，输入缺失时再探测 rootSource，最坏 150 次串行 IO，真机
/// 上表现为工作台首屏可见卡顿。改为「去重路径 + 分批并行探测」后，同一
/// 探测目标只 stat 一次，语义（exists / state / eligibleAsNextInput /
/// inputMissing / replayHint）必须逐字段不变——本文件就是这条回归护栏。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('kelivo_builds_annotate_');
    ApkWorkspaceBindingService.debugAnnotationProbeCount = 0;
  });

  tearDown(() async {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> seed(List<Map<String, dynamic>> entries) async {
    SharedPreferences.setMockInitialValues({
      'apk_mod_build_index_v1': jsonEncode(entries),
    });
  }

  test('50 条共用输入与根包的台账只探测去重后的路径（原为 150 次串行）', () async {
    final root = File('${tmp.path}/root.apk');
    await root.writeAsBytes(const [1, 2, 3]);
    final input = '${tmp.path}/input.apk'; // 不存在
    await seed([
      for (var i = 0; i < 50; i++)
        {
          'output': '${tmp.path}/out_$i.apk',
          'input': input,
          'rootSource': root.path,
          'pendingChanges': [
            {'field': 'a'},
          ],
          'timestamp': i,
        },
    ]);

    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.length, 50);
    for (final build in builds) {
      expect(build['exists'], isFalse);
      expect(build['state'], 'missing');
      expect(build['eligibleAsNextInput'], isFalse);
      expect(build['inputMissing'], isTrue);
      expect(build['replayHint'], contains('(1 items)'));
    }
    // 50 个 output + 1 个共享 input = 51，再 + 1 个共享 rootSource = 52。
    // 修复前是 50 次 output + 50 次 input + 50 次 rootSource = 150 次串行。
    expect(ApkWorkspaceBindingService.debugAnnotationProbeCount, 52);
  });

  test('标注语义逐字段保持：ready/eligible/nextInputHint/inputMissing/replayHint', () async {
    final readyOut = File('${tmp.path}/ready.apk');
    await readyOut.writeAsBytes(const [1]);
    final readyNext = File('${tmp.path}/ready_next.apk');
    await readyNext.writeAsBytes(const [1]);
    final aliveInput = File('${tmp.path}/alive_input.apk');
    await aliveInput.writeAsBytes(const [1]);
    final root = File('${tmp.path}/root.apk');
    await root.writeAsBytes(const [1]);

    await seed([
      {
        'output': readyOut.path,
        'timestamp': 7,
      },
      {
        'output': readyNext.path,
        'modificationInputReady': true,
        'timestamp': 6,
      },
      {
        'output': '${tmp.path}/gone_with_alive_input.apk',
        'input': aliveInput.path,
        'timestamp': 5,
      },
      {
        'output': '${tmp.path}/gone_with_dead_input.apk',
        'input': '${tmp.path}/dead_input.apk',
        'timestamp': 4,
      },
      {
        'output': '${tmp.path}/gone_dead_input_alive_root.apk',
        'input': '${tmp.path}/dead_input.apk',
        'rootSource': root.path,
        'pendingChanges': <Object?>[],
        'timestamp': 3,
      },
      {
        'output': '${tmp.path}/gone_input_is_output.apk',
        'input': '${tmp.path}/gone_input_is_output.apk',
        'timestamp': 2,
      },
      {
        'output': '${tmp.path}/gone_replayable.apk',
        'input': '${tmp.path}/dead_input.apk',
        'rootSource': root.path,
        'pendingChanges': [
          {'field': 'a'},
          {'field': 'b'},
          {'field': 'c'},
        ],
        'timestamp': 1,
      },
    ]);

    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.length, 7);
    final byOutput = {
      for (final b in builds) (b['output'] as String): b,
    };

    final plain = byOutput[readyOut.path]!;
    expect(plain['exists'], isTrue);
    expect(plain['state'], 'ready');
    expect(plain['eligibleAsNextInput'], isFalse);
    expect(plain['nextInputHint'], isNotNull);
    expect(plain.containsKey('inputMissing'), isFalse);

    final ready = byOutput[readyNext.path]!;
    expect(ready['exists'], isTrue);
    expect(ready['eligibleAsNextInput'], isTrue);
    expect(ready.containsKey('nextInputHint'), isFalse);

    final aliveInputGone = byOutput['${tmp.path}/gone_with_alive_input.apk']!;
    expect(aliveInputGone['exists'], isFalse);
    expect(aliveInputGone['state'], 'missing');
    expect(aliveInputGone.containsKey('inputMissing'), isFalse);

    final deadInput = byOutput['${tmp.path}/gone_with_dead_input.apk']!;
    expect(deadInput['inputMissing'], isTrue);
    expect(deadInput.containsKey('replayHint'), isFalse);

    final rootButNoChanges =
        byOutput['${tmp.path}/gone_dead_input_alive_root.apk']!;
    expect(rootButNoChanges['inputMissing'], isTrue);
    expect(rootButNoChanges.containsKey('replayHint'), isFalse);

    final inputIsOutput = byOutput['${tmp.path}/gone_input_is_output.apk']!;
    expect(inputIsOutput['exists'], isFalse);
    expect(inputIsOutput.containsKey('inputMissing'), isFalse);

    final replayable = byOutput['${tmp.path}/gone_replayable.apk']!;
    expect(replayable['inputMissing'], isTrue);
    expect(replayable['replayHint'], contains('(3 items)'));
    expect(replayable['replayHint'], contains('rootSource'));
  });

  test('非法路径不让整个产物列表打崩（按不存在处理）', () async {
    await seed([
      {
        'output': '${tmp.path}/bad\u0000name.apk',
        'timestamp': 1,
      },
      {
        'output': '${tmp.path}/normal_missing.apk',
        'timestamp': 0,
      },
    ]);

    final builds = await ApkWorkspaceBindingService.readBuilds();
    expect(builds.length, 2);
    for (final build in builds) {
      expect(build['exists'], isFalse);
      expect(build['state'], 'missing');
    }
  });
}
