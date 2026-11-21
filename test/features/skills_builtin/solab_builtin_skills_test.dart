import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/dev_assistant/services/solab_dev_skills.dart';
import 'package:solab/features/skills_builtin/solab_builtin_skills.dart';
import 'package:solab/features/skills_builtin/solab_general_skills.dart';
import 'package:solab/features/solab_apk/assistant/builtin_assistant.dart';
import 'package:solab/features/solab_apk/services/solab_apk_skills.dart';

/// 内置技能：**通用（所有助手）+ 助手级（仅对应 agent）** 两层，互不串。
void main() {
  const apk = BuiltinApkMod.assistantId;
  const dev = BuiltinDevAssistant.assistantId;

  test('通用技能对所有助手都可见（含用户自建助手）', () {
    for (final agent in <String?>[apk, dev, 'user-made', null]) {
      final visible = SolabBuiltinSkills.visibleFor(agent);
      for (final name in SolabBuiltinSkills.globalNames) {
        expect(visible, contains(name), reason: '$name 是通用技能，$agent 也应看到');
      }
    }
  });

  test('逆向助手只多出 APK 那套，看不到开发专属技能', () {
    final visible = SolabBuiltinSkills.visibleFor(apk);
    expect(SolabBuiltinSkills.assistantNamesFor(apk), SolabApkSkills.skillNames);
    expect(visible.any((n) => n.startsWith('dev_')), isFalse);
    expect(visible.length, SolabBuiltinSkills.globalNames.length + 16);
  });

  test('开发助手只多出开发那套，看不到 APK 专属技能', () {
    final visible = SolabBuiltinSkills.visibleFor(dev);
    expect(SolabBuiltinSkills.assistantNamesFor(dev), SolabDevSkills.skillNames);
    expect(visible.any((n) => n.startsWith('apk_')), isFalse);
    expect(visible.length, SolabBuiltinSkills.globalNames.length + 6);
  });

  test('三套技能 id 互不重叠，并集无重复', () {
    final all = <String>[
      ...SolabGeneralSkills.skillNames,
      ...SolabApkSkills.skillNames,
      ...SolabDevSkills.skillNames,
    ];
    expect(all.toSet().length, all.length);
    expect(SolabBuiltinSkills.unionNames.toSet().length,
        SolabBuiltinSkills.unionNames.length);
    expect(SolabBuiltinSkills.unionNames.toSet(), all.toSet());
  });

  test('作用域判定正确', () {
    expect(SolabBuiltinSkills.scopeOf('general_code_review'), 'general');
    expect(SolabBuiltinSkills.isGeneral('general_release_discipline'), isTrue);
    expect(SolabBuiltinSkills.scopeOf('apk_base_analysis'), 'apk');
    expect(SolabBuiltinSkills.scopeOf('dev_flutter_dart'), 'dev');
    expect(SolabBuiltinSkills.scopeOf('nope'), isNull);
    expect(SolabBuiltinSkills.activation('nope'), isNull);
  });

  test('每个内置技能都能读正文并给出激活信息（含 scope）', () {
    for (final skill in SolabBuiltinSkills.unionNames) {
      final payload = jsonDecode(SolabBuiltinSkills.read(skill));
      expect(payload, isA<Map>(), reason: '$skill 正文必须是 JSON 对象');
      expect((payload as Map)['name'], isNotEmpty, reason: '$skill 缺少 name');

      final activation = SolabBuiltinSkills.activation(skill);
      expect(activation, isNotNull, reason: '$skill 应可激活');
      expect(activation!['id'], skill);
      expect(activation['scope'], SolabBuiltinSkills.scopeOf(skill));
      expect(activation['trigger'], isNotNull, reason: '$skill 缺 trigger 提示');
      expect(activation['rules'], isA<List>());
      expect(activation['fullSkillTool'], contains(skill));
    }
  });

  test('通用技能是英文硬货（含可执行字段），不是空话', () {
    for (final skill in SolabGeneralSkills.skillNames) {
      final raw = SolabGeneralSkills.read(skill);
      expect(raw, isNot(contains('先复述目标')), reason: '$skill 不应是中文套话');
      final payload = jsonDecode(raw) as Map;
      // 每条通用技能都要有「步骤类」或「规则类」字段，且非空
      final hasSteps = (payload['steps'] as List?)?.isNotEmpty ?? false;
      final hasRules = (payload['rules'] as List?)?.isNotEmpty ?? false;
      expect(hasSteps || hasRules, isTrue, reason: '$skill 必须有可执行内容');
    }
  });

  test('开发专属覆盖用户点名的技术栈', () {
    for (final expected in const <String>[
      'dev_android_native',
      'dev_flutter_dart',
      'dev_web_frontend',
      'dev_web_backend_api',
    ]) {
      expect(SolabDevSkills.skillNames, contains(expected));
    }
  });

  test('面板分组全量：通用 + 每个助手专属，合计等于并集（不随当前助手过滤）', () {
    final groups = SolabBuiltinSkills.displayGroups;
    expect(groups.length, 1 + SolabBuiltinSkills.assistantSkillNames.length);

    // 首组是通用，其余按助手分组。
    expect(groups.first.assistantId, isNull);
    expect(groups.first.names, SolabBuiltinSkills.globalNames);
    expect(
      groups.map((group) => group.assistantId).whereType<String>().toSet(),
      SolabBuiltinSkills.assistantSkillNames.keys.toSet(),
    );

    // 全量：三组拼起来就是并集（切任何助手都看得到全部）。
    final all = <String>[for (final group in groups) ...group.names];
    expect(all.toSet(), SolabBuiltinSkills.unionNames.toSet());
    expect(all.length, SolabBuiltinSkills.unionNames.length);
  });
}
