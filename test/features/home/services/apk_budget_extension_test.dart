import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/apk_analysis_guard.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/features/home/services/tool_handler_service.dart';

/// Agent M5：`apk_budget_extension` 提问的回答必须落到守卫的预算上。
///
/// 过去守卫拦下调用后，信封让模型问用户「追加 40 次 / 追加 80 次」，但回答
/// 回来后没有任何代码读它、调 `grantBudget`——用户点了追加，守卫仍耗尽。
/// 这里钉死：解析档位（40/80）→ 落到守卫 → 被拦的调用随即放行；含糊、
/// 拒绝、跳过、无关回答一律不追加。
void main() {
  const questionId = ToolHandlerService.apkBudgetExtensionQuestionId;

  AskUserAnswerValue single(String value) =>
      AskUserAnswerValue.single(value: value, custom: false);

  test('三语按钮文本都能解析出档位：40 → 40，80 → 80', () {
    expect(ToolHandlerService.budgetGrantForAnswer(single('追加 40 次')), 40);
    expect(ToolHandlerService.budgetGrantForAnswer(single('追加 80 次')), 80);
    expect(ToolHandlerService.budgetGrantForAnswer(single('Add 40 more')), 40);
    expect(ToolHandlerService.budgetGrantForAnswer(single('Add 80 more')), 80);
    expect(ToolHandlerService.budgetGrantForAnswer(single('أضف 40')), 40);
    expect(ToolHandlerService.budgetGrantForAnswer(single('أضف 80')), 80);
    // 自定义文本里明确只写一个档位也算数。
    expect(ToolHandlerService.budgetGrantForAnswer(single('40')), 40);
    expect(ToolHandlerService.budgetGrantForAnswer(single('只要 80')), 80);
  });

  test('停止/拒绝回答不追加', () {
    expect(ToolHandlerService.budgetGrantForAnswer(single('停止并汇报')), isNull);
    expect(
      ToolHandlerService.budgetGrantForAnswer(single('Stop and report')),
      isNull,
    );
    expect(
      ToolHandlerService.budgetGrantForAnswer(single('أوقف وقدّم تقريرًا')),
      isNull,
    );
    expect(ToolHandlerService.budgetGrantForAnswer(single('不用了')), isNull);
  });

  test('含糊回答不追加：同时出现 40 与 80、或两者皆无', () {
    expect(
      ToolHandlerService.budgetGrantForAnswer(single('40 和 80 都要')),
      isNull,
    );
    expect(
      ToolHandlerService.budgetGrantForAnswer(single('both 40 and 80 please')),
      isNull,
    );
    expect(ToolHandlerService.budgetGrantForAnswer(single('越多越好')), isNull);
    expect(
      ToolHandlerService.budgetGrantForAnswer(single('give me 100')),
      isNull,
    );
    // 「400」是完整数字 400，不是 40——不能误读。
    expect(ToolHandlerService.budgetGrantForAnswer(single('400')), isNull);
    expect(ToolHandlerService.budgetGrantForAnswer(single('140')), isNull);
  });

  test('跳过与空回答不追加', () {
    expect(
      ToolHandlerService.budgetGrantForAnswer(
        const AskUserAnswerValue.skipped(kind: AskUserQuestionKind.single),
      ),
      isNull,
    );
    expect(ToolHandlerService.budgetGrantForAnswer(null), isNull);
  });

  test('多选回答：只含一个档位时追加，含两个时不追加', () {
    expect(
      ToolHandlerService.budgetGrantForAnswer(
        const AskUserAnswerValue.multi(value: ['追加 80 次'], custom: false),
      ),
      80,
    );
    expect(
      ToolHandlerService.budgetGrantForAnswer(
        const AskUserAnswerValue.multi(
          value: ['追加 40 次', '追加 80 次'],
          custom: false,
        ),
      ),
      isNull,
    );
  });

  ApkAnalysisGuard exhaustedGuard() {
    final guard = ApkAnalysisGuard()..begin('解锁会员');
    for (var i = 0; i < 40; i++) {
      expect(
        guard.before(LocalToolNames.dexXref, {'qualifiedId': 'method$i'}).allowed,
        isTrue,
      );
    }
    final blocked = guard.before(LocalToolNames.dexXref, const {
      'qualifiedId': 'method-next',
    });
    expect(blocked.allowed, isFalse);
    expect(blocked.canRequestBudget, isTrue);
    return guard;
  }

  test('回答 40 落到守卫：被拦的调用随即放行，用户追加记 40', () {
    final guard = exhaustedGuard();
    ToolHandlerService.applyBudgetExtensionToGuard(
      guard,
      AskUserResult.answer({questionId: single('追加 40 次')}),
    );
    expect(
      guard.before(LocalToolNames.dexXref, const {
        'qualifiedId': 'method-next',
      }).allowed,
      isTrue,
    );
    expect(guard.snapshot()['budget']['callsCap']['verify'], 80);
    expect(guard.snapshot()['budget']['callsCap']['userGranted'], 40);
  });

  test('回答 80 落到守卫：被拦的调用随即放行，用户追加记 80', () {
    final guard = exhaustedGuard();
    ToolHandlerService.applyBudgetExtensionToGuard(
      guard,
      AskUserResult.answer({questionId: single('Add 80 more')}),
    );
    expect(
      guard.before(LocalToolNames.dexXref, const {
        'qualifiedId': 'method-next',
      }).allowed,
      isTrue,
    );
    expect(guard.snapshot()['budget']['callsCap']['verify'], 120);
    expect(guard.snapshot()['budget']['callsCap']['userGranted'], 80);
  });

  test('无关回答与停止回答不追加：守卫继续拦', () {
    final guard = exhaustedGuard();
    ToolHandlerService.applyBudgetExtensionToGuard(
      guard,
      AskUserResult.answer({'some_other_question': single('追加 40 次')}),
    );
    ToolHandlerService.applyBudgetExtensionToGuard(
      guard,
      AskUserResult.answer({questionId: single('停止并汇报')}),
    );
    ToolHandlerService.applyBudgetExtensionToGuard(
      guard,
      AskUserResult.answer({questionId: single('40 和 80 都要')}),
    );
    expect(
      guard.before(LocalToolNames.dexXref, const {
        'qualifiedId': 'method-next',
      }).allowed,
      isFalse,
    );
    expect(guard.snapshot()['budget']['callsCap']['userGranted'], 0);
  });
}
