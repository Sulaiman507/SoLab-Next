import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/apk_task_chain_verdict.dart';

/// 报告 2-20 守护：语义挖掘必须有**可判定**的「不适用」，而不是让模型在
/// 「没有这个功能」「描述不够具体」「探针坏了」之间自己猜——三种情况的正确动作
/// 完全不同。
void main() {
  group('FIELD_CANDIDATE_MINE 判定分级', () {
    test('有候选 → candidates_found，可以往下走', () {
      final r = TaskChainVerdicts.classifyFieldCandidates(
        hasCandidates: true,
        outlineFailed: false,
      );
      expect(r.verdict, TaskChainVerdict.candidatesFound);
      expect(r.verdict.wire, 'candidates_found');
      expect(r.verdict.applicable, isTrue);
      expect(r.reason, TaskChainVerdicts.reasonCandidatesFound);
    });

    test('有候选类但拿不到字段体 → inconclusive（补证据，不是下结论）', () {
      final r = TaskChainVerdicts.classifyFieldCandidates(
        hasCandidates: false,
        outlineFailed: true,
      );
      expect(r.verdict, TaskChainVerdict.inconclusive);
      expect(r.verdict.applicable, isTrue, reason: '证据不全不等于不适用');
      expect(r.reason, TaskChainVerdicts.reasonOutlineUnavailable);
      expect(
        TaskChainVerdicts.nextActionsFor(r.verdict),
        isNotEmpty,
        reason: '必须给出可执行出口',
      );
    });

    test('跑完零线索 → not_applicable，且明确不许断言「功能不存在」', () {
      final r = TaskChainVerdicts.classifyFieldCandidates(
        hasCandidates: false,
        outlineFailed: false,
      );
      expect(r.verdict, TaskChainVerdict.notApplicable);
      expect(r.verdict.applicable, isFalse);
      expect(r.reason, TaskChainVerdicts.reasonSemanticNotFound);
      final message = TaskChainVerdicts.messageFor(r.verdict);
      expect(message, contains('does not mean the feature does not exist'));
      expect(message, contains('the feature does not exist'));
    });

    test('探针不可用 → probe_unavailable：连适用与否都判不了', () {
      const verdict = TaskChainVerdict.probeUnavailable;
      expect(verdict.wire, 'probe_unavailable');
      expect(verdict.applicable, isFalse);
      expect(
        TaskChainVerdicts.messageFor(verdict),
        contains('cannot be judged'),
      );
      final actions = TaskChainVerdicts.nextActionsFor(verdict);
      expect(actions, isNotEmpty);
      expect(actions.join(' '), contains('Do not report a probe failure'));
    });

    test('四档取值互不相同（wire 契约）', () {
      final wires = TaskChainVerdict.values.map((v) => v.wire).toSet();
      expect(wires, hasLength(TaskChainVerdict.values.length));
    });
  });

  _outcomeCases();
}

/// 报告 2-22：`ok` 与 `failureReason` 的语义必须能被机器判定，而不是让调用方自己
/// 拼「ok 且 failureReason 为空」这个启发式（写错就把不完整当完成）。
void _outcomeCases() {
  group('链结果 outcome（报告 2-22）', () {
    test('ok + 无 failureReason + 有候选 → succeeded', () {
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: true,
          verdict: TaskChainVerdict.candidatesFound.wire,
        ),
        'succeeded',
      );
    });

    test('零线索 → not_applicable；只有类没有字段体 → incomplete', () {
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: true,
          failureReason: 'NO_CANDIDATES',
          verdict: TaskChainVerdict.notApplicable.wire,
        ),
        'not_applicable',
        reason: '语义挖掘零线索是「不适用」，比 incomplete 更准确',
      );
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: true,
          failureReason: 'OUTLINE_UNAVAILABLE',
        ),
        'incomplete',
      );
    });

    test('ok + verdict=inconclusive → incomplete', () {
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: true,
          verdict: TaskChainVerdict.inconclusive.wire,
        ),
        'incomplete',
      );
    });

    test('ok + verdict=probe_unavailable → not_applicable（连判都判不了）', () {
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: true,
          verdict: TaskChainVerdict.probeUnavailable.wire,
        ),
        'not_applicable',
      );
    });

    test('ok=false 一律 failed，哪怕带着 failureReason', () {
      expect(
        TaskChainVerdicts.outcomeFor(
          ok: false,
          failureReason: 'DEX_SEARCH_FAILED',
        ),
        'failed',
      );
    });

    test('ok + 空 failureReason → succeeded（不误伤）', () {
      expect(TaskChainVerdicts.outcomeFor(ok: true), 'succeeded');
      expect(
        TaskChainVerdicts.outcomeFor(ok: true, failureReason: '   '),
        'succeeded',
      );
    });
  });
}
