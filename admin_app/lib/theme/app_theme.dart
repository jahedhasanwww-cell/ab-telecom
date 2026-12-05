import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AdminTheme {
  static const Color primaryDeep = Color(0xFF1A237E);
  static const Color positiveGreen = Color(0xFF1B8A5A);
  static const Color pendingAmber = Color(0xFFE68A00);
  static const Color rejectedRed = Color(0xFFD32F2F);

  static TextTheme _textTheme(TextTheme base, Locale locale) {
    return locale.languageCode == 'bn'
        ? GoogleFonts.notoSansBengaliTextTheme(base)
        : GoogleFonts.poppinsTextTheme(base);
  }

  static ThemeData light(Locale locale) {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: primaryDeep, brightness: Brightness.light),
      scaffoldBackgroundColor: const Color(0xFFF4F6FA),
      textTheme: _textTheme(base.textTheme, locale),
    );
  }

  static ThemeData dark(Locale locale) {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5C6BC0), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xFF0E1322),
      textTheme: _textTheme(base.textTheme, locale),
    );
  }
}
