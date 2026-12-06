import 'dart:math';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://ab-telecom-api.onrender.com/api/v1',
  );

  late final Dio _dio;
  String? _token;
  String _deviceId = 'ab-device-01';

  ApiService() {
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
    _token = sp.getString('ab_user_token');
    String? dev = sp.getString('ab_device_id');
    if (dev == null) {
      final rnd = Random();
      dev = 'AB-${DateTime.now().millisecondsSinceEpoch}-${rnd.nextInt(99999)}';
      await sp.setString('ab_device_id', dev);
    }
    _deviceId = dev;
  }

  bool get isLoggedIn => _token != null && _token!.isNotEmpty;
  String get deviceId => _deviceId;

  Future<void> saveToken(String token) async {
    _token = token;
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ab_user_token', token);
  }

  Future<void> logout() async {
    _token = null;
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ab_user_token');
  }

  String extractError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        if (msg is List) return msg.join(', ');
        return msg.toString();
      }
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        return 'সার্ভার চালু হচ্ছে... কয়েক সেকেন্ড পর আবার চেষ্টা করুন।';
      }
      return e.message ?? 'নেটওয়ার্ক সমস্যা হয়েছে';
    }
    return e.toString();
  }

  Future<Map<String, dynamic>> login(String identifier, String password) async {
    final res = await _dio.post('/auth/login', data: {
      'identifier': identifier.trim(),
      'password': password,
      'deviceId': _deviceId,
      'deviceName': 'AB Telecom Android',
    });
    final data = Map<String, dynamic>.from(res.data);
    await saveToken(data['accessToken']);
    return data;
  }

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String phone,
    required String password,
    required String pin,
  }) async {
    final res = await _dio.post('/auth/register', data: {
      'fullName': fullName.trim(),
      'phone': phone.trim(),
      'password': password,
      'pin': pin.trim(),
    });
    final data = Map<String, dynamic>.from(res.data);
    await saveToken(data['accessToken']);
    return data;
  }

  Future<String> forgotPin(String phone) async {
    final res = await _dio.post('/auth/forgot-pin', data: {'phone': phone.trim()});
    return res.data['message']?.toString() ?? 'Request sent';
  }

  Future<Map<String, dynamic>> getPublicConfig() async {
    final res = await _dio.get('/config/public');
    return Map<String, dynamic>.from(res.data);
  }

  Future<List<dynamic>> getNotices() async {
    final res = await _dio.get('/notices');
    return List<dynamic>.from(res.data['notices'] ?? []);
  }

  Future<List<dynamic>> pollNotifications() async {
    final res = await _dio.get('/notifications/poll');
    return List<dynamic>.from(res.data['alerts'] ?? []);
  }

  Future<Map<String, dynamic>> getMyNotifications() async {
    final res = await _dio.get('/notifications/my');
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> getWalletSummary() async {
    final res = await _dio.get('/wallet/summary');
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> submitAddBalance({
    required String gateway,
    required String senderNumber,
    required int amountMinor,
    required String trxId,
  }) async {
    final res = await _dio.post('/wallet/add-balance', data: {
      'gateway': gateway,
      'senderNumber': senderNumber,
      'amountMinor': amountMinor,
      'trxId': trxId,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> transferBalance({
    required String recipientPhone,
    required int amountMinor,
    required String pin,
  }) async {
    final res = await _dio.post('/wallet/transfer', data: {
      'recipientPhone': recipientPhone,
      'amountMinor': amountMinor,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> withdrawCommission({
    required int coins,
    required String method,
    required String accountNumber,
    required String pin,
  }) async {
    final res = await _dio.post('/wallet/withdraw-commission', data: {
      'coins': coins,
      'method': method,
      'accountNumber': accountNumber,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> submitRecharge({
    required String operatorName,
    required String targetPhone,
    required int amountMinor,
    required String pin,
  }) async {
    final res = await _dio.post('/orders/recharge', data: {
      'operator': operatorName,
      'targetPhone': targetPhone,
      'amountMinor': amountMinor,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data['order']);
  }

  Future<Map<String, dynamic>> submitMbanking({
    required String provider,
    required String targetPhone,
    required int amountMinor,
    required String transferMode,
    required String pin,
  }) async {
    final res = await _dio.post('/orders/mbanking', data: {
      'provider': provider,
      'targetPhone': targetPhone,
      'amountMinor': amountMinor,
      'transferMode': transferMode,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data['order']);
  }

  Future<List<dynamic>> getOperators() async {
    final res = await _dio.get('/offers/operators');
    return List<dynamic>.from(res.data['operators'] ?? []);
  }

  Future<List<dynamic>> getOffers({String? operatorId, String? type, String? search}) async {
    final res = await _dio.get('/offers', queryParameters: {
      if (operatorId != null) 'operatorId': operatorId,
      if (type != null && type != 'All') 'type': type,
      if (search != null && search.isNotEmpty) 'search': search,
    });
    return List<dynamic>.from(res.data['offers'] ?? []);
  }

  Future<Map<String, dynamic>> buyOffer({
    required String offerId,
    required String targetPhone,
    required String pin,
  }) async {
    final res = await _dio.post('/orders/offer', data: {
      'offerId': offerId,
      'targetPhone': targetPhone,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data['order']);
  }

  Future<List<dynamic>> getShopProducts() async {
    final res = await _dio.get('/shop/products');
    return List<dynamic>.from(res.data['products'] ?? []);
  }

  Future<Map<String, dynamic>> buyShopProduct({
    required String productId,
    required int quantity,
    required String deliveryPhone,
    required String deliveryAddress,
    required String pin,
  }) async {
    final res = await _dio.post('/shop/orders', data: {
      'productId': productId,
      'quantity': quantity,
      'deliveryPhone': deliveryPhone,
      'deliveryAddress': deliveryAddress,
      'pin': pin,
    });
    return Map<String, dynamic>.from(res.data['order']);
  }

  Future<List<dynamic>> getShopHistory({String? from, String? to}) async {
    final res = await _dio.get('/shop/orders', queryParameters: {
      if (from != null) 'from': from,
      if (to != null) 'to': to,
    });
    return List<dynamic>.from(res.data['orders'] ?? []);
  }

  Future<List<dynamic>> getFullHistory({String type = 'ALL', String? from, String? to}) async {
    final res = await _dio.get('/orders/history', queryParameters: {
      'type': type,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
    });
    return List<dynamic>.from(res.data['history'] ?? []);
  }

  Future<String> upgradeMembership(String level, String pin) async {
    final res = await _dio.post('/membership/upgrade', data: {'level': level, 'pin': pin});
    return res.data['message']?.toString() ?? 'Upgraded';
  }

  Future<String> changePin(String oldPin, String newPin) async {
    final res = await _dio.post('/auth/change-pin', data: {'oldPin': oldPin, 'newPin': newPin});
    return res.data['message']?.toString() ?? 'PIN Updated';
  }

  Future<void> updateSecurity({bool? deviceLock, bool? twoStep}) async {
    await _dio.patch('/auth/security', data: {
      if (deviceLock != null) 'deviceLock': deviceLock,
      if (twoStep != null) 'twoStep': twoStep,
      'deviceId': _deviceId,
    });
  }

  Future<List<dynamic>> getDevices() async {
    final res = await _dio.get('/auth/devices');
    return List<dynamic>.from(res.data['devices'] ?? []);
  }
}
