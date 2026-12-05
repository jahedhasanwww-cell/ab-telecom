import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api_service.dart';

/// Step 9: Firebase Cloud Messaging registration and background handling.
/// Safely no-ops if google-services.json is not yet configured in local dev.
class FcmService {
  static Future<void> initializeAndSyncToken(ApiService api) async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await api.updateFcmToken(token);
      }
      messaging.onTokenRefresh.listen((newToken) {
        api.updateFcmToken(newToken);
      });
    } catch (_) {
      // Skip silently until Firebase google-services.json / GoogleService-Info.plist is added
    }
  }
}
