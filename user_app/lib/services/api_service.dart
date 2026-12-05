import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';
import '../models/wallet_models.dart';

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/api/v1',
  );

  final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Uuid _uuid = const Uuid();

  ApiService()
      : _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 15),
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: 'access_token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          options.headers['x-correlation-id'] = _uuid.v4();
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401) {
            final refreshed = await _tryRefreshToken();
            if (refreshed) {
              final token = await _storage.read(key: 'access_token');
              error.requestOptions.headers['Authorization'] = 'Bearer $token';
              final clone = await _dio.fetch(error.requestOptions);
              return handler.resolve(clone);
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  Future<bool> _tryRefreshToken() async {
    final refreshToken = await _storage.read(key: 'refresh_token');
    if (refreshToken == null) return false;
    try {
      final res = await Dio(BaseOptions(baseUrl: baseUrl)).post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      await _storage.write(key: 'access_token', value: res.data['accessToken']);
      await _storage.write(key: 'refresh_token', value: res.data['refreshToken']);
      return true;
    } catch (_) {
      await logout();
      return false;
    }
  }

  Future<bool> hasSession() async {
    final token = await _storage.read(key: 'access_token');
    return token != null && token.isNotEmpty;
  }

  Future<String?> getUserId() => _storage.read(key: 'user_id');

  Future<Map<String, dynamic>> login(String email, String password) async {
    final res = await _dio.post('/auth/login', data: {
      'email': email.trim(),
      'password': password,
    });
    await _saveSession(res.data);
    return res.data;
  }

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
  }) async {
    final res = await _dio.post('/auth/register', data: {
      'fullName': fullName.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'password': password,
    });
    await _saveSession(res.data);
    return res.data;
  }

  Future<void> _saveSession(Map<String, dynamic> data) async {
    await _storage.write(key: 'access_token', value: data['accessToken']);
    await _storage.write(key: 'refresh_token', value: data['refreshToken']);
    if (data['user']?['id'] != null) {
      await _storage.write(key: 'user_id', value: data['user']['id']);
    }
  }

  Future<void> updateFcmToken(String fcmToken) async {
    await _dio.post('/auth/fcm-token', data: {'fcmToken': fcmToken});
  }

  Future<WalletBalance> getBalance() async {
    final res = await _dio.get('/wallet/balance');
    return WalletBalance.fromJson(res.data);
  }

  Future<List<TransactionItem>> getHistory() async {
    final res = await _dio.get('/wallet/history');
    return (res.data as List)
        .map((e) => TransactionItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TransactionItem> createTransferRequest({
    required String idempotencyKey,
    required String recipientName,
    required String recipientPhone,
    required int amountMinor,
    String? note,
  }) async {
    final res = await _dio.post('/wallet/requests', data: {
      'idempotencyKey': idempotencyKey,
      'recipientName': recipientName.trim(),
      'recipientPhone': recipientPhone.trim(),
      'amountMinor': amountMinor,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return TransactionItem.fromJson(res.data);
  }

  Future<void> topupSandbox({required int amountMinor}) async {
    await _dio.post('/wallet/topup-sandbox', data: {
      'idempotencyKey': _uuid.v4(),
      'amountMinor': amountMinor,
      'cardNumber': '4242 4242 4242 4242',
    });
  }

  Future<void> logout() async {
    await _storage.deleteAll();
  }

  static String extractErrorMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join(', ') : msg.toString();
      }
      return error.message ?? 'নেটওয়ার্ক ত্রুটি ঘটেছে';
    }
    return error.toString();
  }
}
