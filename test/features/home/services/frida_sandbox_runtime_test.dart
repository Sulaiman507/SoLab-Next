import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/frida_sandbox_runtime.dart';
import 'package:solab/features/home/services/frida_tool_handler.dart';

/// 假的沙盒执行口：按命令前缀回放结果，并记录所有命令（用于断言写入内容）。
class _FakeExec {
  _FakeExec({
    this.probe = true,
    this.install = true,
    this.runOutput = '{"ok":true,"events":[]}',
    this.runExit = 0,
    this.runStderr = '',
  });

  bool probe;
  bool install;
  String runOutput;
  int runExit = 0;
  String runStderr = '';
  final List<String> commands = <String>[];

  FridaExec get exec => (command, {int timeoutMs = 60000}) async {
        commands.add(command);
        if (command.startsWith('python3 -c "import frida')) {
          return FridaExecResult(
            exitCode: probe ? 0 : 1,
            stdout: probe ? '17.19.0\n' : '',
            stderr: probe ? '' : "ModuleNotFoundError: No module named 'frida'",
          );
        }
        if (command.contains('pip install')) {
          return FridaExecResult(exitCode: install ? 0 : 1, stderr: install ? '' : 'no network');
        }
        if (command.startsWith('printf')) {
          return const FridaExecResult(exitCode: 0);
        }
        if (command.startsWith('python3 ') && command.contains('solab_frida_driver.py')) {
          return FridaExecResult(exitCode: runExit, stdout: runOutput, stderr: runStderr);
        }
        return const FridaExecResult(exitCode: 1, stderr: 'unexpected command');
      };
}

void main() {
  tearDown(() => FridaToolRuntime.sandbox = null);

  test('hook 缺 script 直接结构化拒绝', () async {
    final fake = _FakeExec();
    final runtime = FridaSandboxRuntime(exec: fake.exec);
    final result = await runtime.run('hook', <String, dynamic>{});
    expect(result['ok'], isFalse);
    expect((result['error'] as Map)['code'], 'invalid_arguments');
  });

  test('客户端缺失时自动 pip 安装；装不上给指引', () async {
    final fake = _FakeExec(probe: false, install: false);
    final runtime = FridaSandboxRuntime(exec: fake.exec);
    final failed = await runtime.run('open', <String, dynamic>{});
    expect((failed['error'] as Map)['code'], 'FRIDA_CLIENT_INSTALL_FAILED');
    expect(fake.commands.any((command) => command.contains('pip install')), isTrue);

    final happy = _FakeExec(probe: false, install: true);
    final okRuntime = FridaSandboxRuntime(exec: happy.exec);
    final ok = await okRuntime.run('open', <String, dynamic>{});
    expect(ok['ok'], isTrue);
  });

  test('正常流程：写驱动/spec 再跑，解析最后一行 JSON', () async {
    final fake = _FakeExec(
      runOutput: 'noise line\n{"ok":true,"device":"gadget","result":"pong"}',
    );
    final runtime = FridaSandboxRuntime(exec: fake.exec);
    final result = await runtime.run('call', <String, dynamic>{
      'rpcName': 'call',
      'rpcArgs': ['Java_com_demo_foo', 1],
      'host': '127.0.0.1:27043',
    });
    expect(result['ok'], isTrue);
    expect(result['result'], 'pong');
    expect(result['host'], '127.0.0.1:27043');

    // 驱动与 spec 都是 base64 写入（避免引号/换行被 shell 吃掉）。
    final writes = fake.commands.where((command) => command.startsWith('printf')).toList();
    expect(writes.length, 2);
    final specWrite = writes.firstWhere((command) => command.contains(r'$' '/solab_frida_spec.json'.substring(1)));
    final encoded = RegExp(r"printf '%s' '([A-Za-z0-9+/=]+)'").firstMatch(specWrite)!.group(1)!;
    final spec = jsonDecode(utf8.decode(base64Decode(encoded))) as Map<String, dynamic>;
    expect(spec['action'], 'call');
    expect(spec['host'], '127.0.0.1:27043');
    expect((spec['rpc'] as Map)['name'], 'call');
    expect((spec['source'] as String), contains('NativeFunction'));
  });

  test('驱动非零退出 / 无 JSON / 结果 ok=false 都有结构化错误', () async {
    final failing = _FakeExec(runExit: 3, runStderr: 'Failed to connect to 127.0.0.1:27042');
    final runtime = FridaSandboxRuntime(exec: failing.exec);
    final runFailed = await runtime.run('open', <String, dynamic>{});
    expect((runFailed['error'] as Map)['code'], 'FRIDA_RUN_FAILED');
    expect(runFailed['nextActions'], isNotEmpty);

    final garbage = _FakeExec(runOutput: 'plain text only');
    final noJson = await FridaSandboxRuntime(exec: garbage.exec).run('open', <String, dynamic>{});
    expect((noJson['error'] as Map)['code'], 'FRIDA_BAD_OUTPUT');

    final denied = _FakeExec(runOutput: '{"ok":false,"error":"rpc_missing","message":"rpc x not found"}');
    final rpcMissing = await FridaSandboxRuntime(exec: denied.exec).run('call', <String, dynamic>{'rpcName': 'x'});
    expect((rpcMissing['error'] as Map)['code'], 'rpc_missing');
  });

  test('clientStatus 两态', () async {
    final ok = await FridaSandboxRuntime(
      exec: (command, {int timeoutMs = 60000}) async =>
          const FridaExecResult(exitCode: 0, stdout: '17.19.0\n'),
    ).clientStatus();
    expect(ok['sandboxClient'], isTrue);
    expect(ok['sandboxFridaVersion'], '17.19.0');

    final missing = await FridaSandboxRuntime(exec: _FakeExec(probe: false).exec).clientStatus();
    expect(missing['sandboxClient'], isFalse);
    expect(missing['sandboxClientError'].toString(), contains('frida'));
  });

  test('工具面：未接线报 environment_not_ready，接线后走沙盒驱动', () async {
    final unattached = jsonDecode(await handleFridaTool(<String, dynamic>{'action': 'open'})) as Map;
    expect(unattached['error'], 'environment_not_ready');

    final fake = _FakeExec(runOutput: '{"ok":true,"result":"pong"}');
    FridaToolRuntime.sandbox = FridaSandboxRuntime(exec: fake.exec);
    final attached = jsonDecode(await handleFridaTool(<String, dynamic>{'action': 'open'})) as Map;
    expect(attached['ok'], isTrue);
    expect(attached['action'], 'open');
    expect(fake.commands, isNotEmpty);
  });

  // E-M06 adversarial: two conversations register drivers; the second
  // registration must not hijack the first conversation's frida commands,
  // an unknown scope must refuse, and an unscoped call with two scopes
  // registered must refuse rather than guess.
  test('E-M06: scoped drivers never cross conversations', () async {
    final fakeA = _FakeExec(runOutput: '{"ok":true,"result":"A"}');
    final fakeB = _FakeExec(runOutput: '{"ok":true,"result":"B"}');
    FridaToolRuntime.register('chat-a', FridaSandboxRuntime(exec: fakeA.exec));
    FridaToolRuntime.register('chat-b', FridaSandboxRuntime(exec: fakeB.exec));

    final a = jsonDecode(
      await handleFridaTool(<String, dynamic>{'action': 'open'}, scopeKey: 'chat-a'),
    ) as Map;
    expect(a['ok'], isTrue);
    expect(fakeA.commands, isNotEmpty);
    expect(fakeB.commands, isEmpty);

    final unknown = jsonDecode(
      await handleFridaTool(<String, dynamic>{'action': 'open'}, scopeKey: 'chat-c'),
    ) as Map;
    expect(unknown['ok'], isFalse);
    expect(unknown['error'], 'environment_not_ready');
    expect(fakeB.commands, isEmpty);

    final unscoped = jsonDecode(
      await handleFridaTool(<String, dynamic>{'action': 'open'}),
    ) as Map;
    expect(unscoped['ok'], isFalse);
    expect(unscoped['error'], 'environment_not_ready');
  });
}
