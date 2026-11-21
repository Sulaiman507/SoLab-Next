import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/file_upload_service.dart';

/// 上传分流契约（用户 2026-10-05）：哪些文件直传聊天、哪些放进工作目录。
void main() {
  group('shouldUseWorkspace 分流判定', () {
    test('分析目标一律进工作目录（APK/DEX/SO/JAR/压缩包）', () {
      for (final name in <String>[
        '日记.apk',
        'base.apk',
        'classes.dex',
        'libnative.so',
        'bundle.aar',
        'tools.jar',
        'archive.zip',
        'pack.7z',
        'vdex.elf',
      ]) {
        expect(
          FileUploadService.shouldUseWorkspace(name),
          isTrue,
          reason: '$name 是工具链输入，应进工作目录',
        );
      }
    });

    test('图片永远直传（多模态输入）', () {
      for (final name in <String>['a.png', 'b.JPG', 'c.jpeg', 'd.webp']) {
        expect(
          FileUploadService.shouldUseWorkspace(name, size: 50 * 1024 * 1024),
          isFalse,
          reason: '$name 是图片，无论多大都直传',
        );
      }
    });

    test('小体积文本/代码/文档直传', () {
      for (final name in <String>[
        'notes.txt',
        'readme.md',
        'config.json',
        'main.dart',
        'Main.kt',
        'logcat.log',
        'data.csv',
        'report.pdf',
        'video.mp4',
      ]) {
        expect(
          FileUploadService.shouldUseWorkspace(name, size: 100 * 1024),
          isFalse,
          reason: '$name 是可读类型且体积小，直传',
        );
      }
    });

    test('文本类超过 1MiB 进工作目录（让 AI 按需读而不是灌上下文）', () {
      expect(
        FileUploadService.shouldUseWorkspace(
          'huge.log',
          size: 2 * 1024 * 1024,
        ),
        isTrue,
      );
      expect(
        FileUploadService.shouldUseWorkspace('huge.log', size: 512 * 1024),
        isFalse,
      );
    });

    test('未知类型 / 无扩展名按二进制处理（进工作目录）', () {
      expect(FileUploadService.shouldUseWorkspace('firmware.bin'), isTrue);
      expect(FileUploadService.shouldUseWorkspace('mystery'), isTrue);
      expect(FileUploadService.shouldUseWorkspace('data.xyz123'), isTrue);
    });

    test('size 未知时不做体积判断（只看扩展名档位）', () {
      expect(FileUploadService.shouldUseWorkspace('notes.txt'), isFalse);
      expect(FileUploadService.shouldUseWorkspace('big.apk'), isTrue);
    });
  });
}
