import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/services/errors/user_facing_error.dart';
import 'package:solab/core/services/memory/memory_tools.dart';
import 'package:solab/core/services/network/url_target_guard.dart';
import 'package:solab/features/chat/widgets/tool_step_ui.dart';
import 'package:solab/features/dev_assistant/builtin_dev_assistant.dart';
import 'package:solab/features/home/services/ask_user_interaction_service.dart';
import 'package:solab/l10n/app_localizations.dart';

/// Stage 7 U-1..U-4: display text is localized, model text stays English.
void main() {
  late AppLocalizations ar;
  late AppLocalizations en;

  setUpAll(() async {
    ar = await AppLocalizations.delegate.load(const Locale('ar'));
    en = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('U-1 dev assistant name', () {
    test('Arabic display name, stable id, seed version bumped past 7', () {
      final def = BuiltinDevAssistant.definition();
      expect(def.name, 'مساعد التطوير');
      expect(def.id, 'builtin-dev-agent');
      // The seed upgrade force-refreshes name when stored < version, so
      // a bump past the shipped v7 is what renames installed copies.
      expect(BuiltinDevAssistant.version, greaterThan(7));
    });
  });

  group('U-2 SSRF guard codes', () {
    test(
      'blocked host throws coded exception, English model message',
      () async {
        try {
          await UrlTargetGuard.assertPublicHttpTarget(
            Uri.parse('http://localhost/x'),
          );
          fail('should throw');
        } on UrlTargetGuardException catch (e) {
          expect(e.code, UrlTargetGuardErrorCode.blockedHost);
          expect(e.host, 'localhost');
          expect(e.message, contains('blocked'));
          expect(e, isA<StateError>());
          // Display translation is Arabic and names the host.
          expect(urlGuardDisplayMessage(e, ar), contains('محظور'));
          expect(urlGuardDisplayMessage(e, ar), contains('localhost'));
          expect(urlGuardDisplayMessage(e, en), contains('blocked'));
        }
      },
    );

    test(
      'unresolvable + non-public + downgrade + redirects are coded',
      () async {
        await expectLater(
          UrlTargetGuard.assertPublicHttpTarget(
            Uri.parse('http://example.com/x'),
            hostResolver: (_) async => <InternetAddress>[],
          ),
          throwsA(
            isA<UrlTargetGuardException>().having(
              (e) => e.code,
              'code',
              UrlTargetGuardErrorCode.unresolvableHost,
            ),
          ),
        );
        await expectLater(
          UrlTargetGuard.assertPublicHttpTarget(
            Uri.parse('http://127.0.0.1/x'),
          ),
          throwsA(
            isA<UrlTargetGuardException>().having(
              (e) => e.code,
              'code',
              UrlTargetGuardErrorCode.nonPublicAddress,
            ),
          ),
        );
        final downgrade = UrlTargetGuard.redirectDowngradeError(
          Uri.parse('https://8.8.8.8/a'),
          Uri.parse('http://8.8.8.8/a'),
        );
        expect(downgrade?.code, UrlTargetGuardErrorCode.redirectDowngrade);
        expect(urlGuardDisplayMessage(downgrade!, ar), contains('https'));
        final redirects = UrlTargetGuard.tooManyRedirects(5);
        expect(redirects.code, UrlTargetGuardErrorCode.tooManyRedirects);
        expect(urlGuardDisplayMessage(redirects, ar), contains('5'));
        expect(redirects.message, 'HTTP redirects exceeded the limit of 5');
      },
    );
  });

  group('U-4 central userFacingError', () {
    test('known exceptions map to short Arabic reasons, raw in details', () {
      final timeout = userFacingError(TimeoutException('slow'), ar);
      expect(timeout.message, contains('مهلة'));
      expect(timeout.details, contains('slow'));

      final socket = userFacingError(
        const SocketException('Connection refused'),
        ar,
      );
      expect(socket.message, contains('الشبكة'));
      expect(socket.message, isNot(contains('Connection refused')));
      expect(socket.details, contains('Connection refused'));

      final file = userFacingError(
        const FileSystemException('nope', '/x/y'),
        ar,
      );
      expect(file.message, contains('الملف'));

      final format = userFacingError(const FormatException('bad json'), ar);
      expect(format.message, contains('غير صالحة'));
    });

    test('unknown errors never leak raw English into the message', () {
      final unknown = userFacingError(
        StateError('Some internal English prose 42'),
        ar,
      );
      expect(unknown.message, 'حدث خطأ غير متوقع');
      expect(unknown.details, contains('Some internal English prose 42'));
    });

    test('already-localized UserFacingException passes through', () {
      final e = userFacingError(
        const UserFacingException('Read-only'),
        en,
      );
      expect(e.message, 'Read-only');
    });

    test('guard exception displays localized through the helper', () async {
      try {
        await UrlTargetGuard.assertPublicHttpTarget(
          Uri.parse('ftp://example.com/x'),
        );
        fail('should throw');
      } catch (e) {
        expect(userFacingError(e, ar).message, contains('http'));
        expect(userFacingError(e, ar).message, contains('يُسمح'));
      }
    });
  });

  group('U-3 tool display policy', () {
    test('known English model messages display in Arabic', () {
      expect(
        toolDisplayMessage(
          l10n: ar,
          errorCode: 'approval_denied',
          message: 'User denied the tool call',
        ),
        contains('رفضت'),
      );
      expect(
        toolDisplayMessage(
          l10n: ar,
          message: 'Ask user request was cancelled.',
        ),
        contains('أُلغي'),
      );
      expect(
        toolDisplayMessage(
          l10n: ar,
          displayCode: 'subagent_aborted',
          message: 'The user aborted this subagent run (ran 3 steps)',
        ),
        contains('الوكيل الفرعي'),
      );
      expect(
        toolDisplayMessage(
          l10n: ar,
          errorCode: 'invalid_memory_content',
          message: 'Memory content must not be empty.',
        ),
        contains('الذاكرة'),
      );
    });

    test('displayMessage wins; Arabic prose kept; unknown English generic', () {
      expect(
        toolDisplayMessage(
          l10n: ar,
          displayMessage: 'سبب واضح للمستخدم',
          message: 'English model text',
        ),
        'سبب واضح للمستخدم',
      );
      expect(
        toolDisplayMessage(l10n: ar, message: 'الملف غير موجود'),
        'الملف غير موجود',
      );
      expect(
        toolDisplayMessage(
          l10n: ar,
          errorCode: 'some_code',
          message: 'Totally unknown English failure',
        ),
        'فشلت الأداة',
      );
    });

    test('card line uses display policy; model message untouched', () {
      const result =
          '{"ok":false,"error":"approval_denied","displayCode":"approval_denied",'
          '"message":"User denied the tool call"}';
      expect(toolStepErrorLine(result, l10n: ar), contains('رفضت'));
      // Legacy no-l10n path unchanged.
      expect(toolStepErrorLine(result), 'User denied the tool call');
      // The envelope itself still carries the English model message.
      expect(
        (jsonDecode(result) as Map)['message'],
        'User denied the tool call',
      );
    });

    test('producers emit displayCode alongside English message', () {
      final memory =
          jsonDecode(
                MemoryTools.toolError(
                  error: 'invalid_memory_content',
                  message: 'Memory content must not be empty.',
                  tool: 'memory_write',
                ),
              )
              as Map;
      expect(memory['displayCode'], 'invalid_memory_content');
      expect(memory['message'], 'Memory content must not be empty.');

      final ask =
          jsonDecode(
                const AskUserResult.error(
                  error: 'cancelled',
                  message: 'Ask user request was cancelled.',
                ).toJsonString(),
              )
              as Map;
      expect(ask['displayCode'], 'ask_user_cancelled');
      expect(ask['message'], 'Ask user request was cancelled.');
    });
  });

  group('static gates', () {
    test('no raw exception interpolated into localized sentences', () {
      // U-4 regression gate: l10n.xxx(e.toString()) / ('$error') must
      // not return. uri.toString() and similar non-error args are fine.
      final pattern = RegExp(
        r"l10n\??\.[A-Za-z0-9_]+\([^)]*\b(e|error|err)\.toString\(\)"
        r"|l10n\??\.[A-Za-z0-9_]+\('\$(e|error)'\)",
      );
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.contains('app_localizations')) continue;
        final text = entity.readAsStringSync();
        if (pattern.hasMatch(text)) offenders.add(entity.path);
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('guard and workflow fallbacks carry no Chinese prose', () {
      final chinese = RegExp(r'[\u4e00-\u9fff]');
      for (final path in <String>[
        'lib/core/services/network/url_target_guard.dart',
        'lib/features/workflow/engine/workflow_engine.dart',
        'lib/features/workflow/engine/workflow_validation.dart',
      ]) {
        for (final line in File(path).readAsLinesSync()) {
          final trimmed = line.trim();
          if (trimmed.startsWith('//')) continue;
          // String literals only: comments may stay Chinese.
          for (final literal in RegExp(r"'([^']*)'").allMatches(line)) {
            expect(
              chinese.hasMatch(literal.group(1)!),
              isFalse,
              reason: '$path: $trimmed',
            );
          }
        }
      }
    });
  });
}
