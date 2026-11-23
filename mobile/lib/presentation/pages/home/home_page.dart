import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/banner_entity.dart';
import '../../../domain/entities/shop_entity.dart';
import '../../../domain/repositories/shop_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/shop_discovery/shop_discovery_cubit.dart';
import '../../widgets/barbersmart_header.dart';
import '../../widgets/shop_filter_bottom_sheet.dart';
import '../shop/shop_detail_bottom_sheet.dart';

/// Màn hình Trang chủ chuẩn Pixel-perfect theo Ảnh 3:
/// - Popup hỏi quyền Vị trí & Popup Banner Sale % (kiểu Shopee) cho role USER khi có mã giảm giá từ Admin.
/// - Header BARBERSMART + chuông đỏ + avatar tròn xanh + Thanh tìm kiếm & nút Filter.
/// - Danh sách Card quán lân cận (Ảnh bìa to, Badge sao góc phải trên, Khoảng cách, Giờ mở cửa, Liên hệ).
class HomePage extends StatefulWidget {
  final VoidCallback onNavigateToMapTab;

  const HomePage({
    super.key,
    required this.onNavigateToMapTab,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static String? _shownSalePopupUserId;
  static StreamSubscription<AuthState>? _authResetSub;

  final _searchCtrl = TextEditingController();
  bool _checkingSalePopup = false;

  @override
  void initState() {
    super.initState();
    _ensureAuthResetWatcher();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkAndShowBannerPopup());
      unawaited(_promptLocationPermissionIfNeeded());
    });
  }

  void _ensureAuthResetWatcher() {
    if (_authResetSub != null || !sl.isRegistered<AuthCubit>()) return;
    _authResetSub = sl<AuthCubit>().stream.listen((authState) {
      if (!authState.isAuthenticated) {
        _shownSalePopupUserId = null;
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _promptLocationPermissionIfNeeded() async {
    if (!mounted) return;
    final cubit = context.read<ShopDiscoveryCubit>();
    if (cubit.state.locationPermissionAsked) return;
    final userId = context.read<AuthCubit>().state.user?.id;
    await cubit.requestRealDeviceLocation(userId: userId);
  }

  Future<void> _checkAndShowBannerPopup() async {
    if (!mounted || _checkingSalePopup) return;
    final user = context.read<AuthCubit>().state.user;
    if (user == null) return;
    if (_shownSalePopupUserId == user.id) return;

    _checkingSalePopup = true;
    try {
      final bannerRes = await sl<ShopRepository>().getActiveBanners();
      final banners = bannerRes.data ?? const <BannerEntity>[];
      if (banners.isEmpty || !mounted) return;

      _shownSalePopupUserId = user.id;

      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogCtx) {
          return _BannerPopupDialog(
            banners: banners,
            onTapBanner: (banner) async {
              Navigator.of(dialogCtx).pop();
              if (!mounted) return;

              if (banner.type == BannerType.shop &&
                  banner.shopId != null &&
                  banner.shopId!.isNotEmpty) {
                final discoveryState = context.read<ShopDiscoveryCubit>().state;
                final allShops = [
                  ...discoveryState.allNearbyShops,
                  ...discoveryState.nearbyShops,
                  ...discoveryState.highlightedShops,
                ];
                final foundShop = allShops.firstWhere(
                  (s) => s.id == banner.shopId,
                  orElse: () => ShopEntity(
                    id: banner.shopId!,
                    ownerId: '',
                    name: banner.shopName ?? banner.title,
                    address: banner.shopAddress ?? '',
                    phone: '',
                    description: '',
                    coverImageUrl: banner.imageUrl,
                    galleryUrls: [banner.imageUrl],
                    latitude: 20.9768,
                    longitude: 105.7724,
                    openTime: '08:30',
                    closeTime: '20:30',
                    rating: 5.0,
                    reviewCount: 0,
                  ),
                );
                ShopDetailBottomSheet.show(context, shop: foundShop);
              } else if (banner.type == BannerType.discount) {
                final cubit = context.read<ShopDiscoveryCubit>();
                if (!cubit.state.onlyHighlightedFilter) {
                  cubit.toggleHighlightedFilter(userId: user.id);
                }
              } else {
                // Loại 3: Banner ảnh -> bấm vào không ra gì (chỉ hiện ảnh banner)
              }
            },
          );
        },
      );
    } finally {
      _checkingSalePopup = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final user = context.watch<AuthCubit>().state.user;

    return BlocConsumer<ShopDiscoveryCubit, ShopDiscoveryState>(
      listenWhen: (prev, curr) =>
          prev.filterResetRevision != curr.filterResetRevision ||
          (prev.allNearbyShops.length != curr.allNearbyShops.length &&
              curr.allNearbyShops.isNotEmpty) ||
          (prev.nearbyShops.length != curr.nearbyShops.length &&
              curr.nearbyShops.isNotEmpty),
      listener: (context, state) {
        if (_searchCtrl.text.isNotEmpty &&
            !state.hasActiveFilter &&
            state.searchQuery.isEmpty) {
          setState(() => _searchCtrl.clear());
        }
        unawaited(_checkAndShowBannerPopup());
      },
      builder: (context, state) {
        return Column(
          children: [
            BarberSmartHeader(
              unreadCount: state.unreadNotificationCount,
              onNotificationTap: () async {
                await context.push('/notifications');
                if (context.mounted) {
                  context.read<ShopDiscoveryCubit>().loadAll(userId: user?.id);
                }
              },
              onProfileSocialTap: () => context.push('/profile-social'),
            ),
            Container(
              color: cs.surface,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (v) {
                              setState(() {});
                              context
                                  .read<ShopDiscoveryCubit>()
                                  .updateSearch(v);
                            },
                            decoration: InputDecoration(
                              hintText: 'Tìm kiếm tiệm cắt tóc...',
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: cs.onSurfaceVariant,
                                size: 20,
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        setState(() => _searchCtrl.clear());
                                        context
                                            .read<ShopDiscoveryCubit>()
                                            .updateSearch('');
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Lọc theo đánh giá & khoảng cách',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => ShopFilterBottomSheet.show(
                            context,
                            userId: user?.id,
                          ),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: state.hasActiveFilter
                                  ? cs.primary
                                  : cs.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color: state.hasActiveFilter
                                  ? cs.onPrimary
                                  : cs.primary,
                              size: 21,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      ChoiceChip(
                        avatar: Icon(
                          Icons.storefront_rounded,
                          size: 16,
                          color: !state.onlyHighlightedFilter
                              ? cs.onPrimary
                              : cs.primary,
                        ),
                        label: Text(
                          'Tất cả',
                          style: !state.onlyHighlightedFilter
                              ? tt.bodySmallOnPrimary
                              : tt.bodySmallStrong,
                        ),
                        selected: !state.onlyHighlightedFilter,
                        selectedColor: cs.primary,
                        backgroundColor: cs.surfaceContainer,
                        showCheckmark: false,
                        onSelected: (_) {
                          if (state.onlyHighlightedFilter) {
                            context
                                .read<ShopDiscoveryCubit>()
                                .toggleHighlightedFilter(userId: user?.id);
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: Icon(
                          Icons.workspace_premium_rounded,
                          size: 16,
                          color: state.onlyHighlightedFilter
                              ? cs.onPrimary
                              : cs.primary,
                        ),
                        label: Text(
                          'Nổi bật',
                          style: state.onlyHighlightedFilter
                              ? tt.bodySmallOnPrimary
                              : tt.bodySmallStrong,
                        ),
                        selected: state.onlyHighlightedFilter,
                        selectedColor: cs.primary,
                        backgroundColor: cs.surfaceContainer,
                        showCheckmark: false,
                        onSelected: (_) {
                          if (!state.onlyHighlightedFilter) {
                            context
                                .read<ShopDiscoveryCubit>()
                                .toggleHighlightedFilter(userId: user?.id);
                          }
                        },
                      ),
                    ],
                  ),
                  if (state.hasActiveFilter) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (state.minRatingFilter != null)
                          _buildActiveFilterPill(
                            context,
                            'Từ ${state.minRatingFilter!.toStringAsFixed(1)} ⭐',
                          ),
                        if (state.maxDistanceKmFilter != null)
                          _buildActiveFilterPill(
                            context,
                            '0 – ${state.maxDistanceKmFilter!.round()} km',
                          ),
                        InkWell(
                          onTap: () => context
                              .read<ShopDiscoveryCubit>()
                              .clearFilters(userId: user?.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              'Xoá lọc',
                              style: tt.bodySmallDanger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: state.isLoading && state.nearbyShops.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(),
                    )
                  : RefreshIndicator(
                      color: cs.primary,
                      onRefresh: () => context
                          .read<ShopDiscoveryCubit>()
                          .loadAll(userId: user?.id),
                      child: state.nearbyShops.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 80),
                                Center(
                                  child: Text(
                                    'Không tìm thấy tiệm cắt tóc phù hợp.',
                                    style: tt.bodyMuted,
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: state.nearbyShops.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 16),
                              itemBuilder: (ctx, i) => _buildShopCard(
                                context,
                                state.nearbyShops[i],
                              ),
                            ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildShopCard(BuildContext context, ShopEntity shop) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    return GestureDetector(
      onTap: () {
        ShopDetailBottomSheet.show(
          context,
          shop: shop,
          onDirectionsTap: widget.onNavigateToMapTab,
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: appColors.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9.5,
                  child: Image.network(
                    shop.coverImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: cs.primaryContainer,
                      child: Icon(
                        Icons.storefront_rounded,
                        size: 48,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ),
                if (shop.isHighlightedAt(DateTime.now()) ||
                    shop.activeDiscountPercent > 0)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (shop.isHighlightedAt(DateTime.now()))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 14,
                                  color: cs.onPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Nổi bật',
                                  style: tt.badgeOnPrimary,
                                ),
                              ],
                            ),
                          ),
                        if (shop.activeDiscountPercent > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: cs.error,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Giảm ${shop.activeDiscountPercent}%',
                              style: tt.badgeOnPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (shop.hasRating)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: appColors.translucentSurface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            color: appColors.starRating,
                            size: 16,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            shop.rating.toStringAsFixed(1),
                            style: tt.bodySmallStrong,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shop.name,
                    style: tt.cardTitleLarge,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.near_me_outlined,
                        size: 15,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        AppFormatters.formatDistanceKm(shop.distanceKm),
                        style: tt.bodySmallMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 15,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${shop.openTime} - ${shop.closeTime}',
                        style: tt.bodySmallMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        Icons.phone_in_talk_outlined,
                        size: 15,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Liên hệ: ',
                        style: tt.bodySmallMuted,
                      ),
                      Text(
                        shop.phone,
                        style: tt.bodySmallStrong,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterPill(BuildContext context, String text) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: tt.badgePrimary,
      ),
    );
  }
}

/// Popup Banner quảng cáo (Modal Dialog):
/// - Hiện khi người dùng đăng nhập / vào ứng dụng.
/// - Nếu có từ 2 banner trở lên: Hiển thị slider gạt ngang kèm tự động gạt mỗi 5s.
/// - Có nút 'X' để đóng popup.
class _BannerPopupDialog extends StatefulWidget {
  final List<BannerEntity> banners;
  final void Function(BannerEntity) onTapBanner;

  const _BannerPopupDialog({
    required this.banners,
    required this.onTapBanner,
  });

  @override
  State<_BannerPopupDialog> createState() => _BannerPopupDialogState();
}

class _BannerPopupDialogState extends State<_BannerPopupDialog> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _autoSwipeTimer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    if (widget.banners.length >= 2) {
      _autoSwipeTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
        if (!mounted || !_pageController.hasClients) return;
        final nextIndex = (_currentPage + 1) % widget.banners.length;
        _pageController.animateToPage(
          nextIndex,
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
        );
      });
    }
  }

  @override
  void dispose() {
    _autoSwipeTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final bannerHeight = (MediaQuery.sizeOf(context).height * 0.62)
        .clamp(360.0, 460.0)
        .toDouble();

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            height: bannerHeight,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                PageView.builder(
                  controller: _pageController,
                  itemCount: widget.banners.length,
                  onPageChanged: (idx) {
                    setState(() => _currentPage = idx);
                  },
                  itemBuilder: (ctx, i) {
                    final b = widget.banners[i];
                    return GestureDetector(
                      onTap: () => widget.onTapBanner(b),
                      child: b.type == BannerType.discount
                          ? _DiscountBannerArtwork(banner: b)
                          : Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  b.imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: cs.inverseSurface,
                                    child: const Icon(
                                      Icons.image_rounded,
                                      size: 48,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      stops: const [0.0, 0.45, 1.0],
                                      colors: [
                                        Colors.black.withValues(alpha: 0.25),
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.88),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 16,
                                  left: 16,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: b.type == BannerType.shop
                                          ? cs.primary
                                          : Colors.black87,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      b.type == BannerType.shop
                                          ? 'QUÁN ĐỀ XUẤT'
                                          : 'QUẢNG CÁO',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 20,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        b.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (b.type == BannerType.shop &&
                                          b.shopAddress != null &&
                                          b.shopAddress!.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            const Icon(
                                                Icons.location_on_rounded,
                                                size: 14,
                                                color: Colors.white70),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                b.shopAddress!,
                                                style: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 13),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      if (b.type == BannerType.shop)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: cs.primary,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Xem chi tiết quán',
                                                style: TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 13),
                                              ),
                                              SizedBox(width: 6),
                                              Icon(Icons.arrow_forward_rounded,
                                                  size: 15,
                                                  color: Colors.white),
                                            ],
                                          ),
                                        )
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    );
                  },
                ),

                // Nút đóng góc phải trên
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(7),
                        child: Icon(Icons.close_rounded,
                            size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Chỉ số chấm trang nếu có từ 2 banner trở lên
          if (widget.banners.length >= 2) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.banners.length, (idx) {
                final isSelected = idx == _currentPage;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: isSelected ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? cs.primary
                        : Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiscountBannerArtwork extends StatelessWidget {
  final BannerEntity banner;

  const _DiscountBannerArtwork({required this.banner});

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final startAt = banner.discountStartAt;
    final endAt = banner.discountEndAt;
    final validity = startAt != null && endAt != null
        ? '${AppFormatters.formatDateDdMmYyyy(startAt)} – ${AppFormatters.formatDateDdMmYyyy(endAt)}'
        : endAt != null
            ? 'Đến ${AppFormatters.formatDateDdMmYyyy(endAt)}'
            : 'Ưu đãi có thời hạn';

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cs.inverseSurface, cs.primary, cs.primaryContainer],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -65,
            right: -55,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cs.onPrimary.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            bottom: 85,
            left: -48,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cs.onPrimary.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.content_cut_rounded,
                        color: cs.onPrimary, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'BARBERSMART  •  ƯU ĐÃI',
                      style: textTheme.labelLarge?.copyWith(
                        color: cs.onPrimary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const Spacer(),
                    Icon(Icons.auto_awesome_rounded,
                        color: cs.onPrimary.withValues(alpha: 0.85), size: 22),
                  ],
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.onPrimary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'GIẢM ${banner.discountPercent}%',
                    style: textTheme.labelLarge?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  banner.discountName.isNotEmpty
                      ? banner.discountName
                      : banner.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: cs.onPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: cs.onPrimary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.confirmation_number_outlined,
                          color: cs.onPrimary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MÃ ƯU ĐÃI',
                              style: textTheme.labelSmall?.copyWith(
                                color: cs.onPrimary.withValues(alpha: 0.75),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              banner.discountCode.isNotEmpty
                                  ? banner.discountCode
                                  : 'Áp dụng ưu đãi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                color: cs.onPrimary,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.copy_rounded,
                          color: cs.onPrimary.withValues(alpha: 0.8), size: 18),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.schedule_rounded,
                        color: cs.onPrimary.withValues(alpha: 0.8), size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        validity,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: cs.onPrimary.withValues(alpha: 0.85),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    color: cs.onPrimary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Khám phá ưu đãi',
                        style: textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded,
                          size: 17, color: cs.primary),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
