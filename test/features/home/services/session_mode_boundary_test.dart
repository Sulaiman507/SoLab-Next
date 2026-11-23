import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';

/// APK 边界按钮（2026-11-24）：用户用输入框上方的边界按钮设定本会话的
/// 执行边界（قراءة/تعديل）。边界是硬限制——声明面（filterDefinitions）
/// 与执行期（denyReason）两处咽喉都按它拦截，且模式切换不得覆盖它。
void main() {
  setUp(SessionModeRuntime.reset);
  tearDown(SessionModeRuntime.reset);

  group('SessionModePolicy boundary', () {
    test('read-only boundary blocks mutation in build mode', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(policy.allowsMutation, isFalse);
      expect(policy.effectiveBoundary, ApkExecutionMode.analyzeOnly);
    });

    test('modify boundary allows mutation in build mode', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.modify,
      );
      expect(policy.allowsMutation, isTrue);
    });

    test('read-only boundary wins over a set goal', () {
      const policy = SessionModePolicy(
        mode: SessionMode.goal,
        goal: '把登录页改好',
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(policy.allowsMutation, isFalse);
    });

    test('no boundary defaults to modify (previous behavior)', () {
      const policy = SessionModePolicy(mode: SessionMode.build);
      expect(policy.effectiveBoundary, ApkExecutionMode.modify);
      expect(policy.allowsMutation, isTrue);
    });

    test('denyReason names the boundary, not the mode', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      final denial = policy.denyReason('patch_apk_dex_methods');
      expect(denial?['error'], 'boundary_readonly');
      expect(denial?['message'] as String, contains('boundary'));
      expect(policy.denyReason('dex_search'), isNull);
    });

    test('filterDefinitions strips mutation tools when read-only', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      final defs = [
        {'function': {'name': 'dex_search'}},
        {'function': {'name': 'patch_apk_dex_methods'}},
        {'function': {'name': 'apk_sign'}},
      ];
      final kept = policy.filterDefinitions(defs);
      expect(
        kept.map((d) => (d['function'] as Map)['name']),
        ['dex_search'],
      );
    });

    test('promptHint tells the model the boundary is read-only', () {
      const policy = SessionModePolicy(
        mode: SessionMode.build,
        boundary: ApkExecutionMode.analyzeOnly,
      );
      expect(policy.promptHint, contains('READ-ONLY'));
    });
  });

  group('SessionModeRuntime boundary', () {
    test('setBoundary is visible to policyFor and denyReason', () {
      SessionModeRuntime.apply(
        'conv-a',
        const SessionModePolicy(mode: SessionMode.build),
      );
      SessionModeRuntime.setBoundary('conv-a', ApkExecutionMode.analyzeOnly);
      expect(
        SessionModeRuntime.boundaryFor('conv-a'),
        ApkExecutionMode.analyzeOnly,
      );
      expect(SessionModeRuntime.policyFor('conv-a').allowsMutation, isFalse);
      expect(
        SessionModeRuntime.denyReason('conv-a', 'apk_sign')?['error'],
        'boundary_readonly',
      );
      // other conversation unaffected
      expect(SessionModeRuntime.boundaryFor('conv-b'), isNull);
      expect(SessionModeRuntime.policyFor('conv-b').allowsMutation, isTrue);
    });

    test('mode switches do not wipe an explicit boundary', () {
      SessionModeRuntime.apply(
        'conv-a',
        const SessionModePolicy(
          mode: SessionMode.build,
          boundary: ApkExecutionMode.analyzeOnly,
        ),
      );
      // /goal switch (no boundary in the new policy) must keep read-only.
      SessionModeRuntime.apply(
        'conv-a',
        const SessionModePolicy(mode: SessionMode.goal, goal: '改登录页'),
      );
      expect(
        SessionModeRuntime.boundaryFor('conv-a'),
        ApkExecutionMode.analyzeOnly,
      );
      expect(SessionModeRuntime.policyFor('conv-a').allowsMutation, isFalse);
    });

    test('reset clears the boundary of that conversation only', () {
      SessionModeRuntime.setBoundary('conv-a', ApkExecutionMode.analyzeOnly);
      SessionModeRuntime.setBoundary('conv-b', ApkExecutionMode.analyzeOnly);
      SessionModeRuntime.reset('conv-a');
      expect(SessionModeRuntime.boundaryFor('conv-a'), isNull);
      expect(
        SessionModeRuntime.boundaryFor('conv-b'),
        ApkExecutionMode.analyzeOnly,
      );
    });
  });

  group('SessionModeStore boundary', () {
    test(
      'boundary round-trips through prefs and is cleared with the conversation',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = SessionModeStore();
        expect(await store.boundaryOf('conv-a'), isNull);
        await store.setBoundary('conv-a', ApkExecutionMode.analyzeOnly);
        expect(
          await store.boundaryOf('conv-a'),
          ApkExecutionMode.analyzeOnly,
        );
        await store.setBoundary('conv-a', ApkExecutionMode.modify);
        expect(await store.boundaryOf('conv-a'), ApkExecutionMode.modify);
        await store.clearConversation('conv-a');
        expect(await store.boundaryOf('conv-a'), isNull);
      },
    );
  });
}
