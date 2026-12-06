import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

int toIntSafe(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().split('.').first) ?? fallback;
}

double toDoubleSafe(dynamic v, [double fallback = 0.0]) {
  if (v == null) return fallback;
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? fallback;
}

class NativeNotifier {
  static const MethodChannel _ch = MethodChannel('ab_telecom/notifications');

  static Future<void> requestPermission() async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('requestPermission');
    } catch (_) {}
  }

  static Future<void> show(String title, String body, {int? id}) async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('show', {
        'title': title,
        'body': body,
        'id': id ?? (DateTime.now().millisecondsSinceEpoch % 100000),
      });
    } catch (_) {}
  }
}

class AppState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.light;
  Map<String, dynamic> user = {};
  Map<String, dynamic> helpline = {};
  Map<String, dynamic> gateways = {};
  Map<String, dynamic> coinSettings = {'coinRateBdt': 1.0, 'minWithdrawCoins': 50};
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
    final val = toDoubleSafe(minor) / 100.0;
    if (val == val.roundToDouble()) return '৳${val.toInt()}';
    return '৳${val.toStringAsFixed(2)}';
  }

  void updateDashboard(Map<String, dynamic> summary, Map<String, dynamic> pub, List<dynamic> noticeList) {
    if (summary['user'] is Map) user = Map<String, dynamic>.from(summary['user']);
    if (summary['recentHistory'] is List) recentHistory = List<dynamic>.from(summary['recentHistory']);
    if (pub['helpline'] is Map) helpline = Map<String, dynamic>.from(pub['helpline']);
    if (pub['gateways'] is Map) gateways = Map<String, dynamic>.from(pub['gateways']);
    if (pub['coinSettings'] is Map) coinSettings = Map<String, dynamic>.from(pub['coinSettings']);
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
  static const Color surfaceLight = Color(0xFFF3F6FC);
  static const Color surfaceDark = Color(0xFF091224);
  static const Color cardDark = Color(0xFF13223D);

  static Color cardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? cardDark : Colors.white;

  static Color cardBorder(BuildContext context, [Color? tint]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tint != null) return tint.withAlpha(isDark ? 125 : 65);
    return isDark ? Colors.white.withAlpha(55) : const Color(0xFFD5DFEE);
  }
}
