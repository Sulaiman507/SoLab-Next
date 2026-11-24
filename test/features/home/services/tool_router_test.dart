import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/task_router.dart';
import 'package:solab/features/home/services/tool_router.dart';

void main() {
  group('ToolRouter', () {
    test('APK 路由把自由编排和冲突裁决交给 Agent', () {
      final route = TaskRouter.route('分析 APK 中的混淆会员逻辑');

      expect(route['decisionPolicy']['mode'], 'evidence_driven_composition');
      expect(route['evidenceRoutes'], isNotEmpty);
      expect(route['conflictPolicy'].join('\n'), contains('precise locator'));
      expect(route['workflow'].join('\n'), contains('candidate probes'));
      expect(route['executionMode'], 'analyzeOnly');
    });

    test('casual 判定：你好/谢谢 是闲聊；带任务词不是', () {
      expect(ToolRouter.isCasualText('你好'), isTrue);
      expect(ToolRouter.isCasualText('谢谢'), isTrue);
      expect(ToolRouter.isCasualText('在吗'), isTrue);
      expect(ToolRouter.isCasualText('好的'), isTrue);
      expect(ToolRouter.isCasualText('帮我分析这个apk'), isFalse);
      expect(ToolRouter.isCasualText('查一下文件'), isFalse);
      expect(ToolRouter.isCasualText('修改目标'), isFalse);
      // 过长消息不算闲聊
      expect(ToolRouter.isCasualText('你好，这是一段明显超过二十四字符限制的聊天消息哦'), isFalse);
    });

    test('schema 懒加载：非关键工具不带完整 parameters，关键工具保留', () {
      expect(ToolRouter.isSchemaCritical('ask_user_input_v0'), isTrue);
      expect(ToolRouter.isSchemaCritical('smali_read'), isTrue);
      expect(ToolRouter.isSchemaCritical('get_solab_tool_map'), isTrue);
      expect(ToolRouter.isSchemaCritical('so_patch_into_apk'), isTrue);
      expect(ToolRouter.isSchemaCritical('signature_bypass'), isTrue);
      expect(ToolRouter.isSchemaCritical('apk_rebuild'), isTrue);
      expect(ToolRouter.isSchemaCritical('get_time_info'), isFalse);
    });
  });

  // 2026-11-24 审计 M4：分层选集（ToolExpansion / resolve / Tier0-3）
  // 已是死代码并删除——本组只保留仍在用的意图分类与路由恢复断言。
  group('ToolRouter 意图分类与路由恢复', () {
    test('route_task 的明确轨道优先于结果中的会员等描述词', () {
      expect(
        ToolRouter.resolveTrackFromText(
          '{"track":"dex_native","target":"会员逻辑"}',
        ),
        ToolTrack.dexNative,
      );
    });

    test('会员文字本身不再猜测 Flutter 轨道', () {
      expect(ToolRouter.resolveTrackFromText('会员状态需要先分析'), isNull);
    });

    test('clipboard_tool 等含 lib 子串的文本不误判 SO 轨', () {
      // 回归锁（2026-09-15）：旧实现 text.contains('lib') 会把
      // clipboard_tool / library 等无关文本误判进 SO 轨。
      expect(
        ToolRouter.resolveTrackFromText(
          '{"recommendedTools":["clipboard_tool","file"]}',
        ),
        isNot(ToolTrack.soAnalysis),
      );
      expect(
        ToolRouter.resolveTrackFromText('删除第三方 library 引用'),
        isNot(ToolTrack.soAnalysis),
      );
      // 真实 SO 语境信号仍可定轨
      expect(
        ToolRouter.resolveTrackFromText('{"goal":"分析 libfoo.so 的签名校验"}'),
        ToolTrack.soAnalysis,
      );
      expect(
        ToolRouter.resolveTrackFromText('目标在 libs/arm64-v8a 目录'),
        ToolTrack.soAnalysis,
      );
    });

    test('意图分类：apk_task vs chat', () {
      expect(ToolRouter.isApkTaskIntent('帮我分析这个 apk 去广告'), isTrue);
      expect(ToolRouter.isApkTaskIntent('解锁会员'), isTrue);
      expect(ToolRouter.isApkTaskIntent('查 FLAG_SECURE'), isTrue);
      expect(ToolRouter.isApkTaskIntent('你好'), isFalse);
      expect(ToolRouter.isApkTaskIntent('今天天气怎么样'), isFalse);
    });

    test('有效路由在非闲聊消息中恢复 APK 工具集', () {
      expect(
        ToolRouter.shouldResumeApkTask(
          hasValidRoute: true,
          userText: 'FLAG_SECURE',
        ),
        isTrue,
      );
      expect(
        ToolRouter.shouldResumeApkTask(hasValidRoute: true, userText: '你好'),
        isFalse,
      );
    });

    test('恢复会话从最后一个有效 route_task 结果续接工具轨道', () {
      final route = ToolRouter.latestValidRouteResult([
        <String, dynamic>{
          'role': 'tool',
          'name': 'route_task',
          'content': '{"track":"flutter_vip"}',
        },
        <String, dynamic>{'role': 'user', 'content': '继续修复写回'},
      ]);

      expect(route, isNotNull);
      expect(ToolRouter.isApkTaskContinuation('继续修复写回'), isTrue);
      expect(ToolRouter.isApkTaskContinuation('今天天气怎么样'), isFalse);
    });

    test('恢复会话忽略无有效轨道的旧问答状态', () {
      expect(
        ToolRouter.latestValidRouteResult([
          <String, dynamic>{
            'role': 'tool',
            'name': 'route_task',
            'content': '{"answerMode":"question"}',
          },
        ]),
        isNull,
      );
    });

    test('常用安全与界面目标会路由到专项审查工具', () {
      final route = TaskRouter.route(
        '分析 APK 的加解密、VPN 和虚拟机检测、截屏录屏、公告弹窗更新、登录和脱壳',
      );

      expect(route['intent'], 'solab_apk');
      expect(
        route['recommendedTools'],
        containsAll(<String>[
          'so_analyze',
          'dex_search',
          'class_outline',
          'dex_xref',
          'smali_read',
        ]),
      );
      final audits = route['featureAudits'] as List<dynamic>;
      expect(
        audits.map((item) => item['name']),
        containsAll(<String>[
          'Crypto implementation review',
          'Environment & screen policy review',
          'UI & login flow review',
          'Hardening & runtime payload review',
        ]),
      );
    });
  });
}
