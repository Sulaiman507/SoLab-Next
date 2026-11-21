import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';

/// `get_solab_tool_map` 的 filter 契约回归（2026-09-21 复测 D6）。
///
/// 真机实测：传 `filter=write` 时回 `filterApplied:false, returned:44,
/// totalEnabled:44`——**参数被静默丢弃**（而非法枚举又会被守卫拒，说明参数确实
/// 到达过校验层）。DEF-06 修过 filter，但从来没被测试钉住，所以再次漏网。
/// 这里把两种入口都钉上：服务层直分发 + MCP 面（发布名）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final assistant = Assistant(
    id: 'filter-test',
    name: 'filter test',
    localToolIds: <String>[
      LocalToolNames.apkToolMap,
      LocalToolNames.dexSearch,
      LocalToolNames.apkSign,
      LocalToolNames.workspacePolicy,
    ],
  );

  Future<Map<String, dynamic>> call(Map<String, dynamic> args) async {
    final out = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.apkToolMap,
      args,
      assistant,
    );
    expect(out, isNotNull, reason: '工具已注册且应被分派');
    return jsonDecode(out!) as Map<String, dynamic>;
  }

  test('filter=write 只回写工具，且自证 filterApplied', () async {
    final json = await call(<String, dynamic>{'filter': 'write'});
    expect(json['filterApplied'], isTrue, reason: 'D6：filter 被丢弃时这里恒 false');
    final returned = json['returned'] as int;
    final total = json['totalEnabled'] as int;
    expect(returned, lessThan(total));
    final names = (json['tools'] as List)
        .map((e) => (e as Map)['name'].toString())
        .toList();
    expect(names, contains(LocalToolNames.apkSign));
    expect(names, isNot(contains(LocalToolNames.dexSearch)), reason: '只读工具不该进 write 档');
    // 过滤档里的每一项都必须在单一事实源的写工具名单里。
    for (final name in names) {
      expect(ApkAgentPolicy.mutationToolNames, contains(name));
    }
  });

  test('不带 filter 时回全量并自证 filterApplied=false', () async {
    final json = await call(const <String, dynamic>{});
    expect(json['filterApplied'], isFalse);
    expect(json['returned'], json['totalEnabled']);
  });
}
