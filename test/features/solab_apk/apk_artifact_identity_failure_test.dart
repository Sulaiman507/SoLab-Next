import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:solab/core/database/app_database.dart';
import 'package:solab/core/database/business_preferences.dart';
import 'package:solab/core/database/business_repository.dart';
import 'package:solab/core/database/chat_database_repository.dart';
import 'package:solab/core/models/memory_entry.dart';
import 'package:solab/core/services/memory/memory_repository.dart';
import 'package:solab/features/solab_apk/services/apk_artifact_identity_service.dart';

/// 反查即失败的记忆仓库：模拟 patch memory 不可用（DB 未就绪 / 读写异常）。
class _ThrowingMemoryRepository extends MemoryRepository {
  _ThrowingMemoryRepository(super.preferences);

  @override
  Future<List<MemoryEntry>> readByType(MemoryType type) async {
    throw StateError('memory store unavailable');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase database;
  late BusinessPreferences preferences;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    preferences = BusinessPreferences(BusinessRepository(database));
    await ChatDatabaseRepository(database).ensureReady();
    await preferences.load();
    // certificates 步走真实通道封装：这里给出成功信封（无内置签名 / 无注入痕迹），
    // 让「成品指纹」成为唯一可能命中的证据类别。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('solab/workspace'),
          (call) async => <String, dynamic>{
            'ok': true,
            'selfSignedByToolchain': false,
            'signatureProxyInjected': false,
          },
        );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('solab/workspace'), null);
    await database.close();
  });

  Future<File> writeCandidateApk() async {
    final dir = await Directory.systemTemp.createTemp('kelivo_identity_');
    addTearDown(() => dir.delete(recursive: true));
    final apk = File(p.join(dir.path, 'candidate.apk'));
    await apk.writeAsBytes(List<int>.generate(64, (i) => (i * 7) % 251));
    return apk;
  }

  test('成品指纹反查失败时如实标注，而不是静默判定为原包', () async {
    final apk = await writeCandidateApk();

    final identity = await ApkArtifactIdentityService.identify(
      apk.path,
      memoryRepository: _ThrowingMemoryRepository(preferences),
    );

    // 证据类别之一不可用 ⇒ 不能给出「未处理」这个确定性结论。
    expect(identity.isProcessedArtifact, isFalse);
    expect(identity.checkFailed, isNotNull);
    expect(identity.checkFailed, contains('patch_memory_lookup_failed'));
    expect(identity.kind, 'unknown');
    expect(identity.toJson()['checkFailed'], identity.checkFailed);
  });

  test('反查正常但无命中时结论仍然是确定的原包', () async {
    final apk = await writeCandidateApk();

    final identity = await ApkArtifactIdentityService.identify(
      apk.path,
      memoryRepository: MemoryRepository(preferences),
    );

    expect(identity.verifiedArtifactMatches, isEmpty);
    expect(identity.checkFailed, isNull);
    expect(identity.kind, 'original');
    expect(identity.toJson().containsKey('checkFailed'), isFalse);
  });

  test('证书步失败仍沿用原有 checkFailed 语义（不被反查结果覆盖）', () async {
    final apk = await writeCandidateApk();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('solab/workspace'), (
          call,
        ) async => <String, dynamic>{
          'ok': false,
          'error': {'code': 'apk_archive_unavailable', 'message': 'no archive'},
        });

    final identity = await ApkArtifactIdentityService.identify(
      apk.path,
      memoryRepository: _ThrowingMemoryRepository(preferences),
    );

    expect(identity.checkFailed, 'apk_archive_unavailable');
    expect(identity.kind, 'unknown');
  });
}
