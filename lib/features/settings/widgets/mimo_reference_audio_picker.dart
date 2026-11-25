import 'dart:convert';

import 'package:file_picker/file_picker.dart';

Future<String?> pickMimoReferenceAudioDataUri() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const <String>['mp3', 'wav'],
  );
  if (file == null) return null;

  // file_picker 13 has no in-memory bytes: read the picked file on demand.
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    throw const FormatException('The selected reference audio is empty.');
  }
  if (bytes.lengthInBytes > 10 * 1024 * 1024) {
    throw const FormatException('Reference audio must not exceed 10 MB.');
  }

  final name = file.name.toLowerCase();
  final mime = name.endsWith('.wav') ? 'audio/wav' : 'audio/mpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}
