import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/workflow/services/workflow_history.dart';

/// 撤销/重做栈的时机契约（2026-10-02 审核发现：压栈时机错了会让撤销变成
/// 原地踏步，而 UI 上完全看不出来）。
void main() {
  test('记录的是改动前的状态：撤销能真的回到上一步', () {
    final history = WorkflowHistory();
    history.record('A'); // 改动前是 A（例如「添加节点」之前）
    expect(history.canUndo, isTrue);
    expect(history.canRedo, isFalse);

    final restored = history.undo('B'); // 当前是 B，要回到 A
    expect(restored, 'A');
    expect(history.canUndo, isFalse);
    expect(history.canRedo, isTrue);

    expect(history.redo('A'), 'B');
    expect(history.canRedo, isFalse);
    expect(history.canUndo, isTrue);
  });

  test('新改动清空重做栈（分叉历史不保留）', () {
    final history = WorkflowHistory();
    history.record('A');
    history.undo('B');
    expect(history.canRedo, isTrue);
    history.record('B');
    expect(history.canRedo, isFalse);
  });

  test('步数上限：超出丢最旧的一条（不会无限吃内存）', () {
    final history = WorkflowHistory(limit: 3);
    for (final state in <String>['A', 'B', 'C', 'D']) {
      history.record(state);
    }
    expect(history.undoDepth, 3);
    expect(history.undo('E'), 'D');
    expect(history.undo('D'), 'C');
    expect(history.undo('C'), 'B');
    expect(history.undo('B'), isNull, reason: '最旧的 A 已被丢弃');
  });

  test('空快照不入栈；没有可撤销/可重做时返回 null', () {
    final history = WorkflowHistory();
    history.record('');
    expect(history.canUndo, isFalse);
    expect(history.undo('X'), isNull);
    expect(history.redo('X'), isNull);
    history.clear();
    expect(history.canUndo, isFalse);
    expect(history.canRedo, isFalse);
  });
}
