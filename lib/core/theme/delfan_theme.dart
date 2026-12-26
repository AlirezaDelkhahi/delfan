import 'package:flutter/material.dart';

class DelfanColors {
  // Concept E: Obsidian Glass Hybrid palette
  static const Color canvas = Color(0xFF07090E);
  static const Color surface = Color(0xFF0D111A);
  static const Color card = Color(0xFF111623);
  static const Color cardElevated = Color(0xFF192033);
  static const Color border = Color(0x1EFFFFFF);
  static const Color glassSurface = Color(0xBA0E131F);
  static const Color glassSurfaceStrong = Color(0xD90E131F);
  static const Color glassHighlight = Color(0x14FFFFFF);
  static const Color glassBorder = Color(0x22FFFFFF);
  static const Color accentCyan = Color(0xFF38BDF8);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentCrimson = Color(0xFFE11D48);
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
}

class DelfanTheme {
  static ThemeData dark({required bool isPersian}) {
    final fontFamily = isPersian ? 'Vazirmatn' : 'Inter';
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: DelfanColors.canvas,
      canvasColor: DelfanColors.surface,
      cardColor: DelfanColors.card,
      dividerColor: DelfanColors.border,
      colorScheme: const ColorScheme.dark(
        primary: DelfanColors.accentAmber,
        onPrimary: Color(0xFF07090E),
        secondary: DelfanColors.accentCyan,
        onSecondary: Color(0xFF07090E),
        surface: DelfanColors.surface,
        onSurface: DelfanColors.textPrimary,
        error: DelfanColors.danger,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: fontFamily,
        bodyColor: DelfanColors.textPrimary,
        displayColor: DelfanColors.textPrimary,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          backgroundColor: const Color(0x0FFFFFFF),
          foregroundColor: DelfanColors.textPrimary,
          side: const BorderSide(color: DelfanColors.glassBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF101522),
        hintStyle: const TextStyle(color: DelfanColors.textMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: DelfanColors.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: DelfanColors.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: DelfanColors.accentCyan,
            width: 1.4,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0x10FFFFFF),
        selectedColor: const Color(0xFFF8FAFC).withValues(alpha: 0.16),
        side: const BorderSide(color: DelfanColors.glassBorder),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          color: DelfanColors.textPrimary,
          fontSize: 12.5,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF0F1420),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: DelfanColors.glassBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF141A29),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: DelfanColors.textPrimary,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: DelfanColors.glassBorder),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
