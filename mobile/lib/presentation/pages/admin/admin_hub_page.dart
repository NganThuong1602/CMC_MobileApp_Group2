import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/result.dart';
import '../../../domain/entities/banner_entity.dart';
import '../../../domain/entities/finance_entities.dart';
import '../../../domain/entities/review_report_entity.dart';
import '../../../domain/entities/shop_entity.dart';
import '../../../domain/repositories/shop_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/shop_discovery/shop_discovery_cubit.dart';
import '../../widgets/barbersmart_header.dart';
import '../../widgets/image_picker_widgets.dart';

/// Màn hình Trung tâm Quản trị Hệ thống (Role ADMIN):
/// Giao diện đồng bộ với trang Quản lý của Manager, bao gồm:
/// 1. Duyệt yêu cầu mở quán ("Chờ duyệt"): Xem chi tiết đầy đủ, Phê duyệt hoặc Từ chối.
/// 2. Quản lý Mã giảm giá tự động áp dụng cho quán Gói Hợp tác.
/// 3. Quản lý danh sách quán toàn hệ thống: Xem chi tiết và Xoá quán bất kỳ.
class AdminHubPage extends StatefulWidget {
  final bool isActiveTab;
  final String? navigationToken;

  const AdminHubPage({
    super.key,
    this.isActiveTab = false,
    this.navigationToken,
  });

  @override
  State<AdminHubPage> createState() => _AdminHubPageState();
}

class _AdminHubPageState extends State<AdminHubPage> {
  List<ShopEntity> _pendingShops = [];
  List<ShopEntity> _activeShops = [];
  List<ShopReportEntity> _reports = [];
  bool _loading = true;
  String? _lastToken;

  @override
  void initState() {
    super.initState();
    _lastToken = widget.navigationToken;
    _loadAdminData();
  }

  @override
  void didUpdateWidget(covariant AdminHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.isActiveTab && !oldWidget.isActiveTab) ||
        (widget.navigationToken != null &&
            widget.navigationToken != _lastToken)) {
      final tokenChanged = widget.navigationToken != null &&
          widget.navigationToken != _lastToken;
      _lastToken = widget.navigationToken;
      _loadAdminData().then((_) {
        if (tokenChanged && mounted && _pendingShops.isNotEmpty) {
          _openPendingApprovalScreen();
        }
      });
    }
  }

  Future<void> _loadAdminData() async {
    setState(() => _loading = true);
    final pendingRes = await sl<ShopRepository>().getAdminPendingShops();
    final activeRes = await sl<ShopRepository>().getAdminActiveShops();
    final reportsRes = await sl<ShopRepository>().getAdminShopReports();
    if (!mounted) return;
    setState(() {
      _pendingShops = pendingRes.data ?? [];
      _activeShops = activeRes.data ?? [];
      _reports = reportsRes.data ?? [];
      _loading = false;
    });
  }

  void _openPendingApprovalScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminPendingShopsScreen(
          onChanged: () {
            _loadAdminData();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  void _openActiveShopsScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminActiveShopsScreen(
          onChanged: () {
            _loadAdminData();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  void _openDiscountsScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminDiscountsScreen(
          onChanged: () {
            _loadAdminData();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  void _openBannersScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminBannersScreen(
          activeShops: _activeShops,
          onChanged: () {
            _loadAdminData();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  Future<void> _openReportsScreen() async {
    setState(() {
      _reports = _reports.map((r) => r.copyWith(isSeenByAdmin: true)).toList();
    });
    await sl<ShopRepository>().markAdminShopReportsSeen();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminShopReportsScreen(
          onChanged: _loadAdminData,
        ),
      ),
    );
    if (mounted) {
      _loadAdminData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;
    final user = context.watch<AuthCubit>().state.user;

    return BlocBuilder<ShopDiscoveryCubit, ShopDiscoveryState>(
      builder: (context, discoveryState) {
        return Column(
          children: [
            BarberSmartHeader(
              unreadCount: discoveryState.unreadNotificationCount,
              onNotificationTap: () async {
                await context.push('/notifications');
                if (context.mounted) {
                  context.read<ShopDiscoveryCubit>().loadAll(userId: user?.id);
                  _loadAdminData();
                }
              },
              onProfileSocialTap: () => context.push('/profile-social'),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _loadAdminData,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Container(
                            height: 186,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: appColors.cardShadow,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  'https://images.unsplash.com/photo-1585747860715-2ba37e788b70?w=1000&q=80',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: cs.inverseSurface,
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        appColors.bannerOverlayTop,
                                        appColors.bannerOverlayBottom,
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 16,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cs.primary,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          'ADMIN HỆ THỐNG',
                                          style: tt.badgeOnPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Trung tâm Quản trị BarberSmart',
                                        style: tt.cardTitleOnInverse,
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.pending_actions_rounded,
                                                size: 15,
                                                color: cs.secondary,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'Chờ duyệt: ${_pendingShops.length} quán',
                                                style: tt.bodySmallOnInverse,
                                              ),
                                            ],
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.storefront_rounded,
                                                size: 15,
                                                color: cs.secondary,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'Đang hoạt động: ${_activeShops.length} quán',
                                                style: tt.bodySmallOnInverse,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _buildAdminMenuCard(
                            context: context,
                            icon: Icons.verified_outlined,
                            title: 'Duyệt mở quán (Chờ duyệt)',
                            subtitle: _pendingShops.isEmpty
                                ? 'Hiện không có yêu cầu mở quán nào chờ duyệt'
                                : 'Có ${_pendingShops.length} yêu cầu mở quán đang chờ Admin phê duyệt',
                            badgeCount: _pendingShops.length,
                            onTap: _openPendingApprovalScreen,
                          ),
                          const SizedBox(height: 12),
                          _buildAdminMenuCard(
                            context: context,
                            icon: Icons.local_offer_outlined,
                            title: 'Thêm mã giảm giá',
                            subtitle:
                                'Tạo & quản lý ưu đãi tự động áp dụng cho quán Gói Hợp tác',
                            onTap: _openDiscountsScreen,
                          ),
                          const SizedBox(height: 12),
                          _buildAdminMenuCard(
                            context: context,
                            icon: Icons.view_carousel_rounded,
                            title: 'Thêm banner',
                            subtitle:
                                'Tạo & quản lý 3 loại banner (Quán, Giảm giá, Ảnh)',
                            onTap: _openBannersScreen,
                          ),
                          const SizedBox(height: 12),
                          _buildAdminMenuCard(
                            context: context,
                            icon: Icons.store_mall_directory_outlined,
                            title: 'Quản lý danh sách quán',
                            subtitle:
                                'Tổng cộng ${_activeShops.length} quán đang hoạt động • Kiểm tra & xoá quán',
                            onTap: _openActiveShopsScreen,
                          ),
                          const SizedBox(height: 12),
                          _buildAdminMenuCard(
                            context: context,
                            icon: Icons.flag_outlined,
                            title: 'Báo cáo',
                            subtitle: _reports.isEmpty
                                ? 'Hiện chưa có báo cáo nào từ người dùng'
                                : 'Có ${_reports.length} báo cáo từ người dùng về các quán',
                            redBadgeCount:
                                _reports.where((r) => !r.isSeenByAdmin).length,
                            onTap: _openReportsScreen,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAdminMenuCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    int badgeCount = 0,
    int redBadgeCount = 0,
  }) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: appColors.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: cs.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: tt.cardTitle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: tt.bodySmallMuted,
                    ),
                  ],
                ),
              ),
              if (redBadgeCount > 0)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.error,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    redBadgeCount > 99 ? '99+' : '$redBadgeCount',
                    style: tt.badgeOnPrimary,
                  ),
                )
              else if (badgeCount > 0)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: appColors.warningContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$badgeCount chờ duyệt',
                    style: tt.badgePrimary,
                  ),
                ),
              Icon(
                Icons.chevron_right_rounded,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminPendingShopsScreen extends StatefulWidget {
  final VoidCallback onChanged;

  const _AdminPendingShopsScreen({required this.onChanged});

  @override
  State<_AdminPendingShopsScreen> createState() =>
      _AdminPendingShopsScreenState();
}

class _AdminPendingShopsScreenState extends State<_AdminPendingShopsScreen> {
  List<ShopEntity> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await sl<ShopRepository>().getAdminPendingShops();
    if (!mounted) return;
    setState(() {
      _pending = res.data ?? [];
      _loading = false;
    });
  }

  Future<void> _approve(ShopEntity shop) async {
    final cs = context.colorScheme;
    final res = await sl<ShopRepository>().approveShopByAdmin(shop.id);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: cs.error, content: Text(f.message)),
      ),
      onSuccess: (_) {
        widget.onChanged();
        _load();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: Text(
              'Đã phê duyệt quán "${shop.name}"! Chủ quán đã được nâng lên Quản lý.',
            ),
          ),
        );
      },
    );
  }

  Future<void> _reject(ShopEntity shop) async {
    final cs = context.colorScheme;
    final rejectionReason = await showDialog<String>(
      context: context,
      builder: (_) => _AdminReasonDialog(
        title: 'Từ chối yêu cầu mở quán',
        description:
            'Nhập ghi chú lý do không phê duyệt quán "${shop.name}". Ghi chú này sẽ được gửi trực tiếp về thông báo cho người đăng ký:',
        fieldLabel: 'Lý do từ chối duyệt quán *',
        hintText:
            'VD: Ảnh CCCD hoặc Giấy phép kinh doanh bị mờ, vui lòng chụp rõ nét hơn...',
        submitLabel: 'Gửi lý do & Từ chối',
        submitColor: cs.error,
        submitTextColor: cs.onError,
        emptyError:
            'Vui lòng nhập lý do từ chối để thông báo cho người đăng ký',
      ),
    );
    if (rejectionReason == null || rejectionReason.isEmpty || !mounted) return;

    final res = await sl<ShopRepository>().deleteShopByAdmin(
      shop.id,
      reason: rejectionReason,
    );
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: cs.error, content: Text(f.message)),
      ),
      onSuccess: (_) {
        widget.onChanged();
        _load();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: Text(
              'Đã từ chối mở quán "${shop.name}" và gửi lý do về thông báo cho người đăng ký.',
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Duyệt mở quán (Chờ duyệt)'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pending.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Hiện không có yêu cầu đăng ký mở quán nào đang chờ duyệt.',
                      textAlign: TextAlign.center,
                      style: tt.bodyMuted,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _pending.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, i) {
                    final shop = _pending[i];
                    return InkWell(
                      onTap: () => _showPendingShopDetailSheet(shop),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: appColors.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    shop.coverImageUrl,
                                    width: 68,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 68,
                                      height: 68,
                                      color: cs.primaryContainer,
                                      child: Icon(
                                        Icons.storefront_rounded,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              shop.name,
                                              style: tt.cardTitle,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: appColors.warningContainer,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              'Chờ duyệt',
                                              style: tt.badgeWarning,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        shop.address,
                                        style: tt.bodySmallMuted,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'SĐT quán: ${shop.phone} • Giờ mở cửa: ${shop.openTime} - ${shop.closeTime}',
                                        style: tt.bodySmallMuted,
                                      ),
                                      if (shop.subscriptionPlan != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Gói: ${shop.subscriptionPlan!.label}'
                                          '${shop.paymentAmount > 0 ? ' (${AppFormatters.formatVnd(shop.paymentAmount)})' : ''}',
                                          style: tt.bodySmallPrimary,
                                        ),
                                      ],
                                      if (shop.applicantFullName.isNotEmpty ||
                                          shop.ownerName.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          'Họ tên đăng ký: ${shop.applicantFullName.isNotEmpty ? shop.applicantFullName : shop.ownerName}'
                                          '${shop.ownerEmail.isNotEmpty ? ' (${shop.ownerEmail})' : ''}',
                                          style: tt.captionStrong,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (shop.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                shop.description,
                                style: tt.bodyRegular,
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _reject(shop),
                                    icon: Icon(
                                      Icons.close_rounded,
                                      color: cs.error,
                                      size: 18,
                                    ),
                                    label: Text(
                                      'Từ chối',
                                      style: tt.buttonLabelDanger,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _approve(shop),
                                    icon: const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Duyệt mở quán'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  void _showPendingShopDetailSheet(ShopEntity shop) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final ac = context.appColors;
    final center = LatLng(shop.latitude, shop.longitude);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.95,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Chi tiết hồ sơ đăng ký quán',
                          style: tt.dialogTitle,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          shop.coverImageUrl,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 180,
                            color: cs.primaryContainer,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.storefront_rounded,
                              size: 48,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(shop.name, style: tt.pageTitle),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: ac.warningContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text('Chờ duyệt', style: tt.badgeWarning),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildDetailItem(
                        icon: Icons.workspace_premium_outlined,
                        label: 'Gói đăng ký',
                        value: shop.subscriptionPlan?.label ??
                            (shop.isCooperation
                                ? 'Gói Hợp tác'
                                : 'Gói Thành viên'),
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.payments_outlined,
                        label: 'Thông tin thanh toán SePay',
                        value: [
                          if (shop.paymentAmount > 0)
                            AppFormatters.formatVnd(shop.paymentAmount),
                          if (shop.paymentCode.isNotEmpty)
                            'Mã GD: ${shop.paymentCode}',
                          if (shop.paidAt != null)
                            'Thanh toán lúc: ${AppFormatters.formatDateDdMmYyyy(shop.paidAt!)}',
                        ].join(' • ').isEmpty
                            ? 'Đã xác nhận thanh toán'
                            : [
                                if (shop.paymentAmount > 0)
                                  AppFormatters.formatVnd(shop.paymentAmount),
                                if (shop.paymentCode.isNotEmpty)
                                  'Mã GD: ${shop.paymentCode}',
                                if (shop.paidAt != null)
                                  AppFormatters.formatDateDdMmYyyy(
                                      shop.paidAt!),
                              ].join(' • '),
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.location_on_outlined,
                        label: 'Địa chỉ chi tiết',
                        value: shop.address,
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.phone_outlined,
                        label: 'Số điện thoại liên hệ',
                        value: shop.phone,
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.schedule_rounded,
                        label: 'Giờ hoạt động',
                        value: '${shop.openTime} - ${shop.closeTime}',
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.description_outlined,
                        label: 'Mô tả cửa hàng',
                        value: shop.description.trim().isEmpty
                            ? 'Chưa cập nhật mô tả'
                            : shop.description,
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.badge_outlined,
                        label: 'Họ và tên người đăng ký',
                        value: shop.applicantFullName.trim().isNotEmpty
                            ? shop.applicantFullName
                            : (shop.ownerName.trim().isNotEmpty
                                ? shop.ownerName
                                : 'Chưa cập nhật'),
                        tt: tt,
                        cs: cs,
                      ),
                      _buildDetailItem(
                        icon: Icons.person_outline_rounded,
                        label: 'Tài khoản đăng ký',
                        value: [
                          if (shop.ownerName.isNotEmpty) shop.ownerName,
                          if (shop.ownerEmail.isNotEmpty) shop.ownerEmail,
                          if (shop.ownerPhone.isNotEmpty) shop.ownerPhone,
                        ].join(' • '),
                        tt: tt,
                        cs: cs,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Hồ sơ giấy tờ & Hình ảnh đính kèm (Bấm vào ảnh để xem rõ)',
                        style: tt.sectionTitle,
                      ),
                      const SizedBox(height: 8),
                      _buildVerificationImagesGrid(sheetCtx, shop, cs, tt),
                      const SizedBox(height: 16),
                      Text(
                        'Vị trí đã ghim trên bản đồ OpenStreetMap',
                        style: tt.sectionTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tọa độ: ${shop.latitude.toStringAsFixed(5)}, ${shop.longitude.toStringAsFixed(5)}',
                        style: tt.captionMuted,
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          height: 190,
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: center,
                              initialZoom: 15,
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: AppConstants.osmTileUrl,
                                userAgentPackageName:
                                    AppConstants.osmUserAgentPackage,
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: center,
                                    width: 44,
                                    height: 44,
                                    child: Icon(
                                      Icons.location_on_rounded,
                                      size: 40,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _reject(shop);
                          },
                          icon: Icon(Icons.close_rounded, color: cs.error),
                          label: Text('Từ chối', style: tt.buttonLabelDanger),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _approve(shop);
                          },
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: const Text('Duyệt mở quán'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildDetailItem({
    required IconData icon,
    required String label,
    required String value,
    required AppTextStyles tt,
    required ColorScheme cs,
  }) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: tt.captionMuted),
                const SizedBox(height: 2),
                Text(value, style: tt.bodyRegular),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationImagesGrid(
    BuildContext context,
    ShopEntity shop,
    ColorScheme cs,
    AppTextStyles tt,
  ) {
    final items = <({String label, String url})>[
      if (shop.coverImageUrl.trim().isNotEmpty)
        (label: 'Ảnh bìa quán', url: shop.coverImageUrl.trim()),
      if (shop.storefrontImageUrl.trim().isNotEmpty)
        (label: 'Ảnh mặt tiền quán', url: shop.storefrontImageUrl.trim()),
      if (shop.priceListImageUrl.trim().isNotEmpty)
        (label: 'Ảnh bảng giá dịch vụ', url: shop.priceListImageUrl.trim()),
      if (shop.cccdFrontUrl.trim().isNotEmpty)
        (label: 'CCCD mặt trước', url: shop.cccdFrontUrl.trim()),
      if (shop.cccdBackUrl.trim().isNotEmpty)
        (label: 'CCCD mặt sau', url: shop.cccdBackUrl.trim()),
      if (shop.businessLicenseUrl.trim().isNotEmpty)
        (label: 'Giấy phép kinh doanh', url: shop.businessLicenseUrl.trim()),
    ];

    if (items.isEmpty) {
      return Text(
        'Người đăng ký chưa đính kèm ảnh giấy tờ.',
        style: tt.bodySmallMuted,
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.18,
      ),
      itemBuilder: (ctx, i) {
        final doc = items[i];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showZoomableImageDialog(
            context,
            title: doc.label,
            imageUrl: doc.url,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        doc.url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: cs.surfaceContainerLow,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cs.inverseSurface.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.zoom_in_rounded,
                                size: 13,
                                color: cs.onInverseSurface,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Xem rõ',
                                style: tt.captionOnPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    doc.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.captionStrong,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showZoomableImageDialog(
    BuildContext context, {
    required String title,
    required String imageUrl,
  }) {
    _showAdminTransparentImagePopup(
      context,
      title: title,
      imageUrl: imageUrl,
    );
  }
}

void _showAdminTransparentImagePopup(
  BuildContext context, {
  required String title,
  required String imageUrl,
}) {
  final cs = context.colorScheme;
  final tt = context.appTextStyles;
  final appColors = context.appColors;

  showDialog<void>(
    context: context,
    barrierColor: cs.scrim.withValues(alpha: 0.55),
    builder: (dialogCtx) => Dialog(
      backgroundColor: cs.surface.withValues(alpha: 0),
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: appColors.cardShadow,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: tt.cardTitle,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    color: cs.onSurface,
                  ),
                  tooltip: 'Đóng',
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(18),
                boxShadow: appColors.cardShadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.5,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Không thể tải hình ảnh',
                      style: tt.bodyRegular,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AdminReasonDialog extends StatefulWidget {
  final String title;
  final String description;
  final String fieldLabel;
  final String hintText;
  final String submitLabel;
  final String emptyError;
  final Color submitColor;
  final Color submitTextColor;

  const _AdminReasonDialog({
    required this.title,
    required this.description,
    required this.fieldLabel,
    required this.hintText,
    required this.submitLabel,
    required this.emptyError,
    required this.submitColor,
    required this.submitTextColor,
  });

  @override
  State<_AdminReasonDialog> createState() => _AdminReasonDialogState();
}

class _AdminReasonDialogState extends State<_AdminReasonDialog> {
  final _reasonController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _errorText = widget.emptyError);
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final tt = context.appTextStyles;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.description, style: tt.bodyRegular),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              minLines: 3,
              maxLines: 4,
              autofocus: true,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: widget.fieldLabel,
                hintText: widget.hintText,
                errorText: _errorText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.submitColor,
            foregroundColor: widget.submitTextColor,
          ),
          onPressed: _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}

class _AdminActiveShopsScreen extends StatefulWidget {
  final VoidCallback onChanged;

  const _AdminActiveShopsScreen({required this.onChanged});

  @override
  State<_AdminActiveShopsScreen> createState() =>
      _AdminActiveShopsScreenState();
}

class _AdminActiveShopsScreenState extends State<_AdminActiveShopsScreen> {
  List<ShopEntity> _shops = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await sl<ShopRepository>().getAdminActiveShops();
    if (!mounted) return;
    setState(() {
      _shops = res.data ?? [];
      _loading = false;
    });
  }

  Future<void> _confirmDeleteShop(ShopEntity shop) async {
    final cs = context.colorScheme;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _AdminReasonDialog(
        title: 'Xoá quán khỏi hệ thống?',
        description:
            'Nhập ghi chú gửi cho quản lý quán "${shop.name}". Ghi chú sẽ được gửi trong thông báo sau khi xoá quán. Chủ quán và các Barber thuộc quán sẽ chuyển về vai trò Khách hàng.',
        fieldLabel: 'Ghi chú lý do xoá quán *',
        hintText: 'Ví dụ: Quán vi phạm quy định của hệ thống...',
        submitLabel: 'Gửi ghi chú & Xoá quán',
        submitColor: cs.error,
        submitTextColor: cs.onError,
        emptyError: 'Vui lòng nhập lý do để gửi thông báo cho quản lý quán',
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;

    final res = await sl<ShopRepository>().deleteShopByAdmin(
      shop.id,
      reason: reason,
    );
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: cs.error, content: Text(f.message)),
      ),
      onSuccess: (_) {
        widget.onChanged();
        _load();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: Text('Đã xoá quán "${shop.name}" khỏi hệ thống!'),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: Text('Danh sách quán (${_shops.length})'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _shops.isEmpty
              ? Center(
                  child: Text(
                    'Chưa có quán nào đang hoạt động.',
                    style: tt.bodyMuted,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _shops.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, i) {
                    final shop = _shops[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _showActiveShopDetailSheet(shop),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: appColors.cardShadow,
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(
                                shop.coverImageUrl,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 64,
                                  height: 64,
                                  color: cs.primaryContainer,
                                  child: Icon(
                                    Icons.storefront_rounded,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shop.name,
                                    style: tt.cardTitle,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    shop.address,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: tt.bodySmallMuted,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    shop.hasRating
                                        ? 'SĐT: ${shop.phone} • ★ ${shop.rating.toStringAsFixed(1)}'
                                        : 'SĐT: ${shop.phone}',
                                    style: tt.bodySmallPrimary,
                                  ),
                                  if (shop.ownerName.isNotEmpty)
                                    Text(
                                      'Chủ quán: ${shop.ownerName}',
                                      style: tt.captionMuted,
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Xoá quán khỏi hệ thống',
                              onPressed: () => _confirmDeleteShop(shop),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: cs.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  void _showActiveShopDetailSheet(ShopEntity shop) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final center = LatLng(shop.latitude, shop.longitude);

    final docItems = <({String label, String url})>[
      if (shop.coverImageUrl.trim().isNotEmpty)
        (label: 'Ảnh bìa quán', url: shop.coverImageUrl.trim()),
      if (shop.storefrontImageUrl.trim().isNotEmpty)
        (label: 'Ảnh mặt tiền quán', url: shop.storefrontImageUrl.trim()),
      if (shop.priceListImageUrl.trim().isNotEmpty)
        (label: 'Ảnh bảng giá dịch vụ', url: shop.priceListImageUrl.trim()),
      if (shop.cccdFrontUrl.trim().isNotEmpty)
        (label: 'CCCD mặt trước', url: shop.cccdFrontUrl.trim()),
      if (shop.cccdBackUrl.trim().isNotEmpty)
        (label: 'CCCD mặt sau', url: shop.cccdBackUrl.trim()),
      if (shop.businessLicenseUrl.trim().isNotEmpty)
        (label: 'Giấy phép kinh doanh', url: shop.businessLicenseUrl.trim()),
      ...shop.galleryUrls
          .where(
            (u) =>
                u.trim().isNotEmpty &&
                u.trim() != shop.coverImageUrl.trim() &&
                u.trim() != shop.storefrontImageUrl.trim() &&
                u.trim() != shop.priceListImageUrl.trim(),
          )
          .map((u) => (label: 'Ảnh không gian quán', url: u.trim())),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.95,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Thông tin chi tiết quán',
                          style: tt.dialogTitle,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    children: [
                      GestureDetector(
                        onTap: () => _showAdminTransparentImagePopup(
                          sheetCtx,
                          title: 'Ảnh bìa: ${shop.name}',
                          imageUrl: shop.coverImageUrl,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(
                            shop.coverImageUrl,
                            height: 180,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              height: 180,
                              color: cs.primaryContainer,
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.storefront_rounded,
                                size: 48,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(shop.name, style: tt.pageTitle),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Đang hoạt động',
                              style: tt.badgePrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildActiveShopInfoRow(
                        icon: Icons.workspace_premium_outlined,
                        label: 'Gói đăng ký',
                        value: [
                          shop.subscriptionPlan?.label ??
                              (shop.isCooperation
                                  ? 'Gói Hợp tác'
                                  : 'Gói Thành viên'),
                          if (shop.subscriptionExpiresAt != null)
                            'Hạn đến: ${AppFormatters.formatDateDdMmYyyy(shop.subscriptionExpiresAt!)}',
                        ].join(' • '),
                        tt: tt,
                        cs: cs,
                      ),
                      if (shop.paymentAmount > 0 || shop.paymentCode.isNotEmpty)
                        _buildActiveShopInfoRow(
                          icon: Icons.payments_outlined,
                          label: 'Thanh toán SePay',
                          value: [
                            if (shop.paymentAmount > 0)
                              AppFormatters.formatVnd(shop.paymentAmount),
                            if (shop.paymentCode.isNotEmpty)
                              'Mã GD: ${shop.paymentCode}',
                            if (shop.paidAt != null)
                              AppFormatters.formatDateDdMmYyyy(shop.paidAt!),
                          ].join(' • '),
                          tt: tt,
                          cs: cs,
                        ),
                      _buildActiveShopInfoRow(
                        icon: Icons.badge_outlined,
                        label: 'Họ và tên người đăng ký',
                        value: shop.applicantFullName.trim().isNotEmpty
                            ? shop.applicantFullName
                            : (shop.ownerName.trim().isNotEmpty
                                ? shop.ownerName
                                : 'Chủ quán'),
                        tt: tt,
                        cs: cs,
                      ),
                      _buildActiveShopInfoRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Tài khoản chủ quán',
                        value: [
                          if (shop.ownerName.isNotEmpty) shop.ownerName,
                          if (shop.ownerEmail.isNotEmpty) shop.ownerEmail,
                          if (shop.ownerPhone.isNotEmpty) shop.ownerPhone,
                        ].join(' • '),
                        tt: tt,
                        cs: cs,
                      ),
                      _buildActiveShopInfoRow(
                        icon: Icons.location_on_outlined,
                        label: 'Địa chỉ chi tiết',
                        value: shop.address,
                        tt: tt,
                        cs: cs,
                      ),
                      _buildActiveShopInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Số điện thoại liên hệ',
                        value: shop.phone,
                        tt: tt,
                        cs: cs,
                      ),
                      _buildActiveShopInfoRow(
                        icon: Icons.schedule_rounded,
                        label: 'Giờ hoạt động',
                        value: '${shop.openTime} - ${shop.closeTime}',
                        tt: tt,
                        cs: cs,
                      ),
                      if (shop.hasRating)
                        _buildActiveShopInfoRow(
                          icon: Icons.star_outline_rounded,
                          label: 'Đánh giá khách hàng',
                          value:
                              '${shop.rating.toStringAsFixed(1)} ⭐ (${shop.reviewCount} lượt đánh giá)',
                          tt: tt,
                          cs: cs,
                        ),
                      _buildActiveShopInfoRow(
                        icon: Icons.description_outlined,
                        label: 'Mô tả cửa hàng',
                        value: shop.description.trim().isEmpty
                            ? 'Chưa cập nhật mô tả'
                            : shop.description,
                        tt: tt,
                        cs: cs,
                      ),
                      if (docItems.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Hồ sơ giấy tờ & Hình ảnh quán (Bấm vào ảnh để xem rõ)',
                          style: tt.sectionTitle,
                        ),
                        const SizedBox(height: 8),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: docItems.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.18,
                          ),
                          itemBuilder: (ctx, idx) {
                            final doc = docItems[idx];
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showAdminTransparentImagePopup(
                                sheetCtx,
                                title: doc.label,
                                imageUrl: doc.url,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: cs.outlineVariant),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Image.network(
                                        doc.url,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          color: cs.surfaceContainerLow,
                                          alignment: Alignment.center,
                                          child: Icon(
                                            Icons.broken_image_outlined,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      child: Text(
                                        doc.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tt.captionStrong,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Vị trí quán trên bản đồ OpenStreetMap',
                        style: tt.sectionTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tọa độ: ${shop.latitude.toStringAsFixed(5)}, ${shop.longitude.toStringAsFixed(5)}',
                        style: tt.captionMuted,
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          height: 190,
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: center,
                              initialZoom: 15,
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: AppConstants.osmTileUrl,
                                userAgentPackageName:
                                    AppConstants.osmUserAgentPackage,
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: center,
                                    width: 44,
                                    height: 44,
                                    child: Icon(
                                      Icons.location_on_rounded,
                                      size: 40,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildActiveShopInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required AppTextStyles tt,
    required ColorScheme cs,
  }) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: tt.captionMuted),
                const SizedBox(height: 2),
                Text(value, style: tt.bodyRegular),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminShopReportsScreen extends StatefulWidget {
  final VoidCallback onChanged;

  const _AdminShopReportsScreen({required this.onChanged});

  @override
  State<_AdminShopReportsScreen> createState() =>
      _AdminShopReportsScreenState();
}

class _AdminShopReportsScreenState extends State<_AdminShopReportsScreen> {
  List<ShopReportEntity> _reports = [];
  List<ReviewReportEntity> _reviewReports = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await sl<ShopRepository>().getAdminShopReports();
    final revRes = await sl<ShopRepository>().getAdminReviewReports();
    if (!mounted) return;
    setState(() {
      _reports = res.data ?? [];
      _reviewReports = revRes.data ?? [];
      _loading = false;
    });
  }

  Future<void> _deleteReview(ReviewReportEntity r) async {
    final cs = context.colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Xoá đánh giá vi phạm?'),
        content: Text(
          'Bạn có chắc muốn xoá đánh giá "${r.reviewComment}" của "${r.reviewCustomerName}" khỏi quán "${r.shopName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: cs.error, foregroundColor: cs.onError),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await sl<ShopRepository>().deleteReviewByAdmin(r.reviewId);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message), backgroundColor: cs.error),
      ),
      onSuccess: (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xoá đánh giá vi phạm')),
        );
        _load();
        widget.onChanged();
      },
    );
  }

  Future<void> _dismissReviewReport(ReviewReportEntity r) async {
    final res = await sl<ShopRepository>().dismissReviewReport(r.id);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(f.message),
            backgroundColor: context.colorScheme.error),
      ),
      onSuccess: (_) {
        _load();
        widget.onChanged();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Trung tâm Báo cáo'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Báo cáo quán (${_reports.length})'),
              Tab(text: 'Báo cáo đánh giá (${_reviewReports.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  // Tab 1: Báo cáo quán
                  _reports.isEmpty
                      ? Center(
                          child: Text(
                            'Hiện chưa có báo cáo nào về các quán.',
                            style: tt.bodyMuted,
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _reports.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (ctx, i) {
                              final r = _reports[i];
                              final reporterContact = [
                                if (r.reporterEmail.trim().isNotEmpty)
                                  r.reporterEmail.trim(),
                                if (r.reporterPhone.trim().isNotEmpty)
                                  r.reporterPhone.trim(),
                              ].join(' • ');

                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: appColors.cardShadow,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.flag_rounded,
                                            color: cs.error, size: 20),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text('Báo cáo vi phạm quán',
                                              style: tt.cardTitle),
                                        ),
                                        Text(
                                          AppFormatters.formatRelativeTime(
                                              r.createdAt),
                                          style: tt.captionMuted,
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 20),
                                    Text('Người báo cáo',
                                        style: tt.captionMuted),
                                    const SizedBox(height: 2),
                                    Text(
                                      reporterContact.isNotEmpty
                                          ? '${r.reporterName} ($reporterContact)'
                                          : r.reporterName,
                                      style: tt.bodyStrong,
                                    ),
                                    const SizedBox(height: 10),
                                    Text('Quán bị báo cáo',
                                        style: tt.captionMuted),
                                    const SizedBox(height: 2),
                                    Text(
                                      r.shopAddress.trim().isNotEmpty
                                          ? '${r.shopName} • ${r.shopAddress}'
                                          : r.shopName,
                                      style: tt.bodyStrong,
                                    ),
                                    const SizedBox(height: 10),
                                    Text('Nội dung báo cáo',
                                        style: tt.captionMuted),
                                    const SizedBox(height: 4),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: cs.errorContainer
                                            .withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child:
                                          Text(r.reason, style: tt.bodyRegular),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),

                  // Tab 2: Báo cáo đánh giá
                  _reviewReports.isEmpty
                      ? Center(
                          child: Text(
                            'Hiện chưa có báo cáo nào về đánh giá.',
                            style: tt.bodyMuted,
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _reviewReports.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (ctx, i) {
                              final r = _reviewReports[i];
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: appColors.cardShadow,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.report_problem_rounded,
                                            color: cs.error, size: 20),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Báo cáo đánh giá',
                                            style: tt.cardTitle,
                                          ),
                                        ),
                                        Text(
                                          AppFormatters.formatRelativeTime(
                                              r.createdAt),
                                          style: tt.captionMuted,
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 20),
                                    Text('Người báo cáo: ${r.reporterName}',
                                        style: tt.bodySmallStrong),
                                    const SizedBox(height: 4),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: cs.errorContainer
                                            .withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text('Lý do: "${r.reason}"',
                                          style: tt.bodyRegular),
                                    ),
                                    const SizedBox(height: 12),
                                    Text('Nội dung đánh giá bị báo cáo:',
                                        style: tt.captionMuted),
                                    const SizedBox(height: 6),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: cs.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                            color: cs.outlineVariant),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  r.reviewCustomerName.isNotEmpty
                                                      ? r.reviewCustomerName
                                                      : 'Kh\u00e1ch h\u00e0ng',
                                                  style: tt.bodyStrong,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: List.generate(
                                                  r.reviewRating,
                                                  (_) => Icon(
                                                      Icons.star_rounded,
                                                      size: 14,
                                                      color: appColors.starRating),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (r.shopName.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              r.shopName,
                                              style: tt.bodySmallPrimary,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Text(
                                            r.reviewComment.isNotEmpty
                                                ? r.reviewComment
                                                : '(Không có bình luận)',
                                            style: tt.bodyRegular,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton(
                                          onPressed: () =>
                                              _dismissReviewReport(r),
                                          child: const Text('Bỏ qua'),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: cs.error,
                                            foregroundColor: cs.onError,
                                          ),
                                          onPressed: () => _deleteReview(r),
                                          icon: const Icon(Icons.delete_rounded,
                                              size: 16),
                                          label: const Text('Xoá đánh giá'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                ],
              ),
      ),
    );
  }
}

/// Màn hình Quản lý Banner quảng cáo:
/// Admin xem danh sách và Thêm 1 trong 3 loại:
/// Loại 1: Banner cho quán (Admin chọn 1 quán, bấm vào ra chi tiết quán)
/// Loại 2: Banner giảm giá (Admin chọn 1 mã giảm giá còn hiệu lực, bấm vào ra Trang nổi bật)
/// Loại 3: Banner ảnh (Admin nhập ảnh, bấm vào không có hành động)
class _AdminBannersScreen extends StatefulWidget {
  final List<ShopEntity> activeShops;
  final VoidCallback onChanged;

  const _AdminBannersScreen({
    required this.activeShops,
    required this.onChanged,
  });

  @override
  State<_AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<_AdminBannersScreen> {
  List<BannerEntity> _banners = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await sl<ShopRepository>().getAdminBanners();
    if (!mounted) return;
    setState(() {
      _banners = res.data ?? [];
      _loading = false;
    });
  }

  Future<void> _toggleActive(BannerEntity banner) async {
    final res = await sl<ShopRepository>().toggleBannerActive(banner.id);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(f.message),
            backgroundColor: context.colorScheme.error),
      ),
      onSuccess: (_) {
        _load();
        widget.onChanged();
      },
    );
  }

  Future<void> _confirmDelete(BannerEntity banner) async {
    final cs = context.colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Xoá banner này?'),
        content: Text('Bạn có chắc muốn xoá banner "${banner.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: cs.error, foregroundColor: cs.onError),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await sl<ShopRepository>().deleteBanner(banner.id);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message), backgroundColor: cs.error),
      ),
      onSuccess: (_) {
        _load();
        widget.onChanged();
      },
    );
  }

  Future<void> _openBannerEditor({BannerEntity? existing}) async {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;

    // Lấy danh sách mã giảm giá còn hiệu lực
    final discountsRes = await sl<ShopRepository>().getDiscountCodes();
    final now = DateTime.now();
    final allDiscounts = discountsRes.data ?? const <DiscountCodeEntity>[];
    final discountOptions = allDiscounts
        .where(
          (d) => d.isActiveAt(now) || d.id == existing?.discountCodeId,
        )
        .toList();
    final bannerShops = widget.activeShops
        .where(
          (shop) =>
              shop.subscriptionPlan != null &&
              (shop.subscriptionExpiresAt == null ||
                  shop.subscriptionExpiresAt!.isAfter(now)),
        )
        .toList();

    if (!mounted) return;

    var bannerTitle = existing?.title ?? '';
    var imageUrl = existing?.imageUrl ?? '';
    var didSave = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        BannerType selectedType = existing?.type ?? BannerType.shop;
        ShopEntity? selectedShop = bannerShops
            .where((s) => s.id == existing?.shopId)
            .firstOrNull;
        selectedShop ??= bannerShops.isNotEmpty ? bannerShops.first : null;
        DiscountCodeEntity? selectedDiscount = discountOptions
            .where((d) => d.id == existing?.discountCodeId)
            .firstOrNull;
        selectedDiscount ??=
            discountOptions.isNotEmpty ? discountOptions.first : null;
        bool submitting = false;
        String? errorText;

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;

            void submit() async {
              if (!ctx.mounted || submitting) return;
              setModalState(() {
                errorText = null;
                submitting = true;
              });

              Result<BannerEntity> res;
              if (selectedType == BannerType.shop) {
                if (selectedShop == null) {
                  setModalState(() {
                    errorText = 'Vui lòng chọn 1 quán';
                    submitting = false;
                  });
                  return;
                }
                res = existing == null
                    ? await sl<ShopRepository>().createBanner(
                        type: BannerType.shop,
                        shopId: selectedShop!.id,
                        title: bannerTitle.trim().isNotEmpty
                            ? bannerTitle.trim()
                            : selectedShop!.name,
                        imageUrl: selectedShop!.coverImageUrl.isNotEmpty
                            ? selectedShop!.coverImageUrl
                            : 'https://images.unsplash.com/photo-1585747860715-2ba37e788b70?w=1000&q=80',
                      )
                    : await sl<ShopRepository>().updateBanner(
                        id: existing.id,
                        title: bannerTitle,
                        shopId: selectedShop!.id,
                      );
              } else if (selectedType == BannerType.discount) {
                if (selectedDiscount == null) {
                  setModalState(() {
                    errorText = 'Vui lòng chọn 1 mã giảm giá còn hiệu lực';
                    submitting = false;
                  });
                  return;
                }
                res = existing == null
                    ? await sl<ShopRepository>().createBanner(
                        type: BannerType.discount,
                        discountCodeId: selectedDiscount!.id,
                        title: bannerTitle.trim().isNotEmpty
                            ? bannerTitle.trim()
                            : selectedDiscount!.name,
                      )
                    : await sl<ShopRepository>().updateBanner(
                        id: existing.id,
                        title: bannerTitle,
                        discountCodeId: selectedDiscount!.id,
                      );
              } else {
                final url = imageUrl.trim();
                if (url.isEmpty) {
                  setModalState(() {
                    errorText = 'Vui lòng chọn ảnh hoặc nhập URL ảnh';
                    submitting = false;
                  });
                  return;
                }
                res = existing == null
                    ? await sl<ShopRepository>().createBanner(
                        type: BannerType.image,
                        title: bannerTitle.trim().isNotEmpty
                            ? bannerTitle.trim()
                            : 'Banner quảng cáo',
                        imageUrl: url,
                      )
                    : await sl<ShopRepository>().updateBanner(
                        id: existing.id,
                        title: bannerTitle,
                        imageUrl: url,
                      );
              }

              if (!mounted || !ctx.mounted) return;
              res.fold(
                onFailure: (f) {
                  if (!ctx.mounted) return;
                  setModalState(() {
                    errorText = f.message;
                    submitting = false;
                  });
                },
                onSuccess: (_) {
                  didSave = true;
                  Navigator.pop(ctx);
                },
              );
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.add_photo_alternate_rounded,
                            color: cs.primary),
                        const SizedBox(width: 10),
                        Text(
                          existing == null
                              ? 'Thêm Banner mới'
                              : 'Chỉnh sửa Banner',
                          style: tt.sectionTitle,
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (existing == null)
                      Text('Chọn loại banner:', style: tt.bodyStrong),
                    const SizedBox(height: 8),
                    if (existing == null)
                      SegmentedButton<BannerType>(
                        segments: const [
                          ButtonSegment(
                            value: BannerType.shop,
                            label: Text('Quán'),
                            icon: Icon(Icons.storefront_rounded),
                          ),
                          ButtonSegment(
                            value: BannerType.discount,
                            label: Text('Giảm giá'),
                            icon: Icon(Icons.local_offer_rounded),
                          ),
                          ButtonSegment(
                            value: BannerType.image,
                            label: Text('Ảnh'),
                            icon: Icon(Icons.image_rounded),
                          ),
                        ],
                        selected: {selectedType},
                        onSelectionChanged: (set) {
                          setModalState(() => selectedType = set.first);
                        },
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(selectedType.label, style: tt.badgePrimary),
                      ),
                    const SizedBox(height: 16),

                    // Chi tiết từng loại
                    if (selectedType == BannerType.shop) ...[
                      Text('Chọn quán hiển thị trên banner:',
                          style: tt.captionMuted),
                      const SizedBox(height: 6),
                      if (bannerShops.isEmpty)
                        Text('Hệ thống hiện chưa có quán nào đang hoạt động.',
                            style: tt.bodySmallDanger)
                      else
                        DropdownButtonFormField<ShopEntity>(
                          value: selectedShop,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                          ),
                          items: bannerShops.map((s) {
                            return DropdownMenuItem(
                              value: s,
                              child: Text('${s.name} (${s.address})',
                                  overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setModalState(() => selectedShop = val);
                          },
                        ),
                      const SizedBox(height: 10),
                      Text(
                        '💡 Khi người dùng đăng nhập sẽ thấy banner quán này, bấm vào sẽ mở chi tiết quán.',
                        style: tt.captionMuted,
                      ),
                    ] else if (selectedType == BannerType.discount) ...[
                      Text('Chọn mã giảm giá còn hiệu lực:',
                          style: tt.captionMuted),
                      const SizedBox(height: 6),
                      if (discountOptions.isEmpty)
                        Text(
                            'Không có mã giảm giá nào còn hiệu lực. Vui lòng tạo mã trước.',
                            style: tt.bodySmallDanger)
                      else
                        DropdownButtonFormField<DiscountCodeEntity>(
                          value: selectedDiscount,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                          ),
                          items: discountOptions.map((d) {
                            return DropdownMenuItem(
                              value: d,
                              child: Text('${d.name} (-${d.discountPercent}%)',
                                  overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setModalState(() => selectedDiscount = val);
                          },
                        ),
                      const SizedBox(height: 10),
                      Text(
                        '💡 Người dùng bấm vào banner này sẽ được chuyển ngay đến Trang Nổi bật.',
                        style: tt.captionMuted,
                      ),
                    ] else ...[
                      SingleImagePickerField(
                        key: ValueKey(
                            'admin_banner_image_${existing?.id ?? 'new'}'),
                        label: 'Ảnh banner (khung 3:4)',
                        initialUrl: imageUrl,
                        aspectRatio: 3 / 4,
                        onChanged: (url) => imageUrl = url,
                        hintText: 'Dán URL ảnh hoặc chọn ảnh trong thư viện',
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '💡 Ảnh sẽ được căn chỉnh theo khung banner 3:4; bấm vào banner để xem.',
                        style: tt.captionMuted,
                      ),
                    ],

                    const SizedBox(height: 14),
                    Text('Tiêu đề banner (tuỳ chọn):', style: tt.captionMuted),
                    const SizedBox(height: 6),
                    TextFormField(
                      initialValue: bannerTitle,
                      onChanged: (value) => bannerTitle = value,
                      decoration: InputDecoration(
                        hintText: 'Nhập tiêu đề hoặc để trống theo mặc định...',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),

                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(errorText!, style: tt.bodySmallDanger),
                    ],

                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: submitting ? null : submit,
                        icon: submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.check_rounded),
                        label: Text(
                          existing == null
                              ? 'Tạo & Đăng Banner'
                              : 'Lưu thay đổi',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (!mounted) return;
    await _load();
    if (didSave && mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final ac = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: Text('Quản lý Banner (${_banners.length})'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openBannerEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm banner'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _banners.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Chưa có banner nào.\nBấm "Thêm banner" để chọn 1 trong 3 loại banner (Quán, Giảm giá, Ảnh).',
                      textAlign: TextAlign.center,
                      style: tt.bodyMuted,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    itemCount: _banners.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final b = _banners[i];
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: ac.cardShadow,
                          border: Border.all(
                            color: b.isActive ? cs.primary : cs.outlineVariant,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (b.type == BannerType.discount)
                              Container(
                                width: 80,
                                height: 70,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [cs.inverseSurface, cs.primary],
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.local_offer_rounded,
                                        color: cs.onPrimary, size: 19),
                                    const SizedBox(height: 3),
                                    Text(
                                      '-${b.discountPercent}%',
                                      style: tt.badgePrimary.copyWith(
                                        color: cs.onPrimary,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  b.imageUrl,
                                  width: 80,
                                  height: 70,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 80,
                                    height: 70,
                                    color: cs.surfaceContainerHighest,
                                    child: Icon(
                                        Icons.image_not_supported_rounded,
                                        color: cs.onSurfaceVariant),
                                  ),
                                ),
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: b.type == BannerType.shop
                                              ? cs.primaryContainer
                                              : b.type == BannerType.discount
                                                  ? ac.warningContainer
                                                  : cs.secondaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          b.type.label,
                                          style: b.type == BannerType.shop
                                              ? tt.badgePrimary
                                              : b.type == BannerType.discount
                                                  ? tt.badgeWarning
                                                  : tt.badgeSecondary,
                                        ),
                                      ),
                                      const Spacer(),
                                      Switch(
                                        value: b.isActive,
                                        onChanged: (_) => _toggleActive(b),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    b.title,
                                    style: tt.cardTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (b.type == BannerType.shop &&
                                      b.shopName != null &&
                                      b.shopName!.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text('Quán: ${b.shopName}',
                                        style: tt.bodySmallPrimary),
                                  ] else if (b.type == BannerType.discount &&
                                      b.discountName.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Ưu đãi: ${b.discountName} (-${b.discountPercent}%)',
                                      style: tt.bodySmallDanger,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (b.discountCode.isNotEmpty)
                                      Text('Mã: ${b.discountCode}',
                                          style: tt.captionMuted),
                                    if (b.discountStartAt != null ||
                                        b.discountEndAt != null)
                                      Text(
                                        'Thời hạn: ${b.discountStartAt == null ? '—' : AppFormatters.formatDateDdMmYyyy(b.discountStartAt!)} – ${b.discountEndAt == null ? '—' : AppFormatters.formatDateDdMmYyyy(b.discountEndAt!)}',
                                        style: tt.captionMuted,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Text(
                                        b.isActive ? 'Đang hiển thị' : 'Đã tắt',
                                        style: b.isActive
                                            ? tt.bodySmallPrimary
                                            : tt.captionMuted,
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'Chỉnh sửa banner',
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          color: cs.primary,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _openBannerEditor(existing: b),
                                      ),
                                      IconButton(
                                        tooltip: 'Xoá banner',
                                        icon: Icon(Icons.delete_outline_rounded,
                                            color: cs.error, size: 20),
                                        onPressed: () => _confirmDelete(b),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class _AdminDiscountsScreen extends StatefulWidget {
  final VoidCallback onChanged;

  const _AdminDiscountsScreen({required this.onChanged});

  @override
  State<_AdminDiscountsScreen> createState() => _AdminDiscountsScreenState();
}

class _AdminDiscountsScreenState extends State<_AdminDiscountsScreen> {
  List<DiscountCodeEntity> _discounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await sl<ShopRepository>().getDiscountCodes();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _discounts = res.data ?? [];
    });
  }

  String _formatDateTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m • ${AppFormatters.formatDateDdMmYyyy(dt)}';
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (pickedDate == null || !mounted) return null;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (pickedTime == null) return null;
    return DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
  }

  Future<void> _openCreateDiscountModal() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final percentCtrl = TextEditingController(text: '15');
    DateTime startAt = DateTime.now();
    DateTime endAt = DateTime.now().add(const Duration(days: 7));
    String? nameError;
    String? percentError;
    String? dateError;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final cs = ctx.colorScheme;
            final tt = ctx.appTextStyles;
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;

            Future<void> submit() async {
              final name = nameCtrl.text.trim();
              final code = codeCtrl.text.trim();
              final pct = int.tryParse(percentCtrl.text.trim());

              String? nextNameErr;
              String? nextPctErr;
              String? nextDateErr;

              if (name.isEmpty) {
                nextNameErr = 'Vui lòng nhập tên chương trình giảm giá.';
              }
              if (pct == null || pct < 1 || pct > 90) {
                nextPctErr = 'Phần trăm giảm giá phải từ 1% đến 90%.';
              }
              if (!endAt.isAfter(startAt)) {
                nextDateErr = 'Thời gian kết thúc phải sau thời gian bắt đầu.';
              }

              setSheetState(() {
                nameError = nextNameErr;
                percentError = nextPctErr;
                dateError = nextDateErr;
              });

              if (nextNameErr != null ||
                  nextPctErr != null ||
                  nextDateErr != null) {
                return;
              }

              setSheetState(() => saving = true);
              final res = await sl<ShopRepository>().createDiscountCode(
                name: name,
                code: code.isEmpty ? null : code.toUpperCase(),
                discountPercent: pct!,
                startAt: startAt,
                endAt: endAt,
              );
              if (!ctx.mounted) return;
              setSheetState(() => saving = false);

              res.fold(
                onFailure: (f) {
                  setSheetState(() => dateError = f.message);
                },
                onSuccess: (_) {
                  Navigator.pop(sheetCtx);
                  _load();
                  widget.onChanged();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: cs.primary,
                      content: const Text(
                        'Đã tạo mã giảm giá & tự động áp dụng cho các quán Gói Hợp tác!',
                      ),
                    ),
                  );
                },
              );
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Thêm mã giảm giá hệ thống',
                            style: tt.dialogTitle,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    Text(
                      'Mã đang hiệu lực sẽ tự động áp dụng cho toàn bộ quán đang dùng Gói Hợp tác.',
                      style: tt.bodySmallMuted,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Tên chương trình giảm giá *',
                        hintText: 'VD: Ưu đãi Cuối tuần Vàng',
                        prefixIcon: const Icon(Icons.campaign_outlined),
                        errorText: nameError,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Mã code (tùy chọn)',
                              hintText: 'VD: VIP15',
                              prefixIcon:
                                  Icon(Icons.confirmation_number_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: percentCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Giảm (%) *',
                              hintText: '1-90',
                              suffixText: '%',
                              errorText: percentError,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Thời gian bắt đầu', style: tt.bodySmallStrong),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await _pickDateTime(startAt);
                        if (picked != null && ctx.mounted) {
                          setSheetState(() {
                            startAt = picked;
                            dateError = null;
                          });
                        }
                      },
                      icon: const Icon(Icons.event_outlined),
                      label: Text(_formatDateTime(startAt)),
                    ),
                    const SizedBox(height: 10),
                    Text('Thời gian kết thúc', style: tt.bodySmallStrong),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await _pickDateTime(endAt);
                        if (picked != null && ctx.mounted) {
                          setSheetState(() {
                            endAt = picked;
                            dateError = null;
                          });
                        }
                      },
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(_formatDateTime(endAt)),
                    ),
                    if (dateError != null) ...[
                      const SizedBox(height: 6),
                      Text(dateError!, style: tt.bodySmallDanger),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: saving ? null : submit,
                        icon: saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('Lưu & Áp dụng cho quán Hợp tác'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDelete(DiscountCodeEntity discount) async {
    final cs = context.colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Xoá mã giảm giá?'),
        content: Text(
          'Bạn có chắc muốn xoá chương trình "${discount.name}" (-${discount.discountPercent}%)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: cs.error),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await sl<ShopRepository>().deleteDiscountCode(discount.id);
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message), backgroundColor: cs.error),
      ),
      onSuccess: (_) {
        _load();
        widget.onChanged();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final ac = context.appColors;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý Mã giảm giá'),
        actions: [
          TextButton.icon(
            onPressed: _openCreateDiscountModal,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Thêm mã'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateDiscountModal,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm mã giảm giá'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _discounts.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Chưa có mã giảm giá nào.\nBấm "Thêm mã giảm giá" để tự động ưu đãi cho các quán Gói Hợp tác.',
                      textAlign: TextAlign.center,
                      style: tt.bodyMuted,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  itemCount: _discounts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, i) {
                    final d = _discounts[i];
                    final isActiveNow = d.isActiveAt(now);
                    final isUpcoming = d.isActive && now.isBefore(d.startAt);
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: ac.cardShadow,
                        border: Border.all(
                          color: isActiveNow ? cs.primary : cs.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isActiveNow
                                  ? cs.primaryContainer
                                  : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '-${d.discountPercent}%',
                              style: tt.pricePrimary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        d.name,
                                        style: tt.cardTitle,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isActiveNow
                                            ? cs.primaryContainer
                                            : isUpcoming
                                                ? ac.warningContainer
                                                : cs.errorContainer,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isActiveNow
                                            ? 'Đang áp dụng'
                                            : isUpcoming
                                                ? 'Sắp diễn ra'
                                                : 'Hết hạn',
                                        style: isActiveNow
                                            ? tt.badgePrimary
                                            : isUpcoming
                                                ? tt.badgeWarning
                                                : tt.badgeDanger,
                                      ),
                                    ),
                                  ],
                                ),
                                if (d.code.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Mã code: ${d.code}',
                                    style: tt.bodySmallPrimary,
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  'Từ: ${_formatDateTime(d.startAt)}',
                                  style: tt.captionMuted,
                                ),
                                Text(
                                  'Đến: ${_formatDateTime(d.endAt)}',
                                  style: tt.captionMuted,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Áp dụng tự động cho quán dùng Gói Hợp tác',
                                  style: tt.captionMuted,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Xoá mã giảm giá',
                            onPressed: () => _confirmDelete(d),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: cs.error,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
