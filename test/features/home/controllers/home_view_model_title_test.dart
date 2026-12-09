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
import 'package:solab/core/providers/assistant_provider.dart';
import 'package:solab/core/providers/mcp_provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/services/chat/chat_service.dart';
import 'package:solab/core/services/mcp/mcp_tool_service.dart';
import 'package:solab/features/home/controllers/home_page_controller.dart';
import 'package:solab/features/home/controllers/scroll_controller.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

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
  late ChatService chatService;
  late HttpServer server;
  late SettingsProvider settings;
  late AssistantProvider assistantProvider;
  var generateTextRequestCount = 0;
  String? generateTextModel;
  final titleErrors = <Object>[];

  Future<void> handleApiRequest(HttpRequest request) async {
    final body =
        jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>;
    // ignore: avoid_print
    print('TITLEsrv path=${request.uri.path} stream=${body['stream']} model=${body['model']}');
    if (body['stream'] != true) {
      generateTextRequestCount++;
      generateTextModel = body['model'] as String?;
    }
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({
        'choices': [
          {
            'message': {'content': 'Dark mode chat'},
          },
        ],
      }),
    );
    await request.response.close();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('kelivo_title_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(directory.path);
    HttpOverrides.global = null;
    repository = ChatDatabaseRepository.open(
      file: File('${directory.path}/kelivo.db'),
    );
    await repository.ensureReady();
    chatService = ChatService(existingRepository: repository);
    await chatService.init();
    generateTextRequestCount = 0;
    generateTextModel = null;
    titleErrors.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(handleApiRequest);
  });

  tearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    try {
      await server.close(force: true);
    } catch (_) {}
    try {
      await chatService.close().timeout(const Duration(seconds: 10));
    } catch (_) {}
    try {
      await repository.close().timeout(const Duration(seconds: 10));
    } catch (_) {}
    // 测试断言跑完这里只是清临时目录：Windows 上 sqlite 原生库的句柄要等
    // 进程级 GC/映射解除才释放，删除会 errno=32（Linux/macOS 不报）。删不掉就
    // 留给系统临时目录，不影响断言结论，也不要吞掉上面的用例失败。
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Ignored on purpose (see above).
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
          apiKey: 'title-test-key',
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
        name: 'Title Assistant',
      );
      await assistantProvider.setCurrentAssistant(assistantId);
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: chatService),
          ChangeNotifierProvider<AssistantProvider>.value(
            value: assistantProvider,
          ),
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
    controller!.debugViewModel.onBackgroundTaskError = (task, error) {
      titleErrors.add(error);
    };
    return controller!;
  }

  Future<void> seedTwoTurnConversation(String conversationId) async {
    await chatService.addMessage(
      conversationId: conversationId,
      role: 'user',
      content: 'Remember that I prefer dark mode.',
    );
    await chatService.addMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: 'Got it.',
    );
  }

  testWidgets(
    'skips title generation and makes no model call when title model is unset',
    (tester) async {
      final controller = await pumpHarness(tester);
      await tester.runAsync(() async {
        final convo = await chatService.createConversation(
          title: 'New Chat',
          assistantId: assistantProvider.currentAssistantId,
        );
        await seedTwoTurnConversation(convo.id);

        await controller.debugViewModel.debugMaybeGenerateTitleFor(convo.id);

        expect(generateTextRequestCount, 0);
        expect(titleErrors, isEmpty);
        expect(chatService.getConversation(convo.id)!.title, 'New Chat');
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('generates a title when a title model is configured', (
    tester,
  ) async {
    final controller = await pumpHarness(tester);
    await tester.runAsync(() async {
      await settings.setTitleModel('SiliconFlow', 'test-model');
      final convo = await chatService.createConversation(
        title: 'New Chat',
        assistantId: assistantProvider.currentAssistantId,
      );
      await seedTwoTurnConversation(convo.id);

      await controller.debugViewModel.debugMaybeGenerateTitleFor(convo.id);

      expect(generateTextRequestCount, 1);
      expect(generateTextModel, 'test-model');
      expect(titleErrors, isEmpty);
      expect(chatService.getConversation(convo.id)!.title, 'Dark mode chat');
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'follow-current title generation uses the conversation model',
    // skip：本 fork 的标题生成是「只认 titleModel」的显式 opt-in（见
    // _maybeGenerateTitleFor 注释——回落到聊天模型会让没配标题模型的用户每条回复
    // 都触发一次标题请求并弹失败提示）。上游此处回落到会话级模型；若以后改成回落，
    // 把这条用例连同实现一起取回。
    skip: true,
    (tester) async {
    final controller = await pumpHarness(tester);
    await tester.runAsync(() async {
      await settings.setPerChatModelEnabled(true);
      final convo = await chatService.createConversation(
        title: 'New Chat',
        assistantId: assistantProvider.currentAssistantId,
      );
      await chatService.setConversationModel(
        convo.id,
        providerKey: 'SiliconFlow',
        modelId: 'conversation-model',
      );
      await seedTwoTurnConversation(convo.id);

      await controller.debugViewModel.debugMaybeGenerateTitleFor(convo.id);

      expect(generateTextRequestCount, 1);
      expect(generateTextModel, 'conversation-model');
      expect(titleErrors, isEmpty);
      expect(chatService.getConversation(convo.id)!.title, 'Dark mode chat');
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
