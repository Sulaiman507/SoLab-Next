import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

/// Perf M7 (2026-11-25): MCP heavy timeout.
///
/// The audit found the 5 min heavy cap — and the 45 s default most APK
/// tools actually got — firing routinely under TCG while the native task
/// kept running as a zombie. These tests pin the fix without waiting out
/// a real 15-minute timeout: production values are asserted through
/// [McpHttpServer.debugToolTimeoutFor], and timeout behaviour is driven
/// through [McpHttpServer.debugEnqueueToolCall] with a short test-only
/// override ([McpHttpServer.debugTimeoutOverride]).
void main() {
  final server = McpHttpServer.instance;

  tearDown(() {
    server.debugTimeoutOverride = null;
    server.debugQueueWaitOverride = null;
    server.debugClearLanes();
  });

  test('Perf M7: APK toolchain tools get the 15-minute timeout', () {
    const apkTools = <String>{
      LocalToolNames.jadxDecompile,
      LocalToolNames.apkRebuild,
      LocalToolNames.apkAnalyzeWorkspace,
      LocalToolNames.apkPatchDex,
      LocalToolNames.apkPatchDexStrings,
      LocalToolNames.apkPatchManifest,
      LocalToolNames.apkSignatureBypass,
      LocalToolNames.apkSign,
      LocalToolNames.soAnalyze,
      LocalToolNames.soPatchIntoApk,
      LocalToolNames.dexSearch,
      LocalToolNames.dexXref,
      LocalToolNames.classOutline,
      LocalToolNames.stringScan,
      LocalToolNames.smaliRead,
      LocalToolNames.apkArchive,
    };
    for (final tool in apkTools) {
      expect(
        server.debugToolTimeoutFor(tool),
        const Duration(minutes: 15),
        reason:
            '$tool runs the native APK toolchain and must survive '
            'a multi-minute jadx/apktool step under TCG',
      );
    }
    // jadx was the worst case before the fix: it was not in the old
    // heavy list at all, so it got the 45 s default.
    expect(
      server.debugToolTimeoutFor(LocalToolNames.jadxDecompile),
      isNot(const Duration(seconds: 45)),
    );
    // A light so_analyze read keeps the long APK timeout too (it had the
    // 5 min heavy cap before; dropping it to the 45 s default would be a
    // regression for a tool whose own name is in the APK set).
    expect(
      server.debugToolTimeoutFor(
        LocalToolNames.soAnalyze,
        const <String, dynamic>{'action': 'hexdump'},
      ),
      const Duration(minutes: 15),
    );
  });

  test('Perf M7: non-APK timeouts are unchanged', () {
    // runWorkflow keeps the 5 min heavy cap.
    expect(
      server.debugToolTimeoutFor(LocalToolNames.runWorkflow),
      const Duration(minutes: 5),
    );
    // async=true on a non-APK tool keeps the 5 min heavy cap.
    expect(
      server.debugToolTimeoutFor(
        LocalToolNames.apkToolMap,
        const <String, dynamic>{'async': true},
      ),
      const Duration(minutes: 5),
    );
    // Ordinary tools keep the 45 s default.
    expect(
      server.debugToolTimeoutFor(LocalToolNames.apkToolMap),
      const Duration(seconds: 45),
    );
    // File reads keep the 15 s cap, device IO keeps the 5 s cap.
    expect(
      server.debugToolTimeoutFor(LocalToolNames.file, const <String, dynamic>{
        'action': 'read',
      }),
      const Duration(seconds: 15),
    );
    expect(
      server.debugToolTimeoutFor(LocalToolNames.clipboard),
      const Duration(seconds: 5),
    );
  });

  test('Perf M7: timeout error names the tool, the timeout, and that '
      'the task was NOT cancelled', () {
    final decoded =
        jsonDecode(
              server.debugTimeoutError(
                LocalToolNames.jadxDecompile,
                const Duration(minutes: 15),
                heavy: true,
              ),
            )
            as Map<String, dynamic>;
    final error = decoded['error'] as Map<String, dynamic>;
    expect(decoded['ok'], isFalse);
    expect(error['code'], 'tool_busy_timeout');
    final message = error['message'].toString();
    expect(message, contains('jadx_decompile'));
    expect(message, contains('900 s (15 min)'));
    expect(message, contains('NOT cancelled'));
    expect(message, contains('still running'));
    // _toolErrorOutput spreads `details` into `error` (no top-level
    // `details` key survives unifyFailure).
    expect(error['toolName'], 'jadx_decompile');
    expect(error['timeoutSeconds'], 900);
    expect(error['taskCancelled'], isFalse);
    expect(error['underlyingTask'], 'still_running');
    expect(error['heavyLaneCooldownSeconds'], 120);
    final actions = decoded['nextActions'] as List<dynamic>;
    expect(actions, isNotEmpty);
    expect((actions.first as Map<String, dynamic>)['action'], 'poll_or_wait');
  });

  test('Perf M7: timeout error for a non-heavy tool carries no lane '
      'cooldown and formats sub-second timeouts', () {
    final decoded =
        jsonDecode(
              server.debugTimeoutError(
                LocalToolNames.apkToolMap,
                const Duration(milliseconds: 250),
                heavy: false,
              ),
            )
            as Map<String, dynamic>;
    final error = decoded['error'] as Map<String, dynamic>;
    expect(error['code'], 'tool_busy_timeout');
    expect(error['message'].toString(), contains('250ms'));
    expect(error['timeoutSeconds'], 0);
    expect(error['timeoutMs'], 250);
    expect(error['taskCancelled'], isFalse);
    expect(error.containsKey('heavyLaneCooldownSeconds'), isFalse);
  });

  test(
    'Perf M7: a non-heavy timeout releases the write gate at once',
    () async {
      server.debugTimeoutOverride = const Duration(milliseconds: 100);
      final slow = Completer<String>();
      await expectLater(
        server.debugEnqueueToolCall<String>(
          LocalToolNames.file,
          const <String, dynamic>{'action': 'copy'},
          () => slow.future,
          isReadOnly: false,
        ),
        throwsA(isA<TimeoutException>()),
      );
      // Non-heavy: the blocked marker is settled on timeout (no zombie
      // holding hundreds of MB), so nothing stays blocked.
      expect(server.debugBlockedWriteToolName, isNull);
      // And the lane gate itself advanced: a follow-up call runs at once
      // instead of queuing behind the timed-out Future forever.
      final fast = await server.debugEnqueueToolCall<String>(
        LocalToolNames.file,
        const <String, dynamic>{'action': 'copy'},
        () async => 'fast-ok',
        isReadOnly: false,
      );
      expect(fast, 'fast-ok');
    },
  );

  test('C-5: queue-wait budget is the tool timeout capped at 5 minutes', () {
    expect(
      server.debugQueueWaitFor(LocalToolNames.file, const <String, dynamic>{
        'action': 'write',
      }),
      const Duration(seconds: 45),
    );
    expect(
      server.debugQueueWaitFor(LocalToolNames.file, const <String, dynamic>{
        'action': 'read',
      }),
      const Duration(seconds: 15),
    );
    // Heavy APK tools: 15 min execution timeout, but queue wait caps at
    // 5 min (same bound as the Kotlin heavy gate) then tool_busy.
    expect(
      server.debugQueueWaitFor(LocalToolNames.jadxDecompile),
      const Duration(minutes: 5),
    );
    expect(
      server.debugQueueWaitFor(LocalToolNames.runWorkflow),
      const Duration(minutes: 5),
    );
    // Envelope: tool_busy, explicitly NOT executed (the opposite of the
    // tool_busy_timeout still-running semantics), retry/async guidance.
    final decoded =
        jsonDecode(
              server.debugQueueBusyError(
                LocalToolNames.file,
                const Duration(seconds: 45),
              ),
            )
            as Map<String, dynamic>;
    final error = decoded['error'] as Map<String, dynamic>;
    expect(error['code'], 'tool_busy');
    expect(error['message'].toString(), contains('NOT executed'));
    expect(error['executed'], isFalse);
    expect(error['queueWaitSeconds'], 45);
  });

  test('C-5: queue wait expiry returns tool_busy and the expired waiter '
      'never executes', () async {
    server.debugTimeoutOverride = const Duration(seconds: 5);
    server.debugQueueWaitOverride = const Duration(milliseconds: 100);
    final blocker = Completer<String>();
    final blocking = server.debugEnqueueToolCall<String>(
      LocalToolNames.file,
      const <String, dynamic>{'action': 'copy'},
      () => blocker.future,
      isReadOnly: false,
    );
    var waiterRan = false;
    await expectLater(
      server.debugEnqueueToolCall<String>(
        LocalToolNames.file,
        const <String, dynamic>{'action': 'copy'},
        () async {
          waiterRan = true;
          return 'waiter';
        },
        isReadOnly: false,
      ),
      throwsA(
        isA<McpQueueWaitExpiredException>()
            .having((e) => e.code, 'code', 'tool_busy')
            .having((e) => e.toolName, 'toolName', LocalToolNames.file),
      ),
    );
    expect(waiterRan, isFalse);
    blocker.complete('blocker-done');
    expect(await blocking, 'blocker-done');
    // Give the expired slot its turn in the chain: it must be skipped,
    // not executed late, and must not wedge the lane.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(waiterRan, isFalse, reason: 'expired waiter must never execute');
    final fast = await server.debugEnqueueToolCall<String>(
      LocalToolNames.file,
      const <String, dynamic>{'action': 'copy'},
      () async => 'fast-ok',
      isReadOnly: false,
    );
    expect(fast, 'fast-ok');
  });

  test(
    'C-5: heavy-gate wait expiry frees the lane and never executes',
    () async {
      server.debugTimeoutOverride = const Duration(seconds: 5);
      server.debugQueueWaitOverride = const Duration(milliseconds: 100);
      final heavyBlocker = Completer<String>();
      // Heavy read occupies the global heavy gate.
      final blocking = server.debugEnqueueToolCall<String>(
        LocalToolNames.apkRebuild,
        const <String, dynamic>{},
        () => heavyBlocker.future,
        isReadOnly: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      var waiterRan = false;
      // Heavy write acquires the write lane, then waits on the heavy gate.
      await expectLater(
        server.debugEnqueueToolCall<String>(
          LocalToolNames.apkRebuild,
          const <String, dynamic>{},
          () async {
            waiterRan = true;
            return 'waiter';
          },
          isReadOnly: false,
        ),
        throwsA(isA<McpQueueWaitExpiredException>()),
      );
      expect(waiterRan, isFalse);
      // The expired heavy waiter held the write lane while waiting on the
      // heavy gate; expiry must free the lane for a light write even though
      // the heavy blocker is still running.
      server.debugQueueWaitOverride = const Duration(seconds: 2);
      final fast = await server.debugEnqueueToolCall<String>(
        LocalToolNames.file,
        const <String, dynamic>{'action': 'copy'},
        () async => 'fast-ok',
        isReadOnly: false,
      );
      expect(fast, 'fast-ok');
      heavyBlocker.complete('heavy-done');
      expect(await blocking, 'heavy-done');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(waiterRan, isFalse, reason: 'expired waiter must never execute');
    },
  );

  // Declared last on purpose: the timed-out heavy task leaves its heavy
  // hold until the 2-minute cooldown timer fires, so no later test in
  // this file may enqueue another heavy task.
  test('Perf M7: a heavy timeout keeps the heavy lane isolated but '
      'releases the gate Future', () async {
    server.debugTimeoutOverride = const Duration(milliseconds: 100);
    final slow = Completer<String>();
    await expectLater(
      server.debugEnqueueToolCall<String>(
        LocalToolNames.apkRebuild,
        const <String, dynamic>{},
        () => slow.future,
        isReadOnly: false,
      ),
      throwsA(isA<TimeoutException>()),
    );
    // Heavy: the zombie is still running and holding heap, so the lane
    // stays isolated (next heavy tool is refused until the task ends or
    // the 2-minute cooldown expires) — it must NOT be silently released.
    expect(server.debugBlockedWriteToolName, 'apk_rebuild');
    // But the gate Future itself advanced on timeout: a non-heavy call
    // through the enqueue machinery is not wedged behind the zombie's
    // Future (the blocked marker above is a separate, _callTool-level
    // refusal — already covered by the D17 HTTP test).
    final fast = await server.debugEnqueueToolCall<String>(
      LocalToolNames.file,
      const <String, dynamic>{'action': 'copy'},
      () async => 'fast-ok',
      isReadOnly: false,
    );
    expect(fast, 'fast-ok');
  });
}
