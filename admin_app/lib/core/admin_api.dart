import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_state.dart';

class AdminApi {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://ab-telecom-api.onrender.com/api/v1',
  );

  late final Dio _dio;
  String? _token;
  String _deviceId = 'admin-device-01';

  AdminApi() {
    _dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 45),
      receiveTimeout: const Duration(seconds: 45),
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
    ));
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        if (_token != null && _token!.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $_token';
        }
        handler.next(options);
      },
    ));
  }

  Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    if (!kIsWeb) {
      final enc = await NativeAdminSecurity.readSecure('ab_admin_token');
      if (enc.isNotEmpty) {
        _token = enc;
      } else {
        final legacy = sp.getString('ab_admin_token') ?? '';
        if (legacy.isNotEmpty) {
          _token = legacy;
          await NativeAdminSecurity.saveSecure('ab_admin_token', legacy);
          await sp.remove('ab_admin_token');
        }
      }
    } else {
      _token = sp.getString('ab_admin_token');
    }
    String? dev = sp.getString('ab_admin_device_id');
    if (dev == null) {
      final rnd = Random();
      dev = 'ADMIN-${DateTime.now().millisecondsSinceEpoch}-${rnd.nextInt(99999)}';
      await sp.setString('ab_admin_device_id', dev);
    }
    _deviceId = dev;
  }

  bool get isLoggedIn => _token != null && _token!.isNotEmpty;
  String get token => _token ?? '';
  String get deviceId => _deviceId;

  Future<void> logout() async {
    _token = null;
    await NativeAdminSecurity.deleteSecure('ab_admin_token');
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ab_admin_token');
  }

  Future<String> logoutAllDevices() async {
    final res = await _dio.post('/auth/logout-all');
    await logout();
    return res.data['message']?.toString() ?? 'Logged out from all devices';
  }

  String extractError(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] != null) return d['message'].toString();
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        return 'সার্ভার চালু হচ্ছে... কয়েক সেকেন্ড পর আবার চেষ্টা করুন।';
      }
      return e.message ?? 'Network Error';
    }
    return e.toString();
  }

  Future<Map<String, dynamic>?> checkGithubRelease() async {
    try {
      final res = await Dio().get('https://api.github.com/repos/jahedhasanwww-cell/ab-telecom/releases/latest');
      if (res.data is Map) return Map<String, dynamic>.from(res.data);
    } catch (_) {}
    return null;
  }

  Future<bool> checkServerOnline() async {
    try {
      final res = await _dio.get('/health/readiness');
      return res.data is Map && res.data['status'] == 'READY';
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> login(String identifier, String password) async {
    final res = await _dio.post('/auth/login', data: {'identifier': identifier.trim(), 'password': password, 'requireAdmin': true, 'deviceId': _deviceId, 'deviceName': 'AB Telecom Admin Device'});
    final data = Map<String, dynamic>.from(res.data);
    if (data['user']?['role'] != 'ADMIN') throw Exception('শুধুমাত্র অ্যাডমিন অ্যাকাউন্ট দিয়ে লগইন করা যাবে');
    _token = data['accessToken'];
    if (!kIsWeb && await NativeAdminSecurity.saveSecure('ab_admin_token', _token!)) {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('ab_admin_token');
    } else {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('ab_admin_token', _token!);
    }
    return data;
  }

  Future<bool> verifyPin(String pin) async => (await _dio.post('/auth/verify-pin', data: {'pin': pin.trim()})).data['valid'] == true;
  Future<Map<String, dynamic>> getMe() async => Map<String, dynamic>.from((await _dio.get('/auth/me')).data);
  Future<void> updateAdminSecurity({bool? deviceLock}) async => _dio.patch('/auth/security', data: {if (deviceLock != null) 'deviceLock': deviceLock, 'deviceId': _deviceId});
  Future<String> updateOwnCredentials({required String currentPin, String? newPhone, String? newPassword, String? newPin}) async =>
      (await _dio.patch('/admin/profile/credentials', data: {'currentPin': currentPin, if (newPhone != null && newPhone.trim().isNotEmpty) 'newPhone': newPhone.trim(), if (newPassword != null && newPassword.isNotEmpty) 'newPassword': newPassword, if (newPin != null && newPin.trim().isNotEmpty) 'newPin': newPin.trim()})).data['message']?.toString() ?? 'Updated';

  Future<Map<String, dynamic>> getPendingAlertSummary() async => Map<String, dynamic>.from((await _dio.get('/admin/alerts/pending-summary')).data);
  Future<String> testTelegram(String botToken, String chatId) async => (await _dio.post('/admin/notifications/test-telegram', data: {'telegramBotToken': botToken.trim(), 'telegramChatId': chatId.trim()})).data['message']?.toString() ?? 'Sent';
  Future<Map<String, dynamic>> exportBackup() async => Map<String, dynamic>.from((await _dio.get('/admin/backup/export')).data);
  Future<Map<String, dynamic>> getProfitLossReport({String? from, String? to}) async =>
      Map<String, dynamic>.from((await _dio.get('/admin/reports/pnl', queryParameters: {if (from != null) 'from': from, if (to != null) 'to': to})).data);
  Future<String> sendBackupToTelegramNow() async => (await _dio.post('/admin/backup/send-telegram')).data['message']?.toString() ?? 'Sent!';
  Future<String> restoreBackup(Map<String, dynamic> backupData, String pin) async =>
      (await _dio.post('/admin/backup/restore', data: {'backup': backupData, 'pin': pin})).data['message']?.toString() ?? 'Restored!';

  Future<Map<String, dynamic>> getDashboard() async => Map<String, dynamic>.from((await _dio.get('/admin/dashboard')).data);
  Future<List<dynamic>> getServices() async => List<dynamic>.from((await _dio.get('/admin/services')).data['services'] ?? []);
  Future<void> updateService(String code, Map<String, dynamic> body) async => _dio.patch('/admin/services/$code', data: body);

  Future<List<dynamic>> getOperators() async => List<dynamic>.from((await _dio.get('/admin/operators')).data['operators'] ?? []);
  Future<void> createOperator(Map<String, dynamic> body) async => _dio.post('/admin/operators', data: body);
  Future<void> updateOperator(String id, Map<String, dynamic> body) async => _dio.patch('/admin/operators/$id', data: body);
  Future<void> deleteOperator(String id) async => _dio.delete('/admin/operators/$id');

  Future<List<dynamic>> getOffers({String? operatorId}) async => List<dynamic>.from((await _dio.get('/admin/offers', queryParameters: {if (operatorId != null) 'operatorId': operatorId})).data['offers'] ?? []);
  Future<void> createOffer(Map<String, dynamic> body) async => _dio.post('/admin/offers', data: body);
  Future<void> updateOffer(String id, Map<String, dynamic> body) async => _dio.patch('/admin/offers/$id', data: body);
  Future<void> deleteOffer(String id) async => _dio.delete('/admin/offers/$id');

  Future<List<dynamic>> getProducts() async => List<dynamic>.from((await _dio.get('/admin/shop/products')).data['products'] ?? []);
  Future<void> createProduct(Map<String, dynamic> body) async => _dio.post('/admin/shop/products', data: body);
  Future<void> updateProduct(String id, Map<String, dynamic> body) async => _dio.patch('/admin/shop/products/$id', data: body);
  Future<void> deleteProduct(String id) async => _dio.delete('/admin/shop/products/$id');

  Future<List<dynamic>> getOrders({String status = 'ALL', String type = 'ALL', String? from, String? to}) async =>
      List<dynamic>.from((await _dio.get('/admin/orders', queryParameters: {'status': status, 'type': type, if (from != null) 'from': from, if (to != null) 'to': to})).data['orders'] ?? []);
  Future<void> markProcessing(String id, String note) async => _dio.post('/admin/orders/$id/processing', data: {'note': note});
  Future<void> approveOrder(String id, String trnxNote, {String? receiptImage}) async =>
      _dio.post('/admin/orders/$id/approve', data: {'trnxNote': trnxNote, if (receiptImage != null && receiptImage.isNotEmpty) 'receiptImage': receiptImage});
  Future<void> cancelOrder(String id, String reason) async => _dio.post('/admin/orders/$id/cancel', data: {'reason': reason});

  Future<List<dynamic>> getAddBalanceRequests({String status = 'ALL', String? from, String? to}) async =>
      List<dynamic>.from((await _dio.get('/admin/add-balance-requests', queryParameters: {'status': status, if (from != null) 'from': from, if (to != null) 'to': to})).data['requests'] ?? []);
  Future<List<dynamic>> getAdminBalanceSends({String? from, String? to}) async =>
      List<dynamic>.from((await _dio.get('/admin/balance/sends', queryParameters: {if (from != null) 'from': from, if (to != null) 'to': to})).data['sends'] ?? []);
  Future<void> approveAddBalance(String id, String note, String pin) async => _dio.post('/admin/add-balance-requests/$id/approve', data: {'note': note, 'pin': pin});
  Future<void> cancelAddBalance(String id, String reason) async => _dio.post('/admin/add-balance-requests/$id/cancel', data: {'reason': reason});
  Future<String> adminSendBalance(String targetPhone, int amountMinor, String note, String pin) async =>
      (await _dio.post('/admin/balance/send', data: {'targetPhone': targetPhone, 'amountMinor': amountMinor, 'note': note, 'pin': pin})).data['message']?.toString() ?? 'Sent';

  Future<List<dynamic>> getMemberships() async => List<dynamic>.from((await _dio.get('/admin/memberships')).data['memberships'] ?? []);
  Future<void> updateMembership(String code, Map<String, dynamic> body) async => _dio.patch('/admin/memberships/$code', data: body);

  Future<List<dynamic>> getNotices() async => List<dynamic>.from((await _dio.get('/admin/notices')).data['notices'] ?? []);
  Future<void> createNotice(String title, String body) async => _dio.post('/admin/notices', data: {'title': title, 'body': body});
  Future<void> updateNotice(String id, Map<String, dynamic> body) async => _dio.patch('/admin/notices/$id', data: body);
  Future<void> deleteNotice(String id) async => _dio.delete('/admin/notices/$id');

  Future<Map<String, dynamic>> getSettings() async => Map<String, dynamic>.from((await _dio.get('/admin/settings')).data);
  Future<void> updateSetting(String key, Map<String, dynamic> body) async => _dio.patch('/admin/settings/$key', data: body);

  Future<List<dynamic>> getUsers() async => List<dynamic>.from((await _dio.get('/admin/users')).data['users'] ?? []);
  Future<Map<String, dynamic>> getUserHistory(String userId, {String? from, String? to}) async =>
      Map<String, dynamic>.from((await _dio.get('/admin/users/$userId/history', queryParameters: {if (from != null) 'from': from, if (to != null) 'to': to})).data);
  Future<void> createUser(Map<String, dynamic> body) async => _dio.post('/admin/users', data: body);
  Future<void> updateUser(String id, Map<String, dynamic> body) async => _dio.patch('/admin/users/$id', data: body);

  Future<List<dynamic>> getDevices() async => List<dynamic>.from((await _dio.get('/admin/devices')).data['devices'] ?? []);
  Future<List<dynamic>> getAuditLogs() async => List<dynamic>.from((await _dio.get('/admin/audit-logs')).data['logs'] ?? []);
}
