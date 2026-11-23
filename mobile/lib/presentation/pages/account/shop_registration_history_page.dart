import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/shop_entity.dart';
import '../../../domain/repositories/shop_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import 'register_shop_page.dart';

/// Màn hình "Lịch sử đăng ký quán":
/// - Hiển thị trạng thái hồ sơ quán đã đăng ký (Chờ duyệt / Đã duyệt / Bị từ chối).
/// - Nếu bị từ chối: Hiển thị lý do từ chối của Admin và nút "Chỉnh sửa & Gửi lại".
/// - Hiển thị đầy đủ thông tin, ảnh, giấy tờ đã nộp.
class ShopRegistrationHistoryPage extends StatefulWidget {
  const ShopRegistrationHistoryPage({super.key});

  @override
  State<ShopRegistrationHistoryPage> createState() =>
      _ShopRegistrationHistoryPageState();
}

class _ShopRegistrationHistoryPageState
    extends State<ShopRegistrationHistoryPage> {
  ShopEntity? _shop;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _loading = true);
    final user = context.read<AuthCubit>().state.user;
    if (user != null) {
      final res = await sl<ShopRepository>().getShopByOwnerId(user.id);
      if (!mounted) return;
      setState(() {
        _shop = res.data;
        _loading = false;
      });
      return;
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  void _openResubmit() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const RegisterShopPage(initialEditResubmit: true),
      ),
    );
    if (mounted) {
      _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử đăng ký quán'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _shop == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 64,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Bạn chưa gửi hồ sơ đăng ký quán nào.',
                          style: tt.cardTitle,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hãy đăng ký mở quán trên BarberSmart để tiếp cận hàng ngàn khách hàng tiềm năng.',
                          style: tt.bodyMuted,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () => context.push('/register-shop'),
                          icon: const Icon(Icons.add_business_rounded),
                          label: const Text('Đăng ký mở quán ngay'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadHistory,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Card trạng thái
                      _buildStatusCard(context, _shop!),
                      const SizedBox(height: 16),

                      // Card thông tin quán
                      _buildShopInfoCard(context, _shop!),
                    ],
                  ),
                ),
    );
  }

  Widget _buildStatusCard(BuildContext context, ShopEntity shop) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final ac = context.appColors;

    final isRejected = shop.isRejected;
    final isApproved = shop.isActive;

    final bgColor = isRejected
        ? cs.errorContainer.withValues(alpha: 0.35)
        : isApproved
            ? cs.primaryContainer
            : ac.warningContainer;

    final borderColor = isRejected
        ? cs.error.withValues(alpha: 0.5)
        : isApproved
            ? cs.primary.withValues(alpha: 0.4)
            : ac.warning.withValues(alpha: 0.5);

    final iconColor = isRejected
        ? cs.error
        : isApproved
            ? cs.primary
            : ac.warning;

    final iconData = isRejected
        ? Icons.cancel_rounded
        : isApproved
            ? Icons.verified_rounded
            : Icons.hourglass_top_rounded;

    final badgeText = isRejected
        ? 'TRẠNG THÁI: BỊ TỪ CHỐI'
        : isApproved
            ? 'TRẠNG THÁI: ĐÃ DUYỆT'
            : 'TRẠNG THÁI: ĐANG CHỜ DUYỆT';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: ac.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconData, color: iconColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badgeText,
                        style: isRejected
                            ? tt.badgeDanger
                            : isApproved
                                ? tt.badgePrimary
                                : tt.badgeWarning,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(shop.name, style: tt.cardTitle),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isRejected) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.error.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: cs.error),
                      const SizedBox(width: 6),
                      Text('Lý do bị từ chối từ Admin:', style: tt.bodySmallDanger),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    shop.rejectionReason.isNotEmpty
                        ? shop.rejectionReason
                        : 'Thông tin hồ sơ quán chưa đạt yêu cầu kiểm duyệt.',
                    style: tt.bodyRegular,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _openResubmit,
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Chỉnh sửa thông tin & Gửi lại duyệt'),
              ),
            ),
          ] else if (isApproved) ...[
            Text(
              'Hồ sơ đăng ký của bạn đã được phê duyệt thành công! Quán đang hoạt động chính thức trên hệ thống BarberSmart.',
              style: tt.bodyRegular,
            ),
          ] else ...[
            Text(
              'Bạn đã thanh toán phí đăng ký mở quán thành công. Hồ sơ quán đang được Admin hệ thống kiểm tra và phê duyệt.',
              style: tt.bodyRegular,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildShopInfoCard(BuildContext context, ShopEntity shop) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final ac = context.appColors;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: ac.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Thông tin hồ sơ quán đã gửi', style: tt.sectionTitle),
          const SizedBox(height: 14),
          if (shop.coverImageUrl.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                shop.coverImageUrl,
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  height: 120,
                  color: cs.surfaceContainerLow,
                  child: Icon(Icons.storefront_rounded, size: 40, color: cs.primary),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          _buildInfoRow('Tên quán', shop.name, tt),
          _buildInfoRow('Địa chỉ', shop.address, tt),
          _buildInfoRow('Số điện thoại', shop.phone, tt),
          _buildInfoRow('Giờ hoạt động', '${shop.openTime} - ${shop.closeTime}', tt),
          if (shop.subscriptionPlan != null)
            _buildInfoRow('Gói đăng ký', shop.subscriptionPlan!.label, tt),
          if (shop.applicantFullName.isNotEmpty)
            _buildInfoRow('Người đăng ký', shop.applicantFullName, tt),
          if (shop.description.isNotEmpty)
            _buildInfoRow('Mô tả quán', shop.description, tt),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, AppTextStyles tt) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
