import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.light;
  Map<String, dynamic> user = {};
  Map<String, dynamic> helpline = {};
  Map<String, dynamic> gateways = {};
  List<dynamic> services = [];
  List<dynamic> memberships = [];
  List<dynamic> recentHistory = [];
  List<dynamic> notices = [];
  bool noticeShownThisSession = false;

  Future<void> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    isBangla = sp.getBool('ab_is_bangla') ?? true;
    final dark = sp.getBool('ab_dark_mode') ?? false;
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    isBangla = !isBangla;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('ab_is_bangla', isBangla);
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('ab_dark_mode', themeMode == ThemeMode.dark);
    notifyListeners();
  }

  String t(String bn, String en) => isBangla ? bn : en;

  String formatBdt(dynamic minor) {
    final val = (minor is num ? minor.toDouble() : double.tryParse('$minor') ?? 0) / 100.0;
    if (val == val.roundToDouble()) return '৳${val.toInt()}';
    return '৳${val.toStringAsFixed(2)}';
  }

  void updateDashboard(Map<String, dynamic> summary, Map<String, dynamic> pub, List<dynamic> noticeList) {
    if (summary['user'] is Map) user = Map<String, dynamic>.from(summary['user']);
    if (summary['recentHistory'] is List) recentHistory = List<dynamic>.from(summary['recentHistory']);
    if (pub['helpline'] is Map) helpline = Map<String, dynamic>.from(pub['helpline']);
    if (pub['gateways'] is Map) gateways = Map<String, dynamic>.from(pub['gateways']);
    if (pub['services'] is List) services = List<dynamic>.from(pub['services']);
    if (pub['memberships'] is List) memberships = List<dynamic>.from(pub['memberships']);
    notices = noticeList;
    notifyListeners();
  }
}

class AppColors {
  static const Color primaryBlue = Color(0xFF0E49B5);
  static const Color royalBlue = Color(0xFF1565C0);
  static const Color emerald = Color(0xFF0EA66C);
  static const Color deepNavy = Color(0xFF0A1D3D);
  static const Color bkashPink = Color(0xFFE2136E);
  static const Color nagadOrange = Color(0xFFED6B19);
  static const Color surfaceLight = Color(0xFFF4F7FC);
  static const Color surfaceDark = Color(0xFF0B1426);
}
