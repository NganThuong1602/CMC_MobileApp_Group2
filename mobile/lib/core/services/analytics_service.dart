import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/widgets.dart';
import '../../domain/entities/user_entity.dart';
import '../config/firebase_env_config.dart';
import '../enums/app_enums.dart';

/// Wrapper tập trung cho Firebase Analytics (Mục tiêu 1):
/// - Chỉ khởi tạo trên Android (`google-services.json`) hoặc Web (khi đã cấu hình `FirebaseEnvConfig`).
/// - Chỉ ghi nhận `login` và `sign_up` khi NestJS xác nhận thành công (bỏ qua tài khoản mẫu local & session restore).
/// - Mã hóa một chiều `user.id` thành mã phân tích nội bộ (`bs_usr_<16-hex>`) không thể suy ngược danh tính.
/// - Chặn tuyệt đối mọi trường dữ liệu cá nhân/nhạy cảm (email, phone, fullName, password, otp, token, jwt, fcm, chat content...).
class AnalyticsService {
  FirebaseAnalytics? _analytics;
  bool _initialized = false;
  String? _lastLoggedScreenRoute;
  final Set<String> _loggedSignUpUserIds = <String>{};
  late final NavigatorObserver _routeObserver = _AnalyticsRouteObserver(this);

  NavigatorObserver get routeObserver => _routeObserver;

  bool get isActive => _initialized && _analytics != null;

  static const Set<String> _forbiddenParamSubstrings = <String>{
    'email',
    'phone',
    'name',
    'full_name',
    'fullname',
    'password',
    'pass',
    'otp',
    'token',
    'jwt',
    'fcm',
    'secret',
    'content',
    'body',
    'title',
    'message',
    'chat',
    'cccd',
    'address',
    'reason',
    'account_number',
    'transfer',
  };

  Future<void> initialize() async {
    if (_initialized) return;
    final ready = await FirebaseEnvConfig.ensureFirebaseInitialized();
    if (!ready) return;

    try {
      final instance = FirebaseAnalytics.instance;
      await instance.setAnalyticsCollectionEnabled(true);
      _analytics = instance;
      _initialized = true;
    } catch (e) {
      debugPrint('Analytics init skipped: $e');
    }
  }

  /// Tạo mã phân tích nội bộ một chiều (`bs_usr_<16-hex>`) từ userId thật của backend,
  /// đảm bảo đồng nhất trên cả Android (64-bit VM) và Web (JavaScript 53-bit safe int)
  /// nhưng không lộ UUID gốc hay thông tin định danh.
  static String deriveInternalAnalyticsUserId(String rawUserId) {
    final clean = rawUserId.trim();
    if (clean.isEmpty) return '';
    const salt = 'BarberSmart_Analytics_Internal_Salt_v1::';
    final input = '$salt$clean';
    int h1 = 0x811c9dc5;
    int h2 = 0x9e3779b9;
    for (int i = 0; i < input.length; i++) {
      final c = input.codeUnitAt(i);
      h1 ^= c;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (c + ((i + 1) * 31));
      h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
    }
    final hex1 = h1.toRadixString(16).padLeft(8, '0');
    final hex2 = h2.toRadixString(16).padLeft(8, '0');
    return 'bs_usr_$hex1$hex2';
  }

  /// Ánh xạ `UserRole` sang giá trị user property `account_role` (`customer`/`barber`/`manager`/`admin`).
  static String mapAccountRoleProperty(UserRole role) {
    return switch (role) {
      UserRole.user => 'customer',
      UserRole.barber => 'barber',
      UserRole.manager => 'manager',
      UserRole.admin => 'admin',
    };
  }

  Future<void> _applyRemoteUserIdentity(UserEntity user) async {
    await initialize();
    final analytics = _analytics;
    if (analytics == null) return;
    final internalId = deriveInternalAnalyticsUserId(user.id);
    if (internalId.isEmpty) return;
    try {
      await analytics.setUserId(id: internalId);
      await analytics.setUserProperty(
        name: 'account_role',
        value: mapAccountRoleProperty(user.role),
      );
    } catch (e) {
      debugPrint('Analytics setUserId skipped: $e');
    }
  }

  /// Chỉ gọi khi NestJS `/auth/login` xác nhận đăng nhập thành công thật.
  /// Không gọi khi đăng nhập thất bại, fallback tài khoản mẫu local hoặc khôi phục session.
  Future<void> onRemoteLoginSuccess(UserEntity user) async {
    await _applyRemoteUserIdentity(user);
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      await analytics.logLogin(loginMethod: 'email_password');
    } catch (e) {
      debugPrint('Analytics logLogin skipped: $e');
    }
  }

  /// Chỉ gọi khi đăng ký tài khoản mới qua NestJS `/auth/register/verify-otp` thành công,
  /// chống ghi trùng theo `user.id`.
  Future<void> onRemoteSignUpSuccess(UserEntity user) async {
    if (user.id.trim().isEmpty) return;
    final alreadyLogged = !_loggedSignUpUserIds.add(user.id.trim());
    await _applyRemoteUserIdentity(user);
    if (alreadyLogged) return;
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      await analytics.logSignUp(signUpMethod: 'email_otp');
    } catch (e) {
      debugPrint('Analytics logSignUp skipped: $e');
    }
  }

  /// Khôi phục ngữ cảnh user (`user_id` nội bộ & `account_role`) khi mở lại app hoặc refresh session
  /// mà KHÔNG ghi sự kiện `login`.
  Future<void> restoreRemoteUserContext(UserEntity user) async {
    await _applyRemoteUserIdentity(user);
  }

  /// Ghi sự kiện `logout` (nếu là phiên đăng nhập thật) và xóa `user_id` + `account_role`.
  Future<void> onLogout({required bool wasRemoteSession}) async {
    await initialize();
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      if (wasRemoteSession) {
        await analytics.logEvent(name: 'logout');
      }
      await analytics.setUserId(id: null);
      await analytics.setUserProperty(name: 'account_role', value: null);
    } catch (e) {
      debugPrint('Analytics onLogout skipped: $e');
    }
  }

  /// Chuẩn hóa đường dẫn GoRouter để không chứa query nhạy cảm hay ID động,
  /// và chống ghi trùng khi GoRouter rebuild cùng 1 route.
  static String normalizeRouteForAnalytics(String rawLocation) {
    final uri = Uri.tryParse(rawLocation);
    final path = (uri?.path ?? rawLocation).trim();
    if (path.isEmpty || path == '/') {
      final tab = uri?.queryParameters['tab'];
      if (tab != null && tab.isNotEmpty) {
        return '/?tab=$tab';
      }
      return '/';
    }
    if (path.startsWith('/booking/')) return '/booking/:shopId';
    if (path.startsWith('/chat/')) return '/chat/:roomId';
    if (path.startsWith('/profile-social')) return '/profile-social';
    return path;
  }

  static String _screenClassForNormalizedRoute(String normalizedRoute) {
    if (normalizedRoute == '/login' || normalizedRoute == '/auth') {
      return 'AuthPage';
    }
    if (normalizedRoute.startsWith('/booking/')) return 'BookingFlowPage';
    if (normalizedRoute == '/notifications') return 'NotificationsPage';
    if (normalizedRoute == '/my-bookings') return 'MyBookingsPage';
    if (normalizedRoute == '/register-shop') return 'RegisterShopPage';
    if (normalizedRoute == '/profile-social') return 'ProfileSocialPage';
    if (normalizedRoute.startsWith('/chat/')) return 'GroupChatPage';
    return 'MainShellPage';
  }

  Future<void> logScreenView({
    required String routeLocation,
    String? screenClass,
  }) async {
    final normalized = normalizeRouteForAnalytics(routeLocation);
    if (normalized.isEmpty || normalized == _lastLoggedScreenRoute) {
      return;
    }
    _lastLoggedScreenRoute = normalized;
    await initialize();
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      await analytics.logScreenView(
        screenName: normalized,
        screenClass:
            screenClass ?? _screenClassForNormalizedRoute(normalized),
      );
    } catch (e) {
      debugPrint('Analytics logScreenView skipped: $e');
    }
  }

  Future<void> logBookingStart({
    required bool hasPreselectedBarber,
    required int availableServiceCount,
  }) async {
    await _logSafeEvent(
      'booking_start',
      <String, Object>{
        'has_preselected_barber': hasPreselectedBarber ? 1 : 0,
        'available_service_count': availableServiceCount,
      },
    );
  }

  Future<void> logBookingCreated({
    required int serviceCount,
    required int durationMinutes,
    required String paymentMethod,
    required int totalPriceVnd,
  }) async {
    await _logSafeEvent(
      'booking_created',
      <String, Object>{
        'service_count': serviceCount,
        'duration_minutes': durationMinutes,
        'payment_method': paymentMethod,
        'value': totalPriceVnd,
        'currency': 'VND',
      },
    );
  }

  Future<void> logBookingCancelled() async {
    await _logSafeEvent(
      'booking_cancelled',
      const <String, Object>{
        'booking_status': 'cancelled',
      },
    );
  }

  Future<void> logPaymentSuccess({
    required String paymentType,
    required int amountVnd,
  }) async {
    await _logSafeEvent(
      'payment_success',
      <String, Object>{
        'payment_type': paymentType,
        'value': amountVnd,
        'currency': 'VND',
      },
    );
  }

  Future<void> logNotificationReceived({
    required String notificationType,
    required String appState,
  }) async {
    await _logSafeEvent(
      'notification_received',
      <String, Object>{
        'notification_category': _normalizeCategory(notificationType),
        'app_state': appState,
      },
    );
  }

  Future<void> logNotificationOpened({
    required String notificationType,
    required String source,
  }) async {
    await _logSafeEvent(
      'notification_opened',
      <String, Object>{
        'notification_category': _normalizeCategory(notificationType),
        'open_source': source,
      },
    );
  }

  static String _normalizeCategory(String rawType) {
    final clean = rawType.trim().toLowerCase();
    if (clean.isEmpty) return 'system';
    if (clean.contains('booking')) return 'booking';
    if (clean.contains('chat')) return 'chat_message';
    if (clean.contains('invite') || clean.contains('barber')) {
      return 'barber_invite';
    }
    if (clean.contains('shop') || clean.contains('approval')) {
      return 'shop_approval';
    }
    if (clean.contains('payment')) return 'payment_success';
    return 'system';
  }

  Map<String, Object> _sanitizeParameters(Map<String, Object> raw) {
    final sanitized = <String, Object>{};
    for (final entry in raw.entries) {
      final keyLower = entry.key.trim().toLowerCase();
      if (keyLower.isEmpty) continue;
      final isForbidden = _forbiddenParamSubstrings.any(
        (bad) => keyLower.contains(bad),
      );
      if (isForbidden) continue;
      final val = entry.value;
      if (val is num || val is String) {
        if (val is String && val.contains('@')) continue;
        sanitized[keyLower] = val;
      } else if (val is bool) {
        sanitized[keyLower] = val ? 1 : 0;
      }
    }
    return sanitized;
  }

  Future<void> _logSafeEvent(
    String name,
    Map<String, Object> parameters,
  ) async {
    await initialize();
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      final safeParams = _sanitizeParameters(parameters);
      await analytics.logEvent(
        name: name,
        parameters: safeParams.isEmpty ? null : safeParams,
      );
    } catch (e) {
      debugPrint('Analytics logEvent($name) skipped: $e');
    }
  }
}

class _AnalyticsRouteObserver extends NavigatorObserver {
  final AnalyticsService _service;

  _AnalyticsRouteObserver(this._service);

  void _trackRoute(Route<dynamic>? route) {
    if (route == null) return;
    if (route is PopupRoute) return;
    final name = route.settings.name;
    if (name == null || name.trim().isEmpty) return;
    _service.logScreenView(routeLocation: name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _trackRoute(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _trackRoute(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _trackRoute(previousRoute);
  }
}
