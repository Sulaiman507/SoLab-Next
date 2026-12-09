import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';
import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/chat_input_data.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/mcp_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/providers/user_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/features/home/services/local_tools_service.dart';
import 'package:solab/core/services/mcp/mcp_tool_service.dart';
import 'package:solab/features/home/controllers/home_page_controller.dart';
import 'package:solab/features/home/controllers/scroll_controller.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';

import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

/// 子代理「真的干活」端到端锁（2026-09-30）。
///
/// 用户反馈的原话是「指派他，他说 OK，但其实什么工作都不干」。此前所有子代理
/// 测试都用**假驱动 / 假 generator**——能证明循环语义，证明不了「模型真收到
/// 了工具面、工具真被执行、结果真回了模型」。这个文件补上这一环：跑真实的
/// ChatService + 真实 HTTP（本地假 OpenAI 兼容端点），只让模型侧的响应可控。
///
/// 锁三件事：
/// 1. 子代理的模型请求**带 tools**（工具面真的发出去了，不是空手对话）；
/// 2. 循环把模型回的 tool_call **真的执行了**（工具结果进 transcript，且
///    第二轮请求带 `role: tool` + `tool_call_id`——线格式能过严格网关）；
/// 3. 派发结果把「步数 + 工具轨迹」带回给主代理，`ok` 不是嘴上说说。
class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory directory;
  late PathProviderPlatform previousPathProvider;
  late ChatDatabaseRepository repository;
  late ChatService service;
  late HttpServer server;
  late SettingsProvider settings;
  late AssistantProvider assistantProvider;
  late UserProvider userProvider;
  late AskUserInteractionService questions;
  final subAgentRequests = <Map<String, dynamic>>[];
  // 假模型让子代理第一步调用的工具（按用例切换）。
  // 用 todo_read / todo_write：它们是只读/写类里**稳定被授予**的工具，
  // 且执行需要会话上下文——顺手把「嵌套调用带会话」也锁在同一根链上。
  var subAgentFirstTool = LocalToolNames.todoRead;

  /// 子代理请求的判据：system 段里带「无步数/时间/工具上限」那句执行纪律
  /// （SubAgentRunRequest.systemPrompt 拼的；2026-12-04 用户定案取消步数上限后，
  /// 旧的「步数上限」判据已经不存在于 system 里）。
  bool isSubAgentBody(Map<String, dynamic> body) {
    final messages = (body['messages'] as List?) ?? const <dynamic>[];
    if (messages.isEmpty) return false;
    final first = messages.first;
    if (first is! Map || first['role'] != 'system') return false;
    return (first['content'] ?? '').toString().contains(
      'No step, time, or tool-call limit',
    );
  }

  Future<void> handleApiRequest(HttpRequest request) async {
    final body =
        jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>;
    request.response.headers.contentType = ContentType.json;
    if (isSubAgentBody(body)) {
      subAgentRequests.add(body);
      final hasToolResult = (body['messages'] as List).any(
        (m) => m is Map && m['role'] == 'tool',
      );
      if (!hasToolResult) {
        // 第一步：让子代理调用一个真实注册的工具，把「工具面真的发给了
        // 模型」这件事锁死在请求体里。
        request.response.write(
          jsonEncode({
            'id': 'cmpl-sub-1',
            'object': 'chat.completion',
            'created': 0,
            'model': 'test-model',
            'choices': [
              {
                'index': 0,
                'message': {
                  'role': 'assistant',
                  'content': null,
                  'tool_calls': [
                    {
                      'id': 'call-time-1',
                      'type': 'function',
                      'function': {
                        'name': subAgentFirstTool,
                        'arguments': subAgentFirstTool == LocalToolNames.todoWrite
                            ? jsonEncode({
                                'todos': [
                                  {
                                    'text': '验证会话上下文',
                                    'status': 'pending',
                                  },
                                ],
                              })
                            : '{}',
                      },
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          }),
        );
      } else {
        // 第二步：工具结果已在请求里，给结论收口。
        request.response.write(
          jsonEncode({
            'id': 'cmpl-sub-2',
            'object': 'chat.completion',
            'created': 0,
            'model': 'test-model',
            'choices': [
              {
                'index': 0,
                'message': {
                  'role': 'assistant',
                  'content': '时间已取到（工具返回见上一步），结论：链路是通的。',
                },
                'finish_reason': 'stop',
              },
            ],
          }),
        );
      }
    } else if (body['stream'] == true) {
      request.response.headers.contentType = ContentType(
        'text',
        'event-stream',
        charset: 'utf-8',
      );
      request.response.write(
        'data: ${jsonEncode({
          'id': 'cmpl-main',
          'object': 'chat.completion.chunk',
          'created': 0,
          'model': 'test-model',
          'choices': [
            {
              'index': 0,
              'delta': {'role': 'assistant', 'content': '你好呀'},
              'finish_reason': 'stop',
            },
          ],
        })}\n\n',
      );
      request.response.write('data: [DONE]\n\n');
    } else {
      request.response.write(
        jsonEncode({
          'id': 'cmpl-main-nonstream',
          'object': 'chat.completion',
          'created': 0,
          'model': 'test-model',
          'choices': [
            {
              'index': 0,
              'message': {'role': 'assistant', 'content': '好的'},
              'finish_reason': 'stop',
            },
          ],
        }),
      );
    }
    await request.response.close();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('kelivo_subagent_live_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(directory.path);
    HttpOverrides.global = null;
    repository = ChatDatabaseRepository.open(
      file: File('${directory.path}/kelivo.db'),
    );
    await repository.ensureReady();
    service = ChatService(existingRepository: repository);
    await service.init();
    subAgentRequests.clear();
    subAgentFirstTool = LocalToolNames.todoRead;
    questions = AskUserInteractionService();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(handleApiRequest);
  });

  tearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    try {
      await server.close(force: true);
    } catch (_) {}
    try {
      await service.close().timeout(const Duration(seconds: 10));
    } catch (_) {}
    try {
      await repository.close().timeout(const Duration(seconds: 10));
    } catch (_) {}
    if (await directory.exists()) {
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        // Windows 上 SQLite 句柄可能晚于 close() 释放；清理失败不影响断言。
      }
    }
  });

  Future<HomePageController> pumpHarness(WidgetTester tester) async {
    HomePageController? controller;
    final baseUrl = 'http://${server.address.address}:${server.port}/v1';
    await tester.runAsync(() async {
      final settingsPrefs = createBusinessTestPreferences();
      await settingsPrefs.load();
      settings = SettingsProvider(settingsPrefs, secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend()));
      await settings.loaded;
      await settings.setProviderConfig(
        'SiliconFlow',
        ProviderConfig(
          id: 'SiliconFlow',
          enabled: true,
          name: 'SiliconFlow',
          apiKey: 'live-loop-key',
          baseUrl: baseUrl,
          providerType: ProviderKind.openai,
        ),
      );
      await settings.setCurrentModel('SiliconFlow', 'test-model');

      final assistantPrefs = createBusinessTestPreferences();
      await assistantPrefs.load();
      assistantProvider = AssistantProvider(preferences: assistantPrefs);
      await assistantProvider.loaded;
      final assistantId = await assistantProvider.addAssistant(
        name: 'Test Assistant',
      );
      await assistantProvider.setCurrentAssistant(assistantId);
      // 工具面：subagent 挂上（能力开关的判据就是它），子代理要用的只读工具
      // 与 todo 也一并挂上——派发方没有的工具，子代理一律拿不到（各司其职）。
      final created = assistantProvider.currentAssistant!;
      await assistantProvider.updateAssistant(
        created.copyWith(
          localToolIds: <String>[
            LocalToolNames.subagent,
            LocalToolNames.timeInfo,
            LocalToolNames.todoRead,
            LocalToolNames.todoWrite,
            LocalToolNames.file,
          ],
        ),
      );

      final userPrefs = createBusinessTestPreferences();
      await userPrefs.load();
      userProvider = UserProvider(preferences: userPrefs);
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AskUserInteractionService>.value(
            value: questions,
          ),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider<AssistantProvider>.value(
            value: assistantProvider,
          ),
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<McpProvider>(
            create: (_) =>
                McpProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider<McpToolService>(
            create: (_) => McpToolService(),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _ControllerHarness(onCreated: (value) => controller = value),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    return controller!;
  }

  Future<Conversation> openConversation(HomePageController controller) async {
    final convo = await service.createConversation(title: 'Subagent live');
    await controller.chatController.setCurrentConversationAndLoad(convo);
    return convo;
  }

  Future<void> waitFor(bool Function() condition, String description) async {
    for (var i = 0; i < 240; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    fail('timed out waiting for $description');
  }

  testWidgets('子代理端到端：带 tools 请求 → 真执行工具 → 结果回模型 → 轨迹回传', (
    tester,
  ) async {
    final controller = await pumpHarness(tester);
    await tester.runAsync(() async {
      final convo = await openConversation(controller);
      // 先跑一轮主对话：子代理的模型调用口就在这一轮的装配里注册
      // （buildToolDefinitions 是注册点），不先跑一轮，派发会得到
      // 「模型调用口尚未注册」的可执行错误。
      await controller.sendMessage(ChatInputData(text: '你好'));
      await waitFor(
        () => !controller.chatController.isConversationLoading(convo.id),
        'main turn to finish',
      );

      final assistant = assistantProvider.currentAssistant!;
      final raw = await LocalToolsService.subAgentHandler.handle(
        <String, dynamic>{
          'task': '现在几点？用工具取一次时间再回答。',
          'agent': 'general',
          'tools': <String>['read'],
        },
        conversationId: convo.id,
        assistant: assistant,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      // ① 派发本身成功，且带回可核验的轨迹（不是一句「OK」）。
      expect(decoded['ok'], isTrue, reason: '$decoded');
      expect(
        decoded['steps'],
        greaterThanOrEqualTo(2),
        reason: '至少两步：工具调用一步 + 结论一步；只有 1 步说明子代理根本没动手',
      );
      expect(
        (decoded['toolCalls'] as List).cast<String>(),
        contains(LocalToolNames.todoRead),
        reason: '工具轨迹必须如实带回给主代理',
      );
      expect(decoded['text'], contains('链路是通的'));

      // ② 两次子代理请求都到了真实 lane：第一步必须带 tools（工具面真的
      //    发出去了），第二步必须带 role:tool 的结果回填。
      expect(subAgentRequests, hasLength(2), reason: '$subAgentRequests');
      final first = subAgentRequests[0];
      final firstTools = (first['tools'] as List?) ?? const <dynamic>[];
      expect(
        firstTools,
        isNotEmpty,
        reason: '子代理的模型请求必须带工具定义，否则模型只能「说 OK」没法动手',
      );
      final toolNames = firstTools
          .map((t) => (t as Map)['function'])
          .whereType<Map>()
          .map((f) => f['name'])
          .toList();
      expect(toolNames, contains(LocalToolNames.todoRead));

      final second = subAgentRequests[1];
      final toolMessages = (second['messages'] as List)
          .whereType<Map>()
          .where((m) => m['role'] == 'tool')
          .toList();
      expect(
        toolMessages,
        hasLength(1),
        reason: '工具结果必须以 role:tool 回填给模型（严格网关的形状）',
      );
      expect(toolMessages.single['tool_call_id'], 'call-time-1');
      expect(
        toolMessages.single.containsKey('name'),
        isFalse,
        reason: 'tool 消息带 name 会被严格网关整条拒收（既有回归锁）',
      );
      // 工具真的执行了：结果是成功信封，不是任何一道闸门的拒绝。
      final toolContent = toolMessages.single['content'].toString();
      for (final gate in <String>[
        'tool_unavailable',
        'tool_not_granted',
        'conversation_required',
        'subagent_write_requires_mode',
      ]) {
        expect(
          toolContent,
          isNot(contains(gate)),
          reason: '工具必须真的执行成功（命中闸门 $gate）：$toolContent',
        );
      }
      expect(toolContent, contains('"ok":true'), reason: toolContent);
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('子代理的嵌套调用带着派发会话：todo 写进的是派发它的那个会话', (
    tester,
  ) async {
    subAgentFirstTool = LocalToolNames.todoWrite;
    final controller = await pumpHarness(tester);
    await tester.runAsync(() async {
      final convo = await openConversation(controller);
      await controller.sendMessage(ChatInputData(text: '你好'));
      await waitFor(
        () => !controller.chatController.isConversationLoading(convo.id),
        'main turn to finish',
      );

      final assistant = assistantProvider.currentAssistant!;
      final raw = await LocalToolsService.subAgentHandler.handle(
        <String, dynamic>{
          'task': '把「验证会话上下文」写进任务清单。',
          'agent': 'general',
          // todo_write 属 write 类别；general 的 requiresApproval=false，
          // 所以不需要 /goal 也放行（写类角色的审批闸门另有用例覆盖）。
          'tools': <String>['read', 'write'],
        },
        conversationId: convo.id,
        assistant: assistant,
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['ok'], isTrue, reason: '$decoded');
      expect(
        (decoded['toolCalls'] as List).cast<String>(),
        contains(LocalToolNames.todoWrite),
      );
      // 工具回执证明写入成功：conversationId 一路传到了工具层（这正是
      // 2026-09-29 真机复现的根因——漏传会话时这一步必报
      // conversation_required，子代理的待办根本写不进去）。
      //
      // 断言用回执内容而不是 prefs 读回：TodoStore 由静态 handler 持有，
      // 跨用例时它缓存的是上一个 SharedPreferences 实例（测试基建的单例
      // 重置所致），读回会得到空表——那是测试假象，不是产品行为。
      final second = subAgentRequests[1];
      final toolMessage = (second['messages'] as List)
          .whereType<Map>()
          .firstWhere((m) => m['role'] == 'tool');
      final content = toolMessage['content'].toString();
      expect(content, isNot(contains('conversation_required')));
      expect(content, isNot(contains('tool_not_granted')));
      expect(content, isNot(contains('subagent_readonly_write_blocked')));
      expect(content, contains('"ok":true'), reason: content);
      expect(
        content,
        contains('验证会话上下文'),
        reason: '写入回执必须带回落盘的那条待办：$content',
      );
    });
    expect(tester.takeException(), isNull);
  });
}

class _ControllerHarness extends StatefulWidget {
  const _ControllerHarness({required this.onCreated});

  final ValueChanged<HomePageController> onCreated;

  @override
  State<_ControllerHarness> createState() => _ControllerHarnessState();
}

class _ControllerHarnessState extends State<_ControllerHarness>
    with TickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _inputBarKey = GlobalKey();
  final _inputFocus = FocusNode();
  final _inputController = TextEditingController();
  final _mediaController = ChatInputBarController();
  final _scrollController = ChatAutoFollowScrollController();
  late final HomePageController _controller;

  @override
  void initState() {
    super.initState();
    _controller = HomePageController(
      context: context,
      vsync: this,
      scaffoldKey: _scaffoldKey,
      inputBarKey: _inputBarKey,
      inputFocus: _inputFocus,
      inputController: _inputController,
      mediaController: _mediaController,
      scrollController: _scrollController,
    );
    widget.onCreated(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    _inputFocus.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(key: _scaffoldKey);
    }
