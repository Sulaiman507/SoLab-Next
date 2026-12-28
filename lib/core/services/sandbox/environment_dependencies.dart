import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:solab/core/services/sandbox/mirror_service.dart';

import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/providers/environment_provider.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

enum EnvironmentDependency {
  python,
  node,
  git,
  ssh,
  network,
  archive,
  // 2026-10-02 扩展（用户点名「环境预设偏少」，按 APP / 网页 / 服务器开发够用为准）：
  /// 结构化数据处理：jq。
  json,

  /// 代码/文本检索：ripgrep（rg）。
  search,

  /// 本机编译：GCC/G++/make。
  build,

  /// Java/Android 构建与 apksigner 依赖的 JDK。
  java,

  /// 二进制分析：readelf / objdump（SO 与原生库的只读检查用）。
  ///
  /// 评估结论（2026-10-02）：**只收 binutils，不收 llvm**。llvm 包 300MB+，而
  /// SO 的读取/改写我们已有自研管线（so_analyze / so_patch_into_apk），
  /// sandbox 里再装一份 llvm 属于重复投入。
  binutils,
}

enum DependencyStatus { unknown, missing, installed }

enum DependencyFailure { check, install, cancelled }

/// Failure detail for a guest command run through [_run].
///
/// Replaces the bare `StateError('Dependency command failed')`: the exit
/// code, the timeout/cancel/interrupt distinction and the command's
/// output tail are kept so the failure can be shown to the user instead
/// of collapsing into a bare [DependencyFailure] enum value.
class DependencyCommandFailure implements Exception {
  const DependencyCommandFailure({
    this.exitCode,
    this.timeout,
    this.timedOut = false,
    this.cancelled = false,
    this.interrupted = false,
    this.outputTail = '',
  });

  final int? exitCode;
  final Duration? timeout;
  final bool timedOut;
  final bool cancelled;
  final bool interrupted;

  /// Last ~2KB of the command's combined output (stdout + stderr).
  final String outputTail;

  String describe() {
    final buffer = StringBuffer('Dependency command failed');
    if (cancelled) {
      buffer.write(' (cancelled)');
    } else if (timedOut) {
      buffer.write(' (timed out');
      if (timeout != null) buffer.write(' after ${timeout!.inMinutes} min');
      buffer.write(')');
    } else if (interrupted) {
      buffer.write(' (interrupted)');
    } else if (exitCode != null) {
      buffer.write(' (exit code $exitCode)');
    }
    if (outputTail.isNotEmpty) {
      buffer.write('\nLast output:\n$outputTail');
    }
    return buffer.toString();
  }

  @override
  String toString() => describe();
}

/// The pacman database lock is held by a live pacman process: deleting
/// it would corrupt the database, so the run aborts instead (M6).
class PacmanLockBusyException implements Exception {
  const PacmanLockBusyException();

  @override
  String toString() =>
      'pacman database is locked (/var/lib/pacman/db.lck): another '
      'pacman process is still running. Wait for it to finish, then '
      'retry; do not delete the lock while pacman is running.';
}

/// State of the pacman database lock, probed inside the guest (M6).
enum _PacmanLockState { absent, stale, held, unknown }

extension EnvironmentDependencyCommands on EnvironmentDependency {
  String packages({required bool alpine, bool arch = false}) => switch (this) {
    EnvironmentDependency.python =>
      alpine
          ? 'python3 py3-pip py3-virtualenv'
          : arch
          ? 'python python-pip python-virtualenv'
          : 'python3 python3-pip python3-venv',
    EnvironmentDependency.node => 'nodejs npm',
    EnvironmentDependency.git => 'git',
    EnvironmentDependency.ssh =>
      alpine
          ? 'openssh-client-default'
          : arch
          ? 'openssh'
          : 'openssh-client',
    EnvironmentDependency.network => 'curl wget',
    EnvironmentDependency.archive => 'zip unzip',
    EnvironmentDependency.json => 'jq',
    EnvironmentDependency.search => alpine ? 'ripgrep' : 'ripgrep',
    EnvironmentDependency.build =>
      alpine
          ? 'build-base'
          : arch
          ? 'base-devel'
          : 'build-essential',
    EnvironmentDependency.java =>
      alpine
          ? 'openjdk17-jdk'
          : arch
          ? 'jdk17-openjdk'
          : 'default-jdk-headless',
    EnvironmentDependency.binutils => 'binutils',
  };

  String probe({required bool alpine}) => switch (this) {
    EnvironmentDependency.python =>
      'python3 --version && python3 -m pip --version && ${alpine ? 'virtualenv --version' : 'python3 -m venv --help'}',
    EnvironmentDependency.node => 'node --version && npm --version',
    EnvironmentDependency.git => 'git --version',
    EnvironmentDependency.ssh =>
      'ssh -V && command -v scp && command -v sftp && command -v ssh-keygen',
    EnvironmentDependency.network => 'curl --version && wget --version',
    EnvironmentDependency.archive => 'zip -v && unzip -v',
    EnvironmentDependency.json => 'jq --version',
    EnvironmentDependency.search => 'rg --version',
    EnvironmentDependency.build =>
      'gcc --version && g++ --version && make --version',
    EnvironmentDependency.java => 'java -version && javac -version',
    EnvironmentDependency.binutils => 'readelf --version && objdump --version',
  };
}

/// A process-wide installer: leaving the page does not lose progress or start
/// another package transaction. Installed state is probed from the guest.
class EnvironmentDependencies extends ChangeNotifier {
  EnvironmentDependencies({
    required this.runtime,
    required this.env,
    required bool alpine,
    required this.mirrors,
  }) : _defaultAlpine = alpine {
    env.addListener(_environmentChanged);
  }

  final WorkspaceRuntime runtime;
  final EnvironmentProvider env;
  final bool _defaultAlpine;
  bool get alpine =>
      env.state.distro == null ? _defaultAlpine : env.state.distro == 'alpine';
  // Arch Linux ARM is detected as 'archarm' from /etc/os-release (ID),
  // while the catalog entry uses distro 'arch'.
  bool get arch => {'arch', 'archarm'}.contains(env.state.distro);
  bool get supportsPackages =>
      env.state.distro == null ||
      {
        'ubuntu',
        'debian',
        'alpine',
        'arch',
        'archarm',
      }.contains(env.state.distro);
  final MirrorService mirrors;
  MirrorCancelToken? _mirrorCancel;
  final Map<EnvironmentDependency, DependencyStatus> _statuses = {};
  final List<int> _output = [];
  String? _runId;
  bool _cancelled = false;
  bool busy = false;
  EnvironmentDependency? installing;
  EnvironmentDependency? lastInstalled;
  EnvironmentDependency? lastAttempt;
  DependencyFailure? failure;

  /// Diagnostic detail for [failure]: exit code, timeout/cancel
  /// distinction and the failing command's output tail (M8). Null when
  /// the failure carries no detail (e.g. cancelled). Appended to [log]
  /// for installs/system updates, which is what the UI shows.
  String? failureDetails;
  // Full-system upgrade in progress (separate from a single-dependency
  // install so the UI can label it).
  bool systemUpdating = false;
  String get log => utf8.decode(_output, allowMalformed: true);
  DependencyStatus status(EnvironmentDependency dependency) =>
      _statuses[dependency] ?? DependencyStatus.unknown;

  void _environmentChanged() {
    if (env.state.phase != EnvironmentPhase.ready) {
      _statuses.clear();
      lastInstalled = null;
      notifyListeners();
    }
  }

  String get probeScript => [
    for (final dependency in EnvironmentDependency.values)
      'if ( ${dependency.probe(alpine: alpine)} ) >/dev/null 2>&1; then '
          "echo '__kelivo_dep_${dependency.name}=1'; else "
          "echo '__kelivo_dep_${dependency.name}=0'; fi",
  ].join('\n');

  /// Preamble run before every pacman invocation in the guest.
  ///
  /// - Disables pacman's download sandbox: pacman 7 sandboxes downloads
  ///   with Landlock (filesystem) + seccomp (syscalls) and drops to the
  ///   unprivileged `alpm` user, but the Android kernel under PRoot
  ///   supports neither Landlock nor the user switch, so every pacman
  ///   run fails at "Synchronizing package databases..." with
  ///   "Landlock is not supported by the kernel!". `DisableSandbox`
  ///   (under [options] in /etc/pacman.conf) turns the whole sandbox
  ///   off. RootfsPatcher seeds it at install/repair time (E-M12), so
  ///   manual pacman runs in the terminal work from the start; this
  ///   preamble stays as defense for guests patched before that.
  ///   Idempotent: only added once.
  /// - Initializes the keyring: the Arch rootfs ships without
  ///   /etc/pacman.d/gnupg, so signatures cannot be verified until the
  ///   keyring is created and the archlinuxarm keys are imported. Both
  ///   steps are idempotent on re-runs.
  static const _pacmanPreamble =
      r'''if ! grep -q '^DisableSandbox$' /etc/pacman.conf 2>/dev/null; then
  sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf 2>/dev/null || true
fi
pacman-key --init
pacman-key --populate archlinuxarm
''';

  /// Probe script for the pacman database lock (M6).
  ///
  /// Prints `__kelivo_pacman_lock=1` when `/var/lib/pacman/db.lck`
  /// exists and `__kelivo_pacman_alive=1` when a pacman process is
  /// alive. `pgrep` is used, not `ps`: `ps` fails under PRoot.
  /// Always exits 0 so [_run] returns the markers instead of throwing.
  static const _pacmanLockProbeScript = r'''
if [ -e /var/lib/pacman/db.lck ]; then echo '__kelivo_pacman_lock=1'; else echo '__kelivo_pacman_lock=0'; fi
if ! command -v pgrep >/dev/null 2>&1; then echo '__kelivo_pacman_alive=unknown';
elif pgrep -a pacman >/dev/null 2>&1; then echo '__kelivo_pacman_alive=1'; else echo '__kelivo_pacman_alive=0'; fi
''';

  /// Probe the pacman database lock inside the guest.
  Future<_PacmanLockState> _checkPacmanLock() async {
    final output = await _run(
      _pacmanLockProbeScript,
      timeout: const Duration(seconds: 30),
    );
    final lines = const LineSplitter().convert(output).toSet();
    final locked = lines.contains('__kelivo_pacman_lock=1');
    final unlocked = lines.contains('__kelivo_pacman_lock=0');
    final alive = lines.contains('__kelivo_pacman_alive=1');
    final dead = lines.contains('__kelivo_pacman_alive=0');
    // E-m10: pgrep missing must read as unknown, never as "dead" —
    // deleting a live lock corrupts the pacman database.
    final unknown = lines.contains('__kelivo_pacman_alive=unknown');
    if (locked == unlocked ||
        [alive, dead, unknown].where((v) => v).length != 1) {
      throw const FormatException('Incomplete pacman lock probe');
    }
    if (!locked) return _PacmanLockState.absent;
    if (unknown) return _PacmanLockState.unknown;
    return alive ? _PacmanLockState.held : _PacmanLockState.stale;
  }

  /// M6: a killed app mid `pacman -Syu` leaves `/var/lib/pacman/db.lck`
  /// behind and every later pacman run fails with "unable to lock
  /// database". The in-memory `busy` guard cannot know about it after
  /// a restart, so recover here, at the start of every pacman run:
  /// a stale lock (no pacman alive) is removed and the run proceeds;
  /// a live lock aborts — deleting it would corrupt the database.
  /// No-op on non-Arch distros (apt self-recovers via
  /// `DPkg::Lock::Timeout=60`, apk has `--wait 60`).
  Future<void> _ensurePacmanLockFree() async {
    if (!arch) return;
    final state = await _checkPacmanLock();
    switch (state) {
      case _PacmanLockState.absent:
        return;
      case _PacmanLockState.held:
      case _PacmanLockState.unknown:
        // Unknown (no pgrep in guest) aborts like held: never delete
        // a lock whose owner cannot be checked (E-m10).
        throw const PacmanLockBusyException();
      case _PacmanLockState.stale:
        await _run(
          'rm -f /var/lib/pacman/db.lck\n',
          timeout: const Duration(seconds: 30),
        );
        _appendLog(
          'Removed stale pacman database lock '
          '(/var/lib/pacman/db.lck): no pacman process was running.',
        );
    }
  }

  /// M6: when a pacman run fails with a lock error, say what the lock
  /// state is now, so the user is not left guessing. Best effort: a
  /// failed re-probe keeps the original failure detail.
  Future<void> _appendPacmanLockFailureNote() async {
    final detail = failureDetails ?? '';
    if (!detail.contains('unable to lock database') &&
        !detail.contains('failed to lock') &&
        !detail.contains('db.lck') &&
        !log.contains('unable to lock database') &&
        !log.contains('failed to lock') &&
        !log.contains('db.lck')) {
      return;
    }
    try {
      final state = await _checkPacmanLock();
      final note = switch (state) {
        _PacmanLockState.absent =>
          'pacman lock state: no lock file is present now — the lock '
              'error came from the failed run itself; retry the update.',
        _PacmanLockState.stale =>
          'pacman lock state: stale lock file /var/lib/pacman/db.lck '
              'is present but no pacman process is running — retry and '
              'the stale lock will be removed automatically.',
        _PacmanLockState.held =>
          'pacman lock state: /var/lib/pacman/db.lck is held by a '
              'running pacman process — wait for it to finish, then retry.',
        _PacmanLockState.unknown =>
          'pacman lock state: /var/lib/pacman/db.lck is present but '
              'pgrep is unavailable in the guest, so whether pacman is '
              'running cannot be checked; the lock was left untouched.',
      };
      failureDetails = failureDetails == null ? note : '$failureDetails\n$note';
      _appendLog(note);
    } catch (_) {
      // Re-probe failed; the original failure detail stands.
    }
  }

  /// M8: keep the underlying detail of [error] on [failureDetails]
  /// (and, for installs/system updates, in [log] where the UI shows
  /// it) instead of collapsing everything into a bare enum value.
  /// A cancelled run carries no detail — the enum already says it.
  void _recordFailure(
    Object error,
    DependencyFailure kind, {
    bool appendToLog = false,
  }) {
    failure = _cancelled ? DependencyFailure.cancelled : kind;
    failureDetails = _cancelled ? null : _describeFailure(error);
    final details = failureDetails;
    if (appendToLog && details != null && details.isNotEmpty) {
      _appendLog('Failure: $details');
    }
  }

  static String? _describeFailure(Object error) {
    if (error is DependencyCommandFailure) return error.describe();
    if (error is PacmanLockBusyException) return error.toString();
    if (error is FormatException) {
      return error.message.isEmpty ? error.toString() : error.message;
    }
    if (error is StateError) {
      return error.message.isEmpty ? null : error.message;
    }
    return error.toString();
  }

  void _appendLog(String line) {
    _output.addAll(utf8.encode(line.endsWith('\n') ? line : '$line\n'));
    if (_output.length > 65536) {
      _output.removeRange(0, _output.length - 65536);
    }
    notifyListeners();
  }

  String installScript(EnvironmentDependency dependency) {
    final packages = dependency.packages(alpine: alpine, arch: arch);
    if (alpine) {
      return 'set -e\napk --wait 60 update\napk --wait 60 add $packages\n';
    }
    if (arch) {
      return 'set -e\n$_pacmanPreamble'
          'pacman -Syu --noconfirm $packages\n';
    }
    return 'set -e\nexport DEBIAN_FRONTEND=noninteractive\n'
        'dpkg --configure -a\n'
        'apt-get -o DPkg::Lock::Timeout=60 -o Acquire::Retries=2 '
        '-o APT::Update::Error-Mode=any update\n'
        'apt-get -o DPkg::Lock::Timeout=60 -f install -y\n'
        'apt-get -o DPkg::Lock::Timeout=60 -o Acquire::Retries=2 '
        'install -y --no-install-recommends ca-certificates $packages\n';
  }

  /// m5: يعيد true عندما بدأ هذا الاستدعاء الفحص فعلًا، وfalse عندما
  /// كان عمل آخر يعمل أصلًا أو كانت البيئة غير جاهزة.
  Future<bool> refresh() async {
    if (busy ||
        !supportsPackages ||
        env.state.phase != EnvironmentPhase.ready) {
      return false;
    }
    busy = true;
    _cancelled = false;
    failure = null;
    failureDetails = null;
    notifyListeners();
    try {
      await _probe();
    } catch (e) {
      _recordFailure(e, DependencyFailure.check);
    } finally {
      busy = false;
      notifyListeners();
    }
    return true;
  }

  /// 需要安装的依赖（一键安装的输入）：支持包管理且当前不是「已安装」。
  ///
  /// 用户 2026-10-03：「预设依赖那么多，搞一个一键安装，每个安装前自动检测最快
  /// 的」。判定只看当前探针结果，不猜——`unknown` 也按需要安装处理，装完会再探。
  List<EnvironmentDependency> dependenciesToInstall() {
    // 沙盒没就绪 / 发行版不支持包管理时给空列表：一键安装入口据此置灰，
    // 不会出现「点了没反应」。
    if (!supportsPackages || env.state.phase != EnvironmentPhase.ready) {
      return const <EnvironmentDependency>[];
    }
    return <EnvironmentDependency>[
      for (final dependency in EnvironmentDependency.values)
        if (status(dependency) != DependencyStatus.installed) dependency,
    ];
  }

  /// m5: يعيد true عندما بدأ هذا الاستدعاء التثبيت فعلًا، وfalse عندما
  /// كان عمل آخر يعمل أصلًا أو كانت البيئة غير جاهزة/لا تدعم الحزم.
  Future<bool> install(EnvironmentDependency dependency) async {
    if (busy ||
        !supportsPackages ||
        env.state.phase != EnvironmentPhase.ready) {
      return false;
    }
    busy = true;
    _cancelled = false;
    installing = dependency;
    lastAttempt = dependency;
    lastInstalled = null;
    failure = null;
    failureDetails = null;
    _output.clear();
    _statuses[dependency] = DependencyStatus.unknown;
    notifyListeners();
    try {
      _mirrorCancel = MirrorCancelToken();
      final categories = {
        arch
            ? MirrorCategory.pacman
            : alpine
            ? MirrorCategory.apk
            : MirrorCategory.apt,
        if (dependency == EnvironmentDependency.python) MirrorCategory.pip,
        if (dependency == EnvironmentDependency.node) MirrorCategory.npm,
      };
      await _applyMirrors(categories);
      if (_cancelled) throw StateError('Cancelled');
      // M6: recover a stale pacman lock left by a killed update
      // before starting this pacman run; aborts on a live lock.
      await _ensurePacmanLockFree();
      if (_cancelled) throw StateError('Cancelled');
      await _run(
        installScript(dependency),
        timeout: const Duration(minutes: 30),
        showOutput: true,
      );
      if (_cancelled) throw StateError('Cancelled');
      await _probe();
      if (status(dependency) != DependencyStatus.installed) {
        throw StateError('Installed commands failed verification');
      }
      lastInstalled = dependency;
      await env.clearCachedDiskUsage();
    } catch (e) {
      _recordFailure(e, DependencyFailure.install, appendToLog: true);
      if (arch) await _appendPacmanLockFailureNote();
    } finally {
      _mirrorCancel = null;
      installing = null;
      busy = false;
      notifyListeners();
    }
    return true;
  }

  Future<void> _applyMirrors(Set<MirrorCategory> categories) async {
    for (final category in categories) {
      final selection = env.mirrors[category];
      if (selection == null) continue;
      final entry = selection.useMirror
          ? MirrorService.findEntry(
              category,
              id: selection.mirrorId,
              url: selection.selectedBaseUrl,
              arch: env.state.arch ?? 'arm64',
              distro: env.state.distro ?? 'ubuntu',
            )
          : MirrorService.officialEntry(
              category,
              arch: env.state.arch ?? 'arm64',
              distro: env.state.distro ?? 'ubuntu',
            );
      if (entry == null) throw StateError('Unknown package source');
      await mirrors.applyEntry(
        category,
        entry,
        manual: selection.manual,
        cancelToken: _mirrorCancel,
      );
    }
  }

  /// Short command shown on the system-update button, e.g. `pacman -Syu`.
  String get systemUpdateCommand => arch
      ? 'pacman -Syu'
      : alpine
      ? 'apk update && apk upgrade'
      : 'apt update && apt upgrade';

  /// Full-system upgrade script for the current distro.
  String systemUpdateScript() {
    if (arch) {
      // Same preamble as installScript (sandbox fix + keyring init):
      // without DisableSandbox, pacman -Syu fails at "Synchronizing
      // package databases..." because the Android kernel has no Landlock.
      return 'set -e\n$_pacmanPreamble'
          'pacman -Syu --noconfirm\n';
    }
    if (alpine) {
      return 'set -e\napk --wait 60 update\napk --wait 60 upgrade\n';
    }
    return 'set -e\nexport DEBIAN_FRONTEND=noninteractive\n'
        'dpkg --configure -a\n'
        'apt-get -o DPkg::Lock::Timeout=60 -o Acquire::Retries=2 '
        '-o APT::Update::Error-Mode=any update\n'
        'apt-get -o DPkg::Lock::Timeout=60 -f install -y\n'
        'apt-get -o DPkg::Lock::Timeout=60 -o Acquire::Retries=2 '
        'upgrade -y\n';
  }

  /// Upgrades every installed package in the guest. The live log is
  /// streamed to [log] (shown in the system-update dialog); cancellable
  /// via [cancel]. Re-probes the preset dependencies afterwards, since
  /// the upgrade may have installed some of them.
  ///
  /// m5: يعيد true عندما بدأ هذا الاستدعاء التحديث فعلًا، وfalse عندما
  /// كان عمل آخر يعمل أصلًا أو كانت البيئة غير جاهزة/لا تدعم الحزم.
  Future<bool> updateSystem() async {
    if (busy ||
        !supportsPackages ||
        env.state.phase != EnvironmentPhase.ready) {
      return false;
    }
    busy = true;
    systemUpdating = true;
    _cancelled = false;
    failure = null;
    failureDetails = null;
    _output.clear();
    notifyListeners();
    try {
      _mirrorCancel = MirrorCancelToken();
      final category = arch
          ? MirrorCategory.pacman
          : alpine
          ? MirrorCategory.apk
          : MirrorCategory.apt;
      await _applyMirrors({category});
      if (_cancelled) throw StateError('Cancelled');
      // M6: recover a stale pacman lock left by a killed update
      // before starting this pacman run; aborts on a live lock.
      await _ensurePacmanLockFree();
      if (_cancelled) throw StateError('Cancelled');
      await _run(
        systemUpdateScript(),
        timeout: const Duration(minutes: 60),
        showOutput: true,
      );
      if (_cancelled) throw StateError('Cancelled');
      await _probe();
      await env.clearCachedDiskUsage();
    } catch (e) {
      _recordFailure(e, DependencyFailure.install, appendToLog: true);
      if (arch) await _appendPacmanLockFailureNote();
    } finally {
      _mirrorCancel = null;
      systemUpdating = false;
      busy = false;
      notifyListeners();
    }
    return true;
  }

  Future<void> cancel() async {
    if (!busy) return;
    _cancelled = true;
    _mirrorCancel?.cancel();
    final id = _runId;
    if (id != null) await runtime.cancel(id);
  }

  Future<void> _probe() async {
    final output = await _run(
      probeScript,
      timeout: const Duration(seconds: 90),
    );
    final lines = const LineSplitter().convert(output).toSet();
    final statuses = <EnvironmentDependency, DependencyStatus>{};
    for (final dependency in EnvironmentDependency.values) {
      final prefix = '__kelivo_dep_${dependency.name}=';
      final installed = lines.contains('${prefix}1');
      final missing = lines.contains('${prefix}0');
      if (installed == missing) {
        throw const FormatException('Incomplete dependency probe');
      }
      statuses[dependency] = installed
          ? DependencyStatus.installed
          : DependencyStatus.missing;
    }
    _statuses.addAll(statuses);
  }

  Future<String> _run(
    String script, {
    required Duration timeout,
    bool showOutput = false,
  }) async {
    if (_cancelled) throw StateError('Cancelled');
    final id = _runId = 'dependency-${const Uuid().v4()}';
    final output = <int>[];
    CommandExited? exit;
    try {
      await for (final event in runtime.run(
        CommandRequest(runId: id, command: script, cwd: '/', timeout: timeout),
      )) {
        if (event is CommandOutput) {
          output.addAll(event.bytes);
          if (output.length > 65536) {
            output.removeRange(0, output.length - 65536);
          }
          if (showOutput) {
            _output.addAll(event.bytes);
            if (_output.length > 65536) {
              _output.removeRange(0, _output.length - 65536);
            }
            notifyListeners();
          }
        } else if (event is CommandExited) {
          exit = event;
          _cancelled = _cancelled || event.cancelled;
        }
      }
      if (exit == null ||
          exit.exitCode != 0 ||
          exit.timedOut ||
          exit.cancelled ||
          exit.interrupted ||
          _cancelled) {
        // M8: keep the exit code, the timeout/cancel/interrupt
        // distinction and the command's output tail on the failure
        // instead of throwing a bare StateError that drops them all.
        final tail = utf8.decode(output, allowMalformed: true);
        throw DependencyCommandFailure(
          exitCode: exit?.exitCode,
          timeout: timeout,
          timedOut: exit?.timedOut ?? false,
          cancelled: _cancelled || (exit?.cancelled ?? false),
          interrupted: exit?.interrupted ?? false,
          outputTail: tail.length > 2000
              ? tail.substring(tail.length - 2000)
              : tail,
        );
      }
      return utf8.decode(output, allowMalformed: true);
    } finally {
      _runId = null;
    }
  }

  @override
  void dispose() {
    env.removeListener(_environmentChanged);
    super.dispose();
  }
}
