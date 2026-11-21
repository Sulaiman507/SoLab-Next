import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/local_tools/workspace_policy_contract.dart';
import 'package:solab/core/services/mcp_server/mcp_http_server.dart';
import 'package:solab/core/services/mcp_server/tool_argument_guard.dart';

/// C5 防漂移：`get_workspace_policy` 公布的内容必须与**真实实现**一致。
///
/// 自省类工具最容易悄悄说谎——文档说 A、实现做 B，而且没有报警。这组测试把
/// 公布内容钉在实现上：
/// - 公布的规范产物字段 = MCP 出口实际注入的那两个；
/// - 公布的参数别名 = 守卫实际用的别名对；
/// - 公布的 MCP 结果上限 = 服务端真正的上限常量；
/// - 公布的参数错误码 = 守卫真正会返回的码。
void main() {
  test('产物字段规范名与别名集合不被改动', () {
    expect(WorkspacePolicyContract.artifactPathCanonical,
        <String>['outputPath', 'nextInputPath']);
    expect(WorkspacePolicyContract.artifactPathAliases,
        containsAll(<String>['output', 'outputApk', 'signedPath']));
  });

  test('公布的参数别名与守卫实现同源（逐个别名对可对上）', () {
    final map = WorkspacePolicyContract.asMap();
    final aliases = (map['parameterAliases'] as Map).keys
        .map((key) => key.toString().replaceAll(' ', ''))
        .toList();
    for (final pair in ToolArgumentGuard.pathAliasPairs) {
      final canonical = '${pair[0]}<->${pair[1]}';
      expect(aliases, contains(canonical),
          reason: '守卫支持 $pair 的别名，公布内容必须列出（否则调用方不知道可以混用）');
    }
  });

  test('公布的 MCP 结果上限等于服务端真实上限', () {
    expect(WorkspacePolicyContract.mcpInlineChars, McpHttpServer.maxResultChars,
        reason: '改服务端结果上限时必须同步公布，否则 agent 按错的预算拆查询');
  });

  test('公布的参数错误码与守卫实际返回一致', () {
    final produced = <String>{};
    final cases = <Map<String, dynamic>>[
      <String, dynamic>{},                                  // 缺必填
      <String, dynamic>{'limit': 'not_a_number'},           // 类型错
      <String, dynamic>{'action': '__bogus__'},             // 枚举越界
    ];
    final schema = <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'action': <String, dynamic>{
          'type': 'string',
          'enum': <String>['list'],
        },
        'limit': <String, dynamic>{'type': 'integer'},
      },
      'required': <String>['action'],
    };
    for (final args in cases) {
      final fault = ToolArgumentGuard.check(schema, Map<String, dynamic>.from(args));
      if (fault != null) produced.add(fault.code);
    }
    expect(produced, isNotEmpty);
    for (final code in produced) {
      expect(WorkspacePolicyContract.argumentErrorCodes, contains(code),
          reason: '守卫会返回 $code，公布内容必须包含它');
    }
    final map = WorkspacePolicyContract.asMap();
    final details = ((map['argumentErrors'] as Map)['details'] as List)
        .map((item) => item.toString())
        .toList();
    expect(details, containsAll(<String>['parameter', 'expected', 'allowedValues']));
  });

  test('三套预览契约都被公布（写工具 / file 写类 / 清理）', () {
    final contract = WorkspacePolicyContract.dryRunContract;
    expect(contract.keys, contains('patch/manifest/sign write tools'));
    expect(contract.keys, contains('file write-class actions'));
    expect(contract.keys, contains('cleanup_apk_builds'));
    expect(contract['note'].toString(), contains('previewToken'));
  });
}
