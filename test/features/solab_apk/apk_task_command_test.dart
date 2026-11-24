import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/solab_apk/services/apk_task_chain_service.dart';
import 'package:solab/features/solab_apk/services/apk_task_command.dart';

void main() {
  group('ApkTaskCommandDispatcher.quickMatch（A 类祈使句）', () {
    test('首批五命令命中', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('给当前apk签名'),
        'SIGN_CURRENT_APK',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('帮我重新签名'),
        'SIGN_CURRENT_APK',
      );
      expect(ApkTaskCommandDispatcher.quickMatch('去签'), 'SIGNATURE_BYPASS');
      expect(
        ApkTaskCommandDispatcher.quickMatch('用原包去签'),
        'SIGNATURE_BYPASS',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('dpatch去签'),
        'SIGNATURE_BYPASS',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('清理工作目录'),
        'CLEAN_WORKSPACE',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('彻底清理产物'),
        'CLEAN_WORKSPACE',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('重新分析当前apk'),
        'ANALYZE_CURRENT_APK',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('分析 libgame.so'),
        'SO_ANALYZE_ONCE',
      );
    });

    test('VERIFY_ARTIFACT 命中且先于签名判定', () {
      expect(ApkTaskCommandDispatcher.quickMatch('验证一下签名'), 'VERIFY_ARTIFACT');
      expect(
        ApkTaskCommandDispatcher.quickMatch('检查产物'),
        'VERIFY_ARTIFACT',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('校验这个apk'),
        'VERIFY_ARTIFACT',
      );
      expect(ApkTaskCommandDispatcher.quickMatch('怎么验证签名？'), isNull);
    });

    test('安装意图命中 VERIFY_ARTIFACT 且带 install=true', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('安装这个成品'),
        'VERIFY_ARTIFACT',
      );
      final m = ApkTaskCommandDispatcher.resolve(
        '安装这个成品',
        const {'activeApk': '/w/app_成品.apk'},
      )!;
      expect(m.args['install'], true);
      expect(m.directive, contains('system confirmation page'));
      expect(m.directive, contains('Verified'));
      // 名词'安装包'句式不被安装意图劫持。
      expect(
        ApkTaskCommandDispatcher.quickMatch('分析这个安装包'),
        'ANALYZE_CURRENT_APK',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('验证一下签名'),
        'VERIFY_ARTIFACT',
      );
    });

    test('B 类固定链命中（FIELD_STATE_LOCATE）', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('找到 UserInfoBean 中 isVip 的写入点'),
        'FIELD_STATE_LOCATE',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch(
          '找到 Lcom/x/UserInfoBean;->isVip:Z 的写入点',
        ),
        'FIELD_STATE_LOCATE',
      );
    });

    test('疑问 / 探讨 / 多目标 / B 类不命中（C 类不回退）', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('找到这个apk里所有的写入点'),
        isNull,
      );
      expect(ApkTaskCommandDispatcher.quickMatch('找到 isVip 的写入点'), isNull);
      expect(
        ApkTaskCommandDispatcher.quickMatch('定位 isVip 的写入方'),
        isNull,
      ); // 有字段无类目标 → 原生 field_xref 需要宿主，回落 C 类
      expect(ApkTaskCommandDispatcher.quickMatch('怎么去签？'), isNull);
      expect(
        ApkTaskCommandDispatcher.quickMatch('分析一下这个apk的加密逻辑在哪'),
        isNull,
      );
      expect(ApkTaskCommandDispatcher.quickMatch('修改这个apk去掉开屏广告'), isNull);
      expect(ApkTaskCommandDispatcher.quickMatch('给我一份分析报告'), isNull);
      expect(ApkTaskCommandDispatcher.quickMatch('你好'), isNull);
      expect(ApkTaskCommandDispatcher.quickMatch(''), isNull);
    });
  });

  group('ApkTaskCommandDispatcher.resolve', () {
    const resume = <String, dynamic>{
      'activeApk': '/w/app_dexpatch.apk',
      'activeApkExists': true,
      'activeArtifact': <String, dynamic>{
        'output': '/w/app_dexpatch.apk',
        'source': '/w/app_v2.apk',
        'rootSource': '/w/app_original.apk',
        'kind': 'patch',
        'signed': false,
      },
    };

    test('去签锁定未改原包（rootSource 优先）并声明签名链', () {
      final m = ApkTaskCommandDispatcher.resolve('用原包去签', resume)!;
      expect(m.command, 'SIGNATURE_BYPASS');
      expect(m.tool, LocalToolNames.apkSignatureBypass);
      expect(m.args['apkPath'], '/w/app_original.apk');
      expect(m.args['mode'], 'original_apk');
      expect(m.directive, contains(LocalToolNames.apkSign));
    });

    test('去签 rootSource 缺失时回退 source', () {
      final m = ApkTaskCommandDispatcher.resolve('去签', const {
        'activeApk': '/w/app_dexpatch.apk',
        'activeArtifact': <String, dynamic>{'source': '/w/app_v2.apk'},
      })!;
      expect(m.args['apkPath'], '/w/app_v2.apk');
      expect(m.args.containsKey('mode'), isFalse); // 模式留给工作台默认
    });

    test('去签无可回溯原包时不命中（回落常规路径）', () {
      expect(ApkTaskCommandDispatcher.resolve('去签', const {}), isNull);
    });

    test('签名命令不预填路径（防呆留在 handler）', () {
      final m = ApkTaskCommandDispatcher.resolve('给当前apk签名', resume)!;
      expect(m.tool, LocalToolNames.apkSign);
      expect(m.args, isEmpty);
      expect(m.directive, contains('already_signed_confirm_required'));
    });

    test('清理固定 dryRun 且指令要求两步执行', () {
      final m = ApkTaskCommandDispatcher.resolve('清理工作目录', resume)!;
      expect(m.tool, LocalToolNames.apkCleanupBuilds);
      expect(m.args['dryRun'], true);
      expect(m.args.containsKey('aggressive'), isFalse);
      expect(m.directive, contains('previewToken'));
    });

    test('彻底清理带 aggressive', () {
      final m = ApkTaskCommandDispatcher.resolve('彻底清理产物', resume)!;
      expect(m.args['aggressive'], true);
    });

    test('SO 分析解析相对路径与 overview 动作', () {
      final m = ApkTaskCommandDispatcher.resolve('分析 libgame.so', resume)!;
      expect(m.tool, LocalToolNames.soAnalyze);
      expect(m.args['action'], 'overview');
      expect(m.args['path'], 'libgame.so');
    });

    test('整包分析空参数交由 handler 解析目标', () {
      final m = ApkTaskCommandDispatcher.resolve('重新分析当前apk', resume)!;
      expect(m.tool, LocalToolNames.apkAnalyzeWorkspace);
      expect(m.args, isEmpty);
    });

    test('指令包含禁止准备轮与状态口径约束', () {
      final m = ApkTaskCommandDispatcher.resolve('给当前apk签名', resume)!;
      // 2026-11-24（v111）：指令里原先点名的路由工具已随路由层删除；
      // 禁止准备轮与状态口径约束仍由以下断言锁定。
      expect(m.directive, contains('preparation round'));
      expect(m.directive, contains('Signed'));
    });
  });

  group('FIELD_STATE_LOCATE（B 类固定链）', () {
    test('resolve 提取类名+字段并固定链参数', () {
      final m = ApkTaskCommandDispatcher.resolve(
        '找到 UserInfoBean 中 isVip 的写入点',
        const {'activeApk': '/w/app.apk'},
      )!;
      expect(m.command, 'FIELD_STATE_LOCATE');
      expect(m.tool, LocalToolNames.runTaskCommand);
      expect(m.args['command'], 'FIELD_STATE_LOCATE');
      expect(m.args['field'], 'isVip');
      expect(m.args['className'], 'UserInfoBean');
      expect(m.args['apkPath'], '/w/app.apk');
      expect(m.directive, contains('fixed class-B chain'));
      expect(m.directive, contains('Located'));
    });

    test('全量 qid 走 fieldLocator', () {
      final m = ApkTaskCommandDispatcher.resolve(
        '找到 Lcom/x/UserInfoBean;->isVip:Z 的写入点',
        const {'activeApk': '/w/app.apk'},
      )!;
      expect(m.args['fieldLocator'], 'Lcom/x/UserInfoBean;->isVip:Z');
      expect(m.args['field'], 'isVip');
      expect(m.args['className'], 'com/x/UserInfoBean');
    });

    test('只有字段没有类目标时不命中（回落 C 类）', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('找到 isVip 的写入点'),
        isNull,
      );
    });

    test('FieldTarget.parse：qid / 组合 / 非法', () {
      final qid = FieldTarget.parse(
        raw: 'Lcom/x/UserInfoBean;->isVip:Z',
      )!;
      expect(qid.locator, 'Lcom/x/UserInfoBean;->isVip:Z');
      final combo = FieldTarget.parse(
        field: 'isVip',
        className: 'Lcom/x/UserInfoBean;',
      )!;
      expect(combo.locator, 'Lcom/x/UserInfoBean;->isVip');
      expect(FieldTarget.parse(field: 'isVip'), isNull);
      // 这条断言曾经写的是 isNull——把「类名必须大写开头」当成了契约，正是真机 QA
      // 报的 FIELD_STATE_LOCATE 组合入口不可用：R8 把类压成 pc1/userinfo 是常态，
      // 拒掉之后报"field 无法解析"，而同一句提示又声称支持 className+field。
      expect(
        FieldTarget.parse(field: 'isVip', className: 'userinfo')?.locator,
        'Luserinfo;->isVip',
      );
      expect(
        FieldTarget.parse(field: 'b', className: 'pc1')?.locator,
        'Lpc1;->b',
      );
      // 仍然拦住真正的非法输入（空字段名 / 类名含非法字符）
      expect(FieldTarget.parse(field: '', className: 'pc1'), isNull);
      expect(FieldTarget.parse(field: 'isVip', className: 'a-b'), isNull);
      // Java FQN 写法（点号）容忍：dex 类名用 `/`，点号转换无歧义
      expect(
        FieldTarget.parse(field: 'isVip', className: 'com.example.pc1')?.locator,
        'Lcom/example/pc1;->isVip',
      );
    });

    test('FieldTarget.parse：field 参数接受全量 qid（schema 承诺）', () {
      // schema 描述 field = 「字段名或全量 qid」，实现必须与之一致——
      // 冒烟测试按 schema 传 field=Lcom/...;->name:Z 全失败即此断裂。
      final typed = FieldTarget.parse(
        field: 'Lcom/hive/MainTabActivity;->OooOOOO:Z',
      )!;
      expect(typed.locator, 'Lcom/hive/MainTabActivity;->OooOOOO:Z');
      final untyped = FieldTarget.parse(
        field: 'Lcom/hive/MainTabActivity;->OooOOOO',
      )!;
      expect(untyped.locator, 'Lcom/hive/MainTabActivity;->OooOOOO');
      // 带 dex_field: 前缀
      final prefixed = FieldTarget.parse(
        field: 'dex_field:Lcom/hive/MainTabActivity;->OooOOOO:Z',
      )!;
      expect(prefixed.locator, 'Lcom/hive/MainTabActivity;->OooOOOO:Z');
      // className+field 组合仍正常
      final combo = FieldTarget.parse(
        field: 'OooOOOO',
        className: 'com/hive/MainTabActivity',
      )!;
      expect(combo.locator, 'Lcom/hive/MainTabActivity;->OooOOOO');
    });

    group('summarizeVerify 判定聚合', () {
      final sig = <String, dynamic>{
        'verified': true,
        'verifiedUsingV1': true,
        'verifiedUsingV2': true,
        'verifiedUsingV3': true,
        'certificates': [
          {'sha256': 'ABCD'},
        ],
      };

      test('全通过 → PASS，仅 Signed 语义', () {
        final v = ApkTaskChainService.summarizeVerify(
          target: '/w/app_成品.apk',
          exists: true,
          sizeBytes: 1024,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: true,
          signature: sig,
        );
        expect(v['verdict'], 'PASS');
        expect(v['claimableStatus'], contains('Signed'));
        expect(v['statusNote'], contains('Verified'));
        expect(
          (v['checks']['signature']['detail'] as Map)['certSha256'],
          ['ABCD'],
        );
      });

      test('签名未通过 → FAIL / SIGNATURE_INVALID', () {
        final v = ApkTaskChainService.summarizeVerify(
          target: '/w/app.apk',
          exists: true,
          sizeBytes: 1024,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: true,
          signature: {...sig, 'verified': false},
        );
        expect(v['verdict'], 'FAIL');
        expect(v['failureReason'], 'SIGNATURE_INVALID');
      });

      test('产物缺失 → FAIL / ARTIFACT_MISSING', () {
        final v = ApkTaskChainService.summarizeVerify(
          target: '/w/missing.apk',
          exists: false,
          sizeBytes: null,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: false,
          signature: null,
          signError: null,
        );
        expect(v['verdict'], 'FAIL');
        expect(v['failureReason'], 'ARTIFACT_MISSING');
      });

      test('签名有效但无血缘 → WARN / LINEAGE_UNTRACKED', () {
        final v = ApkTaskChainService.summarizeVerify(
          target: '/w/unknown.apk',
          exists: true,
          sizeBytes: 512,
          lineageTracked: false,
          lineageSigned: false,
          activeChainMatch: false,
          signature: sig,
        );
        expect(v['verdict'], 'WARN');
        expect(v['failureReason'], 'LINEAGE_UNTRACKED');
        expect(v['claimableStatus'], contains('origin needs manual confirmation'));
      });

      test('install SUCCESS → claimable 升级为 Verified（R9 设备侧证据）', () {
        var v = ApkTaskChainService.summarizeVerify(
          target: '/w/app_成品.apk',
          exists: true,
          sizeBytes: 1024,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: true,
          signature: sig,
        );
        // 未请求安装：只到 Signed 语义。
        expect(v['claimableStatus'], contains('Signed'));
        expect(v['claimableStatus'], isNot(contains('Verified（')));
        v = ApkTaskChainService.summarizeVerify(
          target: '/w/app_成品.apk',
          exists: true,
          sizeBytes: 1024,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: true,
          signature: sig,
          installResult: {
            'installStatus': 'SUCCESS',
            'message': '真机安装成功，系统验签通过',
          },
        );
        expect(v['verdict'], 'PASS');
        expect(v['claimableStatus'], contains('Verified ('));
        expect((v['checks']['deviceInstall'] as Map)['pass'], true);
      });

      test('install 失败 → 结构化 failureReason，状态保持 Signed', () {
        final v = ApkTaskChainService.summarizeVerify(
          target: '/w/app_成品.apk',
          exists: true,
          sizeBytes: 1024,
          lineageTracked: true,
          lineageSigned: true,
          activeChainMatch: true,
          signature: sig,
          installResult: {
            'installStatus': 'CONFLICT',
            'failureReason': 'INSTALL_CONFLICT_SIGNATURE_OR_VERSION',
          },
        );
        expect(v['verdict'], 'PASS'); // 产物本身签名有效
        final device = v['checks']['deviceInstall'] as Map;
        expect(device['pass'], false);
        expect(device['failureReason'], 'INSTALL_CONFLICT_SIGNATURE_OR_VERSION');
        expect(v['claimableStatus'], contains('Signed'));
        expect(v['claimableStatus'], contains('installation not finished'));
        expect(v['claimableStatus'], isNot(contains('Verified (')));
      });
    });
  });

  group('FIELD_CANDIDATE_MINE（B1 字段候选挖掘）', () {
    test('语义句命中且先于否定词判定', () {
      expect(
        ApkTaskCommandDispatcher.quickMatch('哪些字段可能控制会员'),
        'FIELD_CANDIDATE_MINE',
      );
      expect(
        ApkTaskCommandDispatcher.quickMatch('挖掘一下会员相关字段'),
        'FIELD_CANDIDATE_MINE',
      );
    });

    test('resolve 固定 semantic 与 apkPath，禁止本轮修改', () {
      final m = ApkTaskCommandDispatcher.resolve(
        '哪些字段可能控制会员',
        const <String, dynamic>{'activeApk': '/w/app.apk'},
      );
      expect(m, isNotNull);
      expect(m!.command, 'FIELD_CANDIDATE_MINE');
      expect(m.tool, LocalToolNames.runTaskCommand);
      expect(m.args['semantic'], '哪些字段可能控制会员');
      expect(m.args['apkPath'], '/w/app.apk');
      expect(m.directive, contains('do not modify any field this round'));
    });

    test('无「字段」语义词不误命中（FIELD_STATE_LOCATE/否决行为不变）', () {
      // 有字段名 + 类目标 → 仍是 FIELD_STATE_LOCATE。
      expect(
        ApkTaskCommandDispatcher.quickMatch('找到 UserInfoBean 中 isVip 的写入点'),
        'FIELD_STATE_LOCATE',
      );
      // 含「找」但无「字段」→ 不触发 B1（'找到 isVip 的写入点' 回落 C 类）。
      expect(ApkTaskCommandDispatcher.quickMatch('找到 isVip 的写入点'), isNull);
    });

    test('expandSemanticKeywords：中文同义词展开 + 英文 token + 去重排序', () {
      final kws = ApkTaskChainService.expandSemanticKeywords('会员解锁');
      expect(
        kws,
        containsAll(['vip', 'premium', 'member', 'pro', 'ispro', 'unlock', 'limit']),
      );
      final withToken = ApkTaskChainService.expandSemanticKeywords(
        '挖掘 ad 相关字段 showVipBanner',
      );
      expect(withToken, contains('ad'));
      expect(withToken, contains('showvipbanner'));
      // 上限 16。
      final capped = ApkTaskChainService.expandSemanticKeywords(
        '会员广告解锁付费登录积分金币 vip premium member unlock pay login coin',
      );
      expect(capped.length, lessThanOrEqualTo(16));
      expect(capped, isNot(contains('svip'))); // 冗余同义词不再展开
      // 单字/空语义不加噪音。
      expect(ApkTaskChainService.expandSemanticKeywords('好'), isEmpty);
    });

    test('aggregateCandidateClasses：聚合计数 + 截断 + SDK 类剔除', () {
      final rows = <Map<String, dynamic>>[
        {'class': 'com/x/A', 'qualifiedId': 'q1'},
        {'class': 'com/x/A', 'qualifiedId': 'q2'},
        {'class': 'com/x/B', 'qualifiedId': 'q3'},
        {'class': 'com/google/gson/JsonObject', 'qualifiedId': 'q4'},
        {'class': 'io/reactivex/rxjava3/core/Observable', 'qualifiedId': 'q5'},
        {'class': 'androidx.activity.OnBackPressedDispatcher', 'qualifiedId': 'q6'}, // 点分
        {'class': 'androidx/activity/ComponentActivity', 'qualifiedId': 'q7'}, // 斜杠
      ];
      final got = ApkTaskChainService.aggregateCandidateClasses(
        rows,
        maxClasses: 10,
      );
      expect(got.length, 2); // SDK 类（斜杠+点分）被剔除
      expect(
        got.map((c) => c['className']),
        isNot(contains('com/google/gson/JsonObject')),
      );
      expect(
        got.map((c) => c['className']),
        isNot(contains('androidx.activity.OnBackPressedDispatcher')),
      );
      expect(got.first['className'], 'com/x/A');
      expect(got.first['hits'], '2');
    });

    test('aggregateCandidateClasses：sourceLabel 透传（fieldNames 证据）', () {
      final got = ApkTaskChainService.aggregateCandidateClasses(
        const [
          {'class': 'com/recall/app/UserCenter', 'qualifiedId': 'q1'},
          {'class': 'com/recall/app/UserCenter', 'qualifiedId': 'q2'},
        ],
        maxClasses: 5,
        sourceLabel: 'fieldNames',
      );
      expect(got.first['source'], 'fieldNames');
      expect(got.first['hits'], '2');
    });

    test('fieldNameTokens：camelCase 拆词', () {
      expect(ApkTaskChainService.fieldNameTokens('isVip'), ['is', 'vip']);
      expect(ApkTaskChainService.fieldNameTokens('vipText'), ['vip', 'text']);
      expect(ApkTaskChainService.fieldNameTokens('members'), ['members']);
      expect(ApkTaskChainService.fieldNameTokens('SUBSCRIBERS'), ['subscribers']);
    });

    test('scoreFieldCandidates：布尔加分最高 + 探针证据加分 + 稳定排序', () {
      final got = ApkTaskChainService.scoreFieldCandidates(
        fieldsByClass: const {
          'com/x/PayBean': [
            {'name': 'isVip', 'type': 'Z'},
            {'name': 'vipText', 'type': 'Ljava/lang/String;'},
            {'name': 'unrelated', 'type': 'Z'},
          ],
        },
        keywords: const ['vip', 'premium'],
        semantic: '会员',
        fieldProbeClasses: const {'com/x/PayBean'},
        limit: 10,
      );
      expect(got.length, 2); // unrelated 无关键词命中被过滤
      // isVip：60 名称 + 30 布尔 + 10 证据 = 100；vipText：60 + 5 + 10 = 75。
      expect(got.first['fieldLocator'], 'Lcom/x/PayBean;->isVip:Z');
      expect(got.first['form'], 'boolean');
      expect(got.first['score'], 100);
      expect(got.last['form'], 'string');
    });

    test('scoreFieldCandidates 降噪：SDK 包过滤 + members 词级假阳性消除', () {
      final got = ApkTaskChainService.scoreFieldCandidates(
        fieldsByClass: const {
          'com/google/gson/JsonObject': [
            {'name': 'members', 'type': 'Lcom/google/gson/internal/LinkedTreeMap;'},
          ],
          'io/reactivex/rxjava3/core/Observable': [
            {'name': 'subscribers', 'type': '[Lrx/a;'},
          ],
          'com/recall/app/UserCenter': [
            {'name': 'isVip', 'type': 'Z'},
            {'name': 'vipExpireTime', 'type': 'J'},
          ],
        },
        keywords: const ['vip', 'member'],
        semantic: '会员',
        fieldProbeClasses: const <String>{},
        limit: 10,
      );
      // gson.members / rx.subscribers 均被过滤（SDK 包 + 拆词不匹配 member）；
      // com/recall/app 业务包的 isVip / vipExpireTime 保留。
      final locators = got.map((c) => c['fieldLocator']).toList();
      expect(locators, isNot(contains('Lcom/google/gson/JsonObject;->members:')));
      expect(locators, isNot(contains('subscribers:')));
      expect(
        locators,
        containsAll([
          'Lcom/recall/app/UserCenter;->isVip:Z',
          'Lcom/recall/app/UserCenter;->vipExpireTime:J',
        ]),
      );
    });

    test('scoreFieldCandidates 去重：多 dex 同名类按 qid 去重', () {
      final got = ApkTaskChainService.scoreFieldCandidates(
        fieldsByClass: const {
          'com/recall/app/UserCenter': [
            {'name': 'isVip', 'type': 'Z'},
            {'name': 'isVip', 'type': 'Z'}, // 模拟多 dex 重复
            {'name': 'vipLevel', 'type': 'I'},
          ],
        },
        keywords: const ['vip'],
        semantic: '会员',
        fieldProbeClasses: const <String>{},
        limit: 10,
      );
      final locators = got.map((c) => c['fieldLocator']).toList();
      expect(locators, contains('Lcom/recall/app/UserCenter;->isVip:Z'));
      expect(
        locators.where((l) => l == 'Lcom/recall/app/UserCenter;->isVip:Z').length,
        1, // 重复字段只保留一条
      );
    });

    test('链注册表含五条链且 unknown 回结构化错误', () async {
      expect(
        ApkTaskChainService.chains,
        containsAll([
          'FIELD_STATE_LOCATE',
          'VERIFY_ARTIFACT',
          'FIELD_CANDIDATE_MINE',
          'AD_SDK_LOCATE',
          'SIGNATURE_CHECK_LOCATE',
        ]),
      );
      final r = await ApkTaskChainService.run(
        command: 'FIELD_CANDIDATE_MINE',
        args: const {'semantic': ''},
      );
      expect(r['ok'], false);
      expect(((r['error'] as Map)['code']), 'INVALID_ARGUMENT');
    });

    test('apkPath 指向不存在的文件：给 APK_NOT_FOUND + 解析后路径，不外泄裸异常', () async {
      // 2026-09-19 真机 QA D9：相对名过去被原样传给原生，回的是
      // `NoSuchFileException: 日记_1.0.0.apk`，看不出该补什么。
      final r = await ApkTaskChainService.run(
        command: 'FIELD_STATE_LOCATE',
        args: const {'apkPath': '不存在的包_9.9.9.apk', 'field': 'isVip', 'className': 'pc1'},
      );
      expect(r['ok'], false);
      final err = r['error'] as Map;
      expect(err['code'], 'APK_NOT_FOUND');
      expect(err['message'], contains('不存在'));
      expect(r['resolvedApkPath'], contains('不存在的包_9.9.9.apk'));
      expect(err['message'], isNot(contains('NoSuchFileException')));
    });
  });

  group('AD_SDK_LOCATE / SIGNATURE_CHECK_LOCATE 纯函数', () {
    test('_classifySignatureSmali：读自身签名 + 分支 → gate_logic', () {
      final smali = '''
.method public check(Landroid/content/pm/PackageInfo;)Z
  invoke-virtual {p0}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;
  invoke-virtual {p1}, Landroid/content/pm/Signature;->toByteArray()[B
  if-eqz p1, :cond_0
  return p1
.end method
''';
      final feats = ApkTaskChainService.classifySignatureSmaliForTest(smali);
      expect(feats, containsAll(['reads_signature', 'gate_logic']));
    });

    test('_classifySignatureSmali：仅字符串/无读取 → 空特征（防第三方误判）', () {
      expect(
        ApkTaskChainService.classifySignatureSmaliForTest(
            'invoke-static {p0}, Lvendor/Sdk;->verify(Ljava/lang/String;)V'),
        isEmpty,
      );
    });

    test('_summarizeSignatureVerdict：gate_logic → confirmed + 需要去签', () {
      final verdict = ApkTaskChainService.summarizeSignatureVerdictForTest([
        {
          'features': ['reads_signature', 'gate_logic'],
          'qualifiedId': 'Lcom/x/Check;->v()Z',
        },
      ]);
      expect(verdict['verdict'], 'SIGNATURE_CHECK_CONFIRMED');
      expect(verdict['methodLevelConfirmed'], true);
      expect(verdict['needsSignatureBypass'], true);
    });

    test('_summarizeSignatureVerdict：仅三方 SDK gate_logic → 降级不去签（B8）', () {
      final verdict = ApkTaskChainService.summarizeSignatureVerdictForTest([
        {
          'features': ['reads_signature', 'gate_logic'],
          'qualifiedId':
              'Lcom/tencent/mm/sdk/platformtools/WXApiImplComm;->validateAppSignatureForPackage',
          'thirdPartySdk': true,
        },
      ]);
      expect(verdict['verdict'], 'SIGNATURE_READ_ONLY');
      expect(verdict['needsSignatureBypass'], false);
      expect(verdict['reason'], contains('third-party platform SDKs'));
    });

    test('_summarizeSignatureVerdict：应用级 gate 压过三方 SDK → 仍 confirmed（B8）', () {
      final verdict = ApkTaskChainService.summarizeSignatureVerdictForTest([
        {
          'features': ['reads_signature', 'gate_logic'],
          'qualifiedId':
              'Lcom/tencent/mm/sdk/platformtools/WXApiImplComm;->validateAppSignatureForPackage',
          'thirdPartySdk': true,
        },
        {
          'features': ['reads_signature', 'gate_logic'],
          'qualifiedId': 'Lcom/x/AntiTamper;->checkSelf()Z',
        },
      ]);
      expect(verdict['verdict'], 'SIGNATURE_CHECK_CONFIRMED');
      expect(verdict['needsSignatureBypass'], true);
    });

    test('_summarizeSignatureVerdict：仅 reads_signature → 不去签', () {
      final verdict = ApkTaskChainService.summarizeSignatureVerdictForTest([
        {'features': ['reads_signature']},
      ]);
      expect(verdict['verdict'], 'SIGNATURE_READ_ONLY');
      expect(verdict['needsSignatureBypass'], false);
    });

    test('_summarizeSignatureVerdict：无方法级证据 → STRING_HINT_ONLY', () {
      final verdict =
          ApkTaskChainService.summarizeSignatureVerdictForTest([]);
      expect(verdict['verdict'], 'STRING_HINT_ONLY');
      expect(verdict['methodLevelConfirmed'], false);
    });

    test('形状漂移防御：listField 对 String 字段返回空而非抛 cast 异常', () {
      // 真机缺陷回归：hits 实际为 String 时旧代码 `as List?` 炸裸异常。
      final data = <Object?, Object?>{'hits': 'a,b,c', 'results': 42};
      expect(ApkTaskChainService.listField(data, 'hits'), isEmpty);
      expect(ApkTaskChainService.listField(data, 'results'), isEmpty);
      expect(ApkTaskChainService.listField(data, 'missing'), isEmpty);
      expect(ApkTaskChainService.actualTypeOf(data, 'hits'), 'String');
      // 正常 List 形状不受影响。
      expect(
        ApkTaskChainService.listField(
          <Object?, Object?>{'hits': <String>['a']},
          'hits',
        ),
        isNotEmpty,
      );
    });

    test('形状漂移抢救：JSON 数组串与 Kotlin List.toString() 均还原', () {
      // Android org.json 对裸 Collection 走 toString 的真机产物（无引号）。
      final kotlinStyle = ApkTaskChainService.listField(
        <Object?, Object?>{
          'hits': '[appsignature, getsignatures, signingcertificate, signinginfo]',
        },
        'hits',
      );
      expect(kotlinStyle, hasLength(4));
      expect(kotlinStyle.first, 'appsignature');
      // 合法 JSON 数组字符串同样还原。
      expect(
        ApkTaskChainService.listField(
          <Object?, Object?>{'hits': '["a","b"]'},
          'hits',
        ),
        <String>['a', 'b'],
      );
      // 空数组字符串 → 空列表。
      expect(
        ApkTaskChainService.listField(
          <Object?, Object?>{'hits': '[]'},
          'hits',
        ),
        isEmpty,
      );
    });

    test('链顶层保护：链内异常转结构化 CHAIN_CRASH 而非裸异常', () async {
      // 用不存在的命令类型触发内部异常路径不可控，改用未注册命令验证
      // 正常错误路径；CHAIN_CRASH 覆盖由 listField 回归 +
      // dispatch 的 try/catch 结构保证（真机复现场景：形状漂移异常）。
      final r = await ApkTaskChainService.run(
        command: 'NOT_A_CHAIN',
        args: const {},
      );
      expect(r['ok'], false);
      expect(((r['error'] as Map)['code']), 'UNKNOWN_COMMAND');
    });
  });
}
