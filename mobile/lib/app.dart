import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'core/constants/app_constants.dart';
import 'core/di/injection_container.dart';
import 'core/enums/app_enums.dart';
import 'core/network/socket_service.dart';
import 'core/services/analytics_service.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'domain/repositories/social_repository.dart';
import 'presentation/blocs/auth/auth_cubit.dart';
import 'presentation/blocs/shop_discovery/shop_discovery_cubit.dart';
import 'presentation/routes/app_router.dart';

class BarberSmartApp extends StatefulWidget {
  const BarberSmartApp({super.key});

  @override
  State<BarberSmartApp> createState() => _BarberSmartAppState();
}

class _BarberSmartAppState extends State<BarberSmartApp> {
  late final AuthCubit _authCubit;
  late final ShopDiscoveryCubit _shopDiscoveryCubit;
  late final GoRouter _router;
  late final AppLifecycleListener _appLifecycleListener;
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<RemoteMessage>? _fcmForegroundSub;
  StreamSubscription<RemoteMessage>? _fcmTapSub;
  StreamSubscription<Map<String, dynamic>>? _roleUpdatedSub;
  StreamSubscription<Map<String, dynamic>>? _socketNotifSub;
  final Set<String> _handledForegroundNotificationIds = <String>{};
  String? _visibleChatRoomId;
  String? _topBannerChatRoomId;
  OverlayEntry? _currentTopBannerEntry;
  Timer? _topBannerDismissTimer;

  @override
  void initState() {
    super.initState();
    _authCubit = sl<AuthCubit>();
    _shopDiscoveryCubit = sl<ShopDiscoveryCubit>();
    _router = AppRouter.createRouter(
      _authCubit,
      chatRouteObserver: _ChatRouteObserver(_onChatRoomChanged),
    );
    _appLifecycleListener = AppLifecycleListener(
      onResume: () {
        final roomId = _visibleChatRoomId;
        if (roomId != null) unawaited(_markChatRead(roomId));
      },
    );
    _bindFcmListeners();
    _bindRoleUpgradeListener();
  }

  void _bindRoleUpgradeListener() {
    if (!sl.isRegistered<SocketService>()) return;
    final socket = sl<SocketService>();
    _roleUpdatedSub = socket.onRoleUpdated.listen((payload) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _authCubit.refreshCurrentUser();
        final newRole = (payload['newRole'] ?? '').toString().toUpperCase();
        if (newRole == 'MANAGER') {
          final ts = DateTime.now().millisecondsSinceEpoch;
          _router.go('/?tab=2&openServices=1&ts=$ts');
        }
      });
    });

    _socketNotifSub = socket.onNewNotification.listen((payload) {
      final metadata = payload['metadata'] is Map
          ? Map<String, dynamic>.from(payload['metadata'] as Map)
          : <String, dynamic>{};
      _handleForegroundNotification(
        title: (payload['title'] ?? '').toString().trim(),
        body: (payload['body'] ?? '').toString().trim(),
        data: {...payload, ...metadata, 'notificationId': payload['id']},
      );
    });
  }

  void _bindFcmListeners() {
    if (!sl.isRegistered<FcmService>()) return;
    final fcm = sl<FcmService>();
    _fcmForegroundSub = fcm.onForegroundMessage.listen((message) {
      final rawType = (message.data['type'] ?? 'SYSTEM').toString();
      if (sl.isRegistered<AnalyticsService>()) {
        unawaited(
          sl<AnalyticsService>().logNotificationReceived(
            notificationType: rawType,
            appState: 'foreground',
          ),
        );
      }
      _handleForegroundNotification(
        title: message.notification?.title?.trim() ?? '',
        body: message.notification?.body?.trim() ?? '',
        data: message.data,
      );
    });
    _fcmTapSub = fcm.onNotificationTap.listen(
      (message) => _handleNotificationNavigation(
        message,
        source: 'background_tap',
      ),
    );
    final initial = fcm.consumePendingInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleNotificationNavigation(
          initial,
          source: 'cold_start',
        ),
      );
    }
  }

  void _openNotificationsPage() {
    if (!_authCubit.state.isAuthenticated) return;
    _router.push('/notifications');
  }

  Future<void> _handleNotificationNavigation(
    RemoteMessage message, {
    required String source,
  }) async {
    final rawType = (message.data['type'] ?? 'SYSTEM').toString();
    if (sl.isRegistered<AnalyticsService>()) {
      unawaited(
        sl<AnalyticsService>().logNotificationOpened(
          notificationType: rawType,
          source: source,
        ),
      );
    }
    if (!_authCubit.state.isAuthenticated) return;

    final typeUpper = rawType.trim().toUpperCase();
    final roomId = (message.data['roomId'] ?? '').toString().trim();
    final approved = (message.data['approved'] ?? '').toString().trim();
    final postId = (message.data['postId'] ?? '').toString().trim();
    final postAuthorId = (message.data['postAuthorId'] ?? '').toString().trim();

    if ((typeUpper == 'POST_LIKE' || typeUpper == 'POST_COMMENT') &&
        postId.isNotEmpty &&
        postAuthorId.isNotEmpty) {
      _router.go(
        '/profile-social?userId=${Uri.encodeComponent(postAuthorId)}&postId=${Uri.encodeComponent(postId)}',
      );
      return;
    }

    if ((typeUpper == 'BOOKING' || typeUpper == 'BOOKING_CREATED') &&
        _authCubit.state.user?.role == UserRole.barber) {
      final bookingId = (message.data['bookingId'] ?? '').toString().trim();
      final bookingDate = (message.data['bookingDate'] ?? '').toString().trim();
      if (bookingId.isNotEmpty && DateTime.tryParse(bookingDate) != null) {
        final ts = DateTime.now().millisecondsSinceEpoch;
        _router.go(
          '/?tab=2&scheduleDate=$bookingDate&bookingId=${Uri.encodeComponent(bookingId)}&ts=$ts',
        );
        return;
      }
    }

    if (typeUpper == 'CHAT_MESSAGE' && roomId.isNotEmpty) {
      final currentUser = _authCubit.state.user;
      if (currentUser?.role == UserRole.manager) {
        final ts = DateTime.now().millisecondsSinceEpoch;
        _router.go('/?tab=2&openConsult=1&roomId=$roomId&ts=$ts');
        return;
      }
      _router.push('/chat/$roomId');
      return;
    }
    if (typeUpper == 'SHOP_APPROVAL' && approved == 'true') {
      await _authCubit.refreshCurrentUser();
      final ts = DateTime.now().millisecondsSinceEpoch;
      _router.go('/?tab=2&ts=$ts');
      return;
    }
    _openNotificationsPage();
  }

  void _onChatRoomChanged(String? roomId) {
    if (_visibleChatRoomId == roomId) return;
    _visibleChatRoomId = roomId;
    if (roomId == null) return;
    if (_topBannerChatRoomId == roomId) _dismissTopBanner();
    if (_isViewingChat(roomId)) unawaited(_markChatRead(roomId));
  }

  bool _isViewingChat(String roomId) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return roomId.isNotEmpty &&
        roomId == _visibleChatRoomId &&
        (lifecycle == AppLifecycleState.resumed ||
            lifecycle == AppLifecycleState.inactive);
  }

  Future<void> _markChatRead(String roomId, {String? notificationId}) async {
    final userId = _authCubit.state.user?.id;
    if (userId == null) return;
    await sl<SocialRepository>().markChatNotificationsRead(
      userId: userId,
      roomId: roomId,
      notificationId: notificationId,
    );
    if (notificationId == null &&
        mounted &&
        _authCubit.state.user?.id == userId) {
      await _shopDiscoveryCubit.loadAll(userId: userId);
    }
  }

  void _handleForegroundNotification({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    final userId = _authCubit.state.user?.id;
    if (!mounted || userId == null) return;
    String field(String key) => (data[key] ?? '').toString().trim();

    final notificationId = field('notificationId');
    final type = field('type').toUpperCase();
    final roomId = field('roomId');
    if (notificationId.isNotEmpty &&
        !_handledForegroundNotificationIds.add(notificationId)) {
      return;
    }
    if (type == 'CHAT_MESSAGE' && _isViewingChat(roomId)) {
      unawaited(_markChatRead(
        roomId,
        notificationId: notificationId.isEmpty ? null : notificationId,
      ));
      return;
    }
    unawaited(_shopDiscoveryCubit.loadAll(userId: userId));
    _showInAppNotificationBanner(
      title: title,
      body: body,
      type: type,
      roomId: roomId,
      bookingId: field('bookingId'),
      bookingDate: field('bookingDate'),
      postId: field('postId'),
      postAuthorId: field('postAuthorId'),
    );
  }

  void _dismissTopBanner() {
    _topBannerDismissTimer?.cancel();
    _topBannerDismissTimer = null;
    _currentTopBannerEntry?.remove();
    _currentTopBannerEntry = null;
    _topBannerChatRoomId = null;
  }

  void _handleBannerTap({
    String? type,
    String? roomId,
    String? bookingId,
    String? bookingDate,
    String? postId,
    String? postAuthorId,
  }) {
    if (!_authCubit.state.isAuthenticated) return;
    final cleanRoomId = (roomId ?? '').trim();
    final typeUpper = (type ?? '').trim().toUpperCase();
    final cleanPostId = (postId ?? '').trim();
    final cleanPostAuthorId = (postAuthorId ?? '').trim();

    if ((typeUpper == 'POST_LIKE' || typeUpper == 'POST_COMMENT') &&
        cleanPostId.isNotEmpty &&
        cleanPostAuthorId.isNotEmpty) {
      _router.go(
        '/profile-social?userId=${Uri.encodeComponent(cleanPostAuthorId)}&postId=${Uri.encodeComponent(cleanPostId)}',
      );
      return;
    }

    if ((typeUpper == 'BOOKING' || typeUpper == 'BOOKING_CREATED') &&
        _authCubit.state.user?.role == UserRole.barber &&
        (bookingId ?? '').isNotEmpty &&
        DateTime.tryParse(bookingDate ?? '') != null) {
      final ts = DateTime.now().millisecondsSinceEpoch;
      _router.go(
        '/?tab=2&scheduleDate=$bookingDate&bookingId=${Uri.encodeComponent(bookingId!)}&ts=$ts',
      );
      return;
    }

    if (cleanRoomId.isNotEmpty) {
      final currentUser = _authCubit.state.user;
      if (currentUser?.role == UserRole.manager) {
        final ts = DateTime.now().millisecondsSinceEpoch;
        _router.go('/?tab=2&openConsult=1&roomId=$cleanRoomId&ts=$ts');
        return;
      }
      _router.push('/chat/$cleanRoomId');
      return;
    }

    if (typeUpper == 'SHOP_APPROVAL') {
      final ts = DateTime.now().millisecondsSinceEpoch;
      _router.go('/?tab=2&ts=$ts');
      return;
    }

    _openNotificationsPage();
  }

  void _showInAppNotificationBanner({
    required String title,
    required String body,
    required String type,
    required String roomId,
    String? bookingId,
    String? bookingDate,
    String? postId,
    String? postAuthorId,
  }) {
    if (title.isEmpty && body.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (type == 'CHAT_MESSAGE' && _isViewingChat(roomId)) return;
      _dismissTopBanner();

      final navState = _router.routerDelegate.navigatorKey.currentState;
      final overlayState = navState?.overlay;
      final ctx = navState?.context ?? _scaffoldMessengerKey.currentContext;
      if (overlayState == null || ctx == null || !overlayState.mounted) return;

      final cs = ctx.colorScheme;
      final ts = ctx.appTextStyles;

      final isChat = type == 'CHAT_MESSAGE' ||
          title.toLowerCase().contains('tin nhắn') ||
          title.toLowerCase().contains('phản hồi từ quán');

      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (overlayContext) {
          final topPadding = MediaQuery.of(overlayContext).padding.top + 8;
          return Positioned(
            top: topPadding,
            left: 14,
            right: 14,
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                onTap: () {
                  _dismissTopBanner();
                  _handleBannerTap(
                    type: type,
                    roomId: roomId,
                    bookingId: bookingId,
                    bookingDate: bookingDate,
                    postId: postId,
                    postAuthorId: postAuthorId,
                  );
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: cs.inverseSurface,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: cs.inversePrimary.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isChat
                              ? Icons.chat_bubble_rounded
                              : Icons.notifications_active_rounded,
                          color: cs.inversePrimary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title.isNotEmpty)
                              Text(
                                title,
                                style: ts.cardTitle.copyWith(
                                  color: cs.onInverseSurface,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (body.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                body,
                                style: ts.bodyMuted.copyWith(
                                  color: cs.onInverseSurface
                                      .withValues(alpha: 0.85),
                                  fontSize: 13,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          backgroundColor:
                              cs.inversePrimary.withValues(alpha: 0.15),
                          foregroundColor: cs.inversePrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          _dismissTopBanner();
                          _handleBannerTap(
                            type: type,
                            roomId: roomId,
                            bookingId: bookingId,
                            bookingDate: bookingDate,
                            postId: postId,
                            postAuthorId: postAuthorId,
                          );
                        },
                        child: const Text(
                          'Xem',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: cs.onInverseSurface.withValues(alpha: 0.6),
                        ),
                        onPressed: _dismissTopBanner,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

      _currentTopBannerEntry = entry;
      _topBannerChatRoomId = type == 'CHAT_MESSAGE' ? roomId : null;
      overlayState.insert(entry);

      _topBannerDismissTimer = Timer(const Duration(seconds: 4), () {
        _dismissTopBanner();
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _appLifecycleListener.dispose();
    _dismissTopBanner();
    _fcmForegroundSub?.cancel();
    _fcmTapSub?.cancel();
    _roleUpdatedSub?.cancel();
    _socketNotifSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: _authCubit),
        BlocProvider<ShopDiscoveryCubit>.value(value: _shopDiscoveryCubit),
      ],
      child: MaterialApp.router(
        title: AppConstants.appName,
        scaffoldMessengerKey: _scaffoldMessengerKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        routerConfig: _router,
        builder: (context, child) {
          if (child == null) return const SizedBox.shrink();
          if (kIsWeb) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                padding: mq.padding.copyWith(bottom: 0),
                viewPadding: mq.viewPadding.copyWith(bottom: 0),
              ),
              child: child,
            );
          }
          return child;
        },
      ),
    );
  }
}

class _ChatRouteObserver extends NavigatorObserver {
  _ChatRouteObserver(this.onChatRoomChanged);

  final ValueChanged<String?> onChatRoomChanged;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final settings = topRoute.settings;
    onChatRoomChanged(
      settings.name == AppRouter.chatRoutePath
          ? settings.arguments as String
          : null,
    );
  }
}
