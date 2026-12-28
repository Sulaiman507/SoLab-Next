import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:solab/core/services/sandbox/environment_dependencies.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

class DependencyTestRuntime extends WorkspaceRuntime {
  final requests = <CommandRequest>[];
  final installed = <EnvironmentDependency>{};
  Completer<void>? installGate;
  bool failInstall = false;
  bool incompleteProbe = false;
  bool cancelled = false;
  String? cancelledId;

  /// M6 fake guest state for the pacman database lock.
  bool pacmanLockExists = false;
  bool pacmanAlive = false;
  // E-m10: guest without pgrep.
  bool pgrepMissing = false;

  /// A concurrent pacman run grabs the lock while an install/update is
  /// running (M6 lock-failure note test).
  bool pacmanLockDuringInstall = false;
  bool pacmanAliveDuringInstall = false;

  /// Output the guest yields for a failing install/update run instead
  /// of the default 'Installing packages…' line (M8: lock errors,
  /// arbitrary stderr tails).
  String? installErrorOutput;

  /// Yield a timed-out exit for install/update runs (M8).
  bool installTimedOut = false;

  @override
  Future<RuntimeStatus> status() async =>
      const RuntimeStatus(ready: true, engine: 'fake', sandboxed: true);
  @override
  Stream<CommandEvent> run(CommandRequest request) async* {
    requests.add(request);
    // Only install/update runs fail or time out: probes and the lock
    // removal always succeed, as they do in the guest.
    var exitCode = 0;
    var timedOut = false;
    if (request.command.contains('__kelivo_pacman_lock')) {
      // M6 lock probe: lock file presence + live pacman process.
      yield CommandOutput(
        OutputStreamKind.stdout,
        Uint8List.fromList(
          utf8.encode(
            '__kelivo_pacman_lock=${pacmanLockExists ? 1 : 0}\n'
            '__kelivo_pacman_alive=${pgrepMissing
                ? 'unknown'
                : pacmanAlive
                ? 1
                : 0}\n',
          ),
        ),
      );
    } else if (request.command.contains('rm -f /var/lib/pacman/db.lck')) {
      // M6 stale-lock removal clears the fake lock.
      pacmanLockExists = false;
    } else if (request.command.contains('__kelivo_dep_')) {
      final body = incompleteProbe
          ? '__kelivo_dep_python=1\n'
          : [
              for (final dependency in EnvironmentDependency.values)
                '__kelivo_dep_${dependency.name}=${installed.contains(dependency) ? 1 : 0}\n',
            ].join();
      yield CommandOutput(
        OutputStreamKind.stdout,
        Uint8List.fromList(utf8.encode(body)),
      );
    } else {
      if (pacmanLockDuringInstall) {
        pacmanLockExists = true;
        pacmanAlive = pacmanAliveDuringInstall;
      }
      yield CommandOutput(
        OutputStreamKind.stdout,
        Uint8List.fromList(
          utf8.encode(installErrorOutput ?? 'Installing packages…\n'),
        ),
      );
      await installGate?.future;
      if (!failInstall && !cancelled) {
        for (final dependency in EnvironmentDependency.values) {
          if (request.command.contains(
            dependency.packages(
              alpine: request.command.contains('apk '),
              arch: request.command.contains('pacman'),
            ),
          )) {
            installed.add(dependency);
          }
        }
      }
      exitCode = failInstall ? 1 : 0;
      timedOut = installTimedOut;
    }
    yield CommandExited(
      exitCode: exitCode,
      timedOut: timedOut,
      cancelled: cancelled,
      interrupted: false,
      duration: Duration.zero,
    );
  }

  @override
  Future<void> cancel(String runId) async {
    cancelledId = runId;
    cancelled = true;
    if (installGate?.isCompleted == false) installGate!.complete();
  }
}
