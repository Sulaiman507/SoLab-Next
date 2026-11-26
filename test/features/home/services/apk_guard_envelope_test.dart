import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/apk_analysis_guard.dart';
import 'package:solab/features/home/services/tool_handler_service.dart';

/// APK 分析守卫拦截信封的契约（`docs/上游对接进度.md` §12.5-A）。
///
/// 守卫本体用例见 `apk_analysis_guard_test.dart`；这里只守「拦下之后回给模型什么」。
void main() {
  Map<String, dynamic> decode(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  test('普通拦截：apk_analysis_guard_blocked + 换路径指引，不带提问参数', () {
    final envelope = decode(
      ToolHandlerService.apkGuardBlockEnvelope(
        const ApkAnalysisGuardDecision.block('同一目标的验证预算已用完。'),
        'so_analyze',
      ),
    );
    expect(envelope['type'], 'tool_error');
    expect(envelope['error'], 'apk_analysis_guard_blocked');
    expect(envelope['tool'], 'so_analyze');
    expect(envelope['message'], '同一目标的验证预算已用完。');
    expect(envelope['instruction'], contains('Do not call again'));
    expect(envelope.containsKey('questionArguments'), isFalse);
    expect(envelope.containsKey('nextRequiredTool'), isFalse);
  });

  test('可申请预算：要求先向用户授权，并给出 ask_user 提问参数与 MCP 兜底文案', () {
    final envelope = decode(
      ToolHandlerService.apkGuardBlockEnvelope(
        const ApkAnalysisGuardDecision.block(
          'APK 分析文本预算已用完。',
          canRequestBudget: true,
        ),
        'apk_read_text',
      ),
    );
    expect(envelope['error'], 'apk_analysis_budget_authorization_required');
    expect(envelope['nextRequiredTool'], 'ask_user_input_v0');
    expect(envelope['mcpFallback'], contains("user's explicit authorization"));
    final questions = (envelope['questionArguments'] as Map)['questions'] as List;
    expect(questions, hasLength(1));
    final question = questions.single as Map;
    expect(question['id'], 'apk_budget_extension');
    expect(question['type'], 'single');
    expect(question['options'], <String>['追加 40 次', '追加 80 次', '停止并汇报']);
  });

  test('放行决定不会走到信封分支（allowed=true 时不应被调用）', () {
    // 契约：只有 !allowed 才调用本函数；这里显式确认 allow() 的字段语义，
    // 防止将来有人把判断写成 `if (decision.canRequestBudget)` 之类。
    const allow = ApkAnalysisGuardDecision.allow();
    expect(allow.allowed, isTrue);
    expect(allow.canRequestBudget, isFalse);
  });
}
