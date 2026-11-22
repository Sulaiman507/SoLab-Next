import 'frida_gadget_sources.dart';

/// Frida 两侧就绪度的**组合诊断**（报告 ⑤-c）。
///
/// 真机实测的坑：测试者按提示在 rootfs 里 `pip install --break-system-packages
/// frida` 装上了 17.20.0 客户端，然后发现链路还是不通——因为**这是两条独立的链路**：
///
///  - **设备侧 gadget**（宿主）：`frida(action=install_gadget)` 下载并校验的那段
///    `.so`，注入目标 APK 后，目标进程才会监听 127.0.0.1:27042。没有它，运行期
///    动作无从连起。
///  - **沙盒侧 python 客户端**（rootfs）：`open/hook/call/read/backtrace/close`
///    的执行器，连的是上面那个监听端口。
///
/// 装客户端不会得到 gadget，反之亦然。过去 `status` 只分别回报两侧状态，没有一句
/// 话把「缺哪一侧、下一步做什么」讲清楚，于是出现「按指引装完还是不能用」。
abstract final class FridaReadiness {
  FridaReadiness._();

  /// 就绪度判定（`verdict`）。
  static const String verdictReady = 'ready';
  static const String verdictNeedGadget = 'need_gadget';
  static const String verdictNeedSandbox = 'need_sandbox';
  static const String verdictNeedBoth = 'need_both';

  /// 组合诊断。纯函数（不碰通道/文件系统），便于单测。
  ///
  /// [clientVersion] 来自沙盒驱动的 `clientStatus()`（拿不到传 null）。
  /// [archivePresent]（F-46，2026-10-04）：安装归档（.xz）已在本地——此时
  /// 「去下载」是错的指引，应直接 install_gadget(localPath=归档)。
  /// [pinnedVersion]：与 [clientVersion] 做 major.minor 比对，错配给 versionSkew。
  static Map<String, Object?> diagnose({
    required bool gadgetPresent,
    required bool sandboxDriverAvailable,
    String? clientVersion,
    String? gadgetSha256,
    bool archivePresent = false,
    String? pinnedVersion,
  }) {
    final verdict = switch ((gadgetPresent, sandboxDriverAvailable)) {
      (true, true) => verdictReady,
      (false, true) => verdictNeedGadget,
      (true, false) => verdictNeedSandbox,
      (false, false) => verdictNeedBoth,
    };
    // F-46：版本错配警告（pinned gadget vs 沙盒客户端），major.minor 不同即提示。
    String mm(String v) => v.split(RegExp(r'[.\-+]')).take(2).join('.');
    final pinned = (pinnedVersion ?? '').trim();
    final client = (clientVersion ?? '').trim();
    final versionSkew =
        (pinned.isNotEmpty && client.isNotEmpty && mm(pinned) != mm(client))
        ? 'Version mismatch: pinned gadget $pinned vs sandbox python client $client'
              ' (major.minor differ) — the frida protocol may be incompatible; '
              'align both sides to the same version first, '
              'do not assume they can pair up.'
        : null;
    return <String, Object?>{
      'verdict': verdict,
      'gadgetPresent': gadgetPresent,
      'sandboxDriverAvailable': sandboxDriverAvailable,
      if (pinned.isNotEmpty) 'pinnedVersion': pinned,
      if (client.isNotEmpty) 'sandboxClientVersion': client,
      if (gadgetSha256 != null && gadgetSha256.isNotEmpty)
        'gadgetSha256': gadgetSha256,
      if (versionSkew != null) 'versionSkew': versionSkew,
      'archivePresent': archivePresent,
      'sides': const <String, Object?>{
        'deviceGadget':
            'Device side: libfrida-gadget.so injected into the target APK, provided by install_gadget + inject',
        'sandboxClient':
            'Sandbox side: the python frida client in rootfs, handling open/hook/call/read/backtrace/close',
        'note':
            'The two sides are independent: installing the client does not give you the gadget, and installing the gadget does not install the client.',
      },
      'summary': _summaryFor(
        verdict,
        clientVersion: clientVersion,
        archivePresent: archivePresent,
      ),
      if (verdict != verdictReady)
        'nextActions': _actionsFor(verdict, archivePresent: archivePresent),
    };
  }

  static String _summaryFor(
    String verdict, {
    String? clientVersion,
    bool archivePresent = false,
  }) {
    final client = (clientVersion ?? '').isNotEmpty
        ? 'Sandbox python client is already $clientVersion'
        : 'Sandbox python client version unknown';
    return switch (verdict) {
      verdictReady =>
        'Both sides ready: gadget is on the host, $client; proceed with inject → apk_sign → install.',
      verdictNeedGadget =>
        archivePresent
            ? 'Missing **device-side gadget**, but the install archive is already local: just run install_gadget(localPath=<archive path>) '
                  'to extract it — do not download over the network again. Note: $client; the gadget is a separate chain.'
            : 'Missing **device-side gadget** (not installed on the host). Note: the python frida client in rootfs '
                  '($client) cannot replace it — they are two independent chains.',
      verdictNeedSandbox =>
        'Gadget is ready, but the **sandbox is not ready**: runtime actions like open/hook/call need a Linux '
            'environment; the host-side inject / apk_sign are unaffected and can be used now.',
      _ =>
        'Both sides missing: install the device-side gadget first, then the Linux sandbox (order does not matter, but both are needed).',
    };
  }

  static List<String> _actionsFor(
    String verdict, {
    bool archivePresent = false,
  }) => switch (verdict) {
    verdictNeedGadget =>
      archivePresent
          ? <String>[
              'Archive is already local: frida(action=install_gadget, localPath=<archive.path from the receipt>) extracts it directly',
              'After extracting: frida(action=inject, apkPath=…) → apk_sign → install on the device',
            ]
          : <String>[
              'frida(action=install_gadget): downloads from mirror candidates automatically and verifies sha256',
              'If neither GitHub nor the mirrors are reachable: manually download ${FridaGadgetSources.canonicalUrl.split('/').last} '
                  'then frida(action=install_gadget, localPath=<local .xz>)',
              'Once you have the gadget: frida(action=inject, apkPath=…) → apk_sign → install on the device',
            ],
    verdictNeedSandbox => <String>[
      'Install the Linux environment (rootfs) in "Settings → Workspace", then retry the runtime actions',
      'If you only need a static conclusion, do not wait for the sandbox: inject + apk_sign already produce an installable injected build',
    ],
    _ => <String>[
      'Run frida(action=install_gadget) first (source=mirror or localPath as a fallback)',
      'Then install the Linux sandbox environment to enable runtime actions',
      'Once both sides are ready: inject → apk_sign → install → runtime open/hook',
    ],
  };
}
