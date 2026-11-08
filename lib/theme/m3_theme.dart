import 'package:flutter/material.dart';

class M3Theme {
  static const String fontUi = 'Inter';
  static const String fontMono = 'JetBrains Mono NL';

  static const List<String> fallbackUi = [
    'Noto Sans SC',
    'sans-serif',
  ];

  static const List<String> fallbackMono = [
    'Noto Sans SC',
    'monospace',
  ];

  /// High-precision tabular figures JetBrains Mono NL style for all dynamic numbers,
  /// byte matrices, fingerprints, and cryptographic metrics.
  static TextStyle mono(
    BuildContext context, {
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.normal,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    final theme = Theme.of(context);
    return TextStyle(
      fontFamily: fontMono,
      fontFamilyFallback: fallbackMono,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? theme.colorScheme.onSurface,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Raw mono style with no context required
  static TextStyle monoStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.normal,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: fontMono,
      fontFamilyFallback: fallbackMono,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextTheme _buildTextTheme(ColorScheme colorScheme) {
    TextStyle makeStyle(double size, FontWeight weight, Color color, [double? spacing]) {
      return TextStyle(
        fontFamily: fontUi,
        fontFamilyFallback: fallbackUi,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
      );
    }

    return TextTheme(
      displayLarge: makeStyle(57, FontWeight.normal, colorScheme.onSurface),
      displayMedium: makeStyle(45, FontWeight.normal, colorScheme.onSurface),
      displaySmall: makeStyle(36, FontWeight.normal, colorScheme.onSurface),
      headlineLarge: makeStyle(32, FontWeight.w600, colorScheme.onSurface),
      headlineMedium: makeStyle(28, FontWeight.w600, colorScheme.onSurface),
      headlineSmall: makeStyle(24, FontWeight.w600, colorScheme.onSurface),
      titleLarge: makeStyle(22, FontWeight.w600, colorScheme.onSurface),
      titleMedium: makeStyle(16, FontWeight.w600, colorScheme.onSurface, 0.15),
      titleSmall: makeStyle(14, FontWeight.w600, colorScheme.onSurface, 0.1),
      bodyLarge: makeStyle(16, FontWeight.normal, colorScheme.onSurface, 0.5),
      bodyMedium: makeStyle(14, FontWeight.normal, colorScheme.onSurface, 0.25),
      bodySmall: makeStyle(12, FontWeight.normal, colorScheme.onSurfaceVariant, 0.4),
      labelLarge: makeStyle(14, FontWeight.w600, colorScheme.onSurface, 0.1),
      labelMedium: makeStyle(12, FontWeight.w600, colorScheme.onSurface, 0.5),
      labelSmall: makeStyle(11, FontWeight.w600, colorScheme.onSurfaceVariant, 0.5),
    );
  }

  static ThemeData lightTheme(Color seedColor) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    );
    return _buildTheme(colorScheme);
  }

  static ThemeData darkTheme(Color seedColor) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    );
    return _buildTheme(colorScheme);
  }

  static ThemeData _buildTheme(ColorScheme colorScheme) {
    final textTheme = _buildTextTheme(colorScheme);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      fontFamily: fontUi,
      fontFamilyFallback: fallbackUi,
      textTheme: textTheme,
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.error, width: 2),
        ),
        labelStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontFamily: fontUi,
          fontFamilyFallback: fallbackUi,
        ),
        hintStyle: TextStyle(
          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          fontFamily: fontUi,
          fontFamilyFallback: fallbackUi,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            fontFamily: fontUi,
            fontFamilyFallback: fallbackUi,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        indicatorColor: colorScheme.secondaryContainer,
        selectedIconTheme: IconThemeData(color: colorScheme.onSecondaryContainer),
        unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
          fontFamily: fontUi,
          fontFamilyFallback: fallbackUi,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.normal,
          fontFamily: fontUi,
          fontFamilyFallback: fallbackUi,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        indicatorColor: colorScheme.secondaryContainer,
        elevation: 0,
      ),
      chipTheme: ChipThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
    );
  }
}
