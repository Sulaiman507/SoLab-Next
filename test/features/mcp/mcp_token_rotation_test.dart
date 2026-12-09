import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cup;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/features/mcp/pages/mcp_host_mode_page.dart';

import 'package:solab/l10n/app_localizations.dart';
import '../../support/business_test_harness.dart';
import '../../support/loaded_async.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 第 48 项回归：MCP 访问令牌必须能被轮换。
///
/// 病根：`SettingsProvider.regenerateMcpServerToken()` 早就写好了（重新随机 32 位、
/// 落盘 `mcp_server_token_v2`），但 lib 全仓零调用者；`setMcpServerAuthEnabled` 重新
/// 打开时还会复用旧令牌，于是令牌一旦泄漏就没有补救路径。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MCP 访问令牌轮换', () {
    test('regenerateMcpServerToken 落盘到 mcp_server_token_v2', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final secrets = ProviderSecretsStore(
        backend: InMemorySecretsBackend(),
      );
      final settings = SettingsProvider(
        harness.preferences,
        secretsStore: secrets,
      );
      await settings.loaded;
      await settings.setMcpServerAuthEnabled(true);
      final first = settings.mcpServerToken;
      expect(first.length, 32);

      await settings.regenerateMcpServerToken();

      final second = settings.mcpServerToken;
      expect(second, isNot(first));
      expect(second.length, 32);
      // The token now lives in the secrets store, not in SharedPreferences.
      expect(await secrets.readMcpToken(), second);
      // 关掉访问保护会清空令牌（服务端此刻 authRequired=false），再打开只能拿到
      // **又一个新令牌**。这是此前唯一存在过的换令牌路径：没有直接轮换入口，
      // 只能拿一段「裸奔窗口」去换——所以才有必要加显式轮换。
      await settings.setMcpServerAuthEnabled(false);
      expect(settings.mcpServerToken, isEmpty);
      await settings.setMcpServerAuthEnabled(true);
      expect(settings.mcpServerToken, isNot(second));
    });

    testWidgets('确认后令牌换新并下发到服务端；取消则不动', (tester) async {
      final harness = await createBusinessTestHarness(initial: {});
      final secrets = ProviderSecretsStore(
        backend: InMemorySecretsBackend(),
      );
      final settings = SettingsProvider(
        harness.preferences,
        secretsStore: secrets,
      );
      await awaitLoadedInRunAsync(settings.loaded);
      await settings.setMcpServerAuthEnabled(true);
      final oldToken = settings.mcpServerToken;
      final server = McpHttpServer.instance;
      server.configure(token: oldToken);
      expect(server.authRequired, isTrue);
      expect(server.debugToken, oldToken);

      bool? result;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: MaterialApp(
            // The dialog assertions below are written against Chinese strings.
            locale: const Locale('zh'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              ...AppLocalizations.localizationsDelegates,
              GlobalMaterialLocalizations.delegate,
              cup.GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await rotateMcpServerToken(context);
                  },
                  child: const Text('rotate'),
                ),
              ),
            ),
          ),
        ),
      );

      // 先取消：令牌、prefs、服务端都不变。
      await tester.tap(find.text('rotate'));
      await tester.pumpAndSettle();
      expect(find.text('重新生成访问令牌？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(settings.mcpServerToken, oldToken);
      expect(server.debugToken, oldToken);

      // 再确认：换新 + 落盘 + 服务端同步。
      await tester.tap(find.text('rotate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新生成'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      final newToken = settings.mcpServerToken;
      expect(newToken, isNot(oldToken));
      expect(newToken.length, 32);
      expect(server.debugToken, newToken);
      expect(server.authRequired, isTrue);
      expect(await secrets.readMcpToken(), newToken);

      // 提示条 3s 后自动消失，跑完它的 timer，避免测试结束时留悬挂计时器。
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  });
}
