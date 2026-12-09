import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/core/models/health_data_type.dart';
import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_service.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Assistant local tools', () {
    const localToolsAssistant = Assistant(
      id: 'a1',
      name: 'Assistant',
      localToolIds: [
        LocalToolNames.timeInfo,
        LocalToolNames.clipboard,
        LocalToolNames.textToSpeech,
        LocalToolNames.askUser,
      ],
    );

    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('solab/workspace'),
            null,
          );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
    });

    test('assistant defaults to no local tools', () {
      const assistant = Assistant(id: 'a1', name: 'Assistant');

      expect(assistant.localToolIds, isEmpty);
    });

    test('APK tool map lists only declared callable tool names', () async {
      const assistant = Assistant(
        id: 'apk-map',
        name: 'APK',
        localToolIds: <String>[
          LocalToolNames.apkToolMap,
          LocalToolNames.file,
          LocalToolNames.soAnalyze,
          'analyzer.global_search',
        ],
      );

      final raw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkToolMap,
        const <String, dynamic>{},
        assistant,
      );
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      final names = (decoded['callableToolNames'] as List<dynamic>).toSet();

      expect(names, assistant.localToolIds.toSet());
      final mappedTools = decoded['tools'] as List<dynamic>;
      expect(mappedTools.length, names.length);
      expect(decoded['compact'], isTrue);
      expect(mappedTools.first['parameters'], isNull);
      expect(decoded['contract'], contains('tool=<name>'));
    });

    test('APK tool map catalog stays complete under tiered runtime subset', () async {
      // 缺陷回归：Tier0 轻量路由下本轮只下发编排/记忆类工具，目录此前
      // 跟着缩水成 12 个，Agent 误判「写工具缺失」而中断。目录必须始终
      // 覆盖全部已启用能力，只用 declaredNow 标注本轮声明状态。
      const assistant = Assistant(
        id: 'apk-map-tier',
        name: 'APK',
        localToolIds: <String>[
          LocalToolNames.apkToolMap,
          LocalToolNames.file,
          LocalToolNames.soAnalyze,
          LocalToolNames.apkPatchDex,
        ],
      );

      final raw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkToolMap,
        <String, dynamic>{
          '__runtimeToolNames': <String>[
            LocalToolNames.apkToolMap,
            'get_tool_result',
          ],
        },
        assistant,
      );
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      final names = (decoded['callableToolNames'] as List<dynamic>).toSet();

      expect(names, assistant.localToolIds.toSet());
      expect(
        (decoded['declaredThisTurn'] as List).toSet(),
        <String>{LocalToolNames.apkToolMap},
      );
      final declaredNow = <String>{
        for (final tool in decoded['tools'] as List<dynamic>)
          if ((tool as Map)['declaredNow'] == true) tool['name'].toString(),
      };
      expect(declaredNow, <String>{LocalToolNames.apkToolMap});
      // 未声明工具仍可在目录中查参数（等挂载后调用），不再被拒
      final requested = jsonDecode(
        (await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkToolMap,
          <String, dynamic>{
            '__runtimeToolNames': <String>[LocalToolNames.apkToolMap],
            'tool': LocalToolNames.apkPatchDex,
          },
          assistant,
        ))!,
      ) as Map<String, dynamic>;
      expect((requested['tools'] as List).single['declaredNow'], isFalse);
      // P0-1 执行层「已启用即放行」后，未声明≠会被拒：contract 直接告知
      // 可调用，不再提示 unknown_function。
      // 2026-11-24：文案已随中文清扫改为英文（与 18 处同类过期断言一致）。
      expect(requested['contract'], contains('call it directly'));
      // 完全未启用的工具仍然拒绝
      final disabled = jsonDecode(
        (await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkToolMap,
          <String, dynamic>{'tool': LocalToolNames.dexSearch},
          assistant,
        ))!,
      ) as Map<String, dynamic>;
      expect((disabled['error'] as Map)['code'], 'tool_not_available');
    });

    test('file schema exposes live workspace inventory', () {
      const assistant = Assistant(
        id: 'files',
        name: 'Files',
        localToolIds: [LocalToolNames.file],
      );

      final definition = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      ).single;
      final action =
          ((((definition['function'] as Map)['parameters'] as Map)['properties']
                  as Map)['action']
              as Map);

      expect(action['enum'], contains('inventory'));
    });

    test(
      'APK tool map returns the complete SO action catalog on request',
      () async {
        const assistant = Assistant(
          id: 'so-catalog',
          name: 'SO catalog',
          localToolIds: <String>[
            LocalToolNames.apkToolMap,
            LocalToolNames.soAnalyze,
          ],
        );

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkToolMap,
          const <String, dynamic>{'tool': LocalToolNames.soAnalyze},
          assistant,
        );
        final decoded = jsonDecode(raw!) as Map<String, dynamic>;
        final tools = decoded['tools'] as List<dynamic>;
        final action =
            (((tools.single as Map)['parameters'] as Map)['properties']
                    as Map)['action']
                as Map;
        final compact =
            LocalToolsService.buildToolDefinitions(
              assistant: assistant,
              supportsTools: true,
            ).singleWhere(
              (definition) =>
                  (definition['function'] as Map)['name'] ==
                  LocalToolNames.soAnalyze,
            );
        final compactAction =
            (((compact['function'] as Map)['parameters'] as Map)['properties']
                    as Map)['action']
                as Map;

        expect(tools.single['name'], LocalToolNames.soAnalyze);
        expect(action['description'], kSoAnalyzeActionCatalog.join(' | '));
        expect(compactAction['description'], isNot(contains('rz_crypto')));
        expect((compactAction['description'] as String).length, lessThan(240));
      },
    );

    test('assistant defaults to web search disabled', () {
      const assistant = Assistant(id: 'a1', name: 'Assistant');

      expect(assistant.searchEnabled, isFalse);
    });

    test('assistant json keeps missing local tools disabled', () {
      final assistant = Assistant.fromJson(const {
        'id': 'a1',
        'name': 'Assistant',
      });

      expect(assistant.localToolIds, isEmpty);
    });

    test('assistant json keeps missing web search disabled', () {
      final assistant = Assistant.fromJson(const {
        'id': 'a1',
        'name': 'Assistant',
      });

      expect(assistant.searchEnabled, isFalse);
    });

    test('assistant json round trips enabled web search', () {
      const assistant = Assistant(
        id: 'a1',
        name: 'Assistant',
        searchEnabled: true,
      );

      final decoded = Assistant.fromJson(assistant.toJson());

      expect(decoded.searchEnabled, isTrue);
    });

    test('assistant json round trips enabled local tools', () {
      const assistant = Assistant(
        id: 'a1',
        name: 'Assistant',
        localToolIds: [LocalToolNames.timeInfo, LocalToolNames.clipboard],
      );

      final decoded = Assistant.fromJson(assistant.toJson());

      expect(decoded.localToolIds, const [
        LocalToolNames.timeInfo,
        LocalToolNames.clipboard,
      ]);
    });

    test(
      'builds enabled local tool definitions only when model supports tools',
      () {
        final disabled = LocalToolsService.buildToolDefinitions(
          assistant: const Assistant(id: 'a2', name: 'Assistant'),
          supportsTools: true,
        );
        final unsupported = LocalToolsService.buildToolDefinitions(
          assistant: localToolsAssistant,
          supportsTools: false,
        );
        final enabled = LocalToolsService.buildToolDefinitions(
          assistant: localToolsAssistant,
          supportsTools: true,
        );

        expect(disabled, isEmpty);
        expect(unsupported, isEmpty);
        expect(enabled.map((tool) => tool['function']['name']), const [
          LocalToolNames.timeInfo,
          LocalToolNames.clipboard,
          LocalToolNames.textToSpeech,
          LocalToolNames.askUser,
        ]);
        expect(enabled.first['function']['parameters']['properties'], isEmpty);
        expect(
          enabled[1]['function']['parameters']['properties']['action']['enum'],
          const ['read', 'write'],
        );
        final ttsParameters = enabled[2]['function']['parameters'];
        expect(ttsParameters['required'], const ['text']);
        expect(ttsParameters['properties']['text']['type'], 'string');
        final askUserParameters = enabled[3]['function']['parameters'];
        expect(askUserParameters['required'], const ['questions']);
        final questionSchema =
            askUserParameters['properties']['questions']['items'];
        expect(questionSchema['required'], const ['id', 'question']);
        expect(questionSchema['properties']['type']['enum'], const [
          'single',
          'multi',
        ]);
        expect(
          questionSchema['properties']['options']['items']['type'],
          'string',
        );
      },
    );

    test('APK write tools expose the same optional local APK path', () {
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [
          LocalToolNames.apkPatchDex,
          LocalToolNames.apkPatchManifest,
          LocalToolNames.soPatchIntoApk,
          LocalToolNames.soAnalyze,
        ],
      );
      final tools = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      );

      for (final tool in tools) {
        final properties = tool['function']['parameters']['properties'] as Map;
        if (tool['function']['name'] != LocalToolNames.soAnalyze) {
          expect(properties['apkPath']['type'], 'string');
        }
        expect(properties['applyAfterPreview']['type'], 'boolean');
      }
    });

    test('so_analyze documents numeric boolean return values', () {
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.soAnalyze],
      );
      final tool = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      ).single;
      final properties = tool['function']['parameters']['properties'] as Map;

      expect(
        properties['edits']['description'],
        contains('returnType=bool requires numeric value 0 or 1'),
      );
      expect(properties['mode']['type'], 'string');
      expect(properties['value']['type'], 'integer');
      expect(properties['returnType']['type'], 'string');
      expect(properties['valueEncoding']['enum'], const [
        'auto',
        'native',
        'dart_aot',
      ]);
    });

    test('DEX search exposes combined anti-obfuscation features', () {
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.dexSearch],
      );
      final tool = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      ).single;
      final properties = tool['function']['parameters']['properties'] as Map;
      expect(properties['action']['enum'], contains('auto'));
      expect(properties['action']['enum'], contains('method_by_strings'));
      expect(properties['action']['enum'], contains('class_by_strings'));
      expect(properties['action']['enum'], contains('method_by_numbers'));
      expect(properties['action']['enum'], contains('method_by_features'));
      expect(properties['numbers']['type'], 'array');
      expect(properties['className']['type'], 'string');
      expect(properties['methodName']['type'], 'string');
      expect(properties['fieldNames']['type'], 'array');
      expect(properties['opNames']['type'], 'array');
      expect(
        (tool['function']['parameters']['required'] as List),
        isNot(contains('keyword')),
      );
    });

    test('DEX auto search forwards every evidence dimension', () async {
      final workspace = await Directory.systemTemp.createTemp(
        'kelivo_dex_auto_',
      );
      addTearDown(() => workspace.delete(recursive: true));
      final apk = File(p.join(workspace.path, 'target.apk'));
      await apk.writeAsBytes([0x50, 0x4b]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: workspace.path,
      });
      Map<String, dynamic>? calledArgs;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('solab/workspace'), (
            call,
          ) async {
            calledArgs = Map<String, dynamic>.from(
              (call.arguments as Map).cast<String, dynamic>(),
            );
            return <String, dynamic>{'ok': true, 'results': const []};
          });
      const assistant = Assistant(
        id: 'apk-auto',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.dexSearch],
      );

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.dexSearch,
        const {
          'path': 'target.apk',
          'className': 'VipState',
          'methodName': 'level',
          'fieldNames': ['memberLevel'],
          'keyword': '至尊',
          'numbers': [5],
          'opNames': ['if-ne'],
          'invokedMethodNames': ['refresh'],
        },
        assistant,
      );

      expect(result, isNotNull);
      expect(calledArgs!['action'], 'auto');
      expect(calledArgs!['className'], 'VipState');
      expect(calledArgs!['methodName'], 'level');
      expect(calledArgs!['fieldNames'], const ['memberLevel']);
      expect(calledArgs!['keyword'], '至尊');
      expect(calledArgs!['numbers'], const [5]);
      expect(calledArgs!['opNames'], const ['if-ne']);
      expect(calledArgs!['invokedMethodNames'], const ['refresh']);
    });

    test('DEX xref exposes call sites graphs and overrides', () {
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.dexXref],
      );
      final tool = LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      ).single;
      final properties = tool['function']['parameters']['properties'] as Map;
      expect(properties['direction']['enum'], contains('overrides'));
      expect(properties['includeGraph']['type'], 'boolean');
    });

    test('text to speech call starts playback and returns success', () async {
      final spokenTexts = <String>[];

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.textToSpeech,
        const {'text': 'Read this aloud.'},
        localToolsAssistant,
        onSpeakText: (text) async {
          spokenTexts.add(text);
        },
      );

      expect(spokenTexts, const ['Read this aloud.']);
      expect(result, isNotNull);
      expect(jsonDecode(result!) as Map<String, dynamic>, {'success': true});
    });

    test('text to speech requires non-empty text', () async {
      // 2026-09-21：断言从「抛 ArgumentError」升级为「回结构化 missing_argument
      // 信封」——参数预校验层（ToolArgumentGuard）上线后，缺参/空白参在 handler
      // 之前就被拦下并给出可执行的修正指引，比裸异常更可用。旧断言测的是预校验层
      // 之前的行为，属过期断言（原登记为预存失败）。
      for (final args in const <Map<String, dynamic>>[{}, {'text': '   '}]) {
        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.textToSpeech,
          args,
          localToolsAssistant,
          onSpeakText: (_) async {},
        );
        final payload = jsonDecode(raw!) as Map<String, dynamic>;
        expect(payload['ok'], isFalse);
        expect((payload['error'] as Map)['code'], 'missing_argument');
        expect((payload['error'] as Map)['parameter'], 'text');
      }
    });

    test(
      'time info call returns local date, weekday, time, timezone fields',
      () async {
        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.timeInfo,
          const {},
          localToolsAssistant,
        );

        expect(result, isNotNull);
        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect(payload['year'], isA<int>());
        expect(payload['month'], isA<int>());
        expect(payload['day'], isA<int>());
        expect(payload['weekday'], isA<String>());
        expect(payload['weekday_en'], isA<String>());
        expect(payload['weekday_index'], inInclusiveRange(1, 7));
        expect(payload['date'], isA<String>());
        expect(payload['time'], isA<String>());
        expect(payload['datetime'], isA<String>());
        expect(payload['timezone'], isA<String>());
        expect(payload['utc_offset'], isA<String>());
        expect(payload['timestamp_ms'], isA<int>());
      },
    );

    test(
      'so_analyze exposes stable rollback and cross-workspace diff inputs',
      () {
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.soAnalyze],
        );
        final tool =
            LocalToolsService.buildToolDefinitions(
                  assistant: assistant,
                  supportsTools: true,
                ).firstWhere(
                  (item) =>
                      item['function']['name'] == LocalToolNames.soAnalyze,
                )['function']
                as Map;
        final properties = tool['parameters']['properties'] as Map;
        expect(properties.containsKey('snapshotId'), isTrue);
        expect(properties.containsKey('compareWorkspaceId'), isTrue);
        expect(properties.containsKey('compareSessionId'), isTrue);
        expect(properties.containsKey('fullInventory'), isTrue);
        expect(properties['blutterAction']['enum'], contains('raw_strings'));
        expect(properties['blutterAction']['enum'], contains('report'));
        expect(properties['blutterAction']['enum'], contains('trace'));
        expect(properties.containsKey('report'), isTrue);
        expect(properties.containsKey('includeEvidence'), isTrue);
        final blutterDescription =
            properties['blutterAction']['description'] as String;
        expect(blutterDescription, contains('result.json'));
        expect(blutterDescription, contains('REPORT_NOT_READY'));
        expect(blutterDescription, contains('disasm, callers'));
      },
    );

    test(
      'SO edit applyAfterPreview reuses targetVersion and applies once',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_so_preview_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (_) async => workspace.path,
            );
        final editCalls = <Map<String, dynamic>>[];
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'soAnalyze');
              final callArgs = Map<String, dynamic>.from(call.arguments as Map);
              if (callArgs['action'] == 'set_work_dir') {
                return <String, dynamic>{'ok': true};
              }
              editCalls.add(callArgs);
              if (callArgs['dryRun'] == true) {
                return <String, dynamic>{
                  'ok': true,
                  'dryRun': true,
                  'previewCount': 1,
                  'targetVersion': 'sha-before',
                  'preview': [
                    {'virtualAddress': '0x1234', 'newHex': '20 00 80 52'},
                  ],
                };
              }
              expect(callArgs['targetVersion'], 'sha-before');
              return <String, dynamic>{
                'ok': true,
                'applied': 1,
                'newTargetVersion': 'sha-after',
              };
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.soAnalyze],
        );

        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.soAnalyze,
          const {
            'action': 'edit_asm',
            'workspaceId': 'ws-1',
            'editSessionId': 'edit-1',
            'locator': '0x1234',
            'edits': [
              {
                'mode': 'force_return_constant',
                'returnType': 'int',
                'value': 5,
              },
            ],
            'dryRun': true,
            'applyAfterPreview': true,
          },
          assistant,
        );

        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect(editCalls, hasLength(2));
        expect(editCalls.first['dryRun'], isTrue);
        expect(editCalls.last['dryRun'], isFalse);
        expect(payload['ok'], isTrue);
        expect(payload['appliedAfterPreview'], isTrue);
        expect(payload['newTargetVersion'], 'sha-after');
        expect(payload.containsKey('applyArguments'), isFalse);
      },
    );

    // D9（2026-09-21）：契约文案一直是"applyAfterPreview=true（或 confirm=true）"，
    // 但单发路径只认 applyAfterPreview —— 传 confirm=true 的调用方拿到预览却
    // 以为已经写回。现在两者真正等价。
    test('dryRun=true + confirm=true 同样一次写回（不再静默只给预览）', () async {
      final workspace = await Directory.systemTemp.createTemp(
        'kelivo_so_confirm_',
      );
      addTearDown(() => workspace.delete(recursive: true));
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: workspace.path,
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => workspace.path,
          );
      final editCalls = <Map<String, dynamic>>[];
      const channel = MethodChannel('solab/workspace');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'soAnalyze');
            final callArgs = Map<String, dynamic>.from(call.arguments as Map);
            if (callArgs['action'] == 'set_work_dir') {
              return <String, dynamic>{'ok': true};
            }
            editCalls.add(callArgs);
            if (callArgs['dryRun'] == true) {
              return <String, dynamic>{
                'ok': true,
                'dryRun': true,
                'previewCount': 1,
                'targetVersion': 'sha-before',
                'preview': [
                  {'virtualAddress': '0x1234', 'newHex': '20 00 80 52'},
                ],
              };
            }
            return <String, dynamic>{
              'ok': true,
              'applied': 1,
              'newTargetVersion': 'sha-after',
            };
          });
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.soAnalyze],
      );

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.soAnalyze,
        const {
          'action': 'edit_asm',
          'workspaceId': 'ws-1',
          'editSessionId': 'edit-1',
          'locator': '0x1234',
          'edits': [
            {'mode': 'force_return_constant', 'returnType': 'int', 'value': 5},
          ],
          'dryRun': true,
          'confirm': true,
        },
        assistant,
      );

      final payload = jsonDecode(result!) as Map<String, dynamic>;
      expect(editCalls, hasLength(2), reason: '必须真的写回，而不是只回预览');
      expect(editCalls.first['dryRun'], isTrue);
      expect(editCalls.last['dryRun'], isFalse);
      expect(payload['appliedAfterPreview'], isTrue);
      expect(payload['newTargetVersion'], 'sha-after');
    });

    test('Blutter analyze returns its background job immediately', () async {
      final workspace = await Directory.systemTemp.createTemp(
        'kelivo_blutter_progress_',
      );
      addTearDown(() => workspace.delete(recursive: true));
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: workspace.path,
      });
      var statusCalls = 0;
      bool? analyzeWait;
      const channel = MethodChannel('solab/workspace');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final callArgs = Map<String, dynamic>.from(call.arguments as Map);
            if (callArgs['action'] == 'set_work_dir') {
              return <String, dynamic>{'ok': true};
            }
            if (callArgs['blutterAction'] == 'status') {
              statusCalls++;
              return <String, dynamic>{
                'ok': true,
                'jobId': 'blutter-progress-test',
                'status': 'running',
                'stage': 'runner_execution',
                'stageLabel': '解析 Dart AOT',
                'progressMessage': 'runner 仍在运行',
                'updatedAt': 2,
                'elapsedMillis': 2100,
                'outputBytes': 0,
                'outputFiles': 0,
              };
            }
            if (callArgs['blutterAction'] == 'analyze') {
              analyzeWait = callArgs['wait'] as bool?;
            }
            return <String, dynamic>{
              'ok': true,
              'jobId': 'blutter-progress-test',
              'status': 'running',
              'stage': 'runner_launch',
            };
          });
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.soAnalyze],
      );

      final result =
          await LocalToolsService.tryHandleToolCall(LocalToolNames.soAnalyze, {
            'action': 'blutter',
            'blutterAction': 'analyze',
            'path': p.join(workspace.path, 'fixture.apk'),
            'wait': true,
            'timeoutMs': 5000,
          }, assistant);
      final payload = jsonDecode(result!) as Map<String, dynamic>;

      expect(statusCalls, 0);
      expect(analyzeWait, isFalse);
      expect(payload['status'], 'running');
      expect(payload['waitDetached'], isTrue);
      // 2026-11-24：文案已随中文清扫改为英文（与 18 处同类过期断言一致）。
      expect(payload['hint'], contains('same jobId'));
    });

    test(
      'file blocks sequential paging of Blutter reference artifacts',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_blutter_reference_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.file],
        );

        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.file,
          const {
            'action': 'read',
            'path': 'SoLab/blutter/v1/results/sample/pp.txt',
            'offset': 80,
            'limit': 500,
          },
          assistant,
        );

        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect((payload['error'] as Map)['code'], 'reference_paging_blocked');
        expect(payload['referenceOnly'], isTrue);
      },
    );

    test(
      'clipboard read returns plain text from the device clipboard',
      () async {
        // 实现已改用自建的 `solab/device_clipboard` 通道（readText/writeText），
        // 不再走 SystemChannels.platform 的 Clipboard.getData —— 旧断言留在上游
        // 通道上，插件缺失时必然 MissingPluginException（2026-09-28 审核实测）。
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('solab/device_clipboard'),
          (call) async {
            if (call.method == 'readText') return 'clipboard text';
            fail('Unexpected platform call: ${call.method}');
          },
        );

        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.clipboard,
          const {'action': 'read'},
          localToolsAssistant,
        );

        expect(result, isNotNull);
        expect(jsonDecode(result!) as Map<String, dynamic>, {
          'text': 'clipboard text',
        });
      },
    );

    test('clipboard write updates the device clipboard', () async {
      String? writtenText;
      // 同上：写盘走 `solab/device_clipboard` 的 writeText。
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('solab/device_clipboard'),
        (call) async {
          if (call.method == 'writeText') {
            writtenText =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
            return true;
          }
          fail('Unexpected platform call: ${call.method}');
        },
      );

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.clipboard,
        const {'action': 'write', 'text': 'next clipboard'},
        localToolsAssistant,
      );

      expect(writtenText, 'next clipboard');
      expect(result, isNotNull);
      expect(jsonDecode(result!) as Map<String, dynamic>, {
        'success': true,
        'text': 'next clipboard',
      });
    });

    test('clipboard write requires text', () async {
      expect(
        () => LocalToolsService.tryHandleToolCall(
          LocalToolNames.clipboard,
          const {'action': 'write'},
          localToolsAssistant,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test(
      'Android exposes location while other iOS tools stay gated',
      () {
      const iosAssistant = Assistant(
        id: 'a1',
        name: 'Assistant',
        localToolIds: [
          LocalToolNames.currentLocation,
          LocalToolNames.weather,
          LocalToolNames.healthSummary,
          LocalToolNames.remindersQuery,
          LocalToolNames.remindersCreate,
          LocalToolNames.remindersComplete,
        ],
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      // 本用例会打开 iOS 能力位，tearDown 必须一并复位，否则泄漏到后续用例
      // （曾让 'weather tool is hidden until WeatherKit is available' 变红）。
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        DeviceLocalTools.debugResetIosCapabilities();
      });
      expect(
        LocalToolsService.buildToolDefinitions(
          assistant: iosAssistant,
          supportsTools: true,
        ).map((tool) => tool['function']['name']),
        [LocalToolNames.currentLocation],
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      DeviceLocalTools.debugSetWeatherKitAvailable(true);
      DeviceLocalTools.debugSetHealthDataAvailable(true);
      final enabled = LocalToolsService.buildToolDefinitions(
        assistant: iosAssistant,
        supportsTools: true,
      );
      expect(enabled.map((tool) => tool['function']['name']), [
        LocalToolNames.currentLocation,
        LocalToolNames.weather,
        LocalToolNames.healthSummary,
        LocalToolNames.remindersQuery,
        LocalToolNames.remindersCreate,
        LocalToolNames.remindersComplete,
      ]);
    });

    test('location is unavailable on desktop platforms', () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final platform in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          LocalToolsService.isAvailableOnThisPlatform(
            LocalToolNames.currentLocation,
          ),
          isFalse,
        );
      }
    });

    test(
      'Android location permissions and calls use the native channel',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        const channel = MethodChannel('app.device_tools');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          messenger.setMockMethodCallHandler(channel, null);
        });
        var granted = false;
        final calls = <String>[];
        const payload = '{"latitude":31.2,"longitude":121.5,"accuracy_m":100}';
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'hasLocationPermission':
              return granted;
            case 'requestLocationPermission':
              granted = true;
              return true;
            case 'getCurrentLocation':
              expect(jsonDecode(call.arguments as String), isEmpty);
              return payload;
            default:
              fail('Unexpected platform call: ${call.method}');
          }
        });

        expect(await DeviceLocalTools.hasLocationPermission(), isFalse);
        expect(await DeviceLocalTools.requestLocationPermission(), isTrue);
        expect(await DeviceLocalTools.hasLocationPermission(), isTrue);
        const assistant = Assistant(
          id: 'a1',
          name: 'Assistant',
          localToolIds: [LocalToolNames.currentLocation],
        );
        expect(
          await LocalToolsService.tryHandleToolCall(
            LocalToolNames.currentLocation,
            {},
            assistant,
          ),
          payload,
        );
        expect(calls, [
          'hasLocationPermission',
          'requestLocationPermission',
          'hasLocationPermission',
          'getCurrentLocation',
        ]);
        calls.clear();
        expect(
          await LocalToolsService.tryHandleToolCall(
            LocalToolNames.currentLocation,
            {},
            const Assistant(id: 'disabled', name: 'Disabled'),
          ),
          isNull,
        );
        expect(calls, isEmpty);
      },
    );

    test(
      'Android permanent denial reaches the UI and settings can open',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        const channel = MethodChannel('app.device_tools');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          messenger.setMockMethodCallHandler(channel, null);
        });
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'requestLocationPermission') {
            throw PlatformException(
              code: DeviceLocalTools.locationPermissionPermanentlyDenied,
            );
          }
          return null;
        });

        await expectLater(
          DeviceLocalTools.requestLocationPermission(),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              DeviceLocalTools.locationPermissionPermanentlyDenied,
            ),
          ),
        );
        expect(calls, ['requestLocationPermission']);
        await DeviceLocalTools.openAppSettings();
        expect(calls, ['requestLocationPermission', 'openAppSettings']);
      },
    );

    test(
      'Android location preserves native permission errors',
      () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('app.device_tools');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'requestLocationPermission') return false;
        return '{"error":"NO_PERMISSION","message":"Location permission is not granted."}';
      });
      expect(await DeviceLocalTools.requestLocationPermission(), isFalse);
      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.currentLocation,
        {},
        const Assistant(
          id: 'a1',
          name: 'Assistant',
          localToolIds: [LocalToolNames.currentLocation],
        ),
      );
      expect(jsonDecode(result!)['error'], 'NO_PERMISSION');
    });

    test('weather tool is hidden until WeatherKit is available', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      expect(DeviceLocalTools.weatherSupported, isFalse);
      expect(
        await LocalToolsService.tryHandleToolCall(
          LocalToolNames.timeInfo,
          const {},
          const Assistant(id: 'a1', name: 'Assistant'),
        ),
        isNull,
      );
      expect(
        await LocalToolsService.tryHandleToolCall(
          'unknown_local_tool',
          const {},
          localToolsAssistant,
        ),
        isNull,
      );
    });

    test(
      'smali_read definition is registered (R4: methods qualifiedId readable as-is)',
      () {
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [
            LocalToolNames.smaliRead,
            LocalToolNames.dexXref,
            LocalToolNames.file,
          ],
        );
        final tools = LocalToolsService.buildToolDefinitions(
          assistant: assistant,
          supportsTools: true,
        );
        final names = tools.map((t) => t['function']['name']).toList();
        expect(names, contains(LocalToolNames.smaliRead));
        final smaliRead =
            tools.firstWhere(
                  (t) => t['function']['name'] == LocalToolNames.smaliRead,
                )['function']
                as Map;
        // 批量模式：required 移除（qualifiedId 单读 / qualifiedIds 批量二选一），
        // 契约由参数 description 约束
        expect(smaliRead['parameters']['required'], isNull);
        expect(
          (smaliRead['parameters']['properties'] as Map).containsKey(
            'qualifiedIds',
          ),
          isTrue,
        );

        // dex_xref：path 可选（自动解析当前目标），callerPrefix 为 classPrefix 别名
        final xref =
            tools.firstWhere(
                  (t) => t['function']['name'] == LocalToolNames.dexXref,
                )['function']
                as Map;
        final xrefProps = xref['parameters']['properties'] as Map;
        expect(xref['parameters']['required'], const ['target']);
        expect(xrefProps.containsKey('callerPrefix'), isTrue);
        expect(xrefProps.containsKey('offset'), isTrue);

        final file =
            tools.firstWhere(
                  (t) => t['function']['name'] == LocalToolNames.file,
                )['function']
                as Map;
        final fileActions =
            file['parameters']['properties']['action']['enum'] as List;
        expect(fileActions, containsAll(const ['read', 'delete', 'grep']));
      },
    );

    test(
      'dex_xref strips dex_method prefix, resolves work-dir path and calls the engine',
      () async {
        final appDataDir = await Directory.systemTemp.createTemp(
          'kelivo_xref_',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => appDataDir.path,
            );
        final apk = File(p.join(appDataDir.path, 'app.apk'));
        await apk.writeAsBytes([0x50, 0x4b]);
        SharedPreferences.setMockInitialValues({
          'apk_mod_output_dir': appDataDir.path,
        });
        const channel = MethodChannel('solab/workspace');
        String? calledMethod;
        Map<String, dynamic>? calledArgs;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calledMethod = call.method;
              calledArgs = Map<String, dynamic>.from(
                (call.arguments as Map).cast<String, dynamic>(),
              );
              return <String, dynamic>{
                'ok': true,
                'tool': 'dex_xref',
                'target': 'Lcom/x/Y;->m()V',
                'directCallers': [
                  {'qualifiedId': 'Lcom/x/Z;->n()V', 'callSiteCount': 2},
                ],
                'dispatchCandidates': <Map<String, dynamic>>[],
                'callees': <Map<String, dynamic>>[],
              };
            });

        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.dexXref],
        );
        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.dexXref,
          const {
            'target': 'dex_method:Lcom/x/Y;->m()V',
            'callerPrefix': 'Lcom/x',
            'path': 'app.apk',
          },
          assistant,
        );

        expect(result, isNotNull);
        expect(calledMethod, 'dexXref');
        expect(calledArgs!['target'], 'Lcom/x/Y;->m()V');
        expect(calledArgs!['classPrefix'], 'Lcom/x');
        expect(calledArgs!['path'], apk.path);
        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect(payload['ok'], isTrue);
        expect(payload['sourceApk'], isNotNull);
        expect(payload['note'], contains('smali_read'));
      },
    );

    test(
      'dex_xref returns structured error when no APK is resolvable',
      () async {
        final appDataDir = await Directory.systemTemp.createTemp(
          'kelivo_xref_',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => appDataDir.path,
            );
        SharedPreferences.setMockInitialValues({});
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.dexXref],
        );
        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.dexXref,
          const {'target': 'Lcom/x/Y;->m()V'},
          assistant,
        );
        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect(payload['ok'], isFalse);
        expect((payload['error'] as Map)['code'], 'invalid_args');
      },
    );

    test(
      'dex_xref resolves an unambiguous workspace APK by file stem',
      () async {
        final appDataDir = await Directory.systemTemp.createTemp(
          'kelivo_xref_',
        );
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_xref_ws_',
        );
        addTearDown(() async {
          await appDataDir.delete(recursive: true);
          await workspace.delete(recursive: true);
        });
        final apk = File(p.join(workspace.path, 'current_release.apk'));
        await apk.writeAsBytes([0x50, 0x4b]);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => appDataDir.path,
            );
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        const channel = MethodChannel('solab/workspace');
        Map<String, dynamic>? calledArgs;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calledArgs = Map<String, dynamic>.from(
                (call.arguments as Map).cast<String, dynamic>(),
              );
              return <String, dynamic>{
                'ok': true,
                'directCallers': <Map<String, dynamic>>[],
                'dispatchCandidates': <Map<String, dynamic>>[],
                'callees': <Map<String, dynamic>>[],
              };
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.dexXref],
        );

        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.dexXref,
          const {'target': 'Lcom/x/Y;->m()V', 'path': 'current_release'},
          assistant,
        );

        expect(result, isNotNull);
        expect(calledArgs!['path'], apk.path);
        expect(await ApkWorkspaceBindingService.activeApkPath(), apk.path);
      },
    );

    test(
      'missing signature base is regenerated without rerunning analysis',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_missing_target_',
        );
        final appData = await Directory.systemTemp.createTemp(
          'kelivo_missing_target_data_',
        );
        addTearDown(() async {
          await workspace.delete(recursive: true);
          await appData.delete(recursive: true);
        });
        final source = File(p.join(workspace.path, 'source.apk'));
        final missing = p.join(workspace.path, 'source_dexpatch.apk');
        await source.writeAsBytes([0x50, 0x4b]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
          'apk_mod_active_apk_v1': missing,
          'apk_mod_build_index_v1': jsonEncode([
            {
              'output': missing,
              'source': source.path,
              'operation': 'signature_compatibility_normal',
              'signatureCompatibility': 'normal',
              'modificationInputReady': true,
            },
          ]),
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => appData.path,
            );
        final calls = <String>[];
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call.method);
              if (call.method == 'patchDexMethods') {
                final args = Map<String, dynamic>.from(call.arguments as Map);
                expect(args['path'], source.path);
                expect(args['signatureBypassMode'], 'normal');
                await File(missing).writeAsBytes([0x50, 0x4b, 1]);
                return <String, dynamic>{'ok': true, 'outputPath': missing};
              }
              expect(call.method, 'dexXref');
              expect((call.arguments as Map)['path'], missing);
              return <String, dynamic>{
                'ok': true,
                'directCallers': <Object?>[],
              };
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.dexXref],
        );

        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.dexXref,
          const {'target': 'Lcom/demo/User;->isVip()Z'},
          assistant,
        );
        final payload = jsonDecode(result!) as Map<String, dynamic>;

        expect(payload['sourceApk'], missing);
        expect(await File(missing).exists(), isTrue);
        expect(calls, ['patchDexMethods', 'dexXref']);
      },
    );

    test(
      'signature bypass keeps normal, original and Dpatch as separate outputs',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_signature_modes_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        final source = File(p.join(workspace.path, 'source.apk'));
        await source.writeAsBytes([0x50, 0x4b]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        final patchArguments = <Map<String, dynamic>>[];
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'scanSignatureCheck') {
                expect((call.arguments as Map)['path'], source.path);
                return <String, dynamic>{
                  'ok': true,
                  'hits': ['check'],
                };
              }
              expect(call.method, 'patchDexMethods');
              final args = Map<String, dynamic>.from(call.arguments as Map);
              patchArguments.add(args);
              final mode = args['signatureBypassMode'].toString();
              return <String, dynamic>{
                'ok': true,
                'outputPath': p.join(workspace.path, 'source_$mode.apk'),
                'signatureBypass': {'mode': mode},
                'signatureBypassVerification': {'verified': true},
              };
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.apkSignatureBypass],
        );

        for (final mode in ['normal', 'original_apk', 'dpatch']) {
          final raw = await LocalToolsService.tryHandleToolCall(
            LocalToolNames.apkSignatureBypass,
            {'apkPath': source.path, 'mode': mode},
            assistant,
          );
          final result = jsonDecode(raw!) as Map<String, dynamic>;
          expect(result['ok'], isTrue);
          expect(result['mode'], mode);
          expect(result['outputPath'], isNot(source.path));
        }

        await ApkWorkspaceBindingService.setSignatureBypassDefaultMode(
          'dpatch',
        );
        final defaultRaw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path},
          assistant,
        );
        final defaultResult = jsonDecode(defaultRaw!) as Map<String, dynamic>;
        expect(defaultResult['mode'], 'dpatch');

        final explicitRaw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path, 'mode': 'normal'},
          assistant,
        );
        final explicitResult =
            jsonDecode(explicitRaw!) as Map<String, dynamic>;
        expect(explicitResult['mode'], 'normal');

        await ApkWorkspaceBindingService.setSignatureBypassDefaultMode('off');
        final disabledRaw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path},
          assistant,
        );
        final disabledResult =
            jsonDecode(disabledRaw!) as Map<String, dynamic>;
        expect((disabledResult['error'] as Map)['code'], 'signature_bypass_disabled');

        expect(patchArguments, hasLength(5));
        expect(patchArguments[0]['originalApkPath'], isNull);
        expect(patchArguments[1]['originalApkPath'], source.path);
        expect(patchArguments[2]['originalApkPath'], source.path);
        expect(patchArguments[3]['originalApkPath'], source.path);
        expect(patchArguments[4]['originalApkPath'], isNull);
        expect(
          patchArguments.every((args) => args['signatureBypass'] == true),
          isTrue,
        );
      },
    );

    test(
      'menstrual flow reaches native code only when selected',
      () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        DeviceLocalTools.debugResetIosCapabilities();
      });
      DeviceLocalTools.debugSetHealthDataAvailable(true);
      const channel = MethodChannel('app.device_tools');
      final queriedTypes = <List<dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getHealthSummary') {
              final args =
                  jsonDecode(call.arguments as String) as Map<String, dynamic>;
              queriedTypes.add(args['types'] as List<dynamic>);
              return '{}';
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      const assistant = Assistant(
        id: 'a1',
        name: 'Assistant',
        localToolIds: [LocalToolNames.healthSummary],
        healthDataTypeIds: [HealthDataTypeIds.steps],
      );
      await LocalToolsService.tryHandleToolCall(
        LocalToolNames.healthSummary,
        const {
          'types': [HealthDataTypeIds.menstrualFlow],
        },
        assistant,
      );
      final selected = assistant.copyWith(
        healthDataTypeIds: [HealthDataTypeIds.menstrualFlow],
      );
      await LocalToolsService.tryHandleToolCall(
        LocalToolNames.healthSummary,
        const {},
        selected,
      );
      expect(queriedTypes, [
        [HealthDataTypeIds.steps],
        [HealthDataTypeIds.menstrualFlow],
      ]);
      final tool = LocalToolsService.buildToolDefinitions(
        assistant: selected,
        supportsTools: true,
      ).single;
      final description = tool['function']['description'] as String;
      expect(description, contains('recorded menstrual flow'));
      expect(description, contains('not predictions'));
      expect(description, contains('90 days'));
    });

    test(
      'signature bypass refuses an output that overwrites the original',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_signature_same_output_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        final source = File(p.join(workspace.path, 'source.apk'));
        await source.writeAsBytes([0x50, 0x4b]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'patchDexMethods');
              return <String, dynamic>{'ok': true, 'outputPath': source.path};
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.apkSignatureBypass],
        );

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path, 'mode': 'dpatch'},
          assistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;

        expect((result['error'] as Map)['code'], 'signature_bypass_output_missing');
      },
    );

    /// D9 / D13 / D18 / D19（2026-09-21 自检）：这四项都是"调用形状与声明的契约
    /// 不一致"类缺陷——改了实现就必须有锁，否则下次重构又会漂回去。
    group('D9/D13/D18/D19 契约形状回归锁', () {
      const shapeAssistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [
          LocalToolNames.apkArchive,
          LocalToolNames.file,
          LocalToolNames.soAnalyze,
        ],
      );

      /// 服务层会把 handler 的 `error: 'code'` 归一成 `{code, message, ...}`，
      /// 两种形状都要能读（别把归一当失败）。
      String errorCodeOf(Map<String, dynamic> payload) {
        final err = payload['error'];
        return err is Map ? '${err['code']}' : '$err';
      }

      test('D9 reads 的两种合法形状必须同结局，action=reads 被结构化拒绝', () async {        final workspace = await Directory.systemTemp.createTemp('kelivo_d9_');
        addTearDown(() => workspace.delete(recursive: true));
        final apkFile = File(p.join(workspace.path, 'app.apk'));
        await apkFile.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'apkArchive');
              final a = Map<String, dynamic>.from(call.arguments as Map);
              // 批量读必须由 reads 触发，且顶层不需要 entry
              expect(a['reads'], isNotNull);
              return <String, dynamic>{
                'ok': true,
                'batch': true,
                'succeeded': 1,
                'failed': 0,
                'reads': [
                  {'entry': 'classes.dex', 'hexPreview': '504b'},
                ],
              };
            });

        final reads = [
          {'entry': 'classes.dex', 'limit': 16},
        ];
        // 形状 1：只传 reads（文档说 action 隐含为 read）
        final bare =
            jsonDecode(
                  (await LocalToolsService.tryHandleToolCall(
                    LocalToolNames.apkArchive,
                    {'path': apkFile.path, 'reads': reads},
                    shapeAssistant,
                  ))!,
                )
                as Map<String, dynamic>;
        // 形状 2：reads + 显式 action=read（过去这条被 schema 判缺 entry）
        final explicit =
            jsonDecode(
                  (await LocalToolsService.tryHandleToolCall(
                    LocalToolNames.apkArchive,
                    {'path': apkFile.path, 'action': 'read', 'reads': reads},
                    shapeAssistant,
                  ))!,
                )
                as Map<String, dynamic>;

        expect(bare['batch'], isTrue, reason: '$bare');
        expect(explicit['batch'], isTrue, reason: '$explicit');
        expect(
          jsonEncode(bare['reads']),
          jsonEncode(explicit['reads']),
          reason: '同一意图的两种形状必须同结局（原缺陷：先成功后失败）',
        );

        // 形状 3：action=reads 不是动作取值 → 参数预校验层按 allowedValues 结构化拒绝
        // （友好文案改在 schema 描述里前置说明，避免模型生成这种参数；
        //  handler 里那条"action=reads 不是动作"的分支是死代码，已删除）
        final bad =
            jsonDecode(
                  (await LocalToolsService.tryHandleToolCall(
                    LocalToolNames.apkArchive,
                    {'path': apkFile.path, 'action': 'reads'},
                    shapeAssistant,
                  ))!,
                )
                as Map<String, dynamic>;
        expect(errorCodeOf(bad), 'invalid_argument_value');
        final badErr = bad['error'] as Map;
        expect('${badErr['allowedValues']}', contains('certificates'));
        expect('${badErr['suggestion']}', isNotEmpty);
      });

      test('D13 move 必须回显原词并显式声明归一（不再静默变成 rename）', () async {
        final workspace = await Directory.systemTemp.createTemp('kelivo_d13_');
        addTearDown(() => workspace.delete(recursive: true));
        final providerDir = await Directory.systemTemp.createTemp(
          'kelivo_d13_provider_',
        );
        addTearDown(() => providerDir.delete(recursive: true));
        // 台账/产物索引落 AppData，需 path_provider；否则 getApplicationDocumentsDirectory 抛 MissingPlugin
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => providerDir.path,
            );
        final src = File(p.join(workspace.path, 'a.apk'));
        final dst = p.join(workspace.path, 'b.apk');
        await src.writeAsBytes([0x50, 0x4b]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'fileOps');
              return <String, dynamic>{
                'ok': true,
                'action': 'rename',
                'moved': true,
              };
            });

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.file,
          {
            'action': 'move',
            'sourcePath': src.path,
            'targetPath': dst,
            'dryRun': false,
          },
          shapeAssistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;
        expect(result['action'], 'move', reason: '必须回显调用方写的动作：$result');
        expect(result['normalizedTo'], 'rename');
        // 2026-11-24：文案已随中文清扫改为英文（与 18 处同类过期断言一致）。
        expect('${result['normalizationNote']}', contains('same implementation'));
      });

      test('D18 退役动作在执行前就被拦下并给替代路径', () async {
        const channel = MethodChannel('solab/workspace');
        var channelCalled = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              channelCalled = true;
              return <String, dynamic>{'ok': true};
            });

        for (final action in const [
          'capabilities',
          'emulate',
          'lief_patch_address',
        ]) {
          final raw = await LocalToolsService.tryHandleToolCall(
            LocalToolNames.soAnalyze,
            {'action': action},
            shapeAssistant,
          );
          final result = jsonDecode(raw!) as Map<String, dynamic>;
          expect(
            errorCodeOf(result),
            'known_broken_action',
            reason: '$action → $result',
          );
          expect(result['status'], 'retired');
          expect('${result['instead']}', isNotEmpty, reason: '$action 必须给替代路径');
        }
        expect(channelCalled, isFalse, reason: '退役动作不该走到原生通道');
      });

      test('D19 域标识符返回"这是域 + 可用子动作"，而非笼统未知 action', () async {
        for (final entry in const {
          'read': 'read_elf',
          'edit': 'edit_hex',
        }.entries) {
          final raw = await LocalToolsService.tryHandleToolCall(
            LocalToolNames.soAnalyze,
            {'action': entry.key},
            shapeAssistant,
          );
          final result = jsonDecode(raw!) as Map<String, dynamic>;
          expect(errorCodeOf(result), 'domain_not_action', reason: '$result');
          expect(result['status'], 'domain');
          expect(
            (result['subActions'] as List).map((e) => e.toString()),
            contains(entry.value),
          );
        }
        // 反向对照：blutter 是**合法动作**，不得被当成域拦掉
        // （本批次一度误归，被既有测试抓住；这里再锁一道）
        final blutter =
            jsonDecode(
                  (await LocalToolsService.tryHandleToolCall(
                    LocalToolNames.soAnalyze,
                    {'action': 'blutter', 'blutterAction': 'status'},
                    shapeAssistant,
                  ))!,
                )
                as Map<String, dynamic>;
        expect(
          errorCodeOf(blutter),
          isNot('domain_not_action'),
          reason: 'blutter 是合法动作：$blutter',
        );
      });

      test('阶段 0（C1/C16）读取动作必须登记进 action 目录，不得被改道或拦截', () {
        for (final action in const ['outline', 'xref_symbol', 'xref_string']) {
          expect(
            kSoAnalyzeActionCatalog,
            contains(action),
            reason: '$action 引擎已接通（SolabChannel.soEngineDispatch），目录漏登记模型就看不到',
          );
          expect(
            kSoAnalyzeRetiredActions.containsKey(action),
            isFalse,
            reason: '$action 不是退役动作，不该被执行前拦截',
          );
          expect(
            kSoAnalyzeActionRenames.containsKey(action),
            isFalse,
            reason: '$action 不该被改道（历史 bug：outline 被改道去 list(view=sections)，'
                '而那是列节区，不是函数级 outline）',
          );
          expect(
            kSoAnalyzeDomains.containsKey(action),
            isFalse,
            reason: '$action 是具体动作，不是域',
          );
        }
      });

      test('outline/xref_symbol/xref_string 直达原生通道，Dart 侧不改道', () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        const channel = MethodChannel('solab/workspace');
        final seen = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              final callArgs = Map<String, dynamic>.from(call.arguments as Map);
              seen.add((callArgs['action'] ?? '').toString());
              return <String, dynamic>{
                'ok': true,
                'action': callArgs['action'],
                'workspaceId': 'ws1',
              };
            });

        for (final action in const ['outline', 'xref_symbol', 'xref_string']) {
          final raw = await LocalToolsService.tryHandleToolCall(
            LocalToolNames.soAnalyze,
            <String, dynamic>{
              'action': action,
              'workspaceId': 'ws1',
              'locator': 'so_sym:0x1234',
            },
            shapeAssistant,
          );
          final result = jsonDecode(raw!) as Map<String, dynamic>;
          expect(
            errorCodeOf(result),
            isNot(
              anyOf(
                'renamed_action',
                'domain_not_action',
                'known_broken_action',
                'missing_argument',
              ),
            ),
            reason: '$action 必须原样下发原生层：$result',
          );
        }
        expect(
          seen,
          <String>['outline', 'xref_symbol', 'xref_string'],
          reason: '三个动作都必须以原名抵达原生通道，且顺序与调用一致',
        );
      });
    });

    test(
      'D8 signature bypass keeps the active artifact unless makeActive is set',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_bypass_active_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        final source = File(p.join(workspace.path, '原包.apk'));
        final output = File(p.join(workspace.path, '原包_bypass_normal_v1.apk'));
        await source.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0x01]);
        await output.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0x02]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        // 现场：活动产物是原包（用户正准备对它做后续修改）
        await ApkWorkspaceBindingService.setActiveApkPath(source.path);
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'patchDexMethods');
              return <String, dynamic>{'ok': true, 'outputPath': output.path};
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.apkSignatureBypass],
        );

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path, 'mode': 'normal'},
          assistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;

        expect(result['ok'], isTrue, reason: '$result');
        expect(result['outputPath'], output.path);
        // 关键：去签只产中转包，活动产物指针不得漂移
        expect(
          await ApkWorkspaceBindingService.activeApkPath(),
          source.path,
          reason: 'activeArtifact 漂移了：$result',
        );
        expect(result['activeArtifactAfter'], source.path);
      },
    );

    test(
      'D8 signature bypass moves the active artifact when makeActive=true',
      () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_bypass_active_on_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        final source = File(p.join(workspace.path, '原包.apk'));
        final output = File(p.join(workspace.path, '原包_bypass_dpatch_v1.apk'));
        await source.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0x01]);
        await output.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 0x02]);
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        await ApkWorkspaceBindingService.setActiveApkPath(source.path);
        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'patchDexMethods');
              return <String, dynamic>{'ok': true, 'outputPath': output.path};
            });
        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.apkSignatureBypass],
        );

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSignatureBypass,
          {'apkPath': source.path, 'mode': 'dpatch', 'makeActive': true},
          assistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;

        expect(result['ok'], isTrue, reason: '$result');
        // 显式要求切换：允许前移（且不得被还原逻辑拉回去）
        expect(result['activeArtifactRestored'], isNull);
      },
    );

    /// D16（2026-09-21 自检）：词表/字段名匹配型能力对 Dart AOT 包必须**在入口**
    /// 回 not_applicable，而不是跑一遍探测再给"未找到"。这里同时锁两件事：
    /// ① 拦截在链启动之前（响应里没有链的产物字段）② 不写失败记忆。
    group('D16 Dart AOT 能力边界前置层', () {
      const analyzerAssistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.runTaskCommand],
      );

      Future<void> seedReport({
        required Directory workspace,
        required bool flutterAot,
      }) async {
        final providerDir = await Directory.systemTemp.createTemp(
          'kelivo_d16_provider_',
        );
        addTearDown(() => providerDir.delete(recursive: true));
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => providerDir.path,
            );
        await ApkWorkspaceService.saveReport(<Object?, Object?>{
          'packageName': 'com.example.app',
          if (flutterAot)
            'flutterApp': <String, Object?>{
              'detected': true,
              'mode': 'aot',
              'abi': 'arm64-v8a',
            },
          'sourceApk': <String, Object?>{'path': p.join(workspace.path, 'a.apk')},
        });
      }

      test('FIELD_STATE_LOCATE 对 Flutter AOT 包回 not_applicable 且不起链', () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_d16_aot_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        await seedReport(workspace: workspace, flutterAot: true);

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.runTaskCommand,
          const {'command': 'FIELD_STATE_LOCATE', 'locator': 'field_7'},
          analyzerAssistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;

        expect(result['applicability'], 'not_applicable', reason: '$result');
        expect(result['reason'], 'dart_aot');
        expect(result['failureMemoryRecorded'], isFalse);
        expect(result['capability'], contains('FIELD_STATE_LOCATE'));
        // 链没有启动：没有它产出的结构化 failureReason / evidence
        expect(result.containsKey('failureReason'), isFalse);
        expect(result.containsKey('evidence'), isFalse);
        expect('${result['instead']}', contains('blutter'));
      });

      test('非 Flutter 包不被拦（前置层只在 Dart AOT 时生效）', () async {
        final workspace = await Directory.systemTemp.createTemp(
          'kelivo_d16_native_',
        );
        addTearDown(() => workspace.delete(recursive: true));
        SharedPreferences.setMockInitialValues({
          ApkWorkspaceBindingService.workDirKey: workspace.path,
        });
        await seedReport(workspace: workspace, flutterAot: false);

        final raw = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.runTaskCommand,
          const {'command': 'FIELD_STATE_LOCATE', 'locator': 'field_7'},
          analyzerAssistant,
        );
        final result = jsonDecode(raw!) as Map<String, dynamic>;

        expect(
          result['applicability'],
          isNot('not_applicable'),
          reason: '非 Dart AOT 包不该被前置层拦截：$result',
        );
      });
    });

    test('DEX applyAfterPreview previews and applies in one call', () async {
      final workspace = await Directory.systemTemp.createTemp(
        'kelivo_preview_apply_',
      );
      addTearDown(() => workspace.delete(recursive: true));
      final source = File(p.join(workspace.path, 'app.apk'));
      final output = File(p.join(workspace.path, 'app_dexpatch.apk'));
      await source.writeAsBytes([0x50, 0x4b]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: workspace.path,
      });
      final dryRuns = <bool>[];
      const channel = MethodChannel('solab/workspace');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'patchDexMethods');
            final callArgs = Map<String, dynamic>.from(call.arguments as Map);
            final dryRun = callArgs['dryRun'] == true;
            dryRuns.add(dryRun);
            if (dryRun) {
              return <String, dynamic>{
                'ok': true,
                'dryRun': true,
                'changed': true,
                'matchedMethods': ['Lcom/demo/User;->isVip()Z'],
              };
            }
            await output.writeAsBytes([0x50, 0x4b, 1]);
            return <String, dynamic>{
              'ok': true,
              'dryRun': false,
              'changed': true,
              'outputPath': output.path,
            };
          });
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.apkPatchDex],
      );

      final result = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkPatchDex,
        {
          'apkPath': source.path,
          'dryRun': true,
          'applyAfterPreview': true,
          'trueMethods': ['Lcom/demo/User;->isVip()Z'],
        },
        assistant,
      );

      final payload = jsonDecode(result!) as Map<String, dynamic>;
      expect(dryRuns, [true, false]);
      expect(payload['ok'], isTrue);
      expect(payload['dryRun'], isFalse);
      expect(payload['appliedAfterPreview'], isTrue);
      expect(payload['nextInputPath'], output.path);
      expect(payload.containsKey('previewToken'), isFalse);
      expect(payload.containsKey('applyArguments'), isFalse);
    });

    test('failed DEX write keeps preview token reusable', () async {
      final workspace = await Directory.systemTemp.createTemp(
        'kelivo_preview_retry_',
      );
      addTearDown(() => workspace.delete(recursive: true));
      final source = File(p.join(workspace.path, 'app.apk'));
      final output = File(p.join(workspace.path, 'app_dexpatch.apk'));
      await source.writeAsBytes([0x50, 0x4b]);
      SharedPreferences.setMockInitialValues({
        ApkWorkspaceBindingService.workDirKey: workspace.path,
      });
      var writeAttempts = 0;
      final dryRuns = <bool>[];
      const channel = MethodChannel('solab/workspace');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final callArgs = Map<String, dynamic>.from(call.arguments as Map);
            final dryRun = callArgs['dryRun'] == true;
            dryRuns.add(dryRun);
            if (dryRun) {
              return <String, dynamic>{
                'ok': true,
                'changed': true,
                'matchedMethods': ['Lcom/demo/User;->isVip()Z'],
              };
            }
            writeAttempts++;
            if (writeAttempts == 1) {
              return <String, dynamic>{
                'ok': false,
                'error': 'temporary_write_failure',
                'message': 'temporary failure',
              };
            }
            await output.writeAsBytes([0x50, 0x4b, 1]);
            return <String, dynamic>{
              'ok': true,
              'changed': true,
              'outputPath': output.path,
            };
          });
      const assistant = Assistant(
        id: 'apk',
        name: 'APK Mod',
        localToolIds: [LocalToolNames.apkPatchDex],
      );

      final failedRaw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkPatchDex,
        {
          'apkPath': source.path,
          'dryRun': true,
          'applyAfterPreview': true,
          'trueMethods': ['Lcom/demo/User;->isVip()Z'],
        },
        assistant,
      );
      final failed = jsonDecode(failedRaw!) as Map<String, dynamic>;
      expect(failed['ok'], isFalse);
      expect(failed['previewTokenReusable'], isTrue);
      expect(failed['applyArguments'], isA<Map>());

      final retriedRaw = await LocalToolsService.tryHandleToolCall(
        LocalToolNames.apkPatchDex,
        Map<String, dynamic>.from(failed['applyArguments'] as Map),
        assistant,
      );
      final retried = jsonDecode(retriedRaw!) as Map<String, dynamic>;
      expect(dryRuns, [true, false, false]);
      expect(retried['ok'], isTrue);
      expect(retried['nextInputPath'], output.path);
    });

    test(
      'apk_sign keeps intermediates and stages verification before cleanup',
      () async {
        final appDataDir = await Directory.systemTemp.createTemp(
          'kelivo_sign_',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (call) async => appDataDir.path,
            );
        final now = DateTime.now().millisecondsSinceEpoch;
        final ws = '${appDataDir.path}/ws';
        final intermediate = '$ws/app_patched.apk';
        SharedPreferences.setMockInitialValues({
          'apk_mod_output_dir': ws,
          'apk_mod_build_index_v1': jsonEncode([
            {
              'output': intermediate,
              'kind': 'patch',
              'rootSource': '$ws/app.apk',
              'signed': false,
              'timestamp': now - 1000,
            },
          ]),
        });
        final intermediateFile = File(intermediate);
        await intermediateFile.parent.create(recursive: true);
        await intermediateFile.writeAsBytes([1, 2, 3]);

        const channel = MethodChannel('solab/workspace');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'apkSign');
              return <String, dynamic>{
                'ok': true,
                'tool': 'apk_sign',
                'success': true,
                'outputApk': '$ws/app-signed.apk',
              };
            });

        const assistant = Assistant(
          id: 'apk',
          name: 'APK Mod',
          localToolIds: [LocalToolNames.apkSign],
        );
        final result = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSign,
          {'path': intermediate},
          assistant,
        );

        final payload = jsonDecode(result!) as Map<String, dynamic>;
        expect(payload['outputApk'], '$ws/app-signed.apk');
        expect(payload['autoCleanedPaths'], isNull);
        // 默认（未显式请求安装验证）：纯签名语义，不带安装等待点字段
        expect(payload['memoryState'], isNull);
        expect(payload['completionBlockedUntilUserAnswer'], isNull);
        expect(payload['persistedToLongTermMemory'], isNull);
        expect(payload['nextRequiredTool'], isNull);
        expect(await intermediateFile.exists(), isTrue);

        // 显式传安装验证相关参数：等待点字段才出现（字段名向后兼容）
        final optedIn = await LocalToolsService.tryHandleToolCall(
          LocalToolNames.apkSign,
          {
            'path': intermediate,
            'requestInstallVerification': true,
          },
          assistant,
        );
        final optedPayload = jsonDecode(optedIn!) as Map<String, dynamic>;
        expect(optedPayload['memoryState'], 'staged_until_user_verification');
        expect(optedPayload['persistedToLongTermMemory'], isFalse);
        expect(optedPayload['nextRequiredTool'], LocalToolNames.askUser);

        final prefs = await SharedPreferences.getInstance();
        final builds =
            (jsonDecode(prefs.getString('apk_mod_build_index_v1')!) as List)
                .cast<Map<String, dynamic>>();
        expect(
          builds.any(
            (b) =>
                b['output'] == '$ws/app-signed.apk' &&
                b['signed'] == true &&
                b['kind'] == 'build',
          ),
          isTrue,
        );
        expect(builds.any((b) => b['output'] == intermediate), isTrue);
        final signed = builds.firstWhere(
          (b) => b['output'] == '$ws/app-signed.apk',
        );
        expect(signed['pendingMemoryStatus'], 'awaiting_user_verification');

        await intermediateFile.parent.delete(recursive: true);
      },
    );
  });
}
