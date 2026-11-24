import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/chat/runtime_tools.dart';
import 'package:solab/features/runtime/models/task.dart';
import 'package:solab/features/runtime/models/task_event.dart';
import 'package:solab/features/runtime/task_runtime.dart';
import 'package:solab/features/runtime/task_session.dart';
import 'package:solab/features/runtime/task_store.dart';
import 'package:solab/features/runtime/verification.dart';
import 'package:solab/l10n/app_localizations_en.dart';

/// 交付收口回归（2026-09-30 审计发现）。
///
/// 病根：状态机主链末位 `TaskStatus.delivered`（§13.2「Delivered 成品和报告已
/// 交付」）在整个 lib/ 里没有任何写入者——`collect_delivery` 只落报告、不推进
/// 状态，任务永远停在 Verified，「交付收口」这一步在实际使用中不可达。
///
/// 契约：报告落盘后，若任务正好停在 Verified 且交付目录里确有产物，由 Runtime
/// 推进到 Delivered（§13.4「状态只能由 Runtime 或验证器推进」）；Signed 及更早
/// 不跳级；空目录不收口。每条正向契约都配一个反例，防止以后有人把 advance 挪成
/// 无条件推进。
class _FakeProbe implements ApkProbe {
  const _FakeProbe();

  @override
  Future<bool?> installable(String apkPath) async => true;

  @override
  Future<bool?> signatureValid(String apkPath) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('交付收口把任务推进到 Delivered', () {
    late Directory temp;
    late TaskRuntime runtime;
    late TaskSession session;
    late Verifier savedVerifier;
    late bool savedBackgroundPrune;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      // ensureTask 会 fire-and-forget 一次后台 GC，它会删未绑定任务目录；
      // 与本用例「建完任务再写 state」的节奏撞上就是随机 PathAccessException
      // （task_session.dart 的 backgroundPruneEnabled 就是为这个坑留的开关）。
      savedBackgroundPrune = TaskSession.backgroundPruneEnabled;
      TaskSession.backgroundPruneEnabled = false;
      temp = await Directory.systemTemp.createTemp('delivery_closure_');
      runtime = TaskRuntime(
        store: TaskStore(rootOverride: Directory(p.join(temp.path, 'store'))),
      );
      session = TaskSession(runtime);
      savedVerifier = RuntimeTools.verifier;
      // 工程验证必须注入假探针：真探针要走原生验签通道，单元测试里跑不了。
      RuntimeTools.verifier = Verifier(probe: const _FakeProbe());
    });

    tearDown(() async {
      RuntimeTools.verifier = savedVerifier;
      TaskSession.backgroundPruneEnabled = savedBackgroundPrune;
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });

    /// 建任务 + 落一个产物，再把状态直接种到 [status]。
    ///
    /// 直接种状态而不重放整条主链：这条用例验证的是交付收口这一步，主链每一步
    /// 的进入条件由 task_runtime 自己的用例保证。
    Future<Task> seeded(TaskStatus status, {bool withArtifact = true}) async {
      final apk = File(p.join(temp.path, 'demo.apk'));
      await apk.writeAsBytes(const [1, 2, 3]);
      final created = await session.ensureTask(
        scopeKey: 's',
        goal: '把签名校验去掉',
        apkPath: apk.path,
      );
      expect(created, isNotNull, reason: '任务没建起来，后面的断言都没意义');
      final outDir = Directory(p.join(created!.workspacePath, 'output'));
      await outDir.create(recursive: true);
      if (withArtifact) {
        await File(p.join(outDir.path, 'demo_signed.apk'))
            .writeAsBytes(const [9, 9, 9, 9]);
      }
      final updated = await runtime.store.updateTask(
        created.id,
        (t) => t.copyWith(status: status),
      );
      expect(updated!.status, status);
      return updated;
    }

    Future<Map<String, dynamic>> collect() async {
      final text = await RuntimeTools.handle(
        'collect_delivery',
        const <String, dynamic>{},
        session: session,
        scopeKey: 's',
      );
      return jsonDecode(text) as Map<String, dynamic>;
    }

    test('Verified + 有产物：推进到 Delivered，信封与落库状态一致', () async {
      final task = await seeded(TaskStatus.verified);
      final before = await runtime.store.loadEvents(task.id);
      final json = await collect();

      expect(json['ok'], isTrue, reason: json.toString());
      final data = json['data'] as Map<String, dynamic>;
      expect(data['status'], 'Delivered', reason: '信封必须报推进后的真实状态');
      expect(data['artifacts'], hasLength(1));
      expect((json['warnings'] as List?) ?? const [], isEmpty);

      final after = await runtime.get(task.id);
      expect(after!.status, TaskStatus.delivered);
      // 2026-11-24：displayName 在中文扫荡后改为方法（需传 l10n），旧断言
      // 直接拿方法撕裂（tear-off）与 '已交付' 比较，恒失败。
      expect(after.status.displayName(AppLocalizationsEn()), 'Delivered');

      final added =
          (await runtime.store.loadEvents(task.id)).sublist(before.length);
      expect(added, hasLength(1), reason: '交付收口只该产生一条状态事件');
      expect(added.single.type, TaskEventType.statusChanged);
      expect(added.single.payload['to'], 'Delivered');
      expect(added.single.payload['reason'], isNotEmpty);
    });

    test('Signed（签名后自动写报告的时机）：只出报告，不跳级到 Delivered', () async {
      final task = await seeded(TaskStatus.signed);
      final before = await runtime.store.loadEvents(task.id);
      final json = await collect();

      expect(json['ok'], isTrue, reason: json.toString());
      expect((json['data'] as Map<String, dynamic>)['status'], 'Signed');
      final after = await runtime.get(task.id);
      expect(after!.status, TaskStatus.signed, reason: '状态机一次只走一格，不许跳级');
      final added =
          (await runtime.store.loadEvents(task.id)).sublist(before.length);
      expect(
        added.where((e) => e.type == TaskEventType.statusChanged),
        isEmpty,
      );
    });

    test('Verified 但交付目录为空：不收口，如实给 warning', () async {
      final task = await seeded(TaskStatus.verified, withArtifact: false);
      final json = await collect();

      expect(json['ok'], isTrue, reason: json.toString());
      final data = json['data'] as Map<String, dynamic>;
      expect(data['status'], 'Verified');
      // v8-D16：目录为空时 warning 前缀固定；台账有登记产物时文案会追加
      // 「但台账已登记 N 个产物」（两个来源不再互相矛盾），故按前缀断言。
      // 2026-11-24：文案在中文扫荡后改为英文，旧中文前缀恒不匹配。
      expect(
        (json['warnings'] as List).map((w) => w.toString()),
        anyElement(startsWith('Delivery directory is empty')),
      );
      final after = await runtime.get(task.id);
      expect(after!.status, TaskStatus.verified, reason: '没有成品不能算已交付');
    });

    test('重复交付：已 Delivered 的任务再交付不重复推进', () async {
      final task = await seeded(TaskStatus.verified);
      await collect();
      final afterFirst = await runtime.store.loadEvents(task.id);
      final json = await collect();

      expect((json['data'] as Map<String, dynamic>)['status'], 'Delivered');
      expect(await runtime.store.loadEvents(task.id), hasLength(afterFirst.length));
      expect((await runtime.get(task.id))!.status, TaskStatus.delivered);
    });
  });
}
