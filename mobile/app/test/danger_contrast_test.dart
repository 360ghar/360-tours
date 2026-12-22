import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/theme/app_theme.dart';

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    test('error text meets AA on light surfaces in $theme', () {
      final palette = theme().colorScheme;
      expect(palette.error, AppColors.dangerStrong);
      for (final surface in [
        AppColors.background,
        AppColors.surface,
        AppColors.surfaceRaised,
        Color.alphaBlend(
          AppColors.danger.withValues(alpha: 0.14),
          AppColors.surface,
        ),
        Color.alphaBlend(
          AppColors.danger.withValues(alpha: 0.08),
          AppColors.background,
        ),
      ]) {
        final contrast =
            (surface.computeLuminance() + 0.05) /
            (palette.error.computeLuminance() + 0.05);
        expect(contrast, greaterThanOrEqualTo(4.5), reason: surface.toString());
      }
    });
  }
}
