import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/sandbox/channel_command_run.dart';
import 'package:solab/core/services/sandbox/workspace_channel.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';
import 'sandbox_channel_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SandboxChannelHarness harness;
  setUp(() {
    harness = SandboxChannelHarness()..install();
  });
  tearDown(() => harness.dispose());
  const args = ExecArgs(runId: 'cancel-me', command: 'true', cwd: '/');

  test(
    'cancel during background setup prevents exec and releases background task',
    () async {
      final setup = Completer<void>();
      var cancelled = false;
      var released = false;
      final result = runChannelCommand(
        channel: harness.channel,
        request: CommandRequest(
          runId: args.runId,
          command: args.command,
          cwd: args.cwd,
          isCancelled: () => cancelled,
        ),
        args: args,
        before: () => setup.future,
        after: () async {
          released = true;
        },
      );
      final expectation = expectLater(result, emitsError(isA<StateError>()));
      cancelled = true;
      setup.complete();
      await expectation;
      expect(harness.methods, isNot(contains('exec')));
      expect(released, isTrue);
    },
  );

  test('cancel is repeated after delayed native registration', () async {
    final entered = Completer<void>();
    final registered = Completer<void>();
    var cancelled = false;
    harness.handler = (call) {
      if (call.method == 'exec') {
        entered.complete();
        return registered.future;
      }
      if (call.method == 'cancel') {
        harness.emit({
          'type': 'exit',
          'runId': args.runId,
          'exitCode': -1,
          'cancelled': true,
        });
        return true;
      }
      return null;
    };
    final result = runChannelCommand(
      channel: harness.channel,
      request: CommandRequest(
        runId: args.runId,
        command: args.command,
        cwd: '/',
        isCancelled: () => cancelled,
      ),
      args: args,
    ).toList();
    await entered.future;
    cancelled = true;
    registered.complete();
    final events = await result.timeout(const Duration(seconds: 3));
    expect(harness.methods, contains('cancel'));
    expect(events.whereType<CommandExited>().single.cancelled, isTrue);
  });

  test(
    'cancelling subscription during setup releases it without starting exec',
    () async {
      final setup = Completer<void>();
      var released = false;
      final subscription = runChannelCommand(
        channel: harness.channel,
        request: const CommandRequest(
          runId: 'cancel-me',
          command: 'true',
          cwd: '/',
        ),
        args: args,
        before: () => setup.future,
        after: () async {
          released = true;
        },
      ).listen((_) {});
      final cancellation = subscription.cancel();
      setup.complete();
      await cancellation.timeout(const Duration(seconds: 3));
      expect(harness.methods, isNot(contains('exec')));
      expect(released, isTrue);
    },
  );

  // E-M08: the exit event never arrives (lost sink). The watchdog must
  // synthesize a timed-out exit and cancel native instead of hanging.
  test('watchdog ends stream when exit event is lost', () async {
    final events = await runChannelCommand(
      channel: harness.channel,
      request: const CommandRequest(
        runId: 'cancel-me',
        command: 'sleep 99',
        cwd: '/',
        timeout: Duration(milliseconds: 100),
      ),
      args: args,
      watchdogGrace: const Duration(milliseconds: 50),
    ).toList().timeout(const Duration(seconds: 3));
    final exited = events.whereType<CommandExited>().single;
    expect(exited.timedOut, isTrue);
    expect(exited.exitCode, -1);
    expect(harness.methods, contains('exec'));
    expect(harness.methods, contains('cancel'));
  });

  // E-M08 race: a natural exit before the deadline stays the only exit.
  test('natural exit beats watchdog and is emitted once', () async {
    harness.handler = (call) {
      if (call.method == 'exec') {
        harness.emit({
          'type': 'exit',
          'runId': args.runId,
          'exitCode': 0,
          'durationMs': 5,
        });
      }
      return null;
    };
    final events = await runChannelCommand(
      channel: harness.channel,
      request: const CommandRequest(
        runId: 'cancel-me',
        command: 'true',
        cwd: '/',
        timeout: Duration(milliseconds: 100),
      ),
      args: args,
      watchdogGrace: const Duration(milliseconds: 50),
    ).toList().timeout(const Duration(seconds: 3));
    // Outlive the watchdog deadline: no second exit, no cancel.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final exited = events.whereType<CommandExited>().single;
    expect(exited.timedOut, isFalse);
    expect(exited.exitCode, 0);
    expect(harness.methods, isNot(contains('cancel')));
  });
}
