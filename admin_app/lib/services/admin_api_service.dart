import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class AdminApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api/v1',
  );

  final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Uuid _uuid = const Uuid();

  AdminApiService()
      : _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'admin_access_token');
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        options.headers['x-correlation-id'] = _uuid.v4();
        handler.next(options);
      },
    ));
  }

  Future<bool> hasSession() async {
    final token = await _storage.read(key: 'admin_access_token');
    return token != null && token.isNotEmpty;
  }

  Future<void> login(String email, String password) async {
    final res = await _dio.post('/auth/login', data: {
      'email': email.trim(),
      'password': password,
    });
    final role = res.data['user']?['role'];
    if (role != 'SUPER_ADMIN' && role != 'APPROVER') {
      throw Exception('এই অ্যাকাউন্টের অ্যাডমিন অ্যাক্সেস নেই (RBAC Denied)');
    }
    await _storage.write(key: 'admin_access_token', value: res.data['accessToken']);
  }

  Future<Map<String, dynamic>> getDashboard() async {
    final res = await _dio.get('/admin/dashboard');
    return Map<String, dynamic>.from(res.data);
  }

  Future<List<Map<String, dynamic>>> getUsers() async {
    final res = await _dio.get('/admin/users');
    return (res.data as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> toggleUserStatus(String userId) async {
    await _dio.post('/admin/users/$userId/toggle-status');
  }

  Future<void> unlockUser(String userId) async {
    await _dio.post('/admin/users/$userId/unlock');
  }

  Future<List<Map<String, dynamic>>> getPendingRequests() async {
    final res = await _dio.get('/admin/requests', queryParameters: {'status': 'PENDING'});
    return (res.data as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> approveRequest(String txId) async {
    await _dio.post('/admin/requests/$txId/approve');
  }

  Future<void> rejectRequest(String txId, String reason) async {
    await _dio.post('/admin/requests/$txId/reject', data: {'reason': reason});
  }

  Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final res = await _dio.get('/admin/audit-logs');
    return (res.data as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> logout() async {
    await _storage.deleteAll();
  }
}
