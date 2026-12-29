import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvService {
  static Future<void> init() async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (e) {
      debugPrint('EnvService init note: $e');
    }
  }

  static String _get(String key) =>
      dotenv.isInitialized ? (dotenv.env[key] ?? '') : '';

  static String get firebaseApiKey => _get('FIREBASE_API_KEY');
  static String get firebaseWebAppId => _get('FIREBASE_WEB_APP_ID');
  static String get firebaseAndroidAppId => _get('FIREBASE_ANDROID_APP_ID');
  static String get firebaseIosAppId => _get('FIREBASE_IOS_APP_ID');
  static String get firebaseIosClientId => _get('FIREBASE_IOS_CLIENT_ID');
  static int get zegoAppId => int.tryParse(_get('ZEGO_APP_ID').trim()) ?? 0;
  static String get zegoAppSign => _get('ZEGO_APP_SIGN').trim();
}
