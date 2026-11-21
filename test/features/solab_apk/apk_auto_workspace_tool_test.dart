import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/solab_apk/services/apk_analysis_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_service.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solab/workspace');
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  const assistant = Assistant(
    id: 'apk',
    name: 'APK Mod',
    localToolIds: [LocalToolNames.apkAnalyzeWorkspace],
  );

  late Directory appDataDir;

  setUp(() async {
    // 报告存 AppData 文件（path_provider 指向临时目录）。
    appDataDir = await Directory.systemTemp.createTemp('kelivo_auto_apk_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          return appDataDir.path;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
  });

  test('automatically analyzes the only APK in the workspace', () async {
    final directory = await Directory.systemTemp.createTemp('kelivo_auto_apk_');
    addTearDown(() => directory.delete(recursive: true));
    final apk = File('${directory.path}${Platform.pathSeparator}only.apk');
    await apk.writeAsBytes([0x50, 0x4b]);
    SharedPreferences.setMockInitialValues({
      ApkWorkspaceBindingService.workDirKey: directory.path,
    });
    var analyzeCalls = 0;
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'patchDexMethods') {
            expect((call.arguments as Map)['signatureBypassMode'], 'normal');
            if ((call.arguments as Map)['path'].toString().endsWith(
              'only_dexpatch.apk',
            )) {
              return <String, Object?>{'ok': true};
            }
            final prepared = File(
              '${directory.path}${Platform.pathSeparator}only_dexpatch.apk',
            );
            await prepared.writeAsBytes([0x50, 0x4b]);
            return <String, Object?>{'ok': true, 'outputPath': prepared.path};
          }
          expect(call.method, 'analyzeApk');
          analyzeCalls++;
          // 默认不去签（工作台未选方案）→ 分析对象就是原包本身
          expect(
            (call.arguments as Map)['path'],
            contains('only.apk'),
          );
          final analyzedFile = File((call.arguments as Map)['path'].toString());
          final stat = await analyzedFile.stat();
          return <String, Object?>{
            'fileName': 'only.apk',
            'analysisVersion': ApkAnalysisService.analysisVersion,
            'sourceApk': <String, Object?>{
              'path': analyzedFile.path,
              'size': stat.size,
              'lastModified': stat.modified.millisecondsSinceEpoch,
            },
            'packageName': 'com.example.only',
            'versionName': '1.0',
            'shellPacking': <String, Object?>{},
            'adSdkMatches': <Object?>[],
          };
        });

    final result = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.apkAnalyzeWorkspace,
      const <String, dynamic>{},
      assistant,
    );

    expect(jsonDecode(result!)['ok'], isTrue);
    expect(jsonDecode(result)['shellDetected'], isFalse);
    // 2026-09-19 起「默认去签名」默认是**不开启**（用户明确要求）：工作台没选方案时，
    // 分析直接跑原包、不做签名准备（'skipped_by_default'，不叫 by_request 以免
    // 把默认值说成调用方的要求）。要签名准备就显式传 signatureMode。
    expect(jsonDecode(result)['signatureCompatibility'], 'skipped_by_default');
    expect(jsonDecode(result)['signatureDefaultMode'], 'off');
    expect(analyzeCalls, 1);
    expect(calls, ['analyzeApk']);
    // 分析对象是原包，不是去签产物
    expect(
      (await ApkWorkspaceService.readReport())?['fileName'],
      'only.apk',
    );
    expect(
      (await ApkWorkspaceService.readReport())?['packageName'],
      'com.example.only',
    );

    calls.clear();
    final repeated = await LocalToolsService.tryHandleToolCall(
      LocalToolNames.apkAnalyzeWorkspace,
      const <String, dynamic>{'fileName': 'only.apk'},
      assistant,
    );
    // 重复 analyze：默认不去签时没有"已准备产物"可复用；报告已新鲜 → 短路复用，
    // 既不重复 patch 也不再跑 analyze（旧断言固定的是"复用已准备签名产物"那条路）。
    expect(jsonDecode(repeated!)['ok'], isTrue);
    expect(analyzeCalls, 1);
    expect(calls, isEmpty);
  });

  test(
    'returns choices instead of analyzing when the workspace has many APKs',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_many_apk_',
      );
      addTearDown(() => directory.delete(recursive: true));
      await File(
        '${directory.path}${Platform.pathSeparator}first.apk',
      ).writeAsBytes([0x50]);
      await File(
        '${directory.path}${Platform.pathSeparator}second.apk',
      ).writeAsBytes([0x50]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            fail('multiple APKs must be selected before native analysis');
          });

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkAnalyzeWorkspace,
        const <String, dynamic>{},
        assistant,
      );
      final payload = jsonDecode(result!) as Map<String, dynamic>;

      expect((payload['error'] as Map)['code'], 'apk_selection_required');
      expect(payload['apks'], hasLength(2));
    },
  );

  test(
    'explicit skip analyzes the original APK without signature preparation',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_skip_sig_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final apk = File('${directory.path}${Platform.pathSeparator}plain.apk');
      await apk.writeAsBytes([0x50, 0x4b]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: directory.path,
      });
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            expect(call.method, 'analyzeApk');
            final analyzedFile = File(
              (call.arguments as Map)['path'].toString(),
            );
            final stat = await analyzedFile.stat();
            return <String, Object?>{
              'fileName': 'plain.apk',
              'analysisVersion': ApkAnalysisService.analysisVersion,
              'sourceApk': <String, Object?>{
                'path': analyzedFile.path,
                'size': stat.size,
                'lastModified': stat.modified.millisecondsSinceEpoch,
              },
              'packageName': 'com.example.plain',
              'versionName': '1.0',
              'shellPacking': <String, Object?>{},
              'adSdkMatches': <Object?>[],
            };
          });

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkAnalyzeWorkspace,
        const <String, dynamic>{
          'fileName': 'plain.apk',
          'signatureMode': 'skip',
        },
        assistant,
      );

      expect(
        jsonDecode(result!)['signatureCompatibility'],
        'skipped_by_request',
      );
      expect(calls, ['analyzeApk']);
    },
  );
}
