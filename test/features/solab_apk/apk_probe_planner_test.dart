import 'package:flutter_test/flutter_test.dart';
import 'package:solab/features/solab_apk/services/apk_probe_planner.dart';

void main() {
  group('固定 cost 表（蓝图 §5.3 示意代价）', () {
    test('STRING=1 FIELD_USAGE=2 XREF=3 METHOD_BODY=5', () {
      expect(ApkProbeCost.stringRule, 1);
      expect(ApkProbeCost.fieldUsage, 2);
      expect(ApkProbeCost.xref, 3);
      expect(ApkProbeCost.methodBody, 5);
      expect(
        ApkProbeKind.costOf(ApkProbeKind.methodBody),
        ApkProbeCost.methodBody,
      );
    });
  });

  group('ApkProbePlanner.decide（固定规则）', () {
    test('初始状态 → R1 优先 FIELD_USAGE（cost 2）', () {
      final d = ApkProbePlanner.decide(const ProbeEvidenceState(), seq: 1);
      expect(d.action, 'probe');
      expect(d.nextProbe, ApkProbeKind.fieldUsage);
      expect(d.rule, Rules.r1NoWriterEvidence);
      expect(d.nextProbeCost, 2);
      expect(d.patchAllowed, false); // 探针阶段证据未收束
    });

    test('只读无写入方 → R2 收束 + patch 禁止（蓝图规则 2）', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(hasFieldUsage: true, writes: 0, reads: 4),
        seq: 2,
      );
      expect(d.action, 'stop');
      expect(d.rule, Rules.r2NoPatchWithoutDirectEvidence);
      expect(d.gap, 'NO_WRITER');
      expect(d.patchAllowed, false);
    });

    test('唯一写入方 → R6 读方法体（cost 5）', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(hasFieldUsage: true, writes: 1, reads: 3),
        seq: 2,
      );
      expect(d.action, 'probe');
      expect(d.nextProbe, ApkProbeKind.methodBody);
      expect(d.rule, Rules.r6WriterBody);
      expect(d.nextProbeCost, 5);
    });

    test('多竞争写入方 → R3 独立第三探针（蓝图规则 3）', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(hasFieldUsage: true, writes: 3, reads: 1),
        seq: 2,
      );
      expect(d.nextProbe, ApkProbeKind.methodBody);
      expect(d.rule, Rules.r3CompetingTargets);
      expect(d.reason, contains('competing writers'));
    });

    test('有方法体无 caller → R4B 补 caller 摘要（cost 3）', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(
          hasFieldUsage: true,
          writes: 1,
          hasMethodBody: true,
          costSpent: 7,
        ),
        seq: 3,
      );
      expect(d.action, 'probe');
      expect(d.nextProbe, ApkProbeKind.xref);
      expect(d.rule, Rules.r4bCallersContext);
      expect(d.nextProbeCost, 3);
    });

    test('方法体 + caller 齐 → R4 停止，patchAllowed=true', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(
          hasFieldUsage: true,
          writes: 1,
          hasMethodBody: true,
          hasCallers: true,
          costSpent: 10,
        ),
        seq: 4,
      );
      expect(d.action, 'stop');
      expect(d.rule, Rules.r4StopOnDirectEvidence);
      expect(d.gap, isNull);
      expect(d.patchAllowed, true);
    });

    test('方法体但零写入方 → 先 R4B 补 caller，最终 R4 停止且 patch 关闭', () {
      final d1 = ApkProbePlanner.decide(
        const ProbeEvidenceState(
          hasFieldUsage: true,
          writes: 0,
          hasMethodBody: true,
        ),
        seq: 3,
      );
      // R4B：caller 摘要属链序补全，先于停止（预算内）。
      expect(d1.action, 'probe');
      expect(d1.nextProbe, ApkProbeKind.xref);
      // 补完后停止；零写入方 → R2 门禁关闭 patch。
      final d2 = ApkProbePlanner.decide(
        const ProbeEvidenceState(
          hasFieldUsage: true,
          writes: 0,
          hasMethodBody: true,
          hasCallers: true,
        ),
        seq: 4,
      );
      expect(d2.action, 'stop');
      expect(d2.rule, Rules.r4StopOnDirectEvidence);
      expect(d2.patchAllowed, false);
    });

    test('预算耗尽 → R5 收束报缺口', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(costSpent: ApkProbePlanner.defaultBudget),
        seq: 2,
      );
      expect(d.action, 'stop');
      expect(d.rule, Rules.r5BudgetExhausted);
      expect(d.gap, 'BUDGET_EXHAUSTED');
      expect(d.patchAllowed, false);
    });

    test('剩余预算付不起最便宜探针 → R5（剩余 1 < 5）', () {
      final d = ApkProbePlanner.decide(
        const ProbeEvidenceState(hasFieldUsage: true, writes: 1, costSpent: 14),
        seq: 3,
      );
      expect(d.action, 'stop');
      expect(d.rule, Rules.r5BudgetExhausted);
      expect(d.gap, 'BUDGET_EXHAUSTED');
    });
  });

  group('全链模拟（writes=1 快乐路径，程序决定 next probe）', () {
    test('FIELD_USAGE → METHOD_BODY → XREF_CALLERS → R4 停止，总 cost=10', () {
      var state = const ProbeEvidenceState();
      final log = <PlannerDecision>[];
      var seq = 0;
      var stopRule = '';
      while (seq < 20) {
        seq++;
        final d = ApkProbePlanner.decide(state, seq: seq);
        log.add(d);
        if (d.action == 'stop') {
          stopRule = d.rule ?? '';
          break;
        }
        // 模拟链体执行：按 nextProbe 推进证据状态与代价。
        switch (d.nextProbe) {
          case ApkProbeKind.fieldUsage:
            state = state.copyWith(
              hasFieldUsage: true,
              writes: 1,
              reads: 6,
              costSpent: state.costSpent + ApkProbeCost.fieldUsage,
            );
          case ApkProbeKind.methodBody:
            state = state.copyWith(
              hasMethodBody: true,
              costSpent: state.costSpent + ApkProbeCost.methodBody,
            );
          case ApkProbeKind.xref:
            state = state.copyWith(
              hasCallers: true,
              costSpent: state.costSpent + ApkProbeCost.xref,
            );
        }
      }
      expect(stopRule, Rules.r4StopOnDirectEvidence);
      expect(
        [for (final d in log) d.nextProbe ?? 'STOP'],
        [
          ApkProbeKind.fieldUsage,
          ApkProbeKind.methodBody,
          ApkProbeKind.xref,
          'STOP',
        ],
      );
      expect(state.costSpent, 10);
      expect(log.last.patchAllowed, true);
      // 决策日志可观察：每条带规则标签与剩余预算。
      for (final d in log) {
        expect(d.rule, isNotNull);
        expect(d.toLog(), contains('costRemaining'));
      }
    });
  });
}
