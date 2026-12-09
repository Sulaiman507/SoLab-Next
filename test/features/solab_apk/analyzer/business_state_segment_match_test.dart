import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/analyzer/analyzer_api.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_gateway_impl.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_index.dart';

/// 真机回归：`analyze_business_state` 噪声候选。
///
/// 事故形态（真机实测）：
///   query=analyze_business_state(isProxy, vip)
///   → sufficiency=COMPLETE, stop_reason=writer_confirmed, score=0.95
///   → top candidate: Lanet/channel/session/TnetSpdySession;->connect()V
///
/// 根因：`ispro` 是 `isproxy` 的裸子串，原 `name.contains(filter)` 让
/// 腾讯网络栈字段 `SessionStatistic;->isProxy:I` 被判为会员敏感字段，
/// 再被 `_businessFieldScore` 的 `:I` 后缀 +1000 抬到第一位，最后以
/// 0.95 + HIGH + writer_confirmed 呈现——把网络层连接方法伪装成业务
/// 状态写入方。
///
/// 本组用例锁定分段匹配语义，确保 `isProxy` 不再命中 `ispro`。
void main() {
  group('业务字段名分段匹配（isProxy 假阳性回归锁）', () {
    // 命中语义：exact = 整名/整段全等；partial = 弱命中；null = 不命中。
    test('短关键词 ispro 对 isProxy 至多 partial，绝无 exact', () {
      // 事故字段本体：分段为 [is, proxy]，与 ispro 无段对齐——
      // 不得判为 exact（旧实现裸子串匹配判 exact，才推出 0.95 假置信）。
      final isProxyMatch =
          DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
            'isProxy',
            'ispro',
          );
      expect(
        isProxyMatch,
        isNot('exact'),
        reason: 'ispro 是 isproxy 的裸子串，分段后 [is, proxy] 无 ispro 段',
      );
      // 当前实现归为 partial（拼接包含）→ 调用方据此降置信。
      expect(isProxyMatch, 'partial');
      for (final name in <String>['isProtected', 'isProduct', 'isPromise']) {
        expect(
          DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
            name,
            'ispro',
          ),
          isNot('exact'),
          reason: '$name 不得被判为精确命中 ispro',
        );
      }
      // 对照：真敏感字段仍须 exact——不能因修假阳性而漏真阳性。
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'isPro',
          'ispro',
        ),
        'exact',
      );
    });

    test('驼峰段边界命中：vip 命中 isVip / vipLevel / userVipFlag', () {
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'isVip',
          'vip',
        ),
        'exact',
      );
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vipLevel',
          'vip',
        ),
        'exact',
      );
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'userVipFlag',
          'vip',
        ),
        'exact',
      );
      // 反例：不含独立 vip 段。
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vipers',
          'vip',
        ),
        'partial',
        reason: 'vipers 是单段，无 vip 整段对齐 → 降级为 partial',
      );
    });

    test('多段拼接命中：viplevel 命中 vipLevel，不命中 vipLength', () {
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vipLevel',
          'viplevel',
        ),
        'exact',
      );
      // vipLength 分段 [vip, length]：无 viplevel 段对齐，但含 vip 段
      // → 归 partial（降置信），绝不 exact。
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vipLength',
          'viplevel',
        ),
        isNot('exact'),
      );
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vipExpireTime',
          'vipexpiretime',
        ),
        'exact',
      );
    });

    test('下划线/数字边界同样生效', () {
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'user_vip_level',
          'vip',
        ),
        'exact',
      );
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength(
          'vip2Level',
          'viplevel',
        ),
        isNot('exact'),
        reason: '数字拆段后为 [vip, 2, level]，拼接是 vip2level 而非 viplevel',
      );
    });

    test('空 filter 视为 wildcard（不做过滤）', () {
      expect(
        DefaultAnalyzerGateway.debugBusinessKeywordMatchStrength('anything', ''),
        'wildcard',
      );
    });
  });

  group('analyze_business_state 空索引语义（降级来源必须显式）', () {
    test('内存索引为空 → stop_reason=index_unavailable，不谎报 writer_not_found', () async {
      final index = AnalyzerIndex(apkId: 'unbound');
      final gateway = DefaultAnalyzerGateway(index: index);

      final biz = await gateway.analyzeBusinessState(
        targetKeyword: 'isProxy',
        domain: 'vip',
      );

      expect(biz.sufficiency, Sufficiency.insufficient);
      // 关键：空索引不得报 writer_not_found（那暗示"扫过了、真没有"）。
      expect(biz.stopReason, 'index_unavailable');
      expect(biz.primaryCandidates, isEmpty);
      // 且必须给出**有意义的**恢复路径：不是"重建索引"（按需模式本就不建），
      // 而是换搜索通道交叉确认。
      expect(
        biz.nextActions.any((a) => a.tool == 'dex_search'),
        isTrue,
        reason: '字段模块未召回时应引导 dex_search 交叉确认',
      );
      // The unbound-analyzer reason string is English in product
      // (analyzer_gateway_impl.dart); assert its stable prefix.
      expect(
        biz.uncertainties.any(
          (u) => (u as Map)['reason'].toString().contains(
            'not bound to any APK',
          ),
        ),
        isTrue,
      );
    });
  });

  group('find_field_usage 空结果不得报 COMPLETE（R5）', () {
    test('无引用时 sufficiency=INSUFFICIENT 且 stop_reason 区分 unbound', () async {
      final index = AnalyzerIndex(apkId: 'unbound');
      final gateway = DefaultAnalyzerGateway(index: index);

      final usage = await gateway.findFieldUsage(
        fieldLocator: 'dex_field:Lanet/channel/statist/SessionStatistic;->isProxy:I',
      );

      // R5 修复前：native_xref 通道空结果会返回 COMPLETE + score 0.0，
      // 让下游把"没找到"读成"已查清"。
      expect(usage.sufficiency, Sufficiency.insufficient);
      expect(usage.score, 0);
      expect(usage.stopReason, 'no_refs_unbound');
      expect(usage.primaryCandidates, isEmpty);
    });
  });
}
