import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/frida_gadget_sources.dart';
import 'package:solab/features/home/services/frida_readiness.dart';

/// 报告 ⑤ 守护：GitHub 不可达时 `frida(action=install_gadget)` 不能只有一条死路。
///
/// 候选源顺序 = 显式 source（最高优先）→ 内置镜像前缀套官方地址 → 官方地址。
/// **安全性不靠源可信**：所有源下载下来的文件都过同一个钉死 sha256（Kotlin 侧校验）。
void main() {
  test('默认候选：内置镜像在前，官方地址兜底且不重复', () {
    final list = FridaGadgetSources.resolve();
    expect(list, hasLength(FridaGadgetSources.mirrorPrefixes.length + 1));
    expect(list.last, FridaGadgetSources.canonicalUrl);
    for (final prefix in FridaGadgetSources.mirrorPrefixes) {
      expect(list, contains('$prefix${FridaGadgetSources.canonicalUrl}'));
    }
    expect(list.toSet().length, list.length, reason: '不能有重复候选');
  });

  test('显式 source 是完整 URL：排在最前，不套前缀', () {
    final list = FridaGadgetSources.resolve(
      source: 'https://my.mirror.example/gadget.xz',
    );
    expect(list.first, 'https://my.mirror.example/gadget.xz');
    expect(list, contains(FridaGadgetSources.canonicalUrl));
  });

  test('显式 source 以 / 结尾：按镜像前缀拼官方地址', () {
    final list = FridaGadgetSources.resolve(source: 'https://my.mirror.example/');
    expect(
      list.first,
      'https://my.mirror.example/${FridaGadgetSources.canonicalUrl}',
    );
  });

  test('显式 source 与内置重复时去重', () {
    final pinned = FridaGadgetSources.canonicalUrl;
    final list = FridaGadgetSources.resolve(source: pinned);
    expect(list.where((url) => url == pinned), hasLength(1));
  });

  test('空/空白 source 不产生空 URL', () {
    for (final raw in const <String?>['', '   ', null]) {
      final list = FridaGadgetSources.resolve(source: raw);
      expect(list.every((url) => url.trim().isNotEmpty), isTrue);
      expect(list, isNotEmpty);
    }
  });

  test('可注入自定义镜像列表（便于按环境调整顺序）', () {
    final list = FridaGadgetSources.resolve(
      mirrors: const <String>['https://only.example/'],
    );
    expect(list, hasLength(2));
    expect(list.first, 'https://only.example/${FridaGadgetSources.canonicalUrl}');
  });

  _readiness();
}

/// ⑤-c：两侧（设备侧 gadget / 沙盒侧客户端）必须能一句话说清缺哪一侧、下一步做什么。
void _readiness() {
  group('Frida 两侧组合诊断', () {
    test('两侧都缺 → need_both，且不谎报可用', () {
      final d = FridaReadiness.diagnose(
        gadgetPresent: false,
        sandboxDriverAvailable: false,
      );
      expect(d['verdict'], FridaReadiness.verdictNeedBoth);
      expect((d['nextActions'] as List), hasLength(3));
    });

    test('只有客户端（rootfs 装了 python frida）→ 仍判 need_gadget，并点明不能互替', () {
      final d = FridaReadiness.diagnose(
        gadgetPresent: false,
        sandboxDriverAvailable: true,
        clientVersion: '17.20.0',
      );
      expect(d['verdict'], FridaReadiness.verdictNeedGadget);
      expect(d['sandboxClientVersion'], '17.20.0');
      expect(d['summary'], contains('cannot replace it'));
      expect(((d['sides'] as Map)['note']).toString(), contains('The two sides are independent'));
      expect((d['nextActions'] as List).join(' '), contains('localPath'));
    });

    test('只有 gadget → need_sandbox，但明确指出宿主侧仍可用', () {
      final d = FridaReadiness.diagnose(
        gadgetPresent: true,
        sandboxDriverAvailable: false,
      );
      expect(d['verdict'], FridaReadiness.verdictNeedSandbox);
      expect(d['summary'], contains('inject'));
      expect(d.containsKey('nextActions'), isTrue);
    });

    test('两侧就绪 → ready，不给多余的 nextActions', () {
      final d = FridaReadiness.diagnose(
        gadgetPresent: true,
        sandboxDriverAvailable: true,
        clientVersion: '17.20.0',
      );
      expect(d['verdict'], FridaReadiness.verdictReady);
      expect(d.containsKey('nextActions'), isFalse);
      expect(d['summary'], contains('Both sides ready'));
    });
  });
}
