import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:solab/core/services/sandbox/workspace_channel.dart';
import 'package:solab/core/services/workspace/workspace_runtime.dart';

/// Maps workspace channel exec events for [request.runId] into [CommandEvent]s.
///
/// [before] / [after] wrap the exec lifetime (iOS background task). The stream
/// closes after the matching `exit` event. If [WorkspaceChannel.exec] throws,
/// the stream errors.
///
/// E-M08 watchdog: native enforces [CommandRequest.timeout] itself, but if
/// the `exit` event is lost (engine/Activity destroyed, event sink stolen
/// by a second engine) nothing would ever close this stream and the shell
/// tool call would hang past every timeout. A Dart timer at
/// `request.timeout + watchdogGrace` therefore synthesizes
/// `CommandExited(timedOut: true)`, cancels native best-effort, and closes.
/// The grace keeps a natural exit racing the native deadline authoritative:
/// whichever of exit/watchdog fires first wins, the other is dropped by the
/// finished flag, so exactly one exit is ever emitted.
Stream<CommandEvent> runChannelCommand({
  required WorkspaceChannel channel,
  required CommandRequest request,
  required ExecArgs args,
  Future<void> Function()? before,
  Future<void> Function()? after,
  Duration watchdogGrace = const Duration(seconds: 60),
}) {
  final controller = StreamController<CommandEvent>();
  late final StreamSubscription<Map<String, Object?>> subscription;
  var began = false;
  var finished = false;
  var closing = false;
  var execIssued = false;
  final startupDone = Completer<void>();
  final stopwatch = Stopwatch()..start();
  Timer? watchdog;

  Future<void> finish() async {
    finished = true;
    watchdog?.cancel();
    watchdog = null;
    if (closing) return;
    closing = true;
    await startupDone.future;
    await subscription.cancel();
    if (began && after != null) {
      try {
        await after();
      } catch (_) {}
    }
    if (!controller.isClosed) {
      await controller.close();
    }
  }

  subscription = channel.events.listen(
    (event) {
      if (event['runId']?.toString() != request.runId) return;
      switch (event['type']) {
        case 'started':
          if (!finished) {
            controller.add(CommandStarted(pid: event['pid'] as int?));
          }
        case 'stdout':
          if (!finished && !controller.isClosed) {
            controller.add(
              CommandOutput(
                OutputStreamKind.stdout,
                _eventBytes(event['data']),
              ),
            );
          }
        case 'stderr':
          if (!finished && !controller.isClosed) {
            controller.add(
              CommandOutput(
                OutputStreamKind.stderr,
                _eventBytes(event['data']),
              ),
            );
          }
        case 'exit':
          if (finished) return;
          if (!controller.isClosed) {
            controller.add(_exitFrom(event));
          }
          unawaited(finish());
      }
    },
    onError: (Object error, StackTrace stack) {
      if (!controller.isClosed) {
        controller.addError(error, stack);
      }
      unawaited(finish());
    },
  );

  watchdog = Timer(request.timeout + watchdogGrace, () {
    if (finished || controller.isClosed) return;
    finished = true;
    controller.add(
      CommandExited(
        exitCode: -1,
        timedOut: true,
        cancelled: false,
        interrupted: false,
        duration: stopwatch.elapsed,
      ),
    );
    if (execIssued) {
      // Best-effort: the platform side may already be gone (that is the
      // failure this watchdog exists for), so a cancel error is noise.
      unawaited(channel.cancel(request.runId).catchError((_) => false));
    }
    unawaited(finish());
  });

  controller.onCancel = () async {
    if (!finished) {
      finished = true;
      if (execIssued) await channel.cancel(request.runId);
    }
    await finish();
  };

  unawaited(() async {
    try {
      if (before != null) {
        await before();
        began = true;
      }
      if (finished || request.isCancelled?.call() == true) {
        throw StateError('command_cancelled');
      }
      execIssued = true;
      await channel.exec(args);
      // Cancellation may have reached native code before the queued exec was
      // registered. Repeat it after the platform acknowledges startup.
      if (finished || request.isCancelled?.call() == true) {
        await channel.cancel(request.runId);
      }
    } catch (error, stack) {
      if (!finished && !controller.isClosed) {
        controller.addError(error, stack);
      }
      unawaited(finish());
    } finally {
      startupDone.complete();
    }
  }());

  return controller.stream;
}

CommandExited _exitFrom(Map<String, Object?> event) {
  return CommandExited(
    exitCode: _eventInt(event['exitCode']) ?? -1,
    timedOut: _eventFlag(event['timedOut']),
    cancelled: _eventFlag(event['cancelled']),
    interrupted: _eventFlag(event['interrupted']),
    duration: Duration(milliseconds: _eventInt(event['durationMs']) ?? 0),
  );
}

/// Treats `true` and `1` as set. iOS `NSNumber` bools can decode as ints.
bool _eventFlag(Object? value) {
  if (value == true || value == 1) return true;
  if (value is String) {
    return value == 'true' || value == '1';
  }
  return false;
}

int? _eventInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

Uint8List _eventBytes(Object? data) {
  if (data is Uint8List) return data;
  if (data is List<int>) return Uint8List.fromList(data);
  return Uint8List(0);
}
