import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_tools.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';

/// 第 61 项：能力总表（get_solab_tool_map）的 analyzer 命名口径。
///
/// 模型函数面声明的是发布名（analyzer_find_field_usage：严格网关要求
/// ^[a-zA-Z0-9_-]+$，点号名会被 400 拒），而 assistant.localToolIds 存的是
/// 内部点号名（analyzer.find_field_usage）。总表过去只按内部名判「是否启用」，
/// 于是 get_solab_tool_map(tool=analyzer_find_field_usage)——恰好是函数面唯一
/// 可见、且 ToolArgumentGuard 建议来查参数的那个名字——直接回 tool_not_available，
/// 把「缺参数就查总表」这条恢复路径堵死；目录/单读里 analyzer 四项也没有
/// description 与 parameters（definitionsByName 只按声明名建键）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final assistant = BuiltinApkMod.definition();

  Future<Map<String, dynamic>> call(Map<String, dynamic> args) async {
    final out = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.apkToolMap,
      args,
      assistant,
    );
    expect(out, isNotNull, reason: '工具已注册且应被分派');
    return jsonDecode(out!) as Map<String, dynamic>;
  }

  Map<String, dynamic> entryNamed(Map<String, dynamic> json, String name) {
    final tools = (json['tools'] as List).cast<Map>();
    return tools
        .firstWhere((entry) => entry['name'] == name)
        .cast<String, dynamic>();
  }

  test('单读发布名 analyzer_find_field_usage 能拿到全量声明', () async {
    final published = AnalyzerToolNames.publishedName(
      AnalyzerToolNames.fieldUsage,
    );
    final json = await call(<String, dynamic>{'tool': published});
    expect(json['error'], isNull, reason: '发布名是函数面唯一可见的名字，总表必须认');
    final entry = entryNamed(json, AnalyzerToolNames.fieldUsage);
    expect(entry['description'], isNotEmpty);
    final params = entry['parameters'] as Map;
    expect((params['required'] as List).cast<String>(), <String>['fieldLocator']);
    expect(entry['publishedName'], published);
  });

  test('目录模式下 analyzer 四项都带摘要与 publishedName', () async {
    final json = await call(const <String, dynamic>{});
    expect(json['compact'], isTrue);
    for (final internal in AnalyzerToolNames.all) {
      final entry = entryNamed(json, internal);
      expect(entry['description'], isNotEmpty, reason: internal);
      expect(
        entry['publishedName'],
        AnalyzerToolNames.publishedName(internal),
        reason: internal,
      );
    }
  });

  test('内部点号名仍可用（不回归既有调用方）', () async {
    final json = await call(<String, dynamic>{'tool': AnalyzerToolNames.fieldUsage});
    expect(json['error'], isNull);
    final params =
        entryNamed(json, AnalyzerToolNames.fieldUsage)['parameters'] as Map;
    expect((params['required'] as List).cast<String>(), <String>['fieldLocator']);
  });

  test('函数面发布的四个 analyzer 名字都能在总表单读', () async {
    for (final internal in AnalyzerToolNames.all) {
      final published = AnalyzerToolNames.publishedName(internal);
      final json = await call(<String, dynamic>{'tool': published});
      expect(json['error'], isNull, reason: published);
      expect(json['tools'], isNotEmpty, reason: published);
      expect(json['contract'], isA<String>(), reason: published);
    }
  });
}
