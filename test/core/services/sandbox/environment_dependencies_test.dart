import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/providers/environment_provider.dart';
import 'package:solab/core/services/sandbox/environment_dependencies.dart';
import 'dependency_test_runtime.dart';
import '../../../support/business_test_harness.dart';
import '../../../features/workspace/environment/environment_test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 环境预设目录守护（2026-10-02 评估后定）：每一项都必须是「能装上、能探测到」
  // 的真依赖，且只留评估通过的组——不照着别的软件截图堆条目。
  test('每个环境预设都有安装包与探测命令（两种发行版都是）', () {
    for (final dependency in EnvironmentDependency.values) {
      for (final alpine in const <bool>[true, false]) {
        expect(
          dependency.packages(alpine: alpine).trim(),
          isNotEmpty,
          reason: '${dependency.name} 缺少安装包（alpine=$alpine）',
        );
        expect(
          dependency.probe(alpine: alpine).trim(),
          isNotEmpty,
          reason: '${dependency.name} 缺少探测命令（alpine=$alpine）',
        );
      }
    }
  });

  test('评估通过的目录：通用小件 + 两个可选大件，不含媒体/编辑器/重复工具链', () {
    final names = EnvironmentDependency.values.map((d) => d.name).toSet();
    expect(names, containsAll(<String>['json', 'search', 'binutils']));
    expect(names, containsAll(<String>['build', 'java']));
    expect(names, isNot(contains('llvm')));
    expect(names, isNot(contains('ffmpeg')));
    expect(names, isNot(contains('vim')));
    expect(
      EnvironmentDependency.binutils.packages(alpine: false),
      isNot(contains('llvm')),
      reason: 'binutils 组不夹带 llvm（与自研 SO 管线重复）',
    );
  });

  late EnvironmentProvider env;
  late DependencyTestRuntime runtime;
  late FakeMirrorService mirrors;
  late EnvironmentDependencies service;
  Future<void> setup({bool alpine = false, bool arch = false}) async {
    env = EnvironmentProvider(preferences: createBusinessTestPreferences());
    await env.loaded;
    await env.setState(
      EnvironmentState(
        phase: EnvironmentPhase.ready,
        distro: arch
            ? 'arch'
            : alpine
            ? 'alpine'
            : 'ubuntu',
        arch: 'arm64',
      ),
    );
    runtime = DependencyTestRuntime();
    mirrors = FakeMirrorService(env);
    service = EnvironmentDependencies(
      runtime: runtime,
      env: env,
      alpine: alpine,
      mirrors: mirrors,
    );
    addTearDown(service.dispose);
    addTearDown(env.dispose);
  }

  for (final alpine in [false, true]) {
    test(
      '${alpine ? 'apk' : 'apt'} installs and verifies each preset in the guest',
      () async {
        await setup(alpine: alpine);
        await service.refresh();
        expect(
          service.status(EnvironmentDependency.python),
          DependencyStatus.missing,
        );
        for (final dependency in EnvironmentDependency.values) {
          await service.install(dependency);
          expect(service.failure, isNull);
          expect(service.status(dependency), DependencyStatus.installed);
          expect(service.lastInstalled, dependency);
        }
        expect(runtime.requests.every((r) => r.cwd == '/'), isTrue);
        expect(
          runtime.requests
              .where(
                (r) =>
                    r.command.contains('install -y') ||
                    r.command.contains('apk --wait 60 add'),
              )
              .every((r) => r.timeout == const Duration(minutes: 30)),
          isTrue,
        );
      },
    );
  }
  test(
    'incomplete status output stays unknown instead of reporting missing',
    () async {
      await setup();
      runtime.incompleteProbe = true;
      await service.refresh();
      expect(service.failure, DependencyFailure.check);
      expect(service.failureDetails, contains('Incomplete dependency probe'));
      expect(
        service.status(EnvironmentDependency.python),
        DependencyStatus.unknown,
      );
    },
  );
  test(
    'failed install has log, remains retryable, then verifies success',
    () async {
      await setup();
      runtime.failInstall = true;
      await service.install(EnvironmentDependency.python);
      expect(service.failure, DependencyFailure.install);
      expect(
        service.status(EnvironmentDependency.python),
        DependencyStatus.unknown,
      );
      expect(service.log, contains('Installing packages'));
      runtime.failInstall = false;
      await service.install(EnvironmentDependency.python);
      expect(service.failure, isNull);
      expect(
        service.status(EnvironmentDependency.python),
        DependencyStatus.installed,
      );
    },
  );
  test(
    'serializes installs, cancels the active guest and never claims success',
    () async {
      await setup();
      runtime.installGate = Completer<void>();
      final installing = service.install(EnvironmentDependency.node);
      await Future<void>.delayed(Duration.zero);
      await service.install(EnvironmentDependency.git);
      expect(runtime.requests, hasLength(1));
      expect(service.busy, isTrue);
      await service.cancel();
      await installing;
      expect(runtime.cancelledId, runtime.requests.first.runId);
      expect(service.failure, DependencyFailure.cancelled);
      // M8: a cancelled run carries no failure detail — the enum
      // already says it was cancelled, not failed.
      expect(service.failureDetails, isNull);
      expect(service.lastInstalled, isNull);
      expect(service.busy, isFalse);
    },
  );
  test(
    'reapplies saved official and mirror sources before installing',
    () async {
      await setup();
      await env.setMirror(
        MirrorCategory.apt,
        const MirrorSelection(useMirror: false, manual: true),
      );
      await env.setMirror(
        MirrorCategory.pip,
        const MirrorSelection(
          useMirror: true,
          mirrorId: 'pip.tuna',
          manual: true,
        ),
      );
      await service.install(EnvironmentDependency.python);
      expect(mirrors.applied.map((v) => v.$1), [
        MirrorCategory.apt,
        MirrorCategory.pip,
      ]);
      expect(mirrors.applied.first.$2.host, 'ports.ubuntu.com');
      expect(mirrors.applied.last.$2.host, 'pypi.tuna.tsinghua.edu.cn');
    },
  );
  test(
    'reset clears detected packages and blocks installation until ready',
    () async {
      await setup();
      await service.install(EnvironmentDependency.git);
      await env.setState(const EnvironmentState());
      final count = runtime.requests.length;
      await service.install(EnvironmentDependency.node);
      expect(runtime.requests, hasLength(count));
      expect(
        service.status(EnvironmentDependency.git),
        DependencyStatus.unknown,
      );
    },
  );

  // 一键安装（用户 2026-10-03）：「依赖那么多，搞一个一键安装，每个安装前自动
  // 检测最快的」。入口的输入就是这里——只列未装项，装完自动排除。
  group('一键安装的输入（dependenciesToInstall）', () {
    test('探针全缺 → 全部列出；装一个 → 立刻从待装列表消失', () async {
      await setup();
      await service.refresh();
      final before = service.dependenciesToInstall();
      expect(before.length, EnvironmentDependency.values.length);
      expect(before, containsAll(EnvironmentDependency.values));

      await service.install(EnvironmentDependency.git);
      expect(
        service.status(EnvironmentDependency.git),
        DependencyStatus.installed,
      );
      final after = service.dependenciesToInstall();
      expect(after, isNot(contains(EnvironmentDependency.git)));
      expect(after.length, before.length - 1);
    });

    test('沙盒未就绪 → 空列表（入口置灰，不出现点了没反应）', () async {
      await setup();
      await service.refresh();
      expect(service.dependenciesToInstall(), isNotEmpty);
      await env.setState(const EnvironmentState());
      expect(service.dependenciesToInstall(), isEmpty);
    });

    test('探测不完整（unknown）仍按待装处理，不误判为已装', () async {
      await setup();
      runtime.incompleteProbe = true;
      await service.refresh();
      expect(service.failure, DependencyFailure.check);
      expect(
        service.status(EnvironmentDependency.python),
        DependencyStatus.unknown,
      );
      expect(
        service.dependenciesToInstall(),
        contains(EnvironmentDependency.python),
      );
    });
  });

  // M6 — قتل التطبيق منتصف `pacman -Syu` يترك `/var/lib/pacman/db.lck`
  // بلا مسار استرداد؛ وM8 — الأخطاء تُبتلع في رموز عامة بلا دليل.
  group('قفل pacman القديم (M6) وتفاصيل الفشل (M8)', () {
    test('Arch: قفل قديم بلا عملية pacman حية يُزال ويكمل التثبيت', () async {
      await setup(arch: true);
      runtime.pacmanLockExists = true;
      runtime.pacmanAlive = false;
      await service.install(EnvironmentDependency.git);
      expect(service.failure, isNull);
      expect(service.failureDetails, isNull);
      expect(
        service.status(EnvironmentDependency.git),
        DependencyStatus.installed,
      );
      expect(service.lastInstalled, EnvironmentDependency.git);
      // Probe first (pgrep, not ps), then the removal, then pacman.
      expect(runtime.requests.first.command, contains('__kelivo_pacman_lock'));
      expect(runtime.requests.first.command, contains('pgrep -a pacman'));
      expect(
        runtime.requests.map((r) => r.command),
        contains(contains('rm -f /var/lib/pacman/db.lck')),
      );
      expect(
        runtime.requests.map((r) => r.command),
        contains(contains('pacman -Syu --noconfirm')),
      );
      expect(service.log, contains('Removed stale pacman database lock'));
      expect(runtime.pacmanLockExists, isFalse);
    });

    test(
      'Arch: قفل حي (عملية pacman تعمل) يوقف التثبيت ولا يحذف القفل',
      () async {
        await setup(arch: true);
        runtime.pacmanLockExists = true;
        runtime.pacmanAlive = true;
        await service.install(EnvironmentDependency.git);
        expect(service.failure, DependencyFailure.install);
        expect(service.failureDetails, contains('/var/lib/pacman/db.lck'));
        expect(service.failureDetails, contains('still running'));
        expect(service.lastInstalled, isNull);
        // No removal ran and pacman itself never started.
        expect(
          runtime.requests.map((r) => r.command),
          isNot(contains(contains('rm -f /var/lib/pacman/db.lck'))),
        );
        expect(
          runtime.requests.map((r) => r.command),
          isNot(contains(contains('pacman -Sy --noconfirm'))),
        );
        expect(runtime.pacmanLockExists, isTrue);
        expect(service.log, contains('Failure:'));
      },
    );

    test('Arch: تحديث النظام يزيل القفل القديم ثم يحدّث', () async {
      await setup(arch: true);
      runtime.pacmanLockExists = true;
      runtime.pacmanAlive = false;
      await service.updateSystem();
      expect(service.failure, isNull);
      expect(service.systemUpdating, isFalse);
      expect(service.busy, isFalse);
      expect(
        runtime.requests.map((r) => r.command),
        contains(contains('rm -f /var/lib/pacman/db.lck')),
      );
      expect(
        runtime.requests.map((r) => r.command),
        contains(contains('pacman -Syu --noconfirm')),
      );
      expect(service.log, contains('Removed stale pacman database lock'));
    });

    test('Arch: قفل حي يوقف تحديث النظام برسالة واضحة', () async {
      await setup(arch: true);
      runtime.pacmanLockExists = true;
      runtime.pacmanAlive = true;
      await service.updateSystem();
      expect(service.failure, DependencyFailure.install);
      expect(service.failureDetails, contains('/var/lib/pacman/db.lck'));
      expect(service.failureDetails, contains('still running'));
      expect(
        runtime.requests.map((r) => r.command),
        isNot(contains(contains('pacman -Syu --noconfirm'))),
      );
    });

    test('Arch: فشل pacman بخطأ قفل يذكر حالة القفل في التفاصيل', () async {
      await setup(arch: true);
      runtime.failInstall = true;
      runtime.installErrorOutput =
          'error: failed to lock database: unable to lock database\n'
          'error: /var/lib/pacman/db.lck is present\n';
      // A concurrent pacman run grabs the lock mid-install, so the
      // failure note re-probes it as stale (no pacman left alive).
      runtime.pacmanLockDuringInstall = true;
      runtime.pacmanAliveDuringInstall = false;
      await service.install(EnvironmentDependency.git);
      expect(service.failure, DependencyFailure.install);
      expect(service.failureDetails, contains('exit code 1'));
      expect(service.failureDetails, contains('unable to lock database'));
      expect(service.failureDetails, contains('stale lock'));
      expect(service.log, contains('pacman lock state:'));
    });

    test(
      'Arch: فشل pacman والقفل بيد عملية حية يذكر ذلك في التفاصيل',
      () async {
        await setup(arch: true);
        runtime.failInstall = true;
        runtime.installErrorOutput =
            'error: failed to lock database: unable to lock database\n';
        runtime.pacmanLockDuringInstall = true;
        runtime.pacmanAliveDuringInstall = true;
        await service.install(EnvironmentDependency.git);
        expect(service.failure, DependencyFailure.install);
        expect(service.failureDetails, contains('unable to lock database'));
        expect(service.failureDetails, contains('held by a running pacman'));
        expect(service.log, contains('pacman lock state:'));
      },
    );

    test('فشل التثبيت يحمل رمز الخروج وذيل المخرجات في التفاصيل', () async {
      await setup();
      runtime.failInstall = true;
      runtime.installErrorOutput = 'E: unable to fetch some archives\n';
      await service.install(EnvironmentDependency.python);
      expect(service.failure, DependencyFailure.install);
      expect(service.failureDetails, contains('exit code 1'));
      expect(service.failureDetails, isNot(contains('timed out')));
      expect(service.failureDetails, contains('unable to fetch'));
      expect(service.log, contains('Failure:'));
      expect(service.log, contains('exit code 1'));
    });

    test('مهلة أمر الضيف تُميَّز عن رمز خروج غير صفري في التفاصيل', () async {
      await setup();
      runtime.installTimedOut = true;
      await service.install(EnvironmentDependency.python);
      expect(service.failure, DependencyFailure.install);
      expect(service.failureDetails, contains('timed out'));
      expect(service.failureDetails, contains('30 min'));
    });

    test('نجاح لاحق يمسح تفاصيل فشل سابق', () async {
      await setup();
      runtime.failInstall = true;
      await service.install(EnvironmentDependency.python);
      expect(service.failureDetails, isNotNull);
      runtime.failInstall = false;
      await service.install(EnvironmentDependency.python);
      expect(service.failure, isNull);
      expect(service.failureDetails, isNull);
    });
  });

  test('E-m10: pgrep missing + lock present aborts, lock untouched', () async {
    await setup(arch: true);
    runtime.pacmanLockExists = true;
    runtime.pgrepMissing = true;
    await service.install(EnvironmentDependency.git);
    expect(service.failure, DependencyFailure.install);
    expect(
      runtime.requests.map((r) => r.command),
      isNot(contains(contains('rm -f /var/lib/pacman/db.lck'))),
    );
    expect(runtime.pacmanLockExists, isTrue);
  });

  test('E-m11/E-m12: alpine java jdk, apt repair in system update', () async {
    expect(EnvironmentDependency.java.packages(alpine: true), 'openjdk17-jdk');
    await setup();
    expect(service.systemUpdateScript(), contains('-f install -y'));
    await setup(arch: true);
    expect(
      service.installScript(EnvironmentDependency.git),
      contains('pacman -Syu --noconfirm'),
    );
  });
}
