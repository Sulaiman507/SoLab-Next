import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/apk_channel_invoke.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';

void main() {
  group('C-4 unified timeout table (option أ)', () {
    test('heavy channel methods get 15 minutes in-app', () {
      for (final m in [
        'soAnalyze',
        'apkRebuild',
        'jadxDecompile',
        'patchDexMethods',
        'patchDexStrings',
        'buildApk',
        // M-04: full/module analysis were raw invokeMethod with no timeout
        // and unknown to the table (would have fallen to 45s).
        'analyzeApk',
        'analyzeModule',
      ]) {
        expect(ApkToolTimeouts.forMethod(m, const {}),
            const Duration(minutes: 15),
            reason: m);
      }
    });

    test('M-04 structural siblings keep the 45s default tier', () {
      for (final m in [
        'setUserRules',
        'restoreSourceApk',
        'checkStoragePermission',
        'requestStoragePermission',
      ]) {
        expect(ApkToolTimeouts.forMethod(m, const {}),
            const Duration(seconds: 45),
            reason: m);
      }
    });

    test('installApk keeps its 6 minute tier', () {
      expect(ApkToolTimeouts.forMethod('installApk', const {}),
          const Duration(minutes: 6));
    });

    test('MCP heavy APK tools match the in-app heavy tier', () {
      final server = McpHttpServer.instance;
      for (final name in [
        LocalToolNames.jadxDecompile,
        LocalToolNames.apkRebuild,
        LocalToolNames.apkSign,
        LocalToolNames.soAnalyze,
        LocalToolNames.apkPatchDex,
      ]) {
        expect(server.debugToolTimeoutFor(name, const {}),
            ApkToolTimeouts.heavyTimeout,
            reason: name);
      }
    });

    test('build/sign tools on MCP never fall to the 45s default', () {
      final server = McpHttpServer.instance;
      for (final name in [LocalToolNames.apkRebuild, LocalToolNames.apkSign]) {
        expect(server.debugToolTimeoutFor(name, const {}),
            greaterThan(const Duration(seconds: 45)),
            reason: name);
      }
    });
  });
}
