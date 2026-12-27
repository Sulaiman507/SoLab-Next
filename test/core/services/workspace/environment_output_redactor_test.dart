import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/models/environment_variable.dart';
import 'package:solab/core/services/workspace/environment_output_redactor.dart';
import 'package:solab/core/services/workspace/workspace_tool_metadata.dart';
import 'package:solab/utils/mcp_structured_image.dart';

void main() {
  test('redacts nested escaped JSON and the metadata preview (E-M05)', () {
    const secret = '密钥"abc\\xyz\nsecond-line';
    final redactor = EnvironmentOutputRedactor(
      EnvironmentExecutionConfig(variables: {'TOKEN': secret}),
    );
    final input = ClientToolResult(
      jsonEncode({
        'stdout': secret,
        'nested': [
          {'error': secret},
        ],
        'exit_code': 1,
      }),
      metadata: const WorkspaceToolMetadata(
        tool: 'shell',
        status: 'ok',
        stdoutPreview: secret,
      ).toJson(),
    );
    final output = redactor.redact(input);
    final payload = jsonDecode(output.content) as Map;
    expect(payload['stdout'], '[REDACTED]');
    expect(payload['nested'], [
      {'error': '[REDACTED]'},
    ]);
    expect(payload['exit_code'], 1);
    expect(payload['privacy_notice'], contains('redacted'));
    // E-M05: the preview travels with the result, so it is masked too.
    expect(
      WorkspaceToolMetadata.fromJson(output.metadata!).stdoutPreview,
      '[REDACTED]',
    );
  });

  test(
    'matches overlapping literal values once, including regex characters',
    () {
      final redactor = EnvironmentOutputRedactor(
        EnvironmentExecutionConfig(
          variables: {'A': 'abcde', 'B': 'abcdefghi', 'C': r'a.b[c]$'},
        ),
      );
      final result = redactor.redact(
        const ClientToolResult(r'abcdefghi abcde a.b[c]$'),
      );
      expect(result.content, startsWith('[REDACTED] [REDACTED] [REDACTED]'));
      expect(result.content, isNot(contains('fghi')));
    },
  );

  test(
    'masks numbered multiline read_file output and its filled preview (E-M05)',
    () {
      final redactor = EnvironmentOutputRedactor(
        EnvironmentExecutionConfig(
          variables: {'KEY': 'first-secret\nsecond-secret'},
        ),
      );
      const raw = '1: first-secret\n2: second-secret';
      final result = redactor.redact(
        ClientToolResult(
          raw,
          metadata: const WorkspaceToolMetadata(
            tool: 'read_file',
            status: 'ok',
          ).toJson(),
        ),
      );
      expect(result.content, startsWith('1: [REDACTED]\n2: [REDACTED]'));
      // E-M05: a filled preview comes from masked content, never raw.
      expect(
        WorkspaceToolMetadata.fromJson(result.metadata!).stdoutPreview,
        isNot(contains('first-secret')),
      );
      expect(
        WorkspaceToolMetadata.fromJson(result.metadata!).stdoutPreview,
        contains('[REDACTED]'),
      );
    },
  );

  test('privacy off and short values leave results untouched', () {
    const input = ClientToolResult('secret true 1234');
    for (final config in [
      EnvironmentExecutionConfig(
        variables: {'TOKEN': 'secret'},
        privacyMode: false,
      ),
      EnvironmentExecutionConfig(
        variables: {'BOOL': 'true', 'PORT': '1234', 'EMPTY': ''},
      ),
    ]) {
      expect(EnvironmentOutputRedactor(config).redact(input), same(input));
    }
  });

  group('E-M05 adversarial: metadata previews', () {
    const secret = 'env-secret-value-123';
    EnvironmentOutputRedactor redactor() => EnvironmentOutputRedactor(
      EnvironmentExecutionConfig(variables: {'TOKEN': secret}),
    );

    test(
      'secret only in preview with clean content is masked (early return)',
      () {
        final input = ClientToolResult(
          'all clean here',
          metadata: const WorkspaceToolMetadata(
            tool: 'shell',
            status: 'ok',
            stdoutPreview: 'echo $secret',
            stderrPreview: 'err $secret',
          ).toJson(),
        );
        final output = redactor().redact(input);
        expect(output.content, 'all clean here');
        expect(jsonEncode(output.metadata), isNot(contains(secret)));
        final meta = WorkspaceToolMetadata.fromJson(output.metadata!);
        expect(meta.stdoutPreview, 'echo [REDACTED]');
        expect(meta.stderrPreview, 'err [REDACTED]');
      },
    );

    test(
      'secret in command/diff/previews masked even when JSON content clean',
      () {
        final input = ClientToolResult(
          jsonEncode({'stdout': 'clean', 'exit_code': 0}),
          metadata: const WorkspaceToolMetadata(
            tool: 'shell',
            status: 'ok',
            command: 'curl -H "Authorization: $secret"',
            stdoutPreview: secret,
            diff: '+$secret',
          ).toJson(),
        );
        final output = redactor().redact(input);
        expect(jsonEncode(output.metadata), isNot(contains(secret)));
        expect(output.content, isNot(contains(secret)));
      },
    );

    test('missing preview is filled from masked content, never raw', () {
      final input = ClientToolResult(
        'value is $secret ok',
        metadata: const WorkspaceToolMetadata(
          tool: 'read_file',
          status: 'ok',
        ).toJson(),
      );
      final output = redactor().redact(input);
      expect(jsonEncode(output.metadata), isNot(contains(secret)));
      expect(
        WorkspaceToolMetadata.fromJson(output.metadata!).stdoutPreview,
        contains('[REDACTED]'),
      );
    });

    test('clean content and clean metadata return the same result', () {
      final input = ClientToolResult(
        'clean',
        metadata: const WorkspaceToolMetadata(
          tool: 'shell',
          status: 'ok',
          stdoutPreview: 'clean',
        ).toJson(),
      );
      expect(redactor().redact(input), same(input));
    });
  });
}
