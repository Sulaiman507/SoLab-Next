import 'dart:convert';

import '../../../core/models/assistant.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/reasoning_request.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api/stream/stream_chunk.dart';
import '../../home/utils/model_display_helper.dart';
import '../engine/workflow_validation.dart';
import '../models/workflow_models.dart';
import 'workflow_generation_stream.dart';
import 'workflow_layout.dart';
import '../../../core/services/errors/user_facing_error.dart';

/// AI 生成工作流（用户 2026-10-03：内置模板没用，要在工作流页面让 AI 生成）。
///
/// 链路：用户一句需求 → 用当前对话模型按**工作流 DSL 规格**生成 JSON →
/// 提取/解码/静态校验 → 存进 [WorkflowStore]。生成失败给结构化错误，
/// 不写半成品。
abstract final class WorkflowGeneration {
  /// 节点类型与配置键的规格说明（生成提示词与文档共用一份，防止漂移）。
  static String get dslSpec {
    final types = <String>[
      for (final type in WorkflowNodeType.values)
        if (type != WorkflowNodeType.start && type != WorkflowNodeType.end)
          '- ${type.wireName}(${type.defaultName})'
              ' config keys: ${type.configKeys.isEmpty ? 'none' : type.configKeys.join(', ')}'
              ' output ports: ${type.outputPorts.join('/')}'
              ' input ports: ${type.inputPorts.join('/')}'
              '${type == WorkflowNodeType.condition ? ' (connect both true/false exits, or only the one needed and explicitly omit the other)' : ''}',
    ].join('\n');
    return '''
Node types (use wireName for type):
$types

Config conventions:
- text.text / output.template: the body supports {{start}} and {{nodeId}} placeholders (referencing upstream output).
- ai_generate.prompt: the instruction for this step; can reference {{start}} / {{nodeId}}. system is optional.
- http_request: url is required, method defaults to GET, body only for POST/PUT.
- condition.expression: a test expression over the upstream text, choosing the true/false exit branch;
  the upstream text is passed to downstream unchanged (the verdict is only recorded in the run log), so a condition can sit in the main chain as a check.
- extract.pattern: a regex to extract from the upstream text (the first capture group is this node's output).
- loop.items: split the upstream output by lines and run the sub-chain per item.
- delay.seconds: a number.
- merge.separator: the separator joining two inputs, default \\n\\n.

Graph rules:
- Exactly one start (no config), at least one output; connect edges by nodeId;
- Directed acyclic graph; dangling edges / self-loops / mismatched ports are rejected by static validation.
- x/y coordinates may be omitted (the system lays out automatically); don't waste output on layout.
''';
  }

  /// 生成提示词：要求**只输出一个 JSON 对象**，便于解析。
  static String buildPrompt(String description) =>
      '''
Arrange the user's request into a workflow (node graph). Output only one JSON object — no explanations, no code fences.

$dslSpec
JSON structure:
{"name":"workflow name (in Chinese, no more than 12 characters)","nodes":[{"id":"n1","type":"start","name":"Start"},{"id":"n2","type":"...","name":"...","config":{...}}],"edges":[{"id":"n1-n2-out","fromNodeId":"n1","fromPort":"out","toNodeId":"n2","toPort":"in"}]}

User request: $description''';

  /// 从模型输出里提取工作流定义。容忍代码围栏与前后废话；
  /// 结构或静态校验不过时返回带原因的失败。
  static WorkflowGenerationResult parse(String raw, {AppLocalizations? l10n}) {
    final jsonText = _extractJson(raw);
    if (jsonText == null) {
      return WorkflowGenerationResult(
        error:
            l10n?.workflowGenerationNoJson ??
            'No JSON workflow definition found in the model output',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      return WorkflowGenerationResult(
        error:
            l10n?.workflowGenerationJsonParseFailed ??
            'Workflow JSON could not be parsed',
      );
    }
    if (decoded is! Map) {
      return WorkflowGenerationResult(
        error:
            l10n?.workflowGenerationJsonNotObject ??
            'Workflow JSON is not an object',
      );
    }
    // AI 生成的 JSON 不带 id（id 是本机存储语义）：就地补一个。
    // 评审批 P2（2026-10-04）：模型自带 id 或 wf<millis> 撞上已存工作流时，
    // store.save() 按 id 覆盖会静默顶掉用户旧流程——生成用微秒级时间戳降撞
    // 概率，最终兜底在落库点（workflow_list_page 落库前查重换新 id）。
    final map = Map<String, dynamic>.from(decoded);
    map['id'] = 'wf${DateTime.now().microsecondsSinceEpoch}';
    // U-9: generated flows need a savable name; use the localized
    // untitled label (English-neutral without l10n), never Chinese.
    if ((map['name']?.toString().trim() ?? '').isEmpty) {
      map['name'] = l10n?.workflowUntitled ?? 'Untitled workflow';
    }
    final flow = WorkflowDefinition.fromJson(map);
    if (flow == null || flow.nodes.isEmpty) {
      return WorkflowGenerationResult(
        error:
            l10n?.workflowGenerationIncomplete ??
            'Workflow structure is incomplete (missing nodes)',
      );
    }
    final cleaned = sanitize(flow);
    final validation = validateWorkflow(cleaned, l10n: l10n);
    if (!validation.ok) {
      return WorkflowGenerationResult(
        error:
            l10n?.workflowGenerationValidationFailed(
              validation.fatalMessage ?? '',
            ) ??
            'The generated workflow failed validation: ${validation.fatalMessage}',
      );
    }
    return WorkflowGenerationResult(
      flow: cleaned,
      warnings: validation.warnings,
    );
  }

  /// 结构清理（AI 产出的常见小毛病，全在解析层兜住，不进画布/引擎）：
  /// - 重复节点 id（保留第一个）；
  /// - 悬挂边（两端节点必须都在）与重复边（同源同端口同目标）；
  /// - 坐标不可用（多个节点重叠/全 0）时按有向图分层自动排布。
  static WorkflowDefinition sanitize(WorkflowDefinition flow) {
    final nodes = <WorkflowNode>[];
    final seenIds = <String>{};
    for (final node in flow.nodes) {
      if (seenIds.add(node.id)) nodes.add(node);
    }
    final edges = <WorkflowEdge>[];
    final seenEdges = <String>{};
    for (final edge in flow.edges) {
      if (!seenIds.contains(edge.fromNodeId) ||
          !seenIds.contains(edge.toNodeId)) {
        continue;
      }
      final key =
          '${edge.fromNodeId}|${edge.fromPort}|${edge.toNodeId}|${edge.toPort}';
      if (seenEdges.add(key)) edges.add(edge);
    }
    final cleaned = flow.copyWith(nodes: nodes, edges: edges);
    if (WorkflowLayout.needsLayout(cleaned)) {
      return WorkflowLayout.apply(cleaned);
    }
    return cleaned;
  }

  /// 调当前对话模型生成一条工作流（不落库——落库由调用方决定）。
  static Future<WorkflowGenerationResult> generate({
    required String description,
    required SettingsProvider settings,
    Conversation? conversation,
    Assistant? assistant,
    AppLocalizations? l10n,
  }) async {
    WorkflowDoneEvent? done;
    await for (final event in stream(
      description: description,
      settings: settings,
      conversation: conversation,
      assistant: assistant,
      l10n: l10n,
    )) {
      if (event is WorkflowDoneEvent) done = event;
    }
    return WorkflowGenerationResult(
      flow: done?.flow,
      error: done?.error,
      warnings: done?.warnings ?? const <WorkflowIssue>[],
    );
  }

  /// 流式生成：边收边解析（节点/连线实时上画布），终态事件给权威结果。
  ///
  /// 2026-10-04 真机反馈「生成要等半天 / 想直接在画布上实时看到」——与
  /// [generate] 的区别：
  /// - 走 `stream: true`：首字即可见，不再等整段 JSON 生成完；
  /// - `textOnly`：禁掉图片路由与内置工具注入（utility 生成不该多一轮搜索）；
  /// - [WorkflowStreamParser] 增量解析只管「先显示」，最终仍以完整文本的
  ///   [parse] 为准（坏输出不会被半截数据掩盖）。
  static Stream<WorkflowGenerationEvent> stream({
    required String description,
    required SettingsProvider settings,
    Conversation? conversation,
    Assistant? assistant,
    String? requestId,
    AppLocalizations? l10n,
  }) async* {
    final model = resolveChatModel(
      settings,
      conversation: conversation,
      assistant: assistant,
    );
    final providerKey = model.providerKey;
    final modelId = model.modelId;
    if (providerKey == null ||
        providerKey.isEmpty ||
        modelId == null ||
        modelId.isEmpty) {
      yield WorkflowDoneEvent(
        error:
            l10n?.workflowNoModelAvailable ??
            'No chat model is currently available',
      );
      return;
    }
    final config = settings.getProviderConfig(providerKey);
    final parser = WorkflowStreamParser();
    final buffer = StringBuffer();
    try {
      await for (final chunk in ChatApiService.sendMessageStream(
        config: config,
        modelId: modelId,
        messages: <Map<String, dynamic>>[
          {'role': 'user', 'content': buildPrompt(description)},
        ],
        stream: true,
        textOnly: true,
        // 结构化输出任务默认**关思考**（与标题/摘要/压缩等工具任务的既定口径
        // 一致——它们的开关默认也是关）。带思考的模型在生成 5-6 节点 JSON 前
        // 会先烧一大段推理 token，这是「生成速率慢」的主因之一；DSL 规格在
        // 提示词里已写全，关思考不影响结构正确性，流的实时上屏也不受影响。
        reasoning: ReasoningRequest.off,
        skipImageParsing: true,
        allowImagesApiRouting: false,
        requestId: requestId,
      )) {
        if (chunk is TextDelta) {
          buffer.write(chunk.text);
          for (final event in parser.feed(chunk.text)) {
            yield event;
          }
        } else if (chunk is RetryPending) {
          yield WorkflowProgressEvent(
            l10n?.workflowGenerationRetrying(chunk.attempt, chunk.maxRetries) ??
                'Network fluctuation, retrying (${chunk.attempt}/${chunk.maxRetries})…',
          );
        }
      }
    } catch (error) {
      yield WorkflowDoneEvent(
        error: l10n == null
            ? 'Generation failed: $error'
            : l10n.workflowGenerateFailed(userFacingError(error, l10n).message),
      );
      return;
    }
    final result = parse(buffer.toString(), l10n: l10n);
    yield WorkflowDoneEvent(
      flow: result.flow,
      error: result.error,
      warnings: result.warnings,
    );
  }

  /// 提取第一段平衡的 JSON 对象文本（容忍 ```json 围栏与前后说明文字）。
  static String? _extractJson(String raw) {
    var text = raw.trim();
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(text);
    if (fence != null) text = fence.group(1)!.trim();
    final begin = text.indexOf('{');
    if (begin < 0) return null;
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = begin; i < text.length; i++) {
      final ch = text[i];
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (ch == '\\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }
      if (ch == '"') {
        inString = true;
      } else if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) return text.substring(begin, i + 1);
      }
    }
    return null;
  }
}

/// 一次生成的结果：成功带定义（+非致命告警），失败带可读原因。
class WorkflowGenerationResult {
  const WorkflowGenerationResult({
    this.flow,
    this.error,
    this.warnings = const [],
  });

  final WorkflowDefinition? flow;

  /// 失败原因（flow == null 时必有）。
  final String? error;

  /// 静态校验的非致命告警（照常可用，但值得提示）。
  final List<WorkflowIssue> warnings;

  bool get ok => flow != null;
}
