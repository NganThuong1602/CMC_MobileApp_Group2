import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Cấu hình tập trung cho Firebase (Android & Web):
/// - Android tự động đọc từ `android/app/google-services.json` (`com.example.barber_booking_app`, project `barbersmart-e49cf`).
/// - Web sử dụng các biến `--dart-define` lấy từ Firebase Console > Project Settings > Your apps > Web app
///   và Cloud Messaging > Web Push certificates (VAPID public key).
/// - Tuyệt đối không chứa Firebase Admin private key hay dữ liệu giả.
class FirebaseEnvConfig {
  FirebaseEnvConfig._();

  static const String projectId = 'barbersmart-e49cf';
  static const String messagingSenderId = '754540768306';
  static const String storageBucket = 'barbersmart-e49cf.firebasestorage.app';
  static const String authDomain = 'barbersmart-e49cf.firebaseapp.com';

  /// Điền qua `--dart-define=FIREBASE_WEB_API_KEY=...` từ Firebase Console > Web App.
  static const String webApiKey = String.fromEnvironment(
    'FIREBASE_WEB_API_KEY',
    defaultValue: '',
  );

  /// Điền qua `--dart-define=FIREBASE_WEB_APP_ID=...` (dạng `1:754540768306:web:...`) từ Firebase Console > Web App.
  static const String webAppId = String.fromEnvironment(
    'FIREBASE_WEB_APP_ID',
    defaultValue: '',
  );

  /// Điền qua `--dart-define=FIREBASE_WEB_MEASUREMENT_ID=...` (dạng `G-...`) từ Firebase Console > Web App.
  static const String webMeasurementId = String.fromEnvironment(
    'FIREBASE_WEB_MEASUREMENT_ID',
    defaultValue: '',
  );

  /// Public VAPID key từ Firebase Console > Project Settings > Cloud Messaging > Web Push certificates.
  static const String webVapidKey = String.fromEnvironment(
    'FIREBASE_WEB_VAPID_KEY',
    defaultValue:
        'BDyH9eHTIHmwOVaAhcPp--D8i6DbEh4H29hS1vDwjzSJxAL6rHGGLZNlFjOKpy67yZ3iUglSwhko_2imbiDDTRs',
  );

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Kiểm tra Web đã được cung cấp đầy đủ `apiKey` và `appId` thật từ Firebase Console hay chưa.
  static bool get hasWebFirebaseOptions =>
      webApiKey.trim().isNotEmpty && webAppId.trim().isNotEmpty;

  /// Kiểm tra Web có đủ cả Firebase Web Options lẫn VAPID public key để lấy FCM Web Push token.
  static bool get hasWebFcmConfig =>
      hasWebFirebaseOptions && webVapidKey.trim().isNotEmpty;

  static bool get canInitializeFirebase =>
      isAndroid || (kIsWeb && hasWebFirebaseOptions);

  static FirebaseOptions? get webFirebaseOptions {
    if (!hasWebFirebaseOptions) return null;
    return FirebaseOptions(
      apiKey: webApiKey.trim(),
      appId: webAppId.trim(),
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      authDomain: authDomain,
      storageBucket: storageBucket,
      measurementId:
          webMeasurementId.trim().isNotEmpty ? webMeasurementId.trim() : null,
    );
  }

  /// Đường dẫn Service Worker cho Web FCM (truyền kèm config công khai qua query string).
  static String get webMessagingServiceWorkerPath {
    final query = <String, String>{
      'apiKey': webApiKey.trim(),
      'appId': webAppId.trim(),
      'messagingSenderId': messagingSenderId,
      'projectId': projectId,
      'authDomain': authDomain,
      'storageBucket': storageBucket,
      if (webMeasurementId.trim().isNotEmpty)
        'measurementId': webMeasurementId.trim(),
    };
    final qs = query.entries
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
        )
        .join('&');
    return '/firebase-messaging-sw.js?$qs';
  }

  /// Khởi tạo Firebase an toàn cho Android và Web (nếu đã cấu hình).
  static Future<bool> ensureFirebaseInitialized() async {
    if (!canInitializeFirebase) return false;
    try {
      if (Firebase.apps.isNotEmpty) return true;
      if (kIsWeb) {
        final opts = webFirebaseOptions;
        if (opts == null) return false;
        await Firebase.initializeApp(options: opts);
      } else {
        await Firebase.initializeApp();
      }
      return true;
    } catch (e) {
      debugPrint('Firebase initialization skipped: $e');
      return false;
    }
  }
}
