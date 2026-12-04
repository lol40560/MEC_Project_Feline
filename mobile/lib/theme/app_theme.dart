import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // Surfaces & neutrals (warm cream canvas, subtle sand tints, soft brown shadows)
  static const Color background = Color(0xFFFAF8F4);
  static const Color card = Color(0xFFFFFFFF);
  static const Color subtle = Color(0xFFF4EFE6);
  static const Color border = Color(0xFFEAE4DA);
  static const Color gridLine = Color(0xFFEFECE6);
  static const Color shadow = Color(0x123D3126);

  // Typography hierarchy
  static const Color textPrimary = Color(0xFF2C2825);
  static const Color textSecondary = Color(0xFF6E6860);
  static const Color textTertiary = Color(0xFF9C948A);

  // Primary accent: Warm sage / emerald
  static const Color sage = Color(0xFF3FA36C);
  static const Color sageDark = Color(0xFF2E7D52);
  static const Color sageSoft = Color(0xFFEBF5EE);

  // Secondary accent: Warm apricot / terracotta harmonizing with Mochi
  static const Color apricot = Color(0xFFE88D4F);
  static const Color apricotDark = Color(0xFFB86228);
  static const Color apricotSoft = Color(0xFFFDF1E7);

  // Semantic status & metric colors
  static const Color amber = Color(0xFFD99536);
  static const Color amberDark = Color(0xFF9A6316);
  static const Color amberSoft = Color(0xFFFDF4E3);

  static const Color coral = Color(0xFFDF6458);
  static const Color coralDark = Color(0xFFB03F35);
  static const Color coralSoft = Color(0xFFFDECEB);

  static const Color waterTeal = Color(0xFF4A90A4);
  static const Color waterTealDark = Color(0xFF2E6A7D);
  static const Color waterTealSoft = Color(0xFFE9F3F6);

  static const Color nightSlate = Color(0xFF6E7699);
  static const Color nightSlateSoft = Color(0xFFEFF0F7);

  static const Color violet = Color(0xFF7B6BA8);
  static const Color violetDark = Color(0xFF554582);
  static const Color violetSoft = Color(0xFFF1EEF8);

  // Mascot accents
  static const Color catOutline = Color(0xFF5C341E);
  static const Color catBlush = Color(0xFFF5B2AA);
  static const Color catPink = Color(0xFFEDA39D);
  static const Color catCushion = Color(0xFFEFE6D8);

  static Color statusAccent(String status) {
    switch (status) {
      case 'CRITICAL':
        return coral;
      case 'WARNING':
        return amber;
      default:
        return sage;
    }
  }
}

class AppTheme {
  static const TextStyle tabularStyle = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle displayFont({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w800,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.nunito(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? AppColors.textPrimary,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AppColors.sage,
      onPrimary: Colors.white,
      secondary: AppColors.apricot,
      onSecondary: Colors.white,
      error: AppColors.coral,
      onError: Colors.white,
      surface: AppColors.card,
      onSurface: AppColors.textPrimary,
      outline: AppColors.border,
    );

    final baseTextTheme = ThemeData.light().textTheme;
    final bodyFontFamily = GoogleFonts.plusJakartaSans().fontFamily;
    final bodyTheme = baseTextTheme.apply(
      fontFamily: bodyFontFamily,
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: bodyFontFamily,
      textTheme: bodyTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.gridLine,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.card,
        indicatorColor: AppColors.sageSoft,
        elevation: 0,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.sageDark : AppColors.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? AppColors.sageDark : AppColors.textSecondary,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.background,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.sage, width: 1.8),
        ),
        labelStyle: const TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.textPrimary,
        contentTextStyle: const TextStyle(
          color: AppColors.background,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
