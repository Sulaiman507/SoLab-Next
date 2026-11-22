import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/runtime/models/evidence.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/l10n/app_localizations.dart';

/// 运行时界面与任务的可用性回归（2026-09-12 真机反馈）。
///
/// 用户实测问题：页面显示英文状态名、任务绑到早已不存在的旧包导致数据对不上、
/// 预算改不了。这里把对应契约钉死。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('界面名本地化', () {
    test('任务状态用本地化显示名，label 仍是英文持久化契约', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
      expect(TaskStatus.analyzed.displayName(l10n), 'تم التحليل');
      expect(TaskStatus.dryRunVerified.displayName(l10n), 'تم التحقق من الخطة');
      expect(TaskStatus.delivered.displayName(l10n), 'تم التسليم');
      // label 是落库/日志契约，不能被中文化（否则旧记录读不回来）。
      expect(TaskStatus.analyzed.label, 'Analyzed');
      // 每个状态都要有本地化显示名。
      for (final s in TaskStatus.values) {
        expect(s.displayName(l10n), isNotEmpty, reason: s.label);
      }
    });

    test('证据等级用本地化显示名', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
      for (final l in EvidenceLevel.values) {
        expect(l.displayName(l10n), isNotEmpty, reason: l.label);
      }
      expect(EvidenceLevel.observed.displayName(l10n), 'تمت ملاحظته');
      expect(EvidenceLevel.observed.label, 'Observed');
    });
  });

  group('预算可改', () {
    test('copyWith 只改上限，已用量原样保留', () {
      const b = TaskBudget(
        maxToolCalls: 200,
        maxCost: 400,
        usedToolCalls: 7,
        usedCost: 13,
      );
      final updated = b.copyWith(maxToolCalls: 50, maxCost: 100);
      expect(updated.maxToolCalls, 50);
      expect(updated.maxCost, 100);
      expect(updated.usedToolCalls, 7);
      expect(updated.usedCost, 13);
      expect(updated.remainingCalls, 43);
    });

    test('上限调到低于已用量时判定为耗尽', () {
      const b = TaskBudget(maxToolCalls: 10, usedToolCalls: 3);
      final lowered = b.copyWith(maxToolCalls: 2);
      expect(lowered.exhausted, isTrue);
    });
  });

  group('任务与 APK 的绑定', () {
    late Directory temp;
    late TaskRuntime runtime;
    late TaskSession session;
    var seq = 0;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('task_binding_');
      runtime = TaskRuntime(
        store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
        idFactory: () => 'id${seq++}',
      );
      session = TaskSession(runtime);
    });

    tearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });

    Future<String> makeApk(String name) async {
      final f = File(p.join(temp.path, name));
      await f.writeAsBytes(const [1, 2, 3]);
      return f.path;
    }

    test('同一 APK 重复调用复用同一条任务', () async {
      final apk = await makeApk('a.apk');
      final first = await session.ensureTask(
        scopeKey: 's',
        goal: 'g',
        apkPath: apk,
      );
      final second = await session.ensureTask(
        scopeKey: 's',
        goal: 'g',
        apkPath: apk,
      );
      expect(first, isNotNull);
      expect(second!.id, first!.id);
    });

    test('换成另一个 APK 时另起新任务，不沿用旧包的数据', () async {
      final a = await makeApk('a.apk');
      final b = await makeApk('b.apk');
      final t1 = await session.ensureTask(scopeKey: 's', goal: 'g', apkPath: a);
      final t2 = await session.ensureTask(scopeKey: 's', goal: 'g', apkPath: b);
      expect(t1, isNotNull);
      expect(t2, isNotNull);
      expect(t2!.id, isNot(t1!.id), reason: '换包必须换任务，否则界面显示的还是旧包');
      expect(t2.contract.inputApk, b);
      // 绑定已指向新任务
      final current = await session.taskFor('s');
      expect(current!.id, t2.id);
    });

    test('空路径不建任务', () async {
      expect(
        await session.ensureTask(scopeKey: 's', goal: 'g', apkPath: '  '),
        isNull,
      );
    });
  });
}
