import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kAppVersion = String.fromEnvironment('APP_VERSION', defaultValue: '7.0.0');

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


String formatDhakaTime(dynamic raw) {
  final s = raw?.toString().trim() ?? '';
  if (s.isEmpty) return '';
  try {
    final dt = DateTime.parse(s).toUtc().add(const Duration(hours: 6));
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    int h = dt.hour;
    final ampm = h >= 12 ? 'PM' : 'AM';
    h = h % 12;
    if (h == 0) h = 12;
    final hh = h.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/$yyyy $hh:$min $ampm';
  } catch (_) {
    return s.replaceFirst('T', ' ').split('.').first;
  }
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


class NativeSecurity {
  static const MethodChannel _ch = MethodChannel('ab_telecom/security');

  static Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('setSecureScreen', {'enabled': enabled}); } catch (_) {}
  }

  static Future<bool> saveSecure(String key, String value) async {
    if (kIsWeb) return false;
    try { return (await _ch.invokeMethod('saveSecure', {'key': key, 'value': value})) == true; } catch (_) { return false; }
  }

  static Future<String> readSecure(String key) async {
    if (kIsWeb) return '';
    try { return (await _ch.invokeMethod('readSecure', {'key': key}))?.toString() ?? ''; } catch (_) { return ''; }
  }

  static Future<void> deleteSecure(String key) async {
    if (kIsWeb) return;
    try { await _ch.invokeMethod('deleteSecure', {'key': key}); } catch (_) {}
  }

  static Future<bool> canBiometric() async {
    if (kIsWeb) return false;
    try { return (await _ch.invokeMethod('canBiometric')) == true; } catch (_) { return false; }
  }

  static Future<bool> authenticateBiometric({String title = 'AB Telecom', String subtitle = 'ফিঙ্গারপ্রিন্ট বা ফেস লক দিয়ে যাচাই করুন'}) async {
    if (kIsWeb) return false;
    try { return (await _ch.invokeMethod('authenticateBiometric', {'title': title, 'subtitle': subtitle})) == true; } catch (_) { return false; }
  }
}

class NativeUpdater {
  static const MethodChannel _ch = MethodChannel('ab_telecom/updater');

  static void listen(void Function(String status, int progress, String message) onEvent) {
    if (kIsWeb) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onUpdateEvent' && call.arguments is Map) {
        final m = Map<String, dynamic>.from(call.arguments as Map);
        onEvent(
          m['status']?.toString() ?? '',
          toIntSafe(m['progress']),
          m['message']?.toString() ?? '',
        );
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
  bool maintenanceMode = false;
  String maintenanceMessage = '';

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
    maintenanceMode = pub['maintenanceMode'] == true;
    maintenanceMessage = pub['maintenanceMessage']?.toString() ?? '';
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
  static const Color primaryBlue = Color(0xFF1546C8);
  static const Color royalBlue = Color(0xFF2563EB);
  static const Color emerald = Color(0xFF0BB57D);
  static const Color deepNavy = Color(0xFF0A1F5C);
  static const Color bkashPink = Color(0xFFE2136E);
  static const Color nagadOrange = Color(0xFFF36B1C);
  static const Color gold = Color(0xFFF5B82E);
  static const Color surfaceLight = Color(0xFFF1F5FB);
  static const Color surfaceDark = Color(0xFF070E1E);
  static const Color cardDark = Color(0xFF111D35);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF091B52), Color(0xFF1546C8), Color(0xFF0E7A8A)],
  );

  static const LinearGradient balanceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A1D56), Color(0xFF1749CF), Color(0xFF0AA878)],
  );

  static const LinearGradient minusGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5D0E1B), Color(0xFFB71C1C), Color(0xFF1E3A8A)],
  );

  static Color cardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? cardDark : Colors.white;

  static Color cardBorder(BuildContext context, [Color? tint]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tint != null) return tint.withAlpha(isDark ? 120 : 60);
    return isDark ? Colors.white.withAlpha(42) : const Color(0xFFD6E0F0);
  }
}
