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
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<RemoteMessage>? _fcmForegroundSub;
  StreamSubscription<RemoteMessage>? _fcmTapSub;
  StreamSubscription<Map<String, dynamic>>? _roleUpdatedSub;
  StreamSubscription<Map<String, dynamic>>? _socketNotifSub;
  final Set<String> _displayedForegroundNotifIds = <String>{};
  OverlayEntry? _currentTopBannerEntry;
  Timer? _topBannerDismissTimer;

  @override
  void initState() {
    super.initState();
    _authCubit = sl<AuthCubit>();
    _shopDiscoveryCubit = sl<ShopDiscoveryCubit>();
    _router = AppRouter.createRouter(_authCubit);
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final currentUserId = _authCubit.state.user?.id;
        if (currentUserId != null && currentUserId.isNotEmpty) {
          unawaited(_shopDiscoveryCubit.loadAll(userId: currentUserId));
        }
        final notifId = (payload['id'] ?? '').toString().trim();
        if (notifId.isNotEmpty && !_displayedForegroundNotifIds.add(notifId)) {
          return;
        }
        final title = (payload['title'] ?? '').toString().trim();
        final body = (payload['body'] ?? '').toString().trim();
        final type = (payload['type'] ?? 'SYSTEM').toString();
        final metadata = payload['metadata'] is Map
            ? Map<String, dynamic>.from(payload['metadata'] as Map)
            : <String, dynamic>{};
        final roomId =
            (metadata['roomId'] ?? payload['roomId'] ?? '').toString().trim();
        final bookingId = (metadata['bookingId'] ?? payload['bookingId'] ?? '')
            .toString()
            .trim();
        final bookingDate =
            (metadata['bookingDate'] ?? payload['bookingDate'] ?? '')
                .toString()
                .trim();
        final postId =
            (metadata['postId'] ?? payload['postId'] ?? '').toString().trim();
        final postAuthorId =
            (metadata['postAuthorId'] ?? payload['postAuthorId'] ?? '')
                .toString()
                .trim();
        _showInAppNotificationBanner(
          title: title,
          body: body,
          type: type,
          roomId: roomId,
          bookingId: bookingId,
          bookingDate: bookingDate,
          postId: postId,
          postAuthorId: postAuthorId,
        );
      });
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
      final currentUserId = _authCubit.state.user?.id;
      if (currentUserId != null && currentUserId.isNotEmpty) {
        unawaited(_shopDiscoveryCubit.loadAll(userId: currentUserId));
      }
      final notifId = (message.data['notificationId'] ?? '').toString().trim();
      if (notifId.isNotEmpty && !_displayedForegroundNotifIds.add(notifId)) {
        return;
      }
      _showForegroundBanner(message);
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

    if (typeUpper == 'BOOKING_CREATED' &&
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

  void _showForegroundBanner(RemoteMessage message) {
    final title = message.notification?.title?.trim() ?? '';
    final body = message.notification?.body?.trim() ?? '';
    final type = (message.data['type'] ?? 'SYSTEM').toString();
    final roomId = (message.data['roomId'] ?? '').toString().trim();
    final bookingId = (message.data['bookingId'] ?? '').toString().trim();
    final bookingDate = (message.data['bookingDate'] ?? '').toString().trim();
    final postId = (message.data['postId'] ?? '').toString().trim();
    final postAuthorId = (message.data['postAuthorId'] ?? '').toString().trim();
    _showInAppNotificationBanner(
      title: title,
      body: body,
      type: type,
      roomId: roomId,
      bookingId: bookingId,
      bookingDate: bookingDate,
      postId: postId,
      postAuthorId: postAuthorId,
    );
  }

  void _dismissTopBanner() {
    _topBannerDismissTimer?.cancel();
    _topBannerDismissTimer = null;
    if (_currentTopBannerEntry != null && _currentTopBannerEntry!.mounted) {
      _currentTopBannerEntry!.remove();
    }
    _currentTopBannerEntry = null;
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

    if (typeUpper == 'BOOKING_CREATED' &&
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
    String? type,
    String? roomId,
    String? bookingId,
    String? bookingDate,
    String? postId,
    String? postAuthorId,
  }) {
    if (title.isEmpty && body.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentPath =
          _router.routeInformationProvider.value.uri.pathSegments;
      if ((type ?? '').trim().toUpperCase() == 'CHAT_MESSAGE' &&
          roomId != null &&
          roomId.isNotEmpty &&
          currentPath.length == 2 &&
          currentPath[0] == 'chat' &&
          currentPath[1] == roomId) {
        return;
      }
      _dismissTopBanner();

      final navState = _router.routerDelegate.navigatorKey.currentState;
      final overlayState = navState?.overlay;
      final ctx = navState?.context ?? _scaffoldMessengerKey.currentContext;
      if (overlayState == null || ctx == null || !overlayState.mounted) return;

      final cs = ctx.colorScheme;
      final ts = ctx.appTextStyles;

      final isChat = (type ?? '').toUpperCase() == 'CHAT_MESSAGE' ||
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
      overlayState.insert(entry);

      _topBannerDismissTimer = Timer(const Duration(seconds: 4), () {
        _dismissTopBanner();
      });
    });
  }

  @override
  void dispose() {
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
