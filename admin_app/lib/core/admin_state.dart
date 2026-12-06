import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminColors {
  static const Color navy = Color(0xFF081430);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color gold = Color(0xFFF0B93A);
  static const Color emerald = Color(0xFF10B981);
  static const Color surfaceLight = Color(0xFFF3F6FB);
  static const Color surfaceDark = Color(0xFF071024);
}

class AdminState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.dark;
  Map<String, dynamic> adminUser = {};

  Future<void> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    isBangla = sp.getBool('ab_admin_bn') ?? true;
    final dark = sp.getBool('ab_admin_dark') ?? true;
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    isBangla = !isBangla;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('ab_admin_bn', isBangla);
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('ab_admin_dark', themeMode == ThemeMode.dark);
    notifyListeners();
  }

  String t(String bn, String en) => isBangla ? bn : en;

  String bdt(dynamic minor) {
    final val = (minor is num ? minor.toDouble() : double.tryParse('$minor') ?? 0) / 100.0;
    if (val == val.roundToDouble()) return '৳${val.toInt()}';
    return '৳${val.toStringAsFixed(2)}';
  }
}
