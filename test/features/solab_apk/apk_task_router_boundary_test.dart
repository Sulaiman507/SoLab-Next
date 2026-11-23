import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';
import 'package:solab/features/solab_apk/services/apk_task_router.dart';

/// 边界按钮 + 轨道自选（2026-11-24）：route_task 返回轨道菜单 + 关键字建议，
/// 模型按目标自选轨道（track 参数）；用户边界压过关键字判定。
void main() {
  test('trackMenu lists every track including the Basic analysis fallback', () {
    final result = ApkTaskRouter.route('帮我看看这个 APK');
    final menu = List<Map<String, dynamic>>.from(result['trackMenu'] as List);
    final names = menu.map((track) => track['name']).toList();
    expect(names, contains('Reverse engineering & obfuscation locating'));
    expect(names, contains('Signature & verification'));
    expect(names, contains('Basic analysis'));
    expect(menu.length, greaterThanOrEqualTo(14));
    expect(result['trackSelection'], 'suggested');
  });

  test('model-selected track wins over the keyword suggestion', () {
    final result = ApkTaskRouter.route(
      '去掉开屏广告',
      track: 'Reverse engineering & obfuscation locating',
    );
    final tracks = List<Map<String, dynamic>>.from(result['tracks'] as List);
    expect(
      tracks.single['name'],
      'Reverse engineering & obfuscation locating',
    );
    expect(result['trackSelection'], 'model');
  });

  test('unknown track name falls back to the keyword suggestion', () {
    final result = ApkTaskRouter.route('去掉开屏广告', track: 'No such track');
    final tracks = List<Map<String, dynamic>>.from(result['tracks'] as List);
    expect(tracks.single['skill'], 'apk_ad_review');
    expect(result['trackSelection'], 'suggested');
  });

  test('track name matching ignores case and surrounding spaces', () {
    final result = ApkTaskRouter.route(
      '去掉开屏广告',
      track: '  basic ANALYSIS  ',
    );
    final tracks = List<Map<String, dynamic>>.from(result['tracks'] as List);
    expect(tracks.single['name'], 'Basic analysis');
    expect(result['trackSelection'], 'model');
  });

  test(
    'boundary override read-only forces analyzeOnly even for a modify goal',
    () {
      final result = ApkTaskRouter.route(
        '去掉广告并重新打包签名',
        boundaryOverride: ApkExecutionMode.analyzeOnly,
      );
      expect(result['executionMode'], 'analyzeOnly');
      expect(result['allowedBoundary'] as String, contains('boundary button'));
    },
  );

  test('boundary override modify forces modify even for an analysis goal', () {
    final result = ApkTaskRouter.route(
      '分析这个 APK 的会员检测',
      boundaryOverride: ApkExecutionMode.modify,
    );
    expect(result['executionMode'], 'modify');
  });

  test('without a boundary the keyword mode still decides', () {
    final modify = ApkTaskRouter.route('去掉广告并重新打包签名');
    expect(modify['executionMode'], 'modify');
    final analyze = ApkTaskRouter.route('分析这个 APK 的会员检测');
    expect(analyze['executionMode'], 'analyzeOnly');
  });

  test('Chinese keywords still trigger their tracks', () {
    final ad = ApkTaskRouter.route('去掉开屏广告');
    final tracks = List<Map<String, dynamic>>.from(ad['tracks'] as List);
    expect(tracks.map((t) => t['name']), contains('Ad handling'));
  });
}
