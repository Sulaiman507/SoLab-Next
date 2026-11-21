import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/runtime/models/tool_result.dart';

/// v13 复测 F-39：任务族（ToolEnvelope）过去是独立失败形状（status/errors[]/
/// retryable），与工具族的规范失败形不是同一套字段。出口统一过
/// ToolErrorPolicy.unifyFailure 后，两族共有键集必须一致。
void main() {
  test('任务族失败信封与工具族同键集（保留自身字段）', () {
    final env = ToolEnvelope.failure(
      tool: 'task_update',
      code: 'ADVANCE_REJECTED',
      message: '当前状态不允许推进',
      data: <String, Object?>{
        'currentStatus': 'Prepared',
        'allowedNext': <String>['Analyzed'],
      },
      suggestedActions: const <String>['可推进到：Analyzed'],
    );
    final map = env.toJson();
    expect(map['ok'], isFalse);

    final err = map['error'] as Map<String, dynamic>;
    for (final key in <String>[
      'code',
      'message',
      'severity',
      'recoverable',
      'retrySameArguments',
      'diagnostics',
    ]) {
      expect(err.containsKey(key), isTrue, reason: 'error 缺 $key');
    }
    // 码归一（UPPER → lower）+ rawCode 双层保留。
    expect(err['code'], 'advance_rejected');
    expect(err['rawCode'], 'ADVANCE_REJECTED');

    // 顶层镜像（与工具族信封同形）。
    expect(map['code'], 'advance_rejected');
    expect(map['message'], '当前状态不允许推进');
    expect(map['recoverable'], isTrue);
    // v14：顶层 retrySameArguments 与工具族同名。
    // v16：旧别名 `retryable` 已从顶层移除（内层 errors[].retryable 保留为本族
    // 自己的数组字段）——两族顶层字段名就此一致。
    expect(map['retrySameArguments'], isFalse);
    expect(map.containsKey('retryable'), isFalse);

    // 任务族原有字段一个不丢。
    expect(map['status'], 'error');
    expect(map['tool'], 'task_update');
    expect(map['errors'], isA<List<dynamic>>());
    expect(map['data'], containsPair('currentStatus', 'Prepared'));
    expect(map['summary'], isNotEmpty);
    expect(map['truncated'], isFalse);
  });
}
