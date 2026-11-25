import 'dart:io';

import 'package:solab/shared/utils/save_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// file_picker 13 fake: the static FilePicker methods delegate to
/// FilePickerPlatform.instance, so the fake implements the platform
/// interface (unused methods throw, as in the real default implementation).
class _SavePickerPlatform with MockPlatformInterfaceMixin implements FilePickerPlatform {
  String? destination;
  String? suggestedName;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    // The helper passes empty bytes on purpose: the plugin only opens the
    // save dialog and creates the destination; the file itself is copied
    // onto it without ever being buffered in Dart memory.
    expect(bytes, isEmpty, reason: 'Existing files must not be buffered');
    suggestedName = fileName;
    return destination == null ? null : Uri.file(destination!);
  }

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickFile() has not been implemented.');
  }

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickFiles() has not been implemented.');
  }

  @override
  Future<List<String>> pickFileAndDirectoryPaths({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) {
    throw UnimplementedError(
      'pickFileAndDirectoryPaths() has not been implemented.',
    );
  }

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('pickDirectory() has not been implemented.');
  }

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    throw UnimplementedError('getDirectoryPath() has not been implemented.');
  }

  @override
  Future<void> clearTemporaryFiles() {
    throw UnimplementedError('clearTemporaryFiles() has not been implemented.');
  }

  @override
  Future<void> skipEntitlementsChecks() {
    throw UnimplementedError(
      'skipEntitlementsChecks() has not been implemented.',
    );
  }
}

// Fail immediately if exporting regresses to reading the entire source.
class _UnbufferedFile implements File {
  _UnbufferedFile(this.file);

  final File file;

  @override
  String get path => file.path;

  @override
  Future<File> copy(String newPath) => file.copy(newPath);

  @override
  Future<Uint8List> readAsBytes() => throw StateError('Whole-file read');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.file_save');
  late Directory temp;
  late File source;
  late _SavePickerPlatform picker;
  FilePickerPlatform? originalPicker;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('save_file_picker_test_');
    source = await File(p.join(temp.path, '报告.txt')).writeAsString('hello 世界');
    originalPicker = FilePickerPlatform.instance;
    picker = _SavePickerPlatform();
    FilePickerPlatform.instance = picker;
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    if (originalPicker != null) FilePickerPlatform.instance = originalPicker!;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await temp.delete(recursive: true);
  });

  test('desktop copies an existing file without reading its bytes', () async {
    picker.destination = p.join(temp.path, 'saved', 'copy.txt');
    final saved = await saveHostFileWithPicker(file: _UnbufferedFile(source));
    expect(saved, picker.destination);
    expect(await File(saved!).readAsString(), 'hello 世界');
    expect(await source.readAsString(), 'hello 世界');
    expect(picker.suggestedName, '报告.txt');
  });

  test('desktop cancellation does not read or modify the source', () async {
    expect(await saveHostFileWithPicker(file: _UnbufferedFile(source)), isNull);
    expect(await source.readAsString(), 'hello 世界');
  });

  test('saving onto the source preserves its contents', () async {
    picker.destination = source.path;
    expect(await saveHostFileWithPicker(file: source), source.path);
    expect(await source.readAsString(), 'hello 世界');
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform sends the source path without a byte payload', () async {
      debugDefaultTargetPlatformOverride = platform;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'saveFileFromPath');
            expect(call.arguments, {
              'sourcePath': source.path,
              'fileName': '报告.txt',
            });
            return true;
          });
      expect(
        await saveHostFileWithPicker(file: _UnbufferedFile(source)),
        '报告.txt',
      );
      expect(picker.suggestedName, isNull);
    });

    test(
      '$platform preserves trailing spaces in the source and name',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        final selected = await File(
          '${source.path} ',
        ).writeAsString('selected');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.arguments, {
                'sourcePath': selected.path,
                'fileName': '报告.txt ',
              });
              expect(
                await File(
                  call.arguments['sourcePath'] as String,
                ).readAsString(),
                'selected',
              );
              return true;
            });
        expect(
          await saveHostFileWithPicker(file: _UnbufferedFile(selected)),
          '报告.txt ',
        );
        expect(await source.readAsString(), 'hello 世界');
      },
    );
  }

  for (final outcome in ['saved', 'cancelled', 'failed']) {
    test('iOS custom name stages a file and cleans up when $outcome', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      late String stagedPath;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            stagedPath = call.arguments['sourcePath'] as String;
            expect(p.basename(stagedPath), '重命名.txt');
            expect(stagedPath, isNot(source.path));
            expect(await File(stagedPath).readAsString(), 'hello 世界');
            if (outcome == 'failed') {
              throw PlatformException(code: 'save_failed');
            }
            return outcome == 'saved';
          });
      final save = saveHostFileWithPicker(
        file: _UnbufferedFile(source),
        fileName: '重命名.txt',
      );
      if (outcome == 'failed') {
        await expectLater(save, throwsA(isA<PlatformException>()));
      } else {
        expect(await save, outcome == 'saved' ? '重命名.txt' : null);
      }
      expect(await Directory(p.dirname(stagedPath)).exists(), isFalse);
      expect(await source.readAsString(), 'hello 世界');
    });
  }
}
