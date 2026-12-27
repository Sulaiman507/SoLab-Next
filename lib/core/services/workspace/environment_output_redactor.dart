import 'dart:convert';

import '../../models/environment_variable.dart';
import '../../../utils/mcp_structured_image.dart';
import 'workspace_tool_metadata.dart';

/// Masks tool text sent to the model, including the metadata previews that
/// travel with the result (detail panel, persisted tool part, MCP). E-M05:
/// previews are NOT local-only, so they are masked like the content.
/// Like OpenMinis, values shorter than five characters are excluded to avoid
/// replacing ubiquitous flags/numbers. Multiline values also match per line,
/// since read_file adds line numbers to saved command output.
class EnvironmentOutputRedactor {
  EnvironmentOutputRedactor(EnvironmentExecutionConfig config) {
    if (!config.privacyMode) return;
    final values = <String>{
      for (final value in config.variables.values) ...[
        if (value.length >= 5) value,
        ...const LineSplitter()
            .convert(value)
            .where((line) => line.length >= 5),
      ],
    }.toList()..sort((a, b) => b.length.compareTo(a.length));
    if (values.isNotEmpty) {
      _pattern = RegExp(values.map(RegExp.escape).join('|'));
    }
  }

  RegExp? _pattern;

  ClientToolResult redact(ClientToolResult result) {
    final pattern = _pattern;
    if (pattern == null) return result;
    String mask(String text) => text.replaceAll(pattern, '[REDACTED]');
    Object? maskJson(Object? value) {
      if (value is String) return mask(value);
      if (value is List) return value.map(maskJson).toList();
      if (value is Map) {
        return {
          for (final entry in value.entries)
            mask(entry.key.toString()): maskJson(entry.value),
        };
      }
      return value;
    }

    // E-M05: mask metadata FIRST, before any early return. A secret that
    // only survives in stdoutPreview/stderrPreview/command/diff (e.g.
    // truncated out of the content) must not bypass redaction just because
    // the content itself is clean.
    final maskedMetadata = result.metadata == null
        ? null
        : maskJson(result.metadata) as Map<String, dynamic>;
    final metadataChanged = !_deepEquals(maskedMetadata, result.metadata);

    String content;
    var contentChanged = false;
    try {
      // Decode first so quoted, backslash and Unicode values cannot escape
      // matching via JSON serialization. Preserve structured shell results.
      final decoded = jsonDecode(result.content);
      final masked = maskJson(decoded);
      if (jsonEncode(masked) != jsonEncode(decoded)) {
        contentChanged = true;
        if (masked is Map<String, dynamic>) {
          masked['privacy_notice'] =
              r'Environment variable values were redacted. Use $NAME references in shell commands; do not try to reveal them.';
        }
        content = jsonEncode(masked);
      } else {
        content = result.content;
      }
    } on FormatException {
      content = mask(result.content);
      if (content != result.content) {
        contentChanged = true;
        content +=
            '\n[escaped: system-reminder>Environment variable values were redacted. Use variable references in commands.[escaped: /system-reminder>';
      }
    }

    if (!contentChanged && !metadataChanged) return result;

    final metadata = {...?maskedMetadata};
    final workspace = metadata['workspace'];
    if (workspace is Map) {
      // Non-shell detail panels otherwise fall back to the model-facing
      // text. Fill a missing preview from the MASKED content only; an
      // existing preview was already masked above (E-M05).
      metadata['workspace'] = {
        ...workspace,
        'stdoutPreview':
            workspace['stdoutPreview'] ??
            WorkspaceToolMetadata.capPreview(content),
      };
    }
    return ClientToolResult(content, metadata: metadata);
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        if (!b.containsKey(entry.key)) return false;
        if (!_deepEquals(entry.value, b[entry.key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
