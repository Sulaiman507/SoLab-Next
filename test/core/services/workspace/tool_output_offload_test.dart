import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:solab/core/services/workspace/output_buffer.dart';

/// 报告 2-3 守护：`output_file` 必须是**全量输出**。
///
/// 真机实测过：长输出的落盘件只有 131,102 B / 2,185 行，数据行 `1..1111` 之后
/// 直接跳到 `18927..20000`——那是**有界缓冲的 head+tail 快照**，文件内还没有任何
/// 截断标记，调用方以为能取回全量。现在改为边跑边 tee，落盘时按顺序拼全。
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('solab-offload-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  /// 写一个「编号行」输出文件，模拟 seq 1..n。
  Future<File> writeParts(File file, int lines, {int padTo = 0}) async {
    final buffer = StringBuffer();
    for (var i = 1; i <= lines; i++) {
      buffer.writeln('line-$i');
    }
    if (padTo > buffer.length) {
      buffer.write('x' * (padTo - buffer.length));
    }
    await file.writeAsString(buffer.toString());
    return file;
  }

  test('长输出：落盘件包含中段（不是 head+tail 快照）', () async {
    final stdoutPart = await writeParts(File(p.join(temp.path, 'a.stdout.part')), 20000);
    final stderrPart = File(p.join(temp.path, 'a.stderr.part'));
    await stderrPart.writeAsString('warn: something\n');

    // 内联预览仍用有界缓冲（这里只喂 head+tail，模拟 BoundedStreamBuffer 的结果）
    const inlineHeadTail = 'line-1\nline-2\n...[中间被缓冲丢掉]...\nline-19999\n';

    final offload = await ToolOutputOffloader.maybeOffload(
      toolCallId: 'call_a',
      stdout: inlineHeadTail,
      stderr: 'warn: something\n',
      outputsDir: temp,
      stdoutPartFile: stdoutPart,
      stderrPartFile: stderrPart,
    );

    expect(offload.offloadHostPath, isNotNull);
    final written = await File(offload.offloadHostPath!).readAsString();
    // 关键断言：中段行必须在文件里（旧实现这里会缺失）。
    expect(written, contains('line-5000'));
    expect(written, contains('line-1111'));
    expect(written, contains('line-18927'));
    expect(written, contains('line-20000'));
    expect(written, contains('=== stdout ==='));
    expect(written, contains('=== stderr ==='));
    expect(written, contains('warn: something'));
    // tee 临时件用完即删。
    expect(await stdoutPart.exists(), isFalse);
    expect(await stderrPart.exists(), isFalse);
    // 字节数如实回报。
    expect(offload.fileBytes, greaterThan(0));
    expect(offload.fileTruncated, isFalse);
  });

  test('短输出：不落盘，也不留临时件', () async {
    final stdoutPart = File(p.join(temp.path, 'b.stdout.part'))..writeAsStringSync('hi\n');
    final stderrPart = File(p.join(temp.path, 'b.stderr.part'))..writeAsStringSync('');

    final offload = await ToolOutputOffloader.maybeOffload(
      toolCallId: 'call_b',
      stdout: 'hi\n',
      stderr: '',
      outputsDir: temp,
      stdoutPartFile: stdoutPart,
      stderrPartFile: stderrPart,
    );

    expect(offload.offloadHostPath, isNull);
    expect(offload.modelText, contains('"stdout":"hi\\n"'));
    expect(await stdoutPart.exists(), isFalse);
    expect(await stderrPart.exists(), isFalse);
    expect(await File(p.join(temp.path, 'call_b.txt')).exists(), isFalse);
  });

  test('落盘件自身超上限：文件内显式标注省略量', () async {
    final stdoutPart = await writeParts(
      File(p.join(temp.path, 'c.stdout.part')),
      20000,
    );

    final offload = await ToolOutputOffloader.maybeOffload(
      toolCallId: 'call_c',
      stdout: 'preview',
      stderr: '',
      outputsDir: temp,
      stdoutPartFile: stdoutPart,
      inlineLimit: 16,
      fileCapBytes: 4096,
    );

    expect(offload.fileTruncated, isTrue);
    final written = await File(offload.offloadHostPath!).readAsString();
    expect(written, contains('output truncated at 4096 bytes'));
    expect(written, contains('remaining bytes omitted'));
    expect(utf8.encode(written).length, lessThan(8192));
  });

  test('没有 tee 件时退回字符串内联（保守但不丢内容语义）', () async {
    final offload = await ToolOutputOffloader.maybeOffload(
      toolCallId: 'call_d',
      stdout: 'x' * 100,
      stderr: '',
      outputsDir: temp,
      inlineLimit: 10,
    );
    expect(offload.offloadHostPath, isNotNull);
    final written = await File(offload.offloadHostPath!).readAsString();
    // 没有 tee 件时用字符串写全量（保守：不假装有 tee 数据）。
    expect(written, contains('x' * 100));
    expect(offload.modelText, contains('output_file_bytes'));
    expect(offload.modelText, contains('outputs/call_d.txt'));
  });
}
