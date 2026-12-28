import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solab/features/settings/search/settings_search_index.dart';
import 'package:solab/features/workflow/models/workflow_models.dart';
import 'package:solab/l10n/app_localizations_ar.dart';
import 'package:solab/l10n/app_localizations_en.dart';
import 'package:solab/theme/app_semantic_colors.dart';
import 'package:solab/theme/custom_theme.dart';

void main() {
  group('Stage 9 UI/l10n minors', () {
    test('U-5/U-6/U-7/U-11 Arabic labels are localized', () {
      final ar = AppLocalizationsAr();
      expect(ar.addProviderSheetApiKeyLabel, 'مفتاح API');
      expect(ar.addProviderSheetBaseUrlLabel, 'رابط API الأساسي');
      expect(ar.addProviderUseResponsesApiLabel, contains('Responses API'));
      expect(ar.searchServicesFieldCategory, 'الفئة');
      expect(ar.backupPageS3Bucket, 'الحاوية');
      expect(ar.memoryPromptEditDistillTitle, 'ملخّص الملف الشخصي');
      expect(ar.memoryPromptEditGateTitle, 'حارس البوابة');
      expect(ar.subagentsToolsShell, 'طرفية');
      expect(ar.terminalExitCode(3), 'الخروج 3');
      expect(ar.searchServicesDialogHighlights, 'أبرز النتائج');
      expect(ar.reasoningLevelCompactHigh, 'مرتفع');
      expect(ar.workflowUntitled, 'سير عمل بلا عنوان');
      expect(AppLocalizationsEn().workflowUntitled, 'Untitled workflow');
    });

    test('U-9 unnamed workflow stores empty name, not Chinese', () {
      final flow = WorkflowDefinition.fromJson(<String, dynamic>{
        'id': 'w1',
        'nodes': <dynamic>[],
        'edges': <dynamic>[],
      });
      expect(flow, isNotNull);
      expect(flow!.name, isEmpty);
    });

    test('U-15 Arabic synonyms find formerly keyword-less entries', () {
      final index = SettingsSearchIndex(
        AppLocalizationsAr(),
        platform: TargetPlatform.android,
      );
      expect(
        index.search('شفافية').map((e) => e.id),
        contains('displaySettingsPageChatInputBackgroundOpacityTitle'),
      );
      expect(
        index.search('اهتزاز').map((e) => e.id),
        contains('displaySettingsPageHapticsGlobalTitle'),
      );
      expect(
        index.search('غامر').map((e) => e.id),
        contains('themeSettingsPageImmersiveModeTitle'),
      );
    });

    test('A-16 contrast ratio and low-contrast detection', () {
      expect(
        contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
        closeTo(21, 0.1),
      );
      expect(
        contrastRatio(const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)),
        closeTo(1, 0.001),
      );
      // A light green seed still generates tonal primary/onPrimary
      // pairs; detection must agree with the actual generated pairs.
      const theme = CustomTheme(id: 't', name: 't', primaryArgb: 0xFF00B96B);
      var expected = false;
      for (final dark in const [false, true]) {
        final cs = customThemeColorScheme(theme, dark: dark);
        if (contrastRatio(cs.primary, cs.onPrimary) < 4.5 ||
            contrastRatio(cs.error, cs.onError) < 4.5) {
          expected = true;
        }
      }
      expect(customThemeHasLowContrast(theme), expected);
    });

    test('S-10 stopped accent comes from semantic colors', () {
      final light = AppSemanticColors.light(
        ColorScheme.fromSeed(seedColor: const Color(0xFF1B5E20)),
      );
      final dark = AppSemanticColors.dark(
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          brightness: Brightness.dark,
        ),
      );
      expect(light.stopped, isNotNull);
      expect(dark.copyWith(stopped: light.stopped).stopped, light.stopped);
      expect(light.lerp(dark, 0.5).stopped, isNotNull);
    });
  });
}
