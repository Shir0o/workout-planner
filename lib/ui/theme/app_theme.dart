import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Backgrounds & Surfaces
  static const Color background = Color(0xFF0D0E0B);
  static const Color surface1 = Color(0xFF151613);
  static const Color surface2 = Color(0xFF1A1B18);
  static const Color surface3 = Color(0xFF22231F);
  static const Color surfaceHighlight = Color(0xFF2E2F2A);

  // Borders & Lines
  static const Color borderLight = Color(0xFF22231F);
  static const Color borderMedium = Color(0xFF3A3B36);

  // Text
  static const Color textPrimary = Color(0xFFF2F2EC);
  static const Color textMuted = Color(0xFF9A9B92);
  static const Color textSubtle = Color(0xFF6A6B63);
  static const Color textDark = Color(0xFF0D0E0B);

  // Primary / AI Accent: Lime
  static const Color primaryLime = Color(0xFFC8F25A);
  static const Color aiCardBg = Color(0xFF1C2310);
  static const Color aiCardBorder = Color(0xFF3A4A1C);

  // Coaching Tips / Guardrails: Amber
  static const Color coachingAmber = Color(0xFFF2B84B);
  static const Color amberCardBg = Color(0xFF221D10);
  static const Color amberCardBorder = Color(0xFF4A3D1C);
  static const Color amberCardText = Color(0xFFEADFC4);
  static const Color coachingCardBg = amberCardBg;
  static const Color coachingCardBorder = amberCardBorder;

  // Badge Backgrounds
  static const Color badgeStrBg = Color(0xFFF2F2EC);
  static const Color badgeStrText = Color(0xFF0D0E0B);
  static const Color badgeHypBg = Color(0xFF2E2F2A);
  static const Color badgeHypText = Color(0xFFF2F2EC);
  static const Color badgeRotBg = Color(0xFFC8F25A);
  static const Color badgeRotText = Color(0xFF0D0E0B);
  // Danger / Irreversible Actions (Turn 12)
  static const Color dangerRed = Color(0xFFF2765A);
  static const Color dangerBg = Color(0xFF2A1611);

  // Coach System (Turn 8: neutral grey cards, not lime or amber)
  static const Color neutralGrey = Color(0xFF8A8B85);
  static const Color coachCardBg = Color(0xFF151613);
  static const Color coachCardBorder = Color(0xFF3A3B36);
}

class AppTypography {
  AppTypography._();

  static const _displayFamily = 'Archivo';
  static const _monoFamily = 'JetBrainsMono';

  /// Display font: Archivo (bundled in assets/fonts; runtime fetch is off)
  static TextStyle display({
    double fontSize = 56,
    FontWeight fontWeight = FontWeight.w800,
    Color color = AppColors.textPrimary,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: _displayFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Body / Section title font: Archivo (bundled in assets/fonts)
  static TextStyle body({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w600,
    Color color = AppColors.textPrimary,
    double? height,
  }) {
    return TextStyle(
      fontFamily: _displayFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  /// Mono font for numbers, metadata, labels, tags: JetBrains Mono (bundled)
  static TextStyle mono({
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w500,
    Color color = AppColors.textMuted,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: _monoFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        surface: AppColors.surface1,
        primary: AppColors.primaryLime,
        onPrimary: AppColors.textDark,
        onSurface: AppColors.textPrimary,
      ),
      textTheme: TextTheme(
        displayLarge: AppTypography.display(fontSize: 56),
        displayMedium: AppTypography.display(fontSize: 44),
        titleLarge: AppTypography.body(
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: AppTypography.body(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: AppTypography.body(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: AppTypography.mono(fontSize: 12),
        labelSmall: AppTypography.mono(fontSize: 10.5, letterSpacing: 0.06),
      ),
    );
  }
}
