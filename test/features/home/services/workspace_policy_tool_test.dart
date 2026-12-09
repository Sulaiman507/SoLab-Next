import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

/// 工作区策略自省工具（对标 MT MCP 的 mt_file_access_policy 落地）。
///
/// 契约：只报代码里的事实源，**未绑定工作目录时如实说 bound=false**，
/// 绝不拿默认路径糊弄外部 agent——它是给外部 agent 判断"能碰什么"用的，
/// 报错比误导便宜。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // 绑定服务读 SharedPreferences；裸测试没有插件，装一个内存 mock。
  SharedPreferences.setMockInitialValues(<String, Object>{});
  // 报告读取会经 AppDirectories 问 path_provider；裸测试没有插件，
  // 给一个指向临时目录的 channel mock（读不到报告 => freshness=missing）。
  final tmp = Directory.systemTemp.createTempSync('policy_test');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async {
      switch (call.method) {
        case 'getApplicationDocumentsDirectory':
        case 'getApplicationSupportDirectory':
        case 'getTemporaryDirectory':
          return tmp.path;
        default:
          return null;
      }
    },
  );

  const assistant = Assistant(
    id: 'policy-test',
    name: 'policy test',
    localToolIds: <String>[LocalToolNames.workspacePolicy],
  );

  Future<Map<String, dynamic>> call() async {
    final out = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.workspacePolicy,
      const <String, dynamic>{},
      assistant,
    );
    expect(out, isNotNull, reason: '工具已注册且应被分派');
    return jsonDecode(out!) as Map<String, dynamic>;
  }

  test('未绑定工作目录时如实返回 bound=false，而不是编一个默认路径', () async {
    final json = await call();
    expect(json['ok'], isTrue);
    expect(json['bound'], isFalse);
    expect(json['workDirectory'], isNull);
    expect(json['activeApk'], isNull);
    expect(json['knownApkCount'], 0);
  });

  test('策略事实来自代码：原件只读、写工具清单、预览契约与结果上限', () async {
    final json = await call();
    expect(json['originalApkReadOnly'], isTrue);
    expect(json['pathRule'], contains('work directory'));

    final mutations = (json['mutationsNeedExplicitUserRequest'] as List)
        .map((e) => e.toString())
        .toList();
    // 抽查两个写工具必须在清单里（清单本体来自 ApkAgentPolicy 单一事实源）。
    expect(mutations, contains('patch_apk_dex_methods'));
    expect(mutations, contains('apk_sign'));
    // 只读工具不该出现在要授权的清单里。
    expect(mutations, isNot(contains('dex_search')));

    expect(json['previewContract'], contains('applyAfterPreview'));
    final caps = json['resultCaps'] as Map<String, dynamic>;
    expect(caps['inlineChars'], greaterThan(0));
    expect(caps['continuationTool'], LocalToolNames.getToolResult);
  });

  test('includeToolStats=true 带 dart 段，且本工具自己的耗时确实被记进去', () async {
    // 记账发生在工具返回**之后**（.then 包在 runInScope 外面），所以第一调用
    // 的 payload 里看不到自己——先调一次，再读第二次的 payload 才是正确口径。
    await call();
    final out = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.workspacePolicy,
      const <String, dynamic>{'includeToolStats': true},
      assistant,
    );
    final json = jsonDecode(out!) as Map<String, dynamic>;
    final stats = json['toolStats'] as Map<String, dynamic>;

    expect(stats.containsKey('dart'), isTrue, reason: 'Dart 面快照必须有 dart 段');
    final dart = stats['dart'] as Map<String, dynamic>;
    final tools = (dart['tools'] as List).cast<Map<String, dynamic>>();
    final row = tools.firstWhere(
      (entry) => entry['tool'] == LocalToolNames.workspacePolicy,
      orElse: () => <String, dynamic>{},
    );
    expect(row, isNotEmpty, reason: '咽喉处的打点必须覆盖本工具');
    expect(row['calls'], greaterThanOrEqualTo(1));
    expect(row['ok'], greaterThanOrEqualTo(1));
    // 字段名与 Kotlin 侧逐字段对齐（读法只有一套）。
    expect(
      row.keys,
      containsAll(<String>[
        'tool',
        'calls',
        'ok',
        'failed',
        'avgMs',
        'p50Ms',
        'p95Ms',
        'maxMs',
        'sampleCount',
        'lastError',
        'lastAt',
      ]),
    );
    expect(dart['totalCalls'], greaterThanOrEqualTo(1));
  });
}
