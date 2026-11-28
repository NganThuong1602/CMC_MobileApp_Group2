import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../config/firebase_env_config.dart';

/// Handler chạy nền khi ứng dụng Android ở trạng thái background/terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

/// Quản lý vòng đời Firebase Cloud Messaging (FCM) cho Android và Web (Mục tiêu 2):
/// - Khởi tạo Firebase từ `google-services.json` trên Android và từ `FirebaseEnvConfig` trên Web (nếu đã cấu hình).
/// - Kiểm tra và xin quyền thông báo thực tế (Android 13+ POST_NOTIFICATIONS & Web Notification Permission).
/// - Lấy FCM Registration Token chuẩn qua `getToken()` & `onTokenRefresh` để tương thích 100% với
///   Firebase Admin SDK (`sendEachForMulticast`) trên NestJS Backend và Firebase Console Campaigns.
/// - Đồng bộ FCM Token lên Backend chỉ khi user đăng nhập phiên remote thật (không đăng ký cho tài khoản mẫu local).
/// - Tuyệt đối không log chuỗi FCM token hoặc secret ra console.
class FcmService {
  bool _initialized = false;
  String? _currentToken;
  AuthorizationStatus? _authorizationStatus;
  RemoteMessage? _pendingInitialMessage;
  Future<void> Function(String token, String platform)? _tokenSyncHandler;
  Future<void> Function(String? token)? _tokenUnregisterHandler;
  StreamSubscription<String>? _onTokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  final _foregroundMessageCtrl = StreamController<RemoteMessage>.broadcast();
  final _notificationTapCtrl = StreamController<RemoteMessage>.broadcast();

  Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundMessageCtrl.stream;
  Stream<RemoteMessage> get onNotificationTap => _notificationTapCtrl.stream;

  AuthorizationStatus? get authorizationStatus => _authorizationStatus;

  bool get isPermissionGranted =>
      _authorizationStatus == AuthorizationStatus.authorized ||
      _authorizationStatus == AuthorizationStatus.provisional;

  String get currentPlatformName => kIsWeb ? 'web' : 'android';

  /// Trả về và xóa thông báo đã kích hoạt mở app từ trạng thái đóng hoàn toàn (cold start).
  RemoteMessage? consumePendingInitialMessage() {
    final msg = _pendingInitialMessage;
    _pendingInitialMessage = null;
    return msg;
  }

  bool get isSupportedPlatform =>
      FirebaseEnvConfig.isAndroid || (kIsWeb && FirebaseEnvConfig.hasWebFcmConfig);

  Future<void> initialize({
    required Future<void> Function(String token, String platform) onTokenSync,
    Future<void> Function(String? token)? onTokenUnregister,
  }) async {
    _tokenSyncHandler = onTokenSync;
    _tokenUnregisterHandler = onTokenUnregister;
    if (!isSupportedPlatform || _initialized) return;

    try {
      final ready = await FirebaseEnvConfig.ensureFirebaseInitialized();
      if (!ready) return;

      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
      }

      final messaging = FirebaseMessaging.instance;
      if (!kIsWeb) {
        await messaging.setAutoInitEnabled(true);
      }
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      _authorizationStatus = settings.authorizationStatus;
      debugPrint(
        'FCM notification permission ($currentPlatformName): ${_authorizationStatus?.name}',
      );

      if (!kIsWeb) {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: false,
          badge: true,
          sound: false,
        );
      }

      _onTokenRefreshSub?.cancel();
      // ignore: deprecated_member_use
      _onTokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        final trimmed = newToken.trim();
        if (trimmed.isEmpty) return;
        _currentToken = trimmed;
        debugPrint(
          'FCM registration token refreshed ($currentPlatformName, length=${trimmed.length})',
        );
        unawaited(_dispatchToken(trimmed));
      });

      _onMessageSub?.cancel();
      _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
        debugPrint(
          'FCM foreground message received (type=${message.data['type'] ?? 'SYSTEM'})',
        );
        if (!_foregroundMessageCtrl.isClosed) {
          _foregroundMessageCtrl.add(message);
        }
      });

      _onMessageOpenedSub?.cancel();
      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((message) {
        if (!_notificationTapCtrl.isClosed) {
          _notificationTapCtrl.add(message);
        }
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _pendingInitialMessage = initialMessage;
      }

      _initialized = true;
      await syncCurrentToken();
    } catch (e) {
      debugPrint('FCM init skipped ($currentPlatformName): ${e.runtimeType}');
    }
  }

  /// Kiểm tra lại trạng thái quyền hệ điều hành, lấy FCM Registration Token qua `getToken()`
  /// và đồng bộ lên Backend nếu user đã đăng nhập phiên remote thật.
  Future<void> syncCurrentToken() async {
    if (!isSupportedPlatform) return;
    if (!_initialized && _tokenSyncHandler != null) {
      await initialize(
        onTokenSync: _tokenSyncHandler!,
        onTokenUnregister: _tokenUnregisterHandler,
      );
      return;
    }
    if (!_initialized) return;

    try {
      final messaging = FirebaseMessaging.instance;
      final currentSettings = await messaging.getNotificationSettings();
      _authorizationStatus = currentSettings.authorizationStatus;
      if (!isPermissionGranted) {
        final requested = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        _authorizationStatus = requested.authorizationStatus;
      }
      if (kIsWeb && !isPermissionGranted) {
        debugPrint(
          'FCM sync skipped (web): notification permission is ${_authorizationStatus?.name}',
        );
        return;
      }

      String? fetchedToken = _currentToken;
      if (fetchedToken == null || fetchedToken.isEmpty) {
        if (kIsWeb) {
          // ignore: deprecated_member_use
          fetchedToken = await messaging.getToken(
            vapidKey: FirebaseEnvConfig.webVapidKey.trim(),
            serviceWorkerScriptPath:
                FirebaseEnvConfig.webMessagingServiceWorkerPath,
          );
        } else {
          // ignore: deprecated_member_use
          fetchedToken = await messaging.getToken();
        }
      }

      final cleanToken = (fetchedToken ?? '').trim();
      if (cleanToken.isEmpty) {
        debugPrint('FCM getToken returned empty ($currentPlatformName)');
        return;
      }
      _currentToken = cleanToken;
      await _dispatchToken(cleanToken);
    } catch (e) {
      debugPrint(
        'FCM sync token skipped ($currentPlatformName): ${e.runtimeType}',
      );
    }
  }

  /// Gỡ đăng ký token trên Backend và xóa token cục bộ khi đăng xuất
  /// để thiết bị không nhận thông báo của tài khoản cũ.
  Future<void> clearTokenOnLogout() async {
    final tokenToRemove = _currentToken;
    _currentToken = null;

    final unregisterHandler = _tokenUnregisterHandler;
    if (unregisterHandler != null) {
      try {
        await unregisterHandler(tokenToRemove);
      } catch (_) {}
    }

    if (!isSupportedPlatform || !_initialized) return;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  Future<void> _dispatchToken(String token) async {
    final handler = _tokenSyncHandler;
    if (handler == null || token.isEmpty) return;
    try {
      await handler(token, currentPlatformName);
      debugPrint(
        'FCM token synced to backend ($currentPlatformName, length=${token.length})',
      );
    } catch (e) {
      debugPrint('FCM backend token sync deferred: ${e.runtimeType}');
    }
  }
}
