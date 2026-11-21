import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/features/home/services/tool_approval_service.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> expectStillPending(Future<dynamic> future) async {
  var completed = false;
  future.whenComplete(() {
    completed = true;
  });
  await Future<void>.delayed(Duration.zero);
  expect(completed, isFalse);
}

void main() {
  test(
    'two conversations sharing a placeholder id keep both Completers',
    () async {
      final service = ToolApprovalService();
      final futureA = service.requestApproval(
        toolCallId: 'round-0:tool-1',
        toolName: 'lookup',
        arguments: const {'q': 'a'},
        conversationId: 'conversation-a',
      );
      final futureB = service.requestApproval(
        toolCallId: 'round-0:tool-1',
        toolName: 'lookup',
        arguments: const {'q': 'b'},
        conversationId: 'conversation-b',
      );

      expect(service.pendingRequests, hasLength(2));
      expect(
        service.pendingFor(
          toolCallId: 'round-0:tool-1',
          conversationId: 'conversation-a',
        ),
        isNotNull,
      );
      expect(
        service.pendingFor(
          toolCallId: 'round-0:tool-1',
          conversationId: 'conversation-b',
        ),
        isNotNull,
      );

      service.approve('round-0:tool-1', conversationId: 'conversation-a');
      final resultA = await futureA;
      expect(resultA.approved, isTrue);
      await expectStillPending(futureB);
      expect(
        service.isPending('round-0:tool-1', conversationId: 'conversation-b'),
        isTrue,
      );
      expect(
        service.isPending('round-0:tool-1', conversationId: 'conversation-a'),
        isFalse,
      );

      service.approve('round-0:tool-1', conversationId: 'conversation-b');
      final resultB = await futureB;
      expect(resultB.approved, isTrue);
      expect(service.hasPending, isFalse);
    },
  );

  test(
    'requestApproval does not overwrite an existing Completer for the same key',
    () async {
      final service = ToolApprovalService();
      final first = service.requestApproval(
        toolCallId: 'round-0:tool-1',
        toolName: 'lookup',
        arguments: const {'q': 'first'},
        conversationId: 'conversation-a',
      );
      final second = service.requestApproval(
        toolCallId: 'round-0:tool-1',
        toolName: 'lookup',
        arguments: const {'q': 'second'},
        conversationId: 'conversation-a',
      );

      expect(service.pendingRequests, hasLength(1));
      service.approve('round-0:tool-1', conversationId: 'conversation-a');
      expect((await first).approved, isTrue);
      expect((await second).approved, isTrue);
    },
  );

  test('unscoped requests with the same toolCallId do not overwrite', () async {
    final service = ToolApprovalService();
    final first = service.requestApproval(
      toolCallId: 'round-0:tool-1',
      toolName: 'lookup',
      arguments: const {'q': 'first'},
    );
    final second = service.requestApproval(
      toolCallId: 'round-0:tool-1',
      toolName: 'lookup',
      arguments: const {'q': 'second'},
    );

    expect(service.pendingRequests, hasLength(2));
    await expectStillPending(first);
    await expectStillPending(second);

    service.cancelAll();
    expect((await first).approved, isFalse);
    expect((await second).approved, isFalse);
  });

  test('cancelForConversation leaves the other chat waiting', () async {
    final service = ToolApprovalService();
    final futureA = service.requestApproval(
      toolCallId: 'round-0:tool-1',
      toolName: 'lookup',
      arguments: const {},
      conversationId: 'conversation-a',
    );
    final futureB = service.requestApproval(
      toolCallId: 'round-0:tool-1',
      toolName: 'lookup',
      arguments: const {},
      conversationId: 'conversation-b',
    );

    service.cancelForConversation('conversation-a');
    expect((await futureA).approved, isFalse);
    await expectStillPending(futureB);
    expect(
      service.pendingFor(
        toolCallId: 'round-0:tool-1',
        conversationId: 'conversation-b',
      ),
      isNotNull,
    );
  });

  group('/goal 免审分级（用户 2026-09-29：免审只覆盖自研产物链）', () {
    setUp(() {
      ToolApprovalService.setBypassApprovals('conv-goal', true);
    });

    tearDown(() {
      ToolApprovalService.clearBypassApprovals();
    });

    test('产物链工具免审：patch/sign/file 直接放行', () async {
      final service = ToolApprovalService();
      for (final tool in <String>[
        'apk_sign',
        'patch_apk_dex_methods',
        'so_patch_into_apk',
        LocalToolNames.file,
        LocalToolNames.todoWrite,
      ]) {
        final result = await service.requestApproval(
          toolCallId: 't-$tool',
          toolName: tool,
          arguments: const {},
          conversationId: 'conv-goal',
        );
        expect(result.approved, isTrue, reason: tool);
      }
      expect(service.hasPending, isFalse);
    });

    test('白名单外仍审批：外部 MCP、shell、日历等待用户确认', () async {
      final service = ToolApprovalService();
      for (final tool in <String>[
        'mt_apk_sign', // 外部 MCP 工具（名字相仿也拦）
        'workspace_shell', // shell 执行
        'workspace_cleanup', // 删除类
        'calendar_create', // 用户数据
      ]) {
        final future = service.requestApproval(
          toolCallId: 't-$tool',
          toolName: tool,
          arguments: const {},
          conversationId: 'conv-goal',
        );
        await expectStillPending(future);
        expect(
          service.pendingFor(toolCallId: 't-$tool', conversationId: 'conv-goal'),
          isNotNull,
          reason: tool,
        );
        service.approve('t-$tool', conversationId: 'conv-goal');
        expect((await future).approved, isTrue);
      }
    });

    test('非 goal 会话不受豁免影响：白名单内也照常审批', () async {
      final service = ToolApprovalService();
      final future = service.requestApproval(
        toolCallId: 't-sign',
        toolName: 'apk_sign',
        arguments: const {},
        conversationId: 'conv-normal',
      );
      await expectStillPending(future);
      service.approve('t-sign', conversationId: 'conv-normal');
      expect((await future).approved, isTrue);
    });
  });
}
