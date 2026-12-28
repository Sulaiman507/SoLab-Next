import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solab/features/chat/pages/image_viewer_page.dart';
import 'package:solab/features/chat/widgets/message_export_sheet.dart';
import 'package:solab/icons/lucide_adapter.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:solab/shared/widgets/ios_form_text_field.dart';
import 'package:solab/shared/widgets/ios_tactile.dart';
import 'package:solab/shared/widgets/numeric_input_formatters.dart';
import 'package:solab/shared/widgets/snackbar.dart';
import 'package:solab/theme/app_semantic_colors.dart';
import 'package:solab/theme/palettes.dart';

double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color fg, Color bg) {
  final l1 = _luminance(fg);
  final l2 = _luminance(bg);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('A-3/A-4/A-5 touch targets', () {
    testWidgets('IosIconButton defaults to a 48dp target with a label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          IosIconButton(
            icon: Lucide.Plus,
            semanticLabel: 'إضافة',
            onTap: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(IosIconButton)), const Size(48, 48));
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('إضافة'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('explicit smaller minSize stays a dense-row exception', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          IosIconButton(
            icon: Lucide.Copy,
            minSize: 32,
            semanticLabel: 'نسخ',
            onTap: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(IosIconButton)), const Size(32, 32));
    });

    test('no copied _TactileIconButton remains; mini-map targets are 48', () {
      final lib = Directory('lib');
      var copies = 0;
      for (final entity in lib.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          if (entity.readAsStringSync().contains('class _TactileIconButton')) {
            copies++;
          }
        }
      }
      expect(copies, 0);
      final miniMap = File(
        'lib/features/home/widgets/mini_map_sheet.dart',
      ).readAsStringSync();
      expect('height: 48'.allMatches(miniMap), hasLength(3));
      expect(miniMap, isNot(contains('width: 36')));
    });
  });

  group('A-6 dialogs', () {
    test('every AlertDialog is scrollable or has bounded content', () {
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        for (final match in RegExp(r'AlertDialog\(').allMatches(source)) {
          var depth = 0;
          var end = match.end - 1;
          for (var i = end; i < source.length; i++) {
            if (source[i] == '(') depth++;
            if (source[i] == ')') {
              depth--;
              if (depth == 0) {
                end = i;
                break;
              }
            }
          }
          final body = source.substring(match.start, end);
          final bounded =
              body.contains('scrollable: true') ||
              body.contains('Expanded(') ||
              body.contains('ListView') ||
              body.contains('GridView') ||
              body.contains('SingleChildScrollView');
          if (!bounded) {
            final line =
                '\n'.allMatches(source.substring(0, match.start)).length + 1;
            offenders.add('${entity.path}:$line');
          }
        }
      }
      expect(offenders, isEmpty);
    });

    testWidgets('long dialog content scrolls and actions stay reachable', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  scrollable: true,
                  title: const Text('عنوان'),
                  content: Text('نص طويل. ' * 200),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('حسنًا'),
                    ),
                  ],
                ),
              ),
              child: const Text('فتح'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      expect(find.text('حسنًا'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('A-7 toast duration and action target', () {
    test('duration scales with length, type, and action', () {
      expect(
        appNotificationDuration('تم', NotificationType.success),
        const Duration(seconds: 3),
      );
      expect(
        appNotificationDuration('س' * 120, NotificationType.info),
        const Duration(seconds: 5),
      );
      expect(
        appNotificationDuration('خطأ', NotificationType.error),
        const Duration(seconds: 5),
      );
      expect(
        appNotificationDuration('خطأ', NotificationType.error, hasAction: true),
        const Duration(seconds: 10),
      );
      expect(
        appNotificationDuration('س' * 1000, NotificationType.info),
        const Duration(seconds: 12),
      );
      // An explicit caller duration is still respected.
      expect(
        AppNotification(
          message: 'س' * 500,
          duration: const Duration(seconds: 2),
        ).duration,
        const Duration(seconds: 2),
      );
    });

    testWidgets('toast action is at least 48dp tall', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSnackBar(
                context,
                message: 'فشل التصدير',
                type: NotificationType.error,
                actionLabel: 'التفاصيل',
                onAction: () {},
              ),
              child: const Text('إظهار'),
            ),
          ),
        ),
      );
      // Overlay host is required for toasts.
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) =>
              AppSnackBarOverlay(child: child ?? const SizedBox.shrink()),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppSnackBar(
                  context,
                  message: 'فشل التصدير',
                  type: NotificationType.error,
                  actionLabel: 'التفاصيل',
                  onAction: () {},
                ),
                child: const Text('إظهار'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('إظهار'));
      await tester.pump(const Duration(milliseconds: 400));
      final action = find.widgetWithText(TextButton, 'التفاصيل');
      expect(action, findsOneWidget);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      AppSnackBarManager().dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });
  });

  group('A-8 cancellable long operations', () {
    testWidgets('export overlay cancel discards the result', (tester) async {
      final gate = Completer<void>();
      bool? finished;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                finished = await runWithExportingOverlay(
                  context,
                  () => gate.future,
                );
              },
              child: const Text('تصدير'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('تصدير'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(finished, isFalse);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Cancel'), findsNothing);
      gate.complete();
      await tester.pump();
    });

    test('distill row exposes cancel between groups', () {
      final source = File(
        'lib/features/solab_apk/pages/solab_apk_page.dart',
      ).readAsStringSync();
      expect(source, contains('_distillCancelRequested'));
      expect(source, contains('apkDistillCancelled'));
    });
  });

  group('A-9 numeric input formatters', () {
    TextEditingValue apply(TextInputFormatter f, String text) =>
        f.formatEditUpdate(
          const TextEditingValue(),
          TextEditingValue(text: text),
        );

    test('digits: letters dropped, Arabic-Indic digits converted', () {
      expect(apply(asciiDigitsInputFormatter, 'a1b2').text, '12');
      expect(apply(asciiDigitsInputFormatter, '٨٠٨٠').text, '8080');
      expect(apply(asciiDigitsInputFormatter, '').text, '');
    });

    test('port: at most five digits', () {
      expect(apply(portInputFormatter, '123456').text, '12345');
      expect(apply(portInputFormatter, '٨٠٨٠').text, '8080');
    });

    test('decimal: one point, Arabic separator converted', () {
      expect(apply(decimalInputFormatter, '1.2.3').text, '1.23');
      expect(apply(decimalInputFormatter, '١٫٥').text, '1.5');
      expect(apply(decimalInputFormatter, 'x').text, '');
    });

    test('keyboard type derives the formatter', () {
      expect(numericInputFormattersFor(TextInputType.number), hasLength(1));
      expect(
        numericInputFormattersFor(
          const TextInputType.numberWithOptions(decimal: true),
        )!.single,
        isA<DecimalInputFormatter>(),
      );
      expect(numericInputFormattersFor(TextInputType.text), isNull);
      expect(numericInputFormattersFor(null), isNull);
    });

    testWidgets('numeric IosFormTextField filters typed text', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(
          IosFormTextField(
            label: 'المنفذ',
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: const [portInputFormatter],
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '٨٠a٨٠٩٩٩');
      expect(controller.text, '80809');
    });
  });

  group('A-10 faint text and warning contrast', () {
    test('light warning and onSurfaceVariant meet AA on the surface', () {
      for (final palette in ThemePalettes.all) {
        final scheme = palette.light;
        final colors = AppSemanticColors.light(scheme);
        expect(
          _contrast(colors.warning, scheme.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.id} warning',
        );
        expect(
          _contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.id} onSurfaceVariant',
        );
      }
    });

    test('named faint-text sites no longer use low alpha', () {
      for (final path in [
        'lib/features/assistant/pages/assistant_prompt_context_tabs.dart',
        'lib/features/home/pages/home_mobile_layout.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('onSurfaceVariant'), reason: path);
        expect(source, isNot(contains('alpha: 0.6')), reason: path);
        expect(source, isNot(contains('alpha: 0.62')), reason: path);
        expect(source, isNot(contains('alpha: 0.45')), reason: path);
        expect(source, isNot(contains('alpha: 0.38')), reason: path);
      }
    });
  });

  group('A-11 image viewer arrows mirror in RTL', () {
    const png =
        'data:image/png;base64,'
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
        'hgGAWjR9awAAAABJRU5ErkJggg==';

    Future<void> pumpViewer(
      WidgetTester tester,
      TextDirection direction,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Directionality(
            textDirection: direction,
            child: const ImageViewerPage(images: [png, png], initialIndex: 1),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('Arabic: previous is at the right (start) edge', (
      tester,
    ) async {
      await pumpViewer(tester, TextDirection.rtl);
      final previous = find.bySemanticsLabel('Previous Image');
      final next = find.bySemanticsLabel('Next Image');
      expect(previous, findsOneWidget);
      expect(next, findsOneWidget);
      expect(
        tester.getCenter(previous).dx,
        greaterThan(tester.getCenter(next).dx),
      );
      expect(find.byIcon(Lucide.ChevronRight), findsWidgets);
    });

    testWidgets('English: previous is at the left edge', (tester) async {
      await pumpViewer(tester, TextDirection.ltr);
      final previous = find.bySemanticsLabel('Previous Image');
      final next = find.bySemanticsLabel('Next Image');
      expect(previous, findsOneWidget);
      expect(next, findsOneWidget);
      expect(
        tester.getCenter(previous).dx,
        lessThan(tester.getCenter(next).dx),
      );
    });
  });
}
