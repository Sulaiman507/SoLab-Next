import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';
import 'package:solab/features/solab_apk/services/apk_workspace_service.dart';

/// 清理路径的"静默失败"回归：
///   - dirReadable 曾经 fail-open：未知异常也当"可读"，权限被拒会被伪装成
///     空目录，调用方拿到静默空结果（R5）。
///   - clearReport 曾经吞掉删除失败却照样失效缓存：盘上留着旧报告，下一次
///     读回的还是旧内容，用户以为"已清除"其实没有。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory appDataDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appDataDir = await Directory.systemTemp.createTemp('kelivo_cleanup_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          return appDataDir.path;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (await appDataDir.exists()) {
      await appDataDir.delete(recursive: true);
    }
  });

  group('dirReadable', () {
    test('a directory with entries is readable', () async {
      final dir = await Directory.systemTemp.createTemp('kelivo_readable_');
      addTearDown(() => dir.delete(recursive: true));
      await File('${dir.path}${Platform.pathSeparator}a.txt').writeAsString('x');

      expect(await ApkWorkspaceBindingService.dirReadable(dir.path), isTrue);
    });

    test('an empty directory is readable, not a permission failure', () async {
      final dir = await Directory.systemTemp.createTemp('kelivo_empty_');
      addTearDown(() => dir.delete(recursive: true));

      expect(await ApkWorkspaceBindingService.dirReadable(dir.path), isTrue);
    });

    test('a missing directory is reported as unreadable', () async {
      final parent = await Directory.systemTemp.createTemp('kelivo_missing_');
      addTearDown(() => parent.delete(recursive: true));

      expect(
        await ApkWorkspaceBindingService.dirReadable(
          '${parent.path}${Platform.pathSeparator}not-there',
        ),
        isFalse,
      );
    });

    test('a path that is a regular file is not a readable directory', () async {
      final file = File(
        '${appDataDir.path}${Platform.pathSeparator}plain.txt',
      );
      await file.writeAsString('x');

      expect(await ApkWorkspaceBindingService.dirReadable(file.path), isFalse);
    });
  });

  group('clearReport', () {
    test('reports success and leaves no report behind', () async {
      await ApkWorkspaceService.saveReport(<String, dynamic>{'fileName': 'old.apk'});

      expect(await ApkWorkspaceService.clearReport(), isTrue);
      expect(await ApkWorkspaceService.readReport(), isNull);
    });

    test('returns true when there was nothing to clear', () async {
      expect(await ApkWorkspaceService.clearReport(), isTrue);
    });

    test('reports failure instead of silently keeping a stale report', () async {
      await ApkWorkspaceService.saveReport(<String, dynamic>{'fileName': 'stale.apk'});
      // 目录解析失败（path_provider 抛错）→ 删除不可能成功，必须如实回 false。
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
            throw PlatformException(code: 'unavailable', message: 'no app dir');
          });

      expect(await ApkWorkspaceService.clearReport(), isFalse);
    });

    test('a later successful clear still removes the report', () async {
      await ApkWorkspaceService.saveReport(<String, dynamic>{'fileName': 'stale.apk'});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
            throw PlatformException(code: 'unavailable', message: 'no app dir');
          });
      expect(await ApkWorkspaceService.clearReport(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
            return appDataDir.path;
          });
      expect(await ApkWorkspaceService.clearReport(), isTrue);
      expect(await ApkWorkspaceService.readReport(), isNull);
    });
  });
}
