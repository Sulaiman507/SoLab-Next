import 'package:solab/core/models/chat_input_data.dart';
import 'package:solab/core/utils/multimodal_input_utils.dart';
import 'package:solab/features/home/services/file_upload_service.dart';
import 'package:solab/features/home/widgets/chat_input_bar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

class _Picker extends FilePicker {
  FileType? type;
  List<String>? extensions;
  bool? buffered;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    this.type = type;
    extensions = allowedExtensions;
    buffered = withData;
    return null;
  }
}

void main() {
  test(
    'picker always allows any type without byte buffering; routing decides after',
    () async {
      final picker = _Picker();
      FilePicker.platform = picker;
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
      expect(picker.buffered, isFalse);
      bound = true;
      await service.onPickFiles();
      expect(picker.type, FileType.any);
      expect(picker.extensions, isNull);
      expect(picker.buffered, isFalse);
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
