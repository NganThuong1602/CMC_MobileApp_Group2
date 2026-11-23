import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/enums/app_enums.dart';
import '../../../core/theme/app_theme.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/shop_discovery/shop_discovery_cubit.dart';
import '../../widgets/role_bottom_nav_bar.dart';
import '../account/account_page.dart';
import '../admin/admin_hub_page.dart';
import '../barber/barber_hub_page.dart';
import '../highlights/highlights_page.dart';
import '../home/home_page.dart';
import '../manager/my_shop_page.dart';
import '../map/map_page.dart';

/// Khung điều hướng chính (Main Shell) tự động thay đổi 4 hoặc 5 Tab dựa theo Role hiện tại:
/// - USER: [Trang chủ, Bản đồ, Diễn đàn, Hồ Sơ]
/// - MANAGER: [Trang chủ, Bản đồ, Quản lý (FAB tròn lồi), Diễn đàn, Hồ Sơ]
/// - BARBER: [Trang chủ, Bản đồ, Lịch (FAB tròn lồi), Diễn đàn, Hồ Sơ]
/// - ADMIN: [Trang chủ, Bản đồ, Admin (FAB tròn lồi), Diễn đàn, Hồ Sơ]
class MainShellPage extends StatefulWidget {
  final int? requestedTabIndex;
  final bool openCustomerConsult;
  final bool openManageServices;
  final String? initialChatRoomId;
  final String? initialCustomerHint;
  final String? initialScheduleDate;
  final String? initialBookingId;
  final String? navigationToken;

  const MainShellPage({
    super.key,
    this.requestedTabIndex,
    this.openCustomerConsult = false,
    this.openManageServices = false,
    this.initialChatRoomId,
    this.initialCustomerHint,
    this.initialScheduleDate,
    this.initialBookingId,
    this.navigationToken,
  });

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _currentIndex = 0;
  String? _lastHandledToken;

  @override
  void initState() {
    super.initState();
    if (widget.requestedTabIndex != null) {
      _currentIndex = widget.requestedTabIndex!;
      _lastHandledToken = widget.navigationToken;
    }
  }

  @override
  void didUpdateWidget(covariant MainShellPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.requestedTabIndex != null &&
        (widget.navigationToken != _lastHandledToken ||
            widget.requestedTabIndex != oldWidget.requestedTabIndex)) {
      _lastHandledToken = widget.navigationToken;
      setState(() {
        _currentIndex = widget.requestedTabIndex!;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final authState = context.watch<AuthCubit>().state;
    final user = authState.user;

    if (!authState.isAuthenticated || user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go('/login');
        }
      });
      return Scaffold(
        backgroundColor: cs.surfaceContainerLow,
        body: Center(
          child: CircularProgressIndicator(color: cs.primary),
        ),
      );
    }

    final pages = _buildPagesForRole(context, user.role, user.id);
    final safeIndex = _currentIndex >= pages.length ? 0 : _currentIndex;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: safeIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: RoleBottomNavBar(
        role: user.role,
        currentIndex: safeIndex,
        onTabSelected: (idx) {
          final prevIndex = safeIndex;
          setState(() => _currentIndex = idx);
          if (prevIndex != idx &&
              (idx == 0 || idx == 1 || prevIndex == 0 || prevIndex == 1)) {
            context
                .read<ShopDiscoveryCubit>()
                .resetAllSearchAndFiltersOnTabSwitch(userId: user.id);
          } else {
            context.read<ShopDiscoveryCubit>().loadAll(userId: user.id);
          }
        },
      ),
    );
  }

  List<Widget> _buildPagesForRole(
    BuildContext innerContext,
    UserRole role,
    String userId,
  ) {
    void goToMap() {
      if (_currentIndex != 1) {
        setState(() => _currentIndex = 1);
        innerContext
            .read<ShopDiscoveryCubit>()
            .resetAllSearchAndFiltersOnTabSwitch(userId: userId);
      }
    }

    switch (role) {
      case UserRole.user:
        return [
          HomePage(
            key: const ValueKey('tab_home_user'),
            onNavigateToMapTab: goToMap,
          ),
          const MapPage(key: ValueKey('tab_map_user')),
          HighlightsPage(
            key: const ValueKey('tab_highlights_user'),
            onNavigateToMapTab: goToMap,
          ),
          AccountPage(
            key: const ValueKey('tab_account_user'),
            isActiveTab: _currentIndex == 3,
          ),
        ];
      case UserRole.manager:
        return [
          HomePage(
            key: const ValueKey('tab_home_manager'),
            onNavigateToMapTab: goToMap,
          ),
          const MapPage(key: ValueKey('tab_map_manager')),
          MyShopPage(
            key: const ValueKey('tab_myshop_manager'),
            isActiveTab: _currentIndex == 2,
            openCustomerConsult: widget.openCustomerConsult,
            openManageServices: widget.openManageServices,
            initialChatRoomId: widget.initialChatRoomId,
            initialCustomerHint: widget.initialCustomerHint,
            navigationToken: widget.navigationToken,
          ),
          HighlightsPage(
            key: const ValueKey('tab_highlights_manager'),
            onNavigateToMapTab: goToMap,
          ),
          AccountPage(
            key: const ValueKey('tab_account_manager'),
            isActiveTab: _currentIndex == 4,
          ),
        ];
      case UserRole.barber:
        return [
          HomePage(
            key: const ValueKey('tab_home_barber'),
            onNavigateToMapTab: goToMap,
          ),
          const MapPage(key: ValueKey('tab_map_barber')),
          BarberHubPage(
            key: const ValueKey('tab_barber_hub'),
            initialScheduleDate: widget.initialScheduleDate,
            initialBookingId: widget.initialBookingId,
            scheduleNavigationToken: widget.navigationToken,
          ),
          HighlightsPage(
            key: const ValueKey('tab_highlights_barber'),
            onNavigateToMapTab: goToMap,
          ),
          AccountPage(
            key: const ValueKey('tab_account_barber'),
            isActiveTab: _currentIndex == 4,
          ),
        ];
      case UserRole.admin:
        return [
          HomePage(
            key: const ValueKey('tab_home_admin'),
            onNavigateToMapTab: goToMap,
          ),
          const MapPage(key: ValueKey('tab_map_admin')),
          AdminHubPage(
            key: const ValueKey('tab_admin_hub'),
            isActiveTab: _currentIndex == 2,
            navigationToken: widget.navigationToken,
          ),
          HighlightsPage(
            key: const ValueKey('tab_highlights_admin'),
            onNavigateToMapTab: goToMap,
          ),
          AccountPage(
            key: const ValueKey('tab_account_admin'),
            isActiveTab: _currentIndex == 4,
          ),
        ];
    }
  }
}
