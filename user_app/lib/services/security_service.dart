import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecurityService {
  final LocalAuthentication _auth = LocalAuthentication();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  String _hashPin(String pin) {
    return sha256.convert(utf8.encode('abtelecom_pin_v1::$pin')).toString();
  }

  Future<bool> hasPin() async {
    final hash = await _storage.read(key: 'user_pin_hash');
    return hash != null && hash.isNotEmpty;
  }

  Future<void> savePin(String pin) async {
    await _storage.write(key: 'user_pin_hash', value: _hashPin(pin));
  }

  Future<void> clearPin() async {
    await _storage.delete(key: 'user_pin_hash');
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: 'user_pin_hash');
    if (stored == null) return false;
    return stored == _hashPin(pin);
  }

  Future<bool> isBiometricEnabled() async {
    return (await _storage.read(key: 'biometric_enabled')) == 'true';
  }

  Future<void> setBiometricEnabled(bool value) async {
    await _storage.write(key: 'biometric_enabled', value: value ? 'true' : 'false');
  }

  Future<bool> authenticateBiometric() async {
    try {
      final canCheck = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canCheck) return false;
      return await _auth.authenticate(
        localizedReason: 'অ্যাকাউন্ট আনলক করতে ফিঙ্গারপ্রিন্ট দিন',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }
}
