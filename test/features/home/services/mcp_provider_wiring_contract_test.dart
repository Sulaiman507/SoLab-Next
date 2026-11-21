import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 契约守护：**MCP 工具面的 provider 不能依赖控件树 context**。
///
/// 这个坑复发过一次：报告 ⑤-b 修了「三个知识服务恒回 unavailable」，但 MCP 面那几个
/// getter 仍然只走 `rootNavigatorKey.currentContext`，而且只在用户打开 MCP 设置页时
/// 才注册——Activity 被回收/后台时 context 为 null，功能会再次「明明做了却用不了」。
///
/// 这里用源码级断言把契约钉住（本仓已有读文件断言的先例，如 schema 黄金快照）：
/// 启动路径必须进程级注册，设置页必须 resolver 优先、context 仅兜底。
void main() {
  final configureGetters = <String>[
    'assistantGetter',
    'worldBookGetter',
    'agentSkillGetter',
    'instructionInjectionGetter',
  ];

  /// 取出 `McpHttpServer.instance.configure(` 的实参块（按括号配平）。
  String configureBlock(String source) {
    final start = source.indexOf('McpHttpServer.instance.configure(');
    expect(start, isNonNegative, reason: '找不到启动期 configure 调用');
    var depth = 0;
    var index = source.indexOf('(', start);
    final open = index;
    for (; index < source.length; index++) {
      final ch = source[index];
      if (ch == '(') depth++;
      if (ch == ')') {
        depth--;
        if (depth == 0) break;
      }
    }
    expect(index, greaterThan(open), reason: 'configure 实参块没闭合');
    return source.substring(open, index);
  }

  /// 去掉行注释后再断言：注释里解释历史坑时会提到 currentContext，
  /// 那是说明不是依赖。
  String stripComments(String source) => source
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  test('main() 启动期就注册四个 getter（不依赖用户打开设置页）', () {
    final source = File('lib/main.dart').readAsStringSync();
    final block = stripComments(configureBlock(source));
    for (final name in configureGetters) {
      expect(
        block,
        contains('$name:'),
        reason: '$name 必须在进程级 configure 里注册，否则后台/回收后 MCP 面失效',
      );
    }
    expect(
      block,
      isNot(contains('currentContext')),
      reason: '进程级注册不得依赖控件树 context（Activity 回收后为 null）',
    );
  });

  test('MCP 设置页：resolver 优先，context 只作兜底', () {
    final source = File('lib/features/mcp/pages/mcp_page.dart').readAsStringSync();
    for (final resolver in <String>[
      'assistantResolver',
      'worldBookResolver',
      'agentSkillResolver',
      'instructionInjectionResolver',
    ]) {
      expect(
        source,
        contains('$resolver?.call()'),
        reason: '$resolver 必须优先于 currentContext（同族缺陷复发点）',
      );
    }
  });

  test('四个 resolver 都是可注入的静态钩子（同族兜底的统一入口）', () {
    final source = File(
      'lib/features/home/services/local_tools_service.dart',
    ).readAsStringSync();
    for (final decl in <String>[
      'static AssistantProvider Function()? assistantResolver;',
      'static WorldBookProvider Function()? worldBookResolver;',
      'static AgentSkillProvider Function()? agentSkillResolver;',
      'static InstructionInjectionProvider Function()? instructionInjectionResolver;',
      'static ChatService Function()? chatServiceResolver;',
    ]) {
      expect(source, contains(decl), reason: '缺 $decl');
    }
  });
}
