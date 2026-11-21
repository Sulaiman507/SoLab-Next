import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:solab/features/workspace/widgets/files/file_browser_ops.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('solab_zip_ops_');
  });

  tearDown(() async {
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> write(String relative, String text) async {
    final file = File(p.join(root.path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  test('zipDirectory streams a tree into a valid zip with posix paths', () async {
    await write('src/a.txt', 'alpha');
    await write('src/nested/deep/b.txt', 'beta');
    final dest = File(p.join(root.path, 'out.zip'));

    final result = await FileBrowserOps.zipDirectory(
      rootPath: root.path,
      source: Directory(p.join(root.path, 'src')),
      dest: dest,
    );

    // resolveInsideRoot canonicalizes (Windows: lower-cases) the destination,
    // which was already the behavior before this change.
    expect(p.equals(result.path, dest.path), isTrue);
    final archive = ZipDecoder().decodeBytes(await dest.readAsBytes());
    final names = archive.files.map((f) => f.name).toList()..sort();
    expect(names, ['a.txt', 'nested/deep/b.txt']);
    expect(utf8.decode(archive.findFile('nested/deep/b.txt')!.content), 'beta');
  });

  test('destination inside the source tree is rejected with a clear error', () async {
    // 上游口径（sync-target-20261001 `file_browser_ops.dart:472`）：目标落在源目录
    // 内时**明确报错**，而不是静默排除后替换——避免把「归档里少了一个文件」
    // 这种半成品交出去。我方旧行为是容忍，这里按上游对齐（见 §13.4）。
    await write('src/keep.txt', 'keep');
    final dest = File(p.join(root.path, 'src', 'bundle.zip'));
    await dest.writeAsString('stale bytes that must not survive');

    await expectLater(
      FileBrowserOps.zipDirectory(
        rootPath: root.path,
        source: Directory(p.join(root.path, 'src')),
        dest: dest,
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('must be outside the source directory'),
        ),
      ),
    );
  });

  test('source outside the workspace root is rejected', () async {
    await expectLater(
      FileBrowserOps.zipDirectory(
        rootPath: root.path,
        source: Directory(p.join(root.parent.path, 'elsewhere')),
        dest: File(p.join(root.path, 'x.zip')),
      ),
      throwsA(isA<StateError>()),
    );
  });
}
