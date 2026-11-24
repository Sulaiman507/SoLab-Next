import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/core/services/workspace/workspace_tools_service.dart';
import 'package:solab/features/home/services/session_mode.dart';
import 'package:solab/features/solab_apk/services/apk_agent_policy.dart';

/// 2026-11-24 审计 M1 修复：mcp-host 边界有了真值与真入口。
///
/// 覆盖：默认 modify（用户 2026-11-24 定稿，不改默认）；边界持久化在
/// SessionModeStore（键 'mcp-host'）；启动预载把它读回运行时；开关
/// setMcpHostBoundary 同时写持久化与运行时。tools/list 可见变化与
/// schema 缓存清理由 mcp_http_server_test 的 HTTP 级用例覆盖。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    SessionModeRuntime.reset('mcp-host');
  });

  test('default mcp-host boundary is modify (nothing stored)', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionModeStore();
    expect(WorkspaceToolsService.mcpHostConversationId, 'mcp-host');
    expect(await store.boundaryOf('mcp-host'), isNull);
    expect(
      SessionModeRuntime.policyFor('mcp-host').effectiveBoundary,
      ApkExecutionMode.modify,
    );
    expect(McpHttpServer.instance.mcpHostBoundary, ApkExecutionMode.modify);
  });

  test('stored mcp-host boundary round-trips and is applied by preload', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionModeStore();
    await store.setBoundary('mcp-host', ApkExecutionMode.analyzeOnly);
    expect(
      await store.boundaryOf('mcp-host'),
      ApkExecutionMode.analyzeOnly,
    );
    // 模拟重启：运行时先是干净的，预载后存过的值回来。
    SessionModeRuntime.reset('mcp-host');
    expect(
      SessionModeRuntime.policyFor('mcp-host').effectiveBoundary,
      ApkExecutionMode.modify,
    );
    await store.preloadIntoRuntime();
    expect(
      SessionModeRuntime.policyFor('mcp-host').effectiveBoundary,
      ApkExecutionMode.analyzeOnly,
    );
    expect(
      McpHttpServer.instance.mcpHostBoundary,
      ApkExecutionMode.analyzeOnly,
    );
  });

  test('setMcpHostBoundary persists and applies to the runtime', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionModeStore();
    final server = McpHttpServer.instance;
    await server.setMcpHostBoundary(
      ApkExecutionMode.analyzeOnly,
      store: store,
    );
    try {
      expect(server.mcpHostBoundary, ApkExecutionMode.analyzeOnly);
      expect(await store.boundaryOf('mcp-host'), ApkExecutionMode.analyzeOnly);
      expect(
        SessionModeRuntime.policyFor('mcp-host').boundary,
        ApkExecutionMode.analyzeOnly,
      );
      // 模拟重启：清运行时再预载，存过的值回来。
      SessionModeRuntime.reset('mcp-host');
      await store.preloadIntoRuntime();
      expect(server.mcpHostBoundary, ApkExecutionMode.analyzeOnly);
    } finally {
      await server.setMcpHostBoundary(ApkExecutionMode.modify, store: store);
    }
    expect(server.mcpHostBoundary, ApkExecutionMode.modify);
    expect(await store.boundaryOf('mcp-host'), ApkExecutionMode.modify);
  });
}
