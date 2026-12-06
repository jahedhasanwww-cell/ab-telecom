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

class NativeAdminNotifier {
  static const MethodChannel _ch = MethodChannel('ab_telecom/notifications');

  static Future<void> requestPermission() async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('requestPermission');
    } catch (_) {}
  }

  static Future<bool> hasPermission() async {
    if (kIsWeb) return true;
    try {
      final res = await _ch.invokeMethod('hasPermission');
      return res == true;
    } catch (_) {
      return false;
    }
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

class AdminColors {
  static const Color navy = Color(0xFF081430);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color gold = Color(0xFFF0B93A);
  static const Color emerald = Color(0xFF10B981);
  static const Color surfaceLight = Color(0xFFF3F6FB);
  static const Color surfaceDark = Color(0xFF071024);
  static const Color cardDark = Color(0xFF101D38);

  static Color cardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? cardDark : Colors.white;

  static Color cardBorder(BuildContext context, [Color? tint]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tint != null) return tint.withAlpha(isDark ? 120 : 75);
    return isDark ? Colors.white.withAlpha(50) : const Color(0xFFD0DBEC);
  }
}

class AdminState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.dark;
  int autoLockMinutes = 0; // 0 = Off (no instant lock on minimize!), or 5, 15, 30
  Map<String, dynamic> adminUser = {};

  Future<void> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    isBangla = sp.getBool('ab_admin_bn') ?? true;
    final dark = sp.getBool('ab_admin_dark') ?? true;
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    autoLockMinutes = sp.getInt('ab_admin_lock_mins') ?? 0;
    notifyListeners();
  }

  Future<void> setAutoLockMinutes(int mins) async {
    autoLockMinutes = mins;
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('ab_admin_lock_mins', mins);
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
    final val = toDoubleSafe(minor) / 100.0;
    if (val == val.roundToDouble()) return '৳${val.toInt()}';
    return '৳${val.toStringAsFixed(2)}';
  }
}
