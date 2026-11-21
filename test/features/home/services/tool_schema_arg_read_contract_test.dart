import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/assistant.dart';
import 'package:solab/features/home/services/local_tools_service.dart';

/// 工具面参数契约守卫（2026-09-29，第 52 项）。
///
/// 背景：`signature_bypass` 的 handler 会读 `args['makeActive']`
/// （lib/features/home/services/local_tool_handlers.dart:1996，D8 语义：去签是
/// 暂存步骤，默认**不**夺取「当前修改目标」，只有 makeActive=true 才前移；
/// 回包文案还反过来要求模型「确实要把它设为后续修改目标时，显式重发本调用并
/// 传 makeActive=true」）。但模型面的 schema 里从来没有声明过这个参数
/// （lib/features/home/services/local_tool_schemas.dart 的 signature_bypass
/// properties 只有 apkPath/mode/originalApkPath）——模型既看不到这个逃生口，
/// 也不知道它存在；声明反而挂在 `patch_apk_dex_methods` 上，而 patch 路径
/// 按设计恒前移、从不读它（全仓 `makeActive` 只有 :1996 一个读取点）。
///
/// 本测试把「参数声明必须落在真正读它的工具上」钉住，防止再次声明与读取错位。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> propertiesOf(Map<String, dynamic> definition) {
    final fn = definition['function'];
    expect(fn, isA<Map>(), reason: '定义缺少 function 外壳');
    final parameters = (fn as Map)['parameters'];
    expect(parameters, isA<Map>(), reason: '定义缺少 parameters');
    final properties = (parameters as Map)['properties'];
    expect(properties, isA<Map>(), reason: '定义缺少 parameters.properties');
    return Map<String, dynamic>.from(properties as Map);
  }

  /// 在「全量工具都启用」的工具面里，找出声明了某个参数的发布名。
  List<String> toolsDeclaring(String parameter) {
    final definitions = LocalToolsService.buildToolDefinitions(
      assistant: const Assistant(
        id: 'arg-read-contract',
        name: 'arg read contract',
        localToolIds: LocalToolNames.all,
      ),
      supportsTools: true,
    );
    final declaring = <String>[];
    for (final definition in definitions) {
      final fn = definition['function'];
      if (fn is! Map) continue;
      final parameters = fn['parameters'];
      if (parameters is! Map) continue;
      final properties = parameters['properties'];
      if (properties is Map && properties.containsKey(parameter)) {
        declaring.add(fn['name'].toString());
      }
    }
    declaring.sort();
    return declaring;
  }

  test('signature_bypass 的工具面必须声明 makeActive（handler 会读它）', () {
    final properties = propertiesOf(
      LocalToolsService.definitionFor(LocalToolNames.apkSignatureBypass),
    );
    expect(properties.keys.toSet(), {
      'apkPath',
      'mode',
      'originalApkPath',
      'makeActive',
    }, reason: 'signature_bypass 的模型面参数集与 handler 实际读取的参数集必须一致');
    final makeActive = properties['makeActive'] as Map;
    expect(makeActive['type'], 'boolean');
    expect(
      makeActive['description'].toString().toLowerCase(),
      contains('active'),
      reason: '描述必须讲清它对「当前修改目标」的影响',
    );
  });

  test('file 的工具面必须声明 include（grep/replace 的真实过滤器）', () {
    final properties = propertiesOf(
      LocalToolsService.definitionFor(LocalToolNames.file),
    );
    expect(
      properties.containsKey('include'),
      isTrue,
      reason:
          'handler local_tool_handlers.dart:6459 会把 args[\'include\'] 转发给工具链，'
          '原生 FileOpsTool.kt:1086-1088 的契约是「逗号分隔扩展名（无点）」，'
          'grep(:869) 与 replace(:956) 都用它；不声明则扩展名过滤对模型不可达',
    );
    expect((properties['include'] as Map)['type'], 'string');
  });

  test('apk_sign 的工具面必须声明 confirm 与 install', () {
    final properties = propertiesOf(
      LocalToolsService.definitionFor(LocalToolNames.apkSign),
    );
    expect(
      properties.containsKey('confirm'),
      isTrue,
      reason:
          'handler local_tool_handlers.dart:4572 读 args[\'confirm\']；'
          'apk_task_command.dart:150-160 的 SIGN_CURRENT_APK 指令还明确要求'
          '「用户同意后才允许在下一轮加 confirm=true 重签」——不声明则这条逃生口不存在',
    );
    expect(
      properties.containsKey('install'),
      isTrue,
      reason:
          'handler :4708-4711 读 args[\'install\'] 决定是否升起安装验证等待点；'
          'capability_manifest.dart:227-241 也用它判定安装授权闸门',
    );
    expect((properties['confirm'] as Map)['type'], 'boolean');
    expect((properties['install'] as Map)['type'], 'boolean');
    expect(
      toolsDeclaring('install'),
      containsAll([LocalToolNames.runTaskCommand, LocalToolNames.apkSign]),
      reason: '两个装机入口都必须显式声明 install，授权表才不是空转',
    );
  });

  test('makeActive 只声明在真正读取它的工具上', () {
    expect(
      toolsDeclaring('makeActive'),
      [LocalToolNames.apkSignatureBypass],
      reason:
          '声明了却从不读取的参数就是对模型说谎：读取点只有 '
          'local_tool_handlers.dart:1996（signature_bypass）',
    );
  });
}
