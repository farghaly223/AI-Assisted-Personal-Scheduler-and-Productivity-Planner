import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─────────────────────────────────────────────
//  Colour palette
// ─────────────────────────────────────────────
abstract final class AppColors {
  // Primary
  static const Color deepNavy = Color(0xFF172B4D);
  static const Color darkTeal = Color(0xFF1F7A71);
  static const Color teal = Color(0xFF2D9C91);

  // Backgrounds
  static const Color softBackground = Color(0xFFF5F7FA);
  static const Color white = Color(0xFFFFFFFF);

  // Text
  static const Color mutedText = Color(0xFF5A6B85);
  static const Color textOnNavy = Color(0xFFC8D2E6);

  // Borders & dividers
  static const Color inputBorder = Color(0xFF8A97AD);
  static const Color divider = Color(0xFFD8DFEA);
  static const Color progressTrack = Color(0xFFDCE3EE);

  // Accent / highlight
  static const Color warmAmber = Color(0xFFF2B866);
  static const Color lightMint = Color(0xFFE8F5F2);
  static const Color softCoral = Color(0xFFD85C63);
  static const Color amberTint = Color(0xFFFCEFD9);
  static const Color coralTint = Color(0xFFFBE4E5);
  static const Color coralDark = Color(0xFF7A262C);
}

// ─────────────────────────────────────────────
//  Border-radius tokens
// ─────────────────────────────────────────────
abstract final class AppRadii {
  /// Text inputs & buttons
  static const double input = 12.0;

  /// Rounded header bottom / cards
  static const double headerBottom = 24.0;
  static const double card = 20.0;
}

// ─────────────────────────────────────────────
//  8-point spacing grid
// ─────────────────────────────────────────────
abstract final class AppSpacing {
  static const double xs = 8.0;
  static const double sm = 16.0;
  static const double md = 24.0;
  static const double lg = 32.0;
}

// ─────────────────────────────────────────────
//  Theme
// ─────────────────────────────────────────────
abstract final class AppTheme {
  static ThemeData get light {
    final String? headingFont = GoogleFonts.sora().fontFamily;
    final String? bodyFont = GoogleFonts.inter().fontFamily;

    final TextTheme customTextTheme = TextTheme(
      // Display / heading → Sora
      displayLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: AppColors.white,
      ),
      displayMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppColors.white,
      ),
      displaySmall: TextStyle(
        fontFamily: headingFont,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.white,
      ),
      headlineLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: AppColors.white,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.white,
      ),
      headlineSmall: TextStyle(
        fontFamily: headingFont,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.white,
      ),
      // Body / labels / inputs / buttons → Inter
      bodyLarge: TextStyle(
        fontFamily: bodyFont,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: AppColors.deepNavy,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFont,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: AppColors.deepNavy,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFont,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: AppColors.mutedText,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFont,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.white,
      ),
      labelMedium: TextStyle(
        fontFamily: bodyFont,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.mutedText,
      ),
      labelSmall: TextStyle(
        fontFamily: bodyFont,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.mutedText,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.softBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.darkTeal,
        primary: AppColors.darkTeal,
        onPrimary: AppColors.white,
        surface: AppColors.softBackground,
        onSurface: AppColors.deepNavy,
      ),
      textTheme: customTextTheme,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.darkTeal, width: 1.5),
        ),
        hintStyle: TextStyle(
          fontFamily: bodyFont,
          fontSize: 15,
          color: AppColors.mutedText,
          fontWeight: FontWeight.w400,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkTeal,
          foregroundColor: AppColors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.input),
          ),
          textStyle: TextStyle(
            fontFamily: bodyFont,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.deepNavy,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.input),
          ),
          side: const BorderSide(color: AppColors.inputBorder),
          textStyle: TextStyle(
            fontFamily: bodyFont,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          elevation: 0,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.darkTeal;
          return AppColors.white;
        }),
        checkColor: WidgetStateProperty.all(AppColors.white),
        side: const BorderSide(color: AppColors.inputBorder, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}