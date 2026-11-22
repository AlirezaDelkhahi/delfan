import 'package:flutter/material.dart';

class DelfanColors {
  static const Color canvas = Color(0xFF0B0D13);
  static const Color surface = Color(0xFF121621);
  static const Color card = Color(0xFF181E2C);
  static const Color cardElevated = Color(0xFF20283A);
  static const Color border = Color(0xFF263046);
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
        onPrimary: Color(0xFF0B0D13),
        secondary: DelfanColors.accentCrimson,
        onSecondary: Colors.white,
        surface: DelfanColors.surface,
        onSurface: DelfanColors.textPrimary,
        error: DelfanColors.danger,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: fontFamily,
        bodyColor: DelfanColors.textPrimary,
        displayColor: DelfanColors.textPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DelfanColors.card,
        hintStyle: const TextStyle(color: DelfanColors.textMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: DelfanColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: DelfanColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: DelfanColors.accentAmber,
            width: 1.5,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: DelfanColors.card,
        selectedColor: DelfanColors.accentAmber.withValues(alpha: 0.22),
        side: const BorderSide(color: DelfanColors.border),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          color: DelfanColors.textPrimary,
          fontSize: 13,
        ),
      ),
    );
  }
}
