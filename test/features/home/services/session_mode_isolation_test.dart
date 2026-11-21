import 'package:flutter_test/flutter_test.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';

/// 会话模式的**跨会话隔离**回归（2026-09-28 复审修复）。
///
/// 历史缺陷：`SessionModeRuntime` 是一个进程级静态策略，外加
/// `ToolApprovalService.bypassAllApprovals` 这个全局布尔。后果是 A 会话 `/goal`
/// 之后，B 会话的高风险工具（patch / sign / install）也走免审批分支——审批门被
/// 跨会话拆掉，而且没有任何 UI 提示。
///
/// 这里钉住不变量：免审批**只**对写入模式的会话生效；其它会话、以及没有会话
/// 上下文的调用（MCP 面、后台）一律照常走审批，宁可多问一次也不静默放行。
void main() {
  setUp(SessionModeRuntime.reset);
  tearDown(SessionModeRuntime.reset);

  test('免审批只对写入模式的会话生效，其它会话与无上下文调用都不受影响', () {
    SessionModeRuntime.apply(
      'conv-a',
      const SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好'),
    );

    expect(SessionModeRuntime.modeFor('conv-a'), SessionMode.goal);
    expect(SessionModeRuntime.policyFor('conv-a').bypassesApproval, isTrue);
    expect(ToolApprovalService.bypassesApprovalsFor('conv-a'), isTrue);

    // 另一个会话没切过模式：必须还是默认 build，且不免审批。
    expect(SessionModeRuntime.modeFor('conv-b'), SessionMode.build);
    expect(SessionModeRuntime.policyFor('conv-b').bypassesApproval, isFalse);
    expect(ToolApprovalService.bypassesApprovalsFor('conv-b'), isFalse);

    // 没有会话上下文（MCP 面 / 后台）→ 绝不跳过审批。
    expect(ToolApprovalService.bypassesApprovalsFor(null), isFalse);
    expect(ToolApprovalService.bypassesApprovalsFor('   '), isFalse);
    expect(SessionModeRuntime.modeFor(null), SessionMode.build);
  });

  test('审批门：owner 会话直接放行，其它会话与无上下文照常挂待审批', () async {
    final service = ToolApprovalService();
    SessionModeRuntime.apply(
      'conv-owner',
      const SessionModePolicy(mode: SessionMode.goal, goal: '把登录页改好'),
    );

    final approved = await service.requestApproval(
      toolCallId: 'call-owner',
      toolName: 'apk_sign',
      arguments: const <String, dynamic>{},
      conversationId: 'conv-owner',
    );
    expect(approved.approved, isTrue, reason: '/goal 会话免审批');
    expect(service.isPending('call-owner', conversationId: 'conv-owner'), isFalse);

    // conv-other 没切 /goal：同一个工具必须仍然停在待审批，不能静默放行。
    var otherCompleted = false;
    final other = service
        .requestApproval(
          toolCallId: 'call-other',
          toolName: 'apk_sign',
          arguments: const <String, dynamic>{},
          conversationId: 'conv-other',
        )
        .then((result) {
          otherCompleted = true;
          return result;
        });
    expect(service.isPending('call-other', conversationId: 'conv-other'), isTrue);
    expect(otherCompleted, isFalse, reason: '非 owner 会话不得被跳过');

    // 无会话上下文同样不免审批。
    final unscoped = service.requestApproval(
      toolCallId: 'call-unscoped',
      toolName: 'apk_sign',
      arguments: const <String, dynamic>{},
    );
    expect(service.isPending('call-unscoped'), isTrue);

    service.deny('call-other', conversationId: 'conv-other', reason: 'test');
    expect((await other).approved, isFalse);
    service.cancelAll();
    expect((await unscoped).approved, isFalse);
  });

  test('reset 只清指定会话，其它会话的策略与免审批保留', () {
    SessionModeRuntime.apply(
      'conv-x',
      const SessionModePolicy(mode: SessionMode.plan),
    );
    SessionModeRuntime.apply(
      'conv-y',
      const SessionModePolicy(mode: SessionMode.goal, goal: 'g'),
    );

    SessionModeRuntime.reset('conv-x');
    expect(SessionModeRuntime.modeFor('conv-x'), SessionMode.build);
    expect(ToolApprovalService.bypassesApprovalsFor('conv-x'), isFalse);
    expect(SessionModeRuntime.modeFor('conv-y'), SessionMode.goal);
    expect(ToolApprovalService.bypassesApprovalsFor('conv-y'), isTrue);
  });
}
