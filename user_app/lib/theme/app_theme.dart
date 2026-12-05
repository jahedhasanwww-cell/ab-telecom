import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Fintech Trust & Stability Color Palette
  static const Color primaryNavy = Color(0xFF1A237E);
  static const Color primaryIndigo = Color(0xFF3949AB);
  static const Color accentPurple = Color(0xFF5E35B1);

  // Semantic Status Colors
  static const Color positiveGreen = Color(0xFF1B8A5A);
  static const Color pendingAmber = Color(0xFFE68A00);
  static const Color rejectedRed = Color(0xFFD32F2F);

  static TextTheme _buildTextTheme(TextTheme base, Locale locale) {
    if (locale.languageCode == 'bn') {
      return GoogleFonts.notoSansBengaliTextTheme(base);
    }
    return GoogleFonts.interTextTheme(base);
  }

  static ThemeData lightTheme(Locale locale) {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryNavy,
        primary: primaryNavy,
        secondary: positiveGreen,
        error: rejectedRed,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: const Color(0xFFF5F7FB),
      cardColor: Colors.white,
      textTheme: _buildTextTheme(base.textTheme, locale),
      appBarTheme: const AppBarTheme(
        backgroundColor: primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ThemeData darkTheme(Locale locale) {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryIndigo,
        primary: const Color(0xFF7986CB),
        secondary: const Color(0xFF4CAF50),
        error: const Color(0xFFEF5350),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF0F1424),
      cardColor: const Color(0xFF1B233D),
      textTheme: _buildTextTheme(base.textTheme, locale),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF161D33),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1B233D),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
