import 'dart:convert';

import 'analyzer_api.dart';
import 'analyzer_gateway_impl.dart';

// ============================================================================
// Analyzer Tools — 4 个高价值语义入口（按需分析模式）
//
// Agent 面对的是「意图」而非「工具」：
//   analyzer.open               打开 APK（按需模式，秒回就绪）
//   analyzer.global_search      跨 dex 聚合搜索（内部 dex_search）
//   analyzer.find_field_usage   字段 READ/WRITE 消费点（内部 field_xref + LRU）
//   analyzer.analyze_business_state 业务语义定位（内部编排 search→outline→xref）
//
// 底层 58 个原子工具作为内部执行器，不再暴露给 Agent。
// ============================================================================

class AnalyzerToolNames {
  AnalyzerToolNames._();

  static const String open = 'analyzer.open';
  static const String globalSearch = 'analyzer.global_search';
  static const String fieldUsage = 'analyzer.find_field_usage';
  static const String businessState = 'analyzer.analyze_business_state';

  static const List<String> all = <String>[
    open,
    globalSearch,
    fieldUsage,
    businessState,
  ];

  /// 对外发布名：点号换成下划线。严格 OpenAI 兼容网关（deepseek/agnes 等）
  /// 要求 function.name 匹配 ^[a-zA-Z0-9_-]+$，点号名会被 400 拒绝
  /// （实测 tools[20].function.name 不匹配 pattern）。host MCP 模式早已
  /// 用 analyzer_open 等别名，主 Agent 声明层必须一致。
  static String publishedName(String internal) {
    switch (internal) {
      case open:
        return 'analyzer_open';
      case globalSearch:
        return 'analyzer_global_search';
      case fieldUsage:
        return 'analyzer_find_field_usage';
      case businessState:
        return 'analyzer_analyze_business_state';
      default:
        return internal;
    }
  }

  /// 由发布名反查内部名；非 analyzer 名原样返回。
  static String internalName(String published) {
    for (final name in all) {
      if (publishedName(name) == published) return name;
    }
    return published;
  }
}

/// 工具 schema 构建 + 分派。
class AnalyzerGatewayTools {
  AnalyzerGatewayTools({AnalyzerGateway? gateway, String contextKey = 'app'})
    : gateway = gateway ?? AnalyzerGatewayRegistry.forKey(contextKey);

  final AnalyzerGateway gateway;

  static const Map<String, String> _descriptions = <String, String>{
    AnalyzerToolNames.open:
        'Open the on-demand analysis context for an APK. Only needed when the Analyzer is not yet bound to the current APK; when an apkId or another tool already gives a precise locator, it is not a fixed starting point.',
    AnalyzerToolNames.globalSearch:
        'Search structural candidates across all DEX files. When obfuscated, query can use a string, field semantics, or a known fragment; results keep their identity by locator, and you may verify with class structure, field usage, XREF, or smali in any order - no fixed sequence is imposed.',
    AnalyzerToolNames.fieldUsage:
        'Query field READ/WRITE consumption points - data-flow evidence that can close a case on its own. fieldLocator can come from any trusted artifact; the returned method locator can be read directly as smali. When field reads/writes already express the target behavior clearly, no extra name search is needed.',
    AnalyzerToolNames.businessState:
        'Business-state candidate aggregator, for VIP, login, ads, and similar. It gives a set of hypotheses and locators, not the only entry; fill fieldName only when there is evidence. If other artifacts already give a precise method or field, skip this tool and verify directly.'
        'This tool relies on matching field names against a built-in vocabulary; on R8/ProGuard-obfuscated packages field names are renamed to short names like a/b/c, so an empty result is an inherent property of the package, not a tool failure -'
        'read detail.primary_candidate_names to see what was actually recalled, then switch to the dex_search (string constant) -> string_scan (cross-confirm) -> dex_xref (trace references) path, which does not depend on field names.',
  };

  static const Map<String, Map<String, dynamic>> _paramSchemas =
      <String, Map<String, dynamic>>{
        AnalyzerToolNames.open: <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'apkPath': <String, dynamic>{'type': 'string'},
          },
          'required': <String>['apkPath'],
        },
        AnalyzerToolNames.globalSearch: <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'query': <String, dynamic>{'type': 'string'},
            'topK': <String, dynamic>{'type': 'integer'},
            'apkId': <String, dynamic>{
              'type': 'string',
              'description': 'Optional. Bind the current target with the apkId returned by analyzer.open.',
            },
          },
          'required': <String>['query'],
        },
        AnalyzerToolNames.fieldUsage: <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'fieldLocator': <String, dynamic>{'type': 'string'},
            'apkId': <String, dynamic>{
              'type': 'string',
              'description': 'Optional. Bind the current target with the apkId returned by analyzer.open.',
            },
          },
          'required': <String>['fieldLocator'],
        },
        AnalyzerToolNames.businessState: <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'targetKeyword': <String, dynamic>{'type': 'string'},
            'domain': <String, dynamic>{'type': 'string'},
            'fieldName': <String, dynamic>{'type': 'string'},
            'apkId': <String, dynamic>{
              'type': 'string',
              'description': 'Optional. Bind the current target with the apkId returned by analyzer.open.',
            },
          },
          'required': <String>['targetKeyword'],
        },
      };

  /// 构建 tools 声明（对外用发布名 analyzer_open 等，规避严格网关对
  /// 点号名的 400 拒绝）。
  static List<Map<String, dynamic>> buildDefinitions(Set<String> enabledNames) {
    final defs = <Map<String, dynamic>>[];
    for (final name in AnalyzerToolNames.all) {
      if (!enabledNames.contains(name)) continue;
      defs.add(<String, dynamic>{
        'type': 'function',
        'function': <String, dynamic>{
          'name': AnalyzerToolNames.publishedName(name),
          'description': _descriptions[name] ?? '',
          'parameters': _paramSchemas[name] ?? const <String, dynamic>{},
        },
      });
    }
    return defs;
  }

  /// 分派：name（发布名或内部名皆可）→ 网关调用 → AnalyzerResult.encode()。
  Future<String> handle(String name, Map<String, dynamic> args) async {
    name = AnalyzerToolNames.internalName(name);
    // R5：必填参数缺失必须返回结构化 invalid_args，不得以空串静默执行——
    // 2026-09-15 真机实测：analyzer_find_field_usage 缺 fieldLocator 时以
    // 空调词跑完全程，返回 INSUFFICIENT 冒充「字段无引用」，误导调用方。
    final requiredParam = switch (name) {
      AnalyzerToolNames.open => 'apkPath',
      AnalyzerToolNames.globalSearch => 'query',
      AnalyzerToolNames.fieldUsage => 'fieldLocator',
      AnalyzerToolNames.businessState => 'targetKeyword',
      _ => '',
    };
    if (requiredParam.isNotEmpty &&
        (args[requiredParam] ?? '').toString().trim().isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'invalid_args',
        'message': '$requiredParam is required.',
      });
    }
    AnalyzerResult r;
    switch (name) {
      case AnalyzerToolNames.open:
        r = await gateway.openWorkspace(
          apkPath: (args['apkPath'] ?? '').toString(),
        );
      case AnalyzerToolNames.globalSearch:
        final result = await gateway.globalSearch(
          query: (args['query'] ?? '').toString(),
          topK: (args['topK'] as num?)?.toInt() ?? 20,
          apkId: args['apkId']?.toString(),
        );
        // E2：显式声明覆盖范围——只搜 DEX 常量池/符号，不含 resources.arsc
        // 与 assets，防止「0 命中」被误读为「应用里没有这句话」。
        return _withScope(result, const <String>['dex'], const <String>[
          'resources.arsc',
          'assets',
          'native .so',
        ]);
      case AnalyzerToolNames.fieldUsage:
        r = await gateway.findFieldUsage(
          fieldLocator: (args['fieldLocator'] ?? '').toString(),
          apkId: args['apkId']?.toString(),
        );
      case AnalyzerToolNames.businessState:
        r = await gateway.analyzeBusinessState(
          targetKeyword: (args['targetKeyword'] ?? '').toString(),
          domain: (args['domain'] ?? 'vip').toString(),
          fieldName: (args['fieldName'] ?? '').toString(),
          apkId: args['apkId']?.toString(),
        );
      default:
        return jsonEncode(<String, dynamic>{
          'type': 'tool_error',
          'error': 'unknown_analyzer_tool',
          'displayCode': 'unknown_analyzer_tool',
          'message': 'Unknown analyzer tool: $name',
        });
    }
    return r.encode();
  }

  /// 给工具响应 JSON 注入 scopeCovered/scopeExcluded（E2 覆盖范围声明）。
  String _withScope(
      AnalyzerResult r, List<String> covered, List<String> excluded) {
    try {
      final decoded = jsonDecode(r.encode());
      if (decoded is Map) {
        final map = decoded.map((k, v) => MapEntry(k.toString(), v));
        map['scopeCovered'] = covered;
        map['scopeExcluded'] = excluded;
        return jsonEncode(map);
      }
    } catch (_) {}
    return r.encode();
  }
}
