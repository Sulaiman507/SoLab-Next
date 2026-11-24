import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/skills_builtin/solab_builtin_skills.dart';
import 'package:solab/features/solab_apk/services/solab_apk_skills.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

void main() {
  test('reverse playbook exposes mapped rules and verification boundaries', () {
    final payload = jsonDecode(
      SolabApkSkills.read('apk_reverse_playbook'),
    ) as Map<String, dynamic>;

    expect(payload['source'], 'reverse-engineering-playbook.md');
    expect(payload['ruleMapping']['Membership'], contains('force_true_methods'));
    expect(payload['engineSignals']['Flutter'], isNotEmpty);
    expect(payload['guardrails'], isNotEmpty);
  });

  test(
    'Flutter skill classifies the system before locating numeric values',
    () {
      expect(SolabApkSkills.skillNames, contains('apk_flutter_locate'));

      final payload = jsonDecode(
        SolabApkSkills.read('apk_flutter_locate'),
      ) as Map<String, dynamic>;
      final steps = (payload['steps'] as List).join('\n');

      expect(steps, contains('pp.txt'));
      expect(steps, contains('values/assembly immediates'));
      expect(steps, contains('500-row results'));
    },
  );

  test('Flutter patch skill writes the rebuilt SO back into the APK', () {
    final payload = jsonDecode(
      SolabApkSkills.read('flutter_vip_unlock'),
    ) as Map<String, dynamic>;
    final steps = (payload['steps'] as List).join('\n');

    expect(steps, contains('so_patch_into_apk'));
    expect(steps, contains('Free composition'));
    expect(steps, contains('one direct behavioral proof'));
    expect(steps, isNot(contains('all three signal classes must agree')));
  });

  test('逆向工具说明允许独立起步和自由组合', () {
    const assistant = Assistant(
      id: 'apk-flex',
      name: 'APK Flex',
      localToolIds: <String>[
        LocalToolNames.dexSearch,
        LocalToolNames.classOutline,
        LocalToolNames.smaliRead,
        LocalToolNames.soAnalyze,
      ],
    );
    final descriptions =
        LocalToolsService.buildToolDefinitions(
              assistant: assistant,
              supportsTools: true,
            )
            .map((tool) => (tool['function'] as Map)['description'].toString())
            .join('\n');

    expect(descriptions, contains('independently callable'));
    // 2026-11-24（v111）：'never mandatory' 是已删路由工具描述里的措辞，
    // 现存逆向工具描述中已无此句；独立起步仍由上下两条断言锁定。
    expect(descriptions, contains('no fixed prerequisite chain'));
  });

  test(
    'patch skill keeps signature compatibility opt-in and standalone',
    () {
      final payload = jsonDecode(
        SolabApkSkills.read('apk_apply_patch'),
      ) as Map<String, dynamic>;
      final steps = (payload['steps'] as List).join('\n');

      expect(steps, contains('unless the user asks to skip it or the Workbench disables it'));
      expect(steps, contains('otherwise follow the Workbench setting'));
      expect(steps, contains('signatureBypass=false'));
      expect(steps, contains('Never re-run or back-fill bypass on an already modified APK'));
    },
  );

  // 防漂移：get_solab_skill 的 schema enum 直接引用 skillNames 生成，
  // 断言注册表中每个 skill 都可被读取且出现在工具 schema enum 里。
  test('skill schema enum covers every registered skill name', () {
    const assistant = Assistant(
      id: 'apk',
      name: 'APK Mod',
      localToolIds: [LocalToolNames.apkSkill],
    );
    final tool =
        LocalToolsService.buildToolDefinitions(
              assistant: assistant,
              supportsTools: true,
            ).first['function']
            as Map;
    final enumValues =
        tool['parameters']['properties']['skill']['enum'] as List;

    // 2026-10-02：`get_solab_skill` 的 enum 现在是**通用 + 两个助手专属**的并集
    // （内置技能分「通用 / 助手级」两层），不再只等于 APK 那套。
    expect(enumValues, SolabBuiltinSkills.unionNames);
    expect(enumValues, containsAll(SolabApkSkills.skillNames));
    for (final name in SolabBuiltinSkills.unionNames) {
      expect(SolabBuiltinSkills.read(name), isNotEmpty);
    }
  });

  // 网络证据（可选抓包 MCP）的判定规则回归锁（2026-09-19 接入 ProxyPin 时定）：
  // 抓包数据是全机流量且不带归属，所以「归属靠目标包字符串交叉验证」与
  // 「抓不到内容也算结论」这两条必须留在技能正文里，不能被后续精简掉。
  test('network evidence skill keeps attribution and degradation rules', () {
    expect(SolabApkSkills.skillNames, contains('apk_network_evidence'));

    final payload =
        jsonDecode(SolabApkSkills.read('apk_network_evidence'))
            as Map<String, dynamic>;
    final steps = (payload['steps'] as List).join('\n');

    expect(steps, contains('list_available_mcp_tools'));
    expect(steps, contains('no network evidence available'));
    expect(steps, contains('not automatically this app'));
    expect(steps, contains('dex_search / string_scan'));
    expect(steps, contains('lead only'));
    expect(steps, contains('content not decryptable'));
    expect(steps, contains('only when the user explicitly asks'));
  });

  test('every built-in skill exposes an active routed summary', () {
    expect(
      SolabApkSkills.activationHints.keys.toSet(),
      SolabApkSkills.skillNames.toSet(),
    );
    expect(
      SolabApkSkills.activationRules.keys.toSet(),
      SolabApkSkills.skillNames.toSet(),
    );
    for (final name in SolabApkSkills.skillNames) {
      final activation = SolabApkSkills.activation(name)!;
      expect(activation['id'], name);
      expect(activation['trigger'], isNotEmpty);
      expect(activation['rules'], isNotEmpty);
      final full = jsonDecode(SolabApkSkills.read(name)) as Map;
      expect(full['activation']['status'], 'active');
    }
  });

  // reverse-skills（MIT）改写件的内容锁：方法论必须落在我们的真实工具名上，
  // 防退化成一堆没有工具出处的泛泛之谈。
  test('SO 方法论技能（reverse-skills 改写）都引用真实工具面', () {
    final emulation = SolabApkSkills.read('apk_emulation_verify');
    expect(emulation, contains('unidbg_dispatch'));
    expect(emulation, contains('session_call'));
    expect(emulation, contains('session_memory_write'));
    expect(emulation, contains('framework_matrix'));
    expect(emulation, contains('rev-unicorn-debug'));
    expect(emulation, contains('verified on device')); // 证据等级边界：禁止夸大为真机验证

    final struct = SolabApkSkills.read('apk_struct_recovery');
    expect(struct, contains('rz_xrefs'));
    expect(struct, contains('rz_decompile'));
    expect(struct, contains('hexdump'));
    expect(struct, contains('apk_note_write'));
    expect(struct, contains('rev-struct'));

    final symbol = SolabApkSkills.read('apk_symbol_recovery');
    expect(symbol, contains('jni_bridge'));
    expect(symbol, contains('read_elf'));
    expect(symbol, contains('Blutter'));
    expect(symbol, contains('rz_functions'));
    expect(symbol, contains('rev-symbol'));
  });
}
