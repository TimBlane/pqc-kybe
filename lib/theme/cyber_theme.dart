import 'package:flutter/material.dart';

class CyberTheme {
  // Deep Obsidian Dark Space
  static const Color obsidianBg = Color(0xFF06080D);
  static const Color obsidianSurface = Color(0xFF0A0F18);
  static const Color obsidianCard = Color(0xFF0E1420);
  static const Color obsidianCardLight = Color(0xFF131C2C);
  static const Color borderSubtle = Color(0xFF1C2738);

  // Accents
  static const Color neonCyan = Color(0xFF00F5D4);
  static const Color neonCyanMuted = Color(0xFF00BFA5);
  static const Color quantumPurple = Color(0xFF7B2CBF);
  static const Color electricPurple = Color(0xFF9D4EDD);
  static const Color amberWarning = Color(0xFFF59E0B);
  static const Color emeraldGreen = Color(0xFF10B981);
  static const Color crimsonRed = Color(0xFFEF4444);

  // Typography Colors
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Legacy and convenience mappings
  static const Color bgDark = obsidianBg;
  static const Color bgObsidian = obsidianBg;
  static const Color surfaceDark = obsidianSurface;
  static const Color surfaceCard = obsidianCard;
  static const Color cardDark = obsidianCard;
  static const Color borderDark = borderSubtle;
  static const Color cyberRed = crimsonRed;
  static const Color neonGreen = emeraldGreen;

  /// Global fallback fonts for full CJK (Chinese / Japanese / Korean) support on Linux & Windows
  static const List<String> fontFallbacks = [
    'Microsoft YaHei',
    '微软雅黑',
    'Noto Sans CJK SC',
    'WenQuanYi Micro Hei',
    'sans-serif',
  ];

  /// High-precision tabular figures monospace text style for stable real-time metric rendering.
  static TextStyle mono({
    double fontSize = 13,
    Color color = textPrimary,
    FontWeight fontWeight = FontWeight.normal,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: fontFallbacks,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static ThemeData get themeData {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: obsidianBg,
      primaryColor: neonCyan,
      colorScheme: const ColorScheme.dark(
        primary: neonCyan,
        secondary: quantumPurple,
        surface: obsidianCard,
        error: crimsonRed,
      ),
      fontFamily: 'Roboto',
      fontFamilyFallback: fontFallbacks,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: obsidianSurface,
        labelStyle: const TextStyle(
          color: textSecondary,
          fontSize: 13,
          fontFamilyFallback: fontFallbacks,
        ),
        hintStyle: TextStyle(
          color: textMuted.withValues(alpha: 0.6),
          fontSize: 13,
          fontFamilyFallback: fontFallbacks,
        ),
        prefixIconColor: textMuted,
        suffixIconColor: textMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderSubtle, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderSubtle, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: neonCyan, width: 1.2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: neonCyan,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
            fontSize: 13,
            fontFamilyFallback: fontFallbacks,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: neonCyan,
          side: const BorderSide(color: borderSubtle, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
            fontSize: 13,
            fontFamilyFallback: fontFallbacks,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }
}
