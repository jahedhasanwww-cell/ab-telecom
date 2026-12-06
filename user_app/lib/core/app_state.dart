import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kAppVersion = '4.0.0';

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

bool isValidElevenDigitPhone(String raw) => RegExp(r'^\d{11}$').hasMatch(raw.trim());

List<TextInputFormatter> phoneInputFormatters() => [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(11),
    ];

class NativeNotifier {
  static const MethodChannel _ch = MethodChannel('ab_telecom/notifications');

  static Future<void> requestPermission() async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('requestPermission'); } catch (_) {}
  }

  static Future<void> show(String title, String body, {int? id}) async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('show', {'title': title, 'body': body, 'id': id ?? (DateTime.now().millisecondsSinceEpoch % 100000)});
    } catch (_) {}
  }

  static Future<bool> startBackgroundService(String apiUrl, String token) async {
    if (kIsWeb) return false;
    try {
      final res = await _ch.invokeMethod('startBackgroundService', {'apiUrl': apiUrl, 'token': token, 'role': 'user'});
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopBackgroundService() async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('stopBackgroundService'); } catch (_) {}
  }
}

Widget buildDynamicImage(String source, {BoxFit fit = BoxFit.cover, Widget? fallback}) {
  final fb = fallback ?? const Icon(Icons.image_not_supported_outlined, size: 42, color: Colors.grey);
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

class AppState extends ChangeNotifier {
  bool isBangla = true;
  ThemeMode themeMode = ThemeMode.light;
  Map<String, dynamic> user = {};
  Map<String, dynamic> helpline = {};
  Map<String, dynamic> gateways = {};
  Map<String, dynamic> coinSettings = {'coinRateBdt': 1.0, 'minWithdrawCoins': 50};
  Map<String, dynamic> branding = {'appName': 'AB Telecom', 'logoUrl': ''};
  Map<String, dynamic> appUpdate = {'latestVersion': kAppVersion, 'userApkUrl': '', 'releaseNotes': ''};
  List<dynamic> services = [];
  List<dynamic> memberships = [];
  List<dynamic> recentHistory = [];
  List<dynamic> notices = [];
  bool noticeShownThisSession = false;

  String get appName {
    final n = branding['appName']?.toString().trim() ?? '';
    return n.isNotEmpty ? n : 'AB Telecom';
  }

  String get brandLogoUrl => branding['logoUrl']?.toString().trim() ?? '';

  Future<void> loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    isBangla = sp.getBool('ab_is_bangla') ?? true;
    final dark = sp.getBool('ab_dark_mode') ?? false;
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    final cachedName = sp.getString('ab_brand_name');
    final cachedLogo = sp.getString('ab_brand_logo');
    if (cachedName != null && cachedName.isNotEmpty) branding['appName'] = cachedName;
    if (cachedLogo != null) branding['logoUrl'] = cachedLogo;
    notifyListeners();
  }

  Future<void> saveBrandingCache() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ab_brand_name', appName);
    await sp.setString('ab_brand_logo', brandLogoUrl);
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
    final neg = val < 0;
    final absVal = val.abs();
    final numStr = absVal == absVal.roundToDouble() ? '${absVal.toInt()}' : absVal.toStringAsFixed(2);
    return neg ? '-৳$numStr' : '৳$numStr';
  }

  void updatePublic(Map<String, dynamic> pub) {
    if (pub['helpline'] is Map) helpline = Map<String, dynamic>.from(pub['helpline']);
    if (pub['gateways'] is Map) gateways = Map<String, dynamic>.from(pub['gateways']);
    if (pub['coinSettings'] is Map) coinSettings = Map<String, dynamic>.from(pub['coinSettings']);
    if (pub['branding'] is Map) {
      branding = Map<String, dynamic>.from(pub['branding']);
      saveBrandingCache();
    }
    if (pub['appUpdate'] is Map) appUpdate = Map<String, dynamic>.from(pub['appUpdate']);
    if (pub['services'] is List) services = List<dynamic>.from(pub['services']);
    if (pub['memberships'] is List) memberships = List<dynamic>.from(pub['memberships']);
    notifyListeners();
  }

  void updateDashboard(Map<String, dynamic> summary, Map<String, dynamic> pub, List<dynamic> noticeList) {
    if (summary['user'] is Map) user = Map<String, dynamic>.from(summary['user']);
    if (summary['recentHistory'] is List) recentHistory = List<dynamic>.from(summary['recentHistory']);
    updatePublic(pub);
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
