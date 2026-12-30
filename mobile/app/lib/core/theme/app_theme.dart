import 'package:material_ui/material_ui.dart';

/// Light, warm real-estate UI. One accent (brass), used sparingly and tonally.
/// The capture overlay is the exception: it stays dark-on-camera by design.
abstract final class AppColors {
  static const background = Color(0xFFFAF8F5);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceRaised = Color(0xFFF2EFE9);
  static const ink = Color(0xFF1D1B17);
  static const inkDim = Color(0xFF6E6A61);
  static const inkFaint = Color(0xFFA8A399);

  /// The single brand accent: warm brass. Never paired with a second hue.
  static const accent = Color(0xFFB08852);
  static const accentDim = Color(0xFF8C6E41);

  static const danger = Color(0xFFC25E4C);

  /// [danger], darkened for a filled button: the light label on it has a
  /// contrast of 5.3:1 (WCAG AA for normal text needs 4.5:1).
  static const dangerStrong = Color(0xFFA84A3A);
  static const success = Color(0xFF6E8F5A);
}

abstract final class AppTheme {
  /// The app keeps one warm palette across capture and viewer flows.
  static ThemeData dark() => light();

  static ThemeData light() {
    const scheme = ColorScheme.light(
      surface: AppColors.background,
      surfaceContainer: AppColors.surface,
      surfaceContainerHigh: AppColors.surfaceRaised,
      primary: AppColors.accent,
      onPrimary: AppColors.ink,
      secondary: AppColors.accentDim,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkDim,
      error: AppColors.dangerStrong,
      outline: Color(0xFFE4E0D8),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: AppColors.background,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.inkDim),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceRaised,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.accentDim),
        ),
        hintStyle: const TextStyle(color: AppColors.inkFaint),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE7E3DC),
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceRaised,
        contentTextStyle: const TextStyle(color: AppColors.ink),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.accent,
        linearTrackColor: AppColors.surfaceRaised,
      ),
    );
  }
}
