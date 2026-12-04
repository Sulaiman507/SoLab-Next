import 'dart:convert';

import 'package:solab/core/services/workspace/workspace_runtime.dart';

/// Runs [script] in [runtime] and returns the process exit code.
Future<int> runGuestScript(
  WorkspaceRuntime runtime,
  String script, {
  String? runId,
  Duration timeout = const Duration(seconds: 60),
}) async {
  final result = await runGuestScriptWithOutput(
    runtime,
    script,
    runId: runId,
    timeout: timeout,
  );
  return result.exitCode;
}

/// Result of a guest script run: the exit code plus the script's combined
/// output tail (last ~2 KB), kept so a failed run can show what the guest
/// actually printed instead of only the exit code (m9).
typedef GuestScriptResult = ({int exitCode, String outputTail});

/// Like [runGuestScript], but also captures the script's output.
Future<GuestScriptResult> runGuestScriptWithOutput(
  WorkspaceRuntime runtime,
  String script, {
  String? runId,
  Duration timeout = const Duration(seconds: 60),
}) async {
  CommandExited? exit;
  // آخر ~2KB فقط: مخرجات السكربت قد تطول، والذيل هو ما يهم عند الفشل.
  final output = <int>[];
  await for (final event in runtime.run(
    CommandRequest(
      runId: runId ?? 'guest-${DateTime.now().microsecondsSinceEpoch}',
      command: script,
      cwd: '/',
      timeout: timeout,
    ),
  )) {
    if (event is CommandOutput) {
      output.addAll(event.bytes);
      if (output.length > 2048) {
        output.removeRange(0, output.length - 2048);
      }
    } else if (event is CommandExited) {
      exit = event;
    }
  }
  return (
    exitCode: exit?.exitCode ?? -1,
    outputTail: utf8.decode(output, allowMalformed: true),
  );
}
