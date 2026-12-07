import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kAdminVersion = String.fromEnvironment('APP_VERSION', defaultValue: '5.0.0');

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

bool isNewerVersion(String latest, String current) {
  final a = latest.replaceAll(RegExp(r'[^0-9.]'), '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final b = current.replaceAll(RegExp(r'[^0-9.]'), '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final maxLen = a.length > b.length ? a.length : b.length;
  for (int i = 0; i < maxLen; i++) {
    final va = i < a.length ? a[i] : 0;
    final vb = i < b.length ? b[i] : 0;
    if (va > vb) return true;
    if (va < vb) return false;
  }
  return false;
}

Future<String?> pickImageAsDataUri(ImageSource source) async {
  try {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: source, maxWidth: 960, maxHeight: 960, imageQuality: 72);
    if (xfile == null) return null;
    final bytes = await xfile.readAsBytes();
    final b64 = base64Encode(bytes);
    return 'data:image/jpeg;base64,$b64';
  } catch (_) {
    return null;
  }
}

Widget buildAdminDynamicImage(String source, {BoxFit fit = BoxFit.cover, Widget? fallback}) {
  final fb = fallback ?? const Icon(Icons.image_outlined, size: 36, color: Colors.grey);
  final s = source.trim();
  if (s.isEmpty) return fb;
  if (s.startsWith('data:image')) {
    try {
      final comma = s.indexOf(',');
      if (comma != -1) {
        final Uint8List bytes = base64Decode(s.substring(comma + 1));
        return Image.memory(bytes, fit: fit, errorBuilder: (_, __, ___) => fb);
      }
    } catch (_) {
      return fb;
    }
  }
  return Image.network(s, fit: fit, errorBuilder: (_, __, ___) => fb);
}

class NativeAdminNotifier {
  static const MethodChannel _ch = MethodChannel('ab_telecom/notifications');

  static Future<void> requestPermission() async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('requestPermission'); } catch (_) {}
  }

  static Future<bool> hasPermission() async {
    if (kIsWeb) return true;
    try { return (await _ch.invokeMethod('hasPermission')) == true; } catch (_) { return false; }
  }

  static Future<void> show(String title, String body, {int? id}) async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('show', {'title': title, 'body': body, 'id': id ?? (DateTime.now().millisecondsSinceEpoch % 100000)}); } catch (_) {}
  }

  static Future<bool> startBackgroundService(String apiUrl, String token) async {
    if (kIsWeb) return false;
    try { return (await _ch.invokeMethod('startBackgroundService', {'apiUrl': apiUrl, 'token': token, 'role': 'admin'})) == true; } catch (_) { return false; }
  }

  static Future<void> stopBackgroundService() async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('stopBackgroundService'); } catch (_) {}
  }

  static Future<bool> isBackgroundRunning() async {
    if (kIsWeb) return false;
    try { return (await _ch.invokeMethod('isBackgroundRunning')) == true; } catch (_) { return false; }
  }
}

class NativeAdminUpdater {
  static const MethodChannel _ch = MethodChannel('ab_telecom/updater');

  static void listen(void Function(String status, int progress, String message) onEvent) {
    if (kIsWeb) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onUpdateEvent' && call.arguments is Map) {
        final m = Map<String, dynamic>.from(call.arguments as Map);
        onEvent(m['status']?.toString() ?? '', toIntSafe(m['progress']), m['message']?.toString() ?? '');
      }
    });
  }

  static void clearListener() {
    if (kIsWeb) return;
    _ch.setMethodCallHandler(null);
  }

  static Future<void> downloadAndInstallApk(String url, String fileName) async {
    if (kIsWeb) return;
    await _ch.invokeMethod('downloadAndInstallApk', {'url': url, 'fileName': fileName});
  }

  static Future<String?> saveBackupFile(String fileName, String content) async {
    if (kIsWeb) return null;
    try {
      final res = await _ch.invokeMethod('saveBackupFile', {'fileName': fileName, 'content': content});
      return res?.toString();
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickBackupFile() async {
    if (kIsWeb) return null;
    try {
      final res = await _ch.invokeMethod('pickBackupFile');
      final text = res?.toString() ?? '';
      return text.isNotEmpty ? text : null;
    } catch (_) {
      return null;
    }
  }
}

class AdminColors {
  static const Color navy = Color(0xFF0A2264);
  static const Color brightBlue = Color(0xFF154FE0);
  static const Color cyan = Color(0xFF06B6D4);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color gold = Color(0xFFF5B82E);
  static const Color emerald = Color(0xFF0BB57D);
  static const Color surfaceLight = Color(0xFFF1F5FB);
  static const Color surfaceDark = Color(0xFF070F22);
  static const Color cardDark = Color(0xFF111E38);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF091D54), Color(0xFF154FE0), Color(0xFF0E7490)],
  );

  static Color cardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? cardDark : Colors.white;

  static Color cardBorder(BuildContext context, [Color? tint]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tint != null) return tint.withAlpha(isDark ? 125 : 70);
    return isDark ? Colors.white.withAlpha(42) : const Color(0xFFD5DFEE);
  }
}

class AdminState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.dark;
  int autoLockMinutes = 0;
  bool bgAlertsEnabled = true;
  Map<String, dynamic> adminUser = {};

  Future<void> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    isBangla = sp.getBool('ab_admin_bn') ?? true;
    final dark = sp.getBool('ab_admin_dark') ?? true;
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    autoLockMinutes = sp.getInt('ab_admin_lock_mins') ?? 0;
    bgAlertsEnabled = sp.getBool('ab_admin_bg_alerts') ?? true;
    notifyListeners();
  }

  Future<void> setAutoLockMinutes(int mins) async {
    autoLockMinutes = mins;
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('ab_admin_lock_mins', mins);
    notifyListeners();
  }

  Future<void> setBgAlertsEnabled(bool val) async {
    bgAlertsEnabled = val;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('ab_admin_bg_alerts', val);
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
    final neg = val < 0;
    final absVal = val.abs();
    final numStr = absVal == absVal.roundToDouble() ? '${absVal.toInt()}' : absVal.toStringAsFixed(2);
    return neg ? '-৳$numStr' : '৳$numStr';
  }
}
