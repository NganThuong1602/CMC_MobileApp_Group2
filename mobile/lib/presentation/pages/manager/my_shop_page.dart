import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/barber_entity.dart';
import '../../../domain/entities/service_entity.dart';
import '../../../domain/entities/shop_entity.dart';
import '../../../domain/entities/social_entities.dart';
import '../../../domain/repositories/barber_repository.dart';
import '../../../domain/repositories/shop_repository.dart';
import '../../../domain/repositories/social_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/shop_discovery/shop_discovery_cubit.dart';
import '../../widgets/barbersmart_header.dart';
import '../../widgets/image_picker_widgets.dart';

/// Màn hình Quản lý quán (Role MANAGER):
/// - Ảnh cover bo góc có gradient đáy, hiển thị Tên quán + Giờ mở cửa + SĐT đè lên ảnh.
/// - 5 Card menu bo góc:
///   1. `Quản lý thông tin` (Sửa thông tin quán, hình ảnh, Trạng thái gói & Gia hạn gói quán SePay)
///   2. `Quản lý dịch vụ` (Nằm ngay dưới Quản lý thông tin: Danh sách dịch vụ + Thêm, Sửa, Xoá dịch vụ)
///   3. `Quản lý barber` (Tìm Email/SĐT mời làm Barber gửi thông báo thật, chỉnh lương cứng, Xoá barber)
///   4. `Tư vấn khách hàng` (Chat trực tiếp giữa Chủ quán và Khách hàng, nhận thông báo thật)
///   5. `Doanh thu và lương` (Chỉ cộng doanh thu & 10% hoa hồng từ lịch COMPLETED)
class MyShopPage extends StatefulWidget {
  final bool isActiveTab;
  final bool openCustomerConsult;
  final bool openManageServices;
  final String? initialChatRoomId;
  final String? initialCustomerHint;
  final String? navigationToken;

  const MyShopPage({
    super.key,
    this.isActiveTab = false,
    this.openCustomerConsult = false,
    this.openManageServices = false,
    this.initialChatRoomId,
    this.initialCustomerHint,
    this.navigationToken,
  });

  @override
  State<MyShopPage> createState() => _MyShopPageState();
}

class _MyShopPageState extends State<MyShopPage> {
  static final Set<String> _autoOpenedEmptyServiceShopIds = <String>{};

  ShopEntity? _shop;
  int _unseenReviewCount = 0;
  bool _loading = true;
  String? _lastHandledConsultToken;
  String? _lastHandledServicesToken;

  @override
  void initState() {
    super.initState();
    _loadShop();
  }

  @override
  void didUpdateWidget(covariant MyShopPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActiveTab && !oldWidget.isActiveTab) {
      _loadShop();
    }
    if (widget.openCustomerConsult &&
        _shop != null &&
        widget.navigationToken != _lastHandledConsultToken) {
      _lastHandledConsultToken = widget.navigationToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _shop != null) {
          _openCustomerConsultScreen(
            _shop!,
            initialRoomId: widget.initialChatRoomId,
            initialCustomerHint: widget.initialCustomerHint,
          );
        }
      });
    } else if (widget.openManageServices &&
        _shop != null &&
        widget.navigationToken != _lastHandledServicesToken) {
      _lastHandledServicesToken = widget.navigationToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _shop != null) {
          _openManageServicesScreen(_shop!);
        }
      });
    }
  }

  Future<void> _loadShop() async {
    final user = context.read<AuthCubit>().state.user;
    if (user == null) return;
    final res = await sl<ShopRepository>().getShopByOwnerId(user.id);
    final loadedShop = res.data;
    int unseenReviews = 0;
    if (loadedShop != null) {
      final revRes = await sl<SocialRepository>().getShopReviews(loadedShop.id);
      final reviews = revRes.data ?? const <ReviewEntity>[];
      unseenReviews = reviews.where((r) => !r.isSeenByManager).length;
    }
    if (mounted) {
      setState(() {
        _shop = loadedShop;
        _unseenReviewCount = unseenReviews;
        _loading = false;
      });
      if (widget.openCustomerConsult &&
          _shop != null &&
          widget.navigationToken != _lastHandledConsultToken) {
        _lastHandledConsultToken = widget.navigationToken;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _shop != null) {
            _openCustomerConsultScreen(
              _shop!,
              initialRoomId: widget.initialChatRoomId,
              initialCustomerHint: widget.initialCustomerHint,
            );
          }
        });
      } else if (widget.openManageServices &&
          _shop != null &&
          widget.navigationToken != _lastHandledServicesToken) {
        _lastHandledServicesToken = widget.navigationToken;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _shop != null) {
            _openManageServicesScreen(_shop!);
          }
        });
      } else if (loadedShop != null &&
          loadedShop.isActive &&
          !_autoOpenedEmptyServiceShopIds.contains(loadedShop.id)) {
        final srvRes =
            await sl<ShopRepository>().getShopServices(loadedShop.id);
        final services = srvRes.data ?? const <ServiceEntity>[];
        if (mounted &&
            services.isEmpty &&
            !_autoOpenedEmptyServiceShopIds.contains(loadedShop.id)) {
          _autoOpenedEmptyServiceShopIds.add(loadedShop.id);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _shop != null) {
              _openManageServicesScreen(_shop!);
            }
          });
        }
      }
    }
  }

  void _openManageInfoSheet(ShopEntity shop) {
    final nameCtrl = TextEditingController(text: shop.name);
    final addrCtrl = TextEditingController(text: shop.address);
    final phoneCtrl = TextEditingController(text: shop.phone);
    final openCtrl = TextEditingController(text: shop.openTime);
    final closeCtrl = TextEditingController(text: shop.closeTime);
    final descCtrl = TextEditingController(text: shop.description);

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => _ManageShopInfoScreen(
          shop: shop,
          nameCtrl: nameCtrl,
          addrCtrl: addrCtrl,
          phoneCtrl: phoneCtrl,
          openCtrl: openCtrl,
          closeCtrl: closeCtrl,
          descCtrl: descCtrl,
          onUpdated: () {
            _loadShop();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  void _openManageServicesScreen(ShopEntity shop) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ManageShopServicesScreen(
          shop: shop,
          onUpdated: () {
            _loadShop();
            context.read<ShopDiscoveryCubit>().loadAll();
          },
        ),
      ),
    );
  }

  void _openManageBarbersScreen(ShopEntity shop) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ManageBarbersScreen(shop: shop),
      ),
    );
  }

  void _openCustomerConsultScreen(
    ShopEntity shop, {
    String? initialRoomId,
    String? initialCustomerHint,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ManagerChatListScreen(
          shop: shop,
          initialRoomId: initialRoomId,
          initialCustomerHint: initialCustomerHint,
        ),
      ),
    );
  }

  Future<void> _openShopReviewsScreen(ShopEntity shop) async {
    setState(() => _unseenReviewCount = 0);
    await sl<SocialRepository>().markShopReviewsSeen(shop.id);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ManagerShopReviewsScreen(shop: shop),
      ),
    );
    if (mounted) {
      _loadShop();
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
                }
              },
              onProfileSocialTap: () => context.push('/profile-social'),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(),
                    )
                  : _shop == null
                      ? Center(
                          child: Text(
                            'Bạn chưa sở hữu cửa hàng nào.',
                            style: tt.bodyMuted,
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Container(
                              height: 196,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: appColors.cardShadow,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    _shop!.coverImageUrl,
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
                                        Text(
                                          _shop!.name,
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
                                                  Icons.access_time_rounded,
                                                  size: 15,
                                                  color: cs.secondary,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  '${_shop!.openTime} - ${_shop!.closeTime}',
                                                  style: tt.bodySmallOnInverse,
                                                ),
                                              ],
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.phone_outlined,
                                                  size: 15,
                                                  color: cs.secondary,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  _shop!.phone,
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
                            if (_shop!.subscriptionExpiresAt != null &&
                                _shop!.subscriptionExpiresAt!
                                        .difference(DateTime.now())
                                        .inDays <=
                                    7) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: appColors.warningContainer,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: appColors.warning
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      color: appColors.warning,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Gói quán sắp hết hạn vào ${AppFormatters.formatDateDdMmYyyy(_shop!.subscriptionExpiresAt!)}. Vui lòng gia hạn trước hạn để tránh quán bị tự động gỡ!',
                                        style: tt.bodySmallStrong,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            _buildManagerMenuCard(
                              context: context,
                              icon: Icons.storefront_outlined,
                              title: 'Quản lý thông tin',
                              onTap: () => _openManageInfoSheet(_shop!),
                            ),
                            const SizedBox(height: 12),
                            _buildManagerMenuCard(
                              context: context,
                              icon: Icons.content_cut_rounded,
                              title: 'Quản lý dịch vụ',
                              onTap: () => _openManageServicesScreen(_shop!),
                            ),
                            const SizedBox(height: 12),
                            _buildManagerMenuCard(
                              context: context,
                              icon: Icons.badge_outlined,
                              title: 'Quản lý barber',
                              onTap: () => _openManageBarbersScreen(_shop!),
                            ),
                            const SizedBox(height: 12),
                            _buildManagerMenuCard(
                              context: context,
                              icon: Icons.support_agent_rounded,
                              title: 'Tư vấn khách hàng',
                              onTap: () => _openCustomerConsultScreen(_shop!),
                            ),
                            const SizedBox(height: 12),
                            _buildManagerMenuCard(
                              context: context,
                              icon: Icons.star_outline_rounded,
                              title: 'Xem đánh giá',
                              redBadgeCount: _unseenReviewCount,
                              onTap: () => _openShopReviewsScreen(_shop!),
                            ),
                          ],
                        ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildManagerMenuCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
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
                child: Text(
                  title,
                  style: tt.cardTitle,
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

class _ManageShopInfoScreen extends StatefulWidget {
  final ShopEntity shop;
  final TextEditingController nameCtrl;
  final TextEditingController addrCtrl;
  final TextEditingController phoneCtrl;
  final TextEditingController openCtrl;
  final TextEditingController closeCtrl;
  final TextEditingController descCtrl;
  final VoidCallback onUpdated;

  const _ManageShopInfoScreen({
    required this.shop,
    required this.nameCtrl,
    required this.addrCtrl,
    required this.phoneCtrl,
    required this.openCtrl,
    required this.closeCtrl,
    required this.descCtrl,
    required this.onUpdated,
  });

  @override
  State<_ManageShopInfoScreen> createState() => _ManageShopInfoScreenState();
}

class _ManageShopInfoScreenState extends State<_ManageShopInfoScreen> {
  late String _coverImageUrl;
  late List<String> _galleryUrls;

  String? _nameError;
  String? _addrError;
  String? _phoneError;
  String? _openError;
  String? _closeError;

  @override
  void initState() {
    super.initState();
    _coverImageUrl = widget.shop.coverImageUrl;
    _galleryUrls = List<String>.from(widget.shop.galleryUrls);
  }

  bool _validateShopInfo() {
    final name = widget.nameCtrl.text.trim();
    final addr = widget.addrCtrl.text.trim();
    final phone = widget.phoneCtrl.text.trim();
    final open = widget.openCtrl.text.trim();
    final close = widget.closeCtrl.text.trim();
    final timeRegex = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

    setState(() {
      _nameError = name.isEmpty ? 'Tên quán không được để trống' : null;
      _addrError = addr.isEmpty ? 'Địa chỉ quán không được để trống' : null;
      _phoneError = AppFormatters.validateVietnamPhone(phone);
      _openError =
          !timeRegex.hasMatch(open) ? 'Giờ mở cửa không hợp lệ (HH:mm)' : null;
      _closeError = !timeRegex.hasMatch(close)
          ? 'Giờ đóng cửa không hợp lệ (HH:mm)'
          : null;
    });

    return _nameError == null &&
        _addrError == null &&
        _phoneError == null &&
        _openError == null &&
        _closeError == null;
  }

  Widget _buildPackageStatusAndRenewSection() {
    final cs = context.colorScheme;
    final ac = context.appColors;
    final tt = context.appTextStyles;
    final shop = widget.shop;
    final now = DateTime.now();
    final expiresAt = shop.subscriptionExpiresAt;
    final int? daysLeft = expiresAt?.difference(now).inDays;
    final bool isExpired = expiresAt != null && expiresAt.isBefore(now);
    final bool isExpiringSoon =
        daysLeft != null && daysLeft >= 0 && daysLeft <= 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Trạng thái gói quán hiện tại', style: tt.sectionTitle),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isExpired
                ? cs.errorContainer
                : isExpiringSoon
                    ? ac.warningContainer
                    : cs.primaryContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isExpired
                  ? cs.error
                  : isExpiringSoon
                      ? ac.warning
                      : cs.primary,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    shop.isCooperation
                        ? Icons.workspace_premium_rounded
                        : Icons.verified_user_outlined,
                    color: isExpired
                        ? cs.error
                        : isExpiringSoon
                            ? ac.warning
                            : cs.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      shop.subscriptionPlan?.label ??
                          (shop.isCooperation
                              ? 'Gói Hợp tác'
                              : 'Gói Thành viên'),
                      style: tt.cardTitle,
                    ),
                  ),
                  if (shop.isCooperation)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text('Hỗ trợ Nổi bật', style: tt.badgeOnPrimary),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                shop.isCooperation
                    ? 'Quán đang được ưu tiên Nổi bật ở đầu Trang chủ & tự động áp dụng Mã giảm giá từ Admin.'
                    : 'Gói tiêu chuẩn đang hoạt động trên hệ thống BarberSmart.',
                style: tt.bodySmallMuted,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.event_available_rounded,
                    size: 16,
                    color: isExpired
                        ? cs.error
                        : isExpiringSoon
                            ? ac.warning
                            : cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      expiresAt == null
                          ? 'Hạn sử dụng: Chưa thiết lập'
                          : isExpired
                              ? 'Đã hết hạn ngày ${AppFormatters.formatDateDdMmYyyy(expiresAt)} — Cần gia hạn ngay để tránh bị tự động gỡ quán'
                              : isExpiringSoon
                                  ? 'Hết hạn: ${AppFormatters.formatDateDdMmYyyy(expiresAt)} (Còn $daysLeft ngày — Sắp hết hạn!)'
                                  : 'Hạn sử dụng đến: ${AppFormatters.formatDateDdMmYyyy(expiresAt)} (Còn $daysLeft ngày)',
                      style: isExpired
                          ? tt.bodySmallDanger
                          : isExpiringSoon
                              ? tt.bodySmallWarning
                              : tt.bodySmallPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;

    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý thông tin & Gói quán')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildPackageStatusAndRenewSection(),
          const SizedBox(height: 12),
          Text(
            'Thông tin cửa hàng',
            style: tt.sectionTitle,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.nameCtrl,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            decoration: InputDecoration(
              labelText: 'Tên quán *',
              errorText: _nameError,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.addrCtrl,
            onChanged: (_) {
              if (_addrError != null) setState(() => _addrError = null);
            },
            decoration: InputDecoration(
              labelText: 'Địa chỉ *',
              errorText: _addrError,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: widget.openCtrl,
                  onChanged: (_) {
                    if (_openError != null) setState(() => _openError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Giờ mở cửa *',
                    errorText: _openError,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.closeCtrl,
                  onChanged: (_) {
                    if (_closeError != null) setState(() => _closeError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Giờ đóng cửa *',
                    errorText: _closeError,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.phoneCtrl,
            onChanged: (_) {
              if (_phoneError != null) setState(() => _phoneError = null);
            },
            decoration: InputDecoration(
              labelText: 'Số điện thoại *',
              errorText: _phoneError,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Giới thiệu'),
          ),
          const SizedBox(height: 12),
          SingleImagePickerField(
            label: 'Ảnh bìa cửa hàng (Tải từ Thiết bị / URL)',
            initialUrl: _coverImageUrl,
            isCircularPreview: false,
            onChanged: (url) => _coverImageUrl = url,
          ),
          const SizedBox(height: 12),
          MultiImagePickerField(
            label: 'Bộ sưu tập ảnh không gian quán',
            initialUrls: _galleryUrls,
            maxImages: 5,
            onChanged: (urls) => setState(() => _galleryUrls = urls),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: () async {
              if (!_validateShopInfo()) return;
              await sl<ShopRepository>().updateShopInfo(
                shopId: widget.shop.id,
                name: widget.nameCtrl.text.trim(),
                address: widget.addrCtrl.text.trim(),
                phone: widget.phoneCtrl.text.trim(),
                description: widget.descCtrl.text.trim(),
                openTime: widget.openCtrl.text.trim(),
                closeTime: widget.closeCtrl.text.trim(),
                coverImageUrl: _coverImageUrl.trim().isNotEmpty
                    ? _coverImageUrl.trim()
                    : widget.shop.coverImageUrl,
                galleryUrls: _galleryUrls,
              );
              widget.onUpdated();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: cs.primary,
                    content: const Text('Đã lưu thông tin & hình ảnh quán!'),
                  ),
                );
              }
            },
            child: const Text('Lưu cập nhật thông tin'),
          ),
        ],
      ),
    );
  }
}

/// Màn hình Quản lý dịch vụ riêng biệt (nằm ngay dưới Quản lý thông tin):
/// Cho phép Chủ quán Thêm dịch vụ mới, Chỉnh sửa dịch vụ hoặc Xoá dịch vụ bất kỳ.
class _ManageShopServicesScreen extends StatefulWidget {
  final ShopEntity shop;
  final VoidCallback onUpdated;

  const _ManageShopServicesScreen({
    required this.shop,
    required this.onUpdated,
  });

  @override
  State<_ManageShopServicesScreen> createState() =>
      _ManageShopServicesScreenState();
}

class _ManageShopServicesScreenState extends State<_ManageShopServicesScreen> {
  List<ServiceEntity> _services = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  Future<void> _loadServices() async {
    final res = await sl<ShopRepository>().getShopServices(widget.shop.id);
    if (mounted) {
      setState(() {
        _services = res.data ?? [];
        _loading = false;
      });
    }
  }

  void _showUpsertServiceDialog({ServiceEntity? existing}) {
    final cs = context.colorScheme;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final priceCtrl = TextEditingController(
      text: (existing?.price ?? 100000).toString(),
    );
    final durCtrl = TextEditingController(
      text: (existing?.durationMinutes ?? 30).toString(),
    );
    String? nameError;
    String? priceError;
    String? durError;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            existing == null ? 'Thêm dịch vụ mới' : 'Chỉnh sửa dịch vụ',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                onChanged: (_) {
                  if (nameError != null) setModalState(() => nameError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Tên dịch vụ *',
                  errorText: nameError,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (priceError != null) {
                    setModalState(() => priceError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Giá (VNĐ) *',
                  errorText: priceError,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: durCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (durError != null) setModalState(() => durError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Thời lượng (phút) *',
                  errorText: durError,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                final cleanName = nameCtrl.text.trim();
                final parsedPrice = int.tryParse(priceCtrl.text.trim());
                final parsedDur = int.tryParse(durCtrl.text.trim());

                setModalState(() {
                  nameError =
                      cleanName.isEmpty ? 'Vui lòng nhập tên dịch vụ' : null;
                  priceError = (parsedPrice == null || parsedPrice <= 0)
                      ? 'Giá dịch vụ phải là số nguyên lớn hơn 0'
                      : null;
                  durError = (parsedDur == null || parsedDur <= 0)
                      ? 'Thời lượng phải lớn hơn 0 phút'
                      : null;
                });

                if (nameError != null ||
                    priceError != null ||
                    durError != null) {
                  return;
                }

                final res = await sl<ShopRepository>().upsertService(
                  shopId: widget.shop.id,
                  serviceId: existing?.id,
                  name: cleanName,
                  price: parsedPrice!,
                  durationMinutes: parsedDur!,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                res.fold(
                  onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: cs.error,
                      content: Text(f.message),
                    ),
                  ),
                  onSuccess: (_) {
                    widget.onUpdated();
                    _loadServices();
                  },
                );
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý dịch vụ'),
        actions: [
          TextButton.icon(
            onPressed: () => _showUpsertServiceDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm dịch vụ'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Danh sách dịch vụ (${_services.length})',
                        style: tt.sectionTitle,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _showUpsertServiceDialog(),
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm dịch vụ'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_services.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'Chưa có dịch vụ nào. Bấm "+ Thêm dịch vụ" để bắt đầu.',
                        style: tt.bodyMuted,
                      ),
                    ),
                  )
                else
                  ..._services.map(
                    (s) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: appColors.cardShadow,
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          s.name,
                          style: tt.bodyStrong,
                        ),
                        subtitle: Text(
                          '${s.durationMinutes} phút • ${AppFormatters.formatVnd(s.price)}',
                          style: tt.bodySmallMuted,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Chỉnh sửa dịch vụ',
                              icon: Icon(
                                Icons.edit_outlined,
                                color: cs.primary,
                              ),
                              onPressed: () =>
                                  _showUpsertServiceDialog(existing: s),
                            ),
                            IconButton(
                              tooltip: 'Xoá dịch vụ',
                              icon: Icon(
                                Icons.delete_outline,
                                color: cs.error,
                              ),
                              onPressed: () async {
                                await sl<ShopRepository>().deleteService(
                                  shopId: widget.shop.id,
                                  serviceId: s.id,
                                );
                                widget.onUpdated();
                                _loadServices();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ManageBarbersScreen extends StatefulWidget {
  final ShopEntity shop;
  const _ManageBarbersScreen({required this.shop});

  @override
  State<_ManageBarbersScreen> createState() => _ManageBarbersScreenState();
}

class _ManageBarbersScreenState extends State<_ManageBarbersScreen> {
  final _inviteIdentifierCtrl = TextEditingController();
  List<BarberEntity> _barbers = [];

  String? _inviteError;

  @override
  void initState() {
    super.initState();
    _loadBarbers();
  }

  @override
  void dispose() {
    _inviteIdentifierCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBarbers() async {
    final res = await sl<ShopRepository>().getShopBarbers(widget.shop.id);
    if (mounted) {
      setState(() => _barbers = res.data ?? []);
    }
  }

  Future<void> _inviteBarber() async {
    final identifier = _inviteIdentifierCtrl.text.trim();

    String? inviteErr;
    if (identifier.isEmpty) {
      inviteErr = 'Vui lòng nhập Email hoặc Số điện thoại của ứng viên';
    } else if (!identifier.contains('@')) {
      inviteErr = AppFormatters.validateVietnamPhone(identifier);
    }

    setState(() {
      _inviteError = inviteErr;
    });

    if (_inviteError != null) return;

    final cs = context.colorScheme;
    final manager = context.read<AuthCubit>().state.user;
    if (manager == null) return;
    final res = await sl<BarberRepository>().inviteBarberToShop(
      managerId: manager.id,
      shopId: widget.shop.id,
      emailOrPhone: identifier,
      baseSalary: 0,
    );
    if (!mounted) return;
    res.fold(
      onFailure: (f) => setState(() => _inviteError = f.message),
      onSuccess: (_) {
        _inviteIdentifierCtrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: const Text(
              'Đã gửi lời mời làm Barber thành công! Thông báo đã gửi tới ứng viên.',
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmRemoveBarber(BarberEntity barber) async {
    final cs = context.colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá Barber khỏi quán?'),
        content: Text(
          'Bạn có chắc chắn muốn xoá Barber "${barber.fullName}" khỏi quán không? Tài khoản này sẽ chuyển về vai trò Khách hàng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá Barber'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await sl<BarberRepository>().removeBarberFromShop(
      barberId: barber.id,
    );
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: cs.error, content: Text(f.message)),
      ),
      onSuccess: (_) {
        _loadBarbers();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: Text('Đã xoá Barber "${barber.fullName}" khỏi quán!'),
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
      appBar: AppBar(title: const Text('Quản lý Barber')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: appColors.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mời nhân sự làm Barber (Theo Email hoặc SĐT)',
                  style: tt.cardTitle,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _inviteIdentifierCtrl,
                  onChanged: (_) {
                    if (_inviteError != null) {
                      setState(() => _inviteError = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Nhập Email hoặc Số điện thoại',
                    prefixIcon: const Icon(Icons.person_search_outlined),
                    errorText: _inviteError,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _inviteBarber,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Gửi lời mời làm Barber'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Đội ngũ Barber hiện tại (${_barbers.length})',
            style: tt.sectionTitle,
          ),
          const SizedBox(height: 10),
          ..._barbers.map(
            (b) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: appColors.cardShadow,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: cs.primaryContainer,
                    backgroundImage:
                        b.avatarUrl != null ? NetworkImage(b.avatarUrl!) : null,
                    child: b.avatarUrl == null
                        ? Icon(Icons.person, color: cs.primary)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.fullName,
                          style: tt.bodyStrong,
                        ),
                        if (b.hasRating)
                          Row(
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 15,
                                color: context.appColors.starRating,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${b.rating.toStringAsFixed(1)} · ${b.ratingCount} đánh giá',
                                style: tt.captionMuted,
                              ),
                            ],
                          ),
                        if (b.email.isNotEmpty || b.phone.isNotEmpty)
                          Text(
                            b.email.isNotEmpty && b.phone.isNotEmpty
                                ? '${b.email} • ${b.phone}'
                                : (b.email.isNotEmpty ? b.email : b.phone),
                            style: tt.bodySmallMuted,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Xoá Barber khỏi quán',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: cs.error,
                    ),
                    onPressed: () => _confirmRemoveBarber(b),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Màn hình Tư vấn khách hàng dành cho Chủ quán (Role MANAGER):
/// Hiển thị danh sách tất cả các cuộc hội thoại khách hàng nhắn cho quán.
class _ManagerChatListScreen extends StatefulWidget {
  final ShopEntity shop;
  final String? initialRoomId;
  final String? initialCustomerHint;

  const _ManagerChatListScreen({
    required this.shop,
    this.initialRoomId,
    this.initialCustomerHint,
  });

  @override
  State<_ManagerChatListScreen> createState() => _ManagerChatListScreenState();
}

class _ManagerChatListScreenState extends State<_ManagerChatListScreen> {
  List<ChatRoomEntity> _rooms = [];
  bool _loading = true;
  bool _didAutoOpenInitialRoom = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res =
        await sl<SocialRepository>().getManagerShopChatRooms(widget.shop.id);
    if (mounted) {
      final loaded = res.data ?? [];
      setState(() {
        _rooms = loaded;
        _loading = false;
      });

      if (!_didAutoOpenInitialRoom) {
        _didAutoOpenInitialRoom = true;
        final wantedId = (widget.initialRoomId ?? '').trim();
        final hint = (widget.initialCustomerHint ?? '').trim().toLowerCase();
        ChatRoomEntity? target;
        if (wantedId.isNotEmpty) {
          for (final r in loaded) {
            if (r.id == wantedId) {
              target = r;
              break;
            }
          }
        }
        if (target == null && hint.isNotEmpty) {
          for (final r in loaded) {
            if (r.customerName.isNotEmpty &&
                hint.contains(r.customerName.toLowerCase())) {
              target = r;
              break;
            }
          }
        }
        if (target == null &&
            (wantedId.isNotEmpty || hint.isNotEmpty) &&
            loaded.isNotEmpty) {
          target = loaded.first;
        }
        if (target != null) {
          final roomIdToOpen = target.id;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            await context.push('/chat/$roomIdToOpen');
            if (mounted) _load();
          });
        } else if (wantedId.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            await context.push('/chat/$wantedId');
            if (mounted) _load();
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Tư vấn khách hàng (Chat với quán)')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rooms.isEmpty
              ? Center(
                  child: Text(
                    'Chưa có cuộc hội thoại tư vấn khách hàng nào.',
                    style: tt.bodyMuted,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _rooms.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final room = _rooms[i];
                    final lastMsg = room.messages.isNotEmpty
                        ? room.messages.last.content
                        : 'Chưa có tin nhắn';
                    return Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: appColors.cardShadow,
                      ),
                      child: Material(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () async {
                            await context.push('/chat/${room.id}');
                            if (mounted) _load();
                          },
                          leading: CircleAvatar(
                            backgroundColor: cs.primaryContainer,
                            child: Icon(
                              Icons.forum_outlined,
                              color: cs.primary,
                            ),
                          ),
                          title: Text(
                            'Khách hàng: ${room.customerName}',
                            style: tt.bodyStrong,
                          ),
                          subtitle: Text(
                            lastMsg,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.bodySmallMuted,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

/// Màn hình Xem đánh giá của quán dành cho Chủ quán (Role MANAGER):
/// Hiển thị toàn bộ đánh giá của người dùng cho quán (Tên người đánh giá, Số sao và Nội dung đánh giá).
class _ManagerShopReviewsScreen extends StatefulWidget {
  final ShopEntity shop;

  const _ManagerShopReviewsScreen({required this.shop});

  @override
  State<_ManagerShopReviewsScreen> createState() =>
      _ManagerShopReviewsScreenState();
}

class _ManagerShopReviewsScreenState extends State<_ManagerShopReviewsScreen> {
  List<ReviewEntity> _reviews = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  Future<void> _loadReviews() async {
    setState(() => _loading = true);
    final res = await sl<SocialRepository>().getShopReviews(widget.shop.id);
    if (!mounted) return;
    setState(() {
      _reviews = res.data ?? [];
      _loading = false;
    });
  }

  void _showReportReviewDialog(ReviewEntity r) {
    final reasonCtrl = TextEditingController();
    String? reasonError;

    showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Báo cáo đánh giá vi phạm'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nhập lý do báo cáo đánh giá của "${r.userName}":',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Nội dung phản cảm, sai sự thật, xúc phạm quán...',
                  errorText: reasonError,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: () async {
                final reason = reasonCtrl.text.trim();
                if (reason.isEmpty) {
                  setDialogState(() => reasonError = 'Vui lòng nhập lý do');
                  return;
                }
                Navigator.pop(dCtx);
                final res = await sl<ShopRepository>().reportReview(
                  reviewId: r.id,
                  reason: reason,
                );
                if (mounted) {
                  res.fold(
                    onFailure: (f) =>
                        ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(f.message),
                          backgroundColor: Theme.of(context).colorScheme.error),
                    ),
                    onSuccess: (_) =>
                        ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Đã gửi báo cáo đánh giá tới Admin hệ thống')),
                    ),
                  );
                }
              },
              child: const Text('Gửi báo cáo'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;
    final avgRating = _reviews.isEmpty
        ? 0.0
        : _reviews.fold<int>(0, (sum, r) => sum + r.rating) / _reviews.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Đánh giá của quán (${_reviews.length})'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reviews.isEmpty
              ? Center(
                  child: Text(
                    'Quán của bạn hiện chưa có đánh giá nào từ khách hàng.',
                    style: tt.bodyMuted,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadReviews,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 36,
                              color: appColors.starRating,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Điểm trung bình: ${avgRating.toStringAsFixed(1)} / 5.0',
                                    style: tt.cardTitleLarge,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Tổng cộng ${_reviews.length} lượt đánh giá từ khách hàng',
                                    style: tt.bodySmallPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      ..._reviews.map(
                        (r) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: appColors.cardShadow,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r.userName,
                                      style: tt.bodyStrong,
                                    ),
                                  ),
                                  Row(
                                    children: List.generate(
                                      r.rating,
                                      (_) => Icon(
                                        Icons.star_rounded,
                                        size: 16,
                                        color: appColors.starRating,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  PopupMenuButton<String>(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    icon: Icon(
                                      Icons.more_vert_rounded,
                                      size: 18,
                                      color: cs.onSurfaceVariant,
                                    ),
                                    onSelected: (val) {
                                      if (val == 'report') {
                                        _showReportReviewDialog(r);
                                      }
                                    },
                                    itemBuilder: (ctx) => [
                                      const PopupMenuItem(
                                        value: 'report',
                                        child: Row(
                                          children: [
                                            Icon(Icons.flag_outlined,
                                                size: 18, color: Colors.red),
                                            SizedBox(width: 8),
                                            Text('Báo cáo đánh giá'),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AppFormatters.formatRelativeTime(r.createdAt),
                                style: tt.captionMuted,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                r.comment,
                                style: tt.bodyRegular,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
