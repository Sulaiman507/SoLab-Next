import 'dart:typed_data';

import 'package:solab/core/models/chat_input_data.dart';
import 'package:solab/core/utils/multimodal_input_utils.dart';
import 'package:solab/features/home/services/file_upload_service.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// file_picker 13 fake: the static FilePicker methods delegate to
/// FilePickerPlatform.instance, so the fake implements the platform
/// interface (unused methods throw, as in the real default implementation).
class _PickerPlatform with MockPlatformInterfaceMixin implements FilePickerPlatform {
  FileType? type;
  List<String>? extensions;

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
  }) async {
    this.type = type;
    extensions = allowedExtensions;
    // file_picker 13 has no withData parameter: pickFiles never loads the
    // file bytes, so there is nothing to buffer by construction.
    return <PlatformFile>[];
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
  }) {
    throw UnimplementedError('saveFile() has not been implemented.');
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

void main() {
  test(
    'picker always allows any type without byte buffering; routing decides after',
    () async {
      final picker = _PickerPlatform();
      FilePickerPlatform.instance = picker;
      var bound = false;
      final service = FileUploadService(
        getContext: () => throw StateError('Cancelled picker needs no UI'),
        mediaController: ChatInputBarController(),
        isImageCropperEnabled: () => false,
        getImageCompressConfig: () => throw StateError('No images selected'),
        hasWorkspace: () => bound,
      );
      // 2026-10-05 上传分流：选择器**一律**放开类型——APK/二进制要能选中，
      // 分流（直传 vs 工作目录）在选择之后由 shouldUseWorkspace 决定。
      await service.onPickFiles();
      expect(picker.type, FileType.any);
      expect(picker.extensions, isNull);
      bound = true;
      await service.onPickFiles();
      expect(picker.type, FileType.any);
      expect(picker.extensions, isNull);
      expect(
        service.inferMimeByExtension('Dockerfile'),
        'application/octet-stream',
      );
      expect(service.inferMimeByExtension('Voice.M4A'), 'audio/mp4');
      expect(service.inferMimeByExtension('recording.flac'), 'audio/flac');
      expect(
        resolveDocumentAttachmentMime(
          const DocumentAttachment(
            path: '/upload/opaque',
            fileName: 'Voice.M4A',
            mime: 'application/octet-stream',
          ),
        ),
        'audio/mp4',
      );
      expect(
        inferMediaMimeFromSource(
          'https://example.com/voice.m4a?token=redacted',
        ),
        'audio/mp4',
      );
    },
  );

  test(
    'archives need a workspace; media and cloud-sandbox data keep existing routes',
    () {
      DocumentAttachment file(String name, String mime) =>
          DocumentAttachment(path: '/upload/$name', fileName: name, mime: mime);
      expect(
        FileUploadService.supportsWithoutWorkspace(
          file('app.apk', 'application/octet-stream'),
        ),
        isFalse,
      );
      expect(
        FileUploadService.supportsWithoutWorkspace(
          file('notes.pdf', 'application/pdf'),
        ),
        isTrue,
      );
      expect(
        FileUploadService.supportsWithoutWorkspace(
          file('song.m4a', 'audio/mp4'),
        ),
        isTrue,
      );
      expect(
        FileUploadService.supportsWithoutWorkspace(
          file('data.xlsx', 'application/octet-stream'),
        ),
        isTrue,
      );
    },
  );
}
