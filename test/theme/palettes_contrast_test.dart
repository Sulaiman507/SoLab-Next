import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solab/theme/palettes.dart';

/// WCAG 2.x relative luminance of an opaque color.
double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// Composite [foreground] over [background] (either may be translucent).
Color _composite(Color foreground, Color background) {
  final a = foreground.a;
  if (a >= 1.0) return foreground;
  double mix(double fg, double bg) => fg * a + bg * (1 - a);
  return Color.from(
    alpha: 1.0,
    red: mix(foreground.r, background.r),
    green: mix(foreground.g, background.g),
    blue: mix(foreground.b, background.b),
  );
}

/// Contrast of [foreground] text on [background], with translucent layers
/// composited over [surface] (the scheme surface the wash sits on).
double _contrast(Color foreground, Color background, Color surface) {
  final bg = _composite(background, surface);
  final fg = _composite(foreground, bg);
  final l1 = _luminance(fg);
  final l2 = _luminance(bg);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('theme palette text contrast (WCAG AA, 4.5:1)', () {
    // Core opaque text roles: "onX" text on its "X" background.
    final pairs = <(
      Color Function(ColorScheme),
      Color Function(ColorScheme),
      String,
    )>[
      ((s) => s.onPrimary, (s) => s.primary, 'onPrimary/primary'),
      ((s) => s.onSecondary, (s) => s.secondary, 'onSecondary/secondary'),
      ((s) => s.onTertiary, (s) => s.tertiary, 'onTertiary/tertiary'),
      ((s) => s.onError, (s) => s.error, 'onError/error'),
      ((s) => s.onSurface, (s) => s.surface, 'onSurface/surface'),
      (
        (s) => s.onSurfaceVariant,
        (s) => s.surface,
        'onSurfaceVariant/surface',
      ),
      (
        (s) => s.onInverseSurface,
        (s) => s.inverseSurface,
        'onInverseSurface/inverseSurface',
      ),
      // Stage 5: *Container washes (text on a translucent container) and
      // inversePrimary (accent on the inverse surface) — same 4.5:1 bar.
      (
        (s) => s.onPrimaryContainer,
        (s) => s.primaryContainer,
        'onPrimaryContainer/primaryContainer',
      ),
      (
        (s) => s.onSecondaryContainer,
        (s) => s.secondaryContainer,
        'onSecondaryContainer/secondaryContainer',
      ),
      (
        (s) => s.onTertiaryContainer,
        (s) => s.tertiaryContainer,
        'onTertiaryContainer/tertiaryContainer',
      ),
      (
        (s) => s.onErrorContainer,
        (s) => s.errorContainer,
        'onErrorContainer/errorContainer',
      ),
      (
        (s) => s.inversePrimary,
        (s) => s.inverseSurface,
        'inversePrimary/inverseSurface',
      ),
    ];

    for (final palette in ThemePalettes.all) {
      for (final entry in <String, ColorScheme>{
        'light': palette.light,
        'dark': palette.dark,
      }.entries) {
        test('${palette.id} ${entry.key}', () {
          final scheme = entry.value;
          for (final (textOf, bgOf, label) in pairs) {
            final ratio = _contrast(
              textOf(scheme),
              bgOf(scheme),
              scheme.surface,
            );
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${palette.id} ${entry.key} $label: '
                  '${ratio.toStringAsFixed(2)}:1 < 4.5:1',
            );
          }
        });
      }
    }
  });
}
