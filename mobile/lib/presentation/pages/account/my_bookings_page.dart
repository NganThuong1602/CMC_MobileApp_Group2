import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/enums/app_enums.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/booking_entity.dart';
import '../../../domain/repositories/booking_repository.dart';
import '../../blocs/auth/auth_cubit.dart';

/// Màn hình Lịch đã đặt của Khách hàng (cho phép Hủy lịch đối với lịch chưa COMPLETED).
class MyBookingsPage extends StatefulWidget {
  const MyBookingsPage({super.key});

  @override
  State<MyBookingsPage> createState() => _MyBookingsPageState();
}

class _MyBookingsPageState extends State<MyBookingsPage> {
  List<BookingEntity> _bookings = [];
  final Set<String> _ratingSavingIds = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = context.read<AuthCubit>().state.user;
    if (user == null) return;
    final res = await sl<BookingRepository>().getCustomerBookings(user.id);
    if (mounted) {
      setState(() {
        _bookings = res.data ?? [];
        _loading = false;
      });
    }
  }

  Future<void> _cancelBooking(BookingEntity booking) async {
    final cs = context.colorScheme;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận hủy lịch?'),
        content: Text(
          'Bạn có chắc muốn hủy lịch hẹn lúc ${booking.timeRangeLabel} tại ${booking.shopName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Không'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hủy lịch'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final user = context.read<AuthCubit>().state.user;
    if (user == null) return;
    final res = await sl<BookingRepository>().cancelBooking(
      bookingId: booking.id,
      customerId: user.id,
    );
    if (!mounted) return;
    res.fold(
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message), backgroundColor: cs.error),
      ),
      onSuccess: (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: cs.primary,
            content: const Text('Đã hủy lịch hẹn thành công!'),
          ),
        );
        _load();
      },
    );
  }

  Future<void> _rateBooking(BookingEntity booking, int rating) async {
    final user = context.read<AuthCubit>().state.user;
    if (user == null || _ratingSavingIds.contains(booking.id)) return;
    setState(() => _ratingSavingIds.add(booking.id));
    final result = await sl<BookingRepository>().rateBarber(
      bookingId: booking.id,
      customerId: user.id,
      rating: rating,
    );
    if (!mounted) return;
    setState(() => _ratingSavingIds.remove(booking.id));
    result.fold(
      onFailure: (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(failure.message),
          backgroundColor: context.colorScheme.error,
        ),
      ),
      onSuccess: (updated) {
        final index = _bookings.indexWhere((b) => b.id == updated.id);
        if (index != -1) setState(() => _bookings[index] = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cảm ơn bạn đã đánh giá ${booking.barberName}!'),
            backgroundColor: context.colorScheme.primary,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Quay lại',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        title: const Text('Lịch đã đặt'),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/'),
            icon: Icon(
              Icons.home_outlined,
              size: 18,
              color: cs.primary,
            ),
            label: Text(
              'Trang chủ',
              style: tt.bodySmallPrimary,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  TabBar(
                    labelColor: cs.primary,
                    tabs: [
                      Tab(text: 'Đã đặt (${_scheduledBookings.length})'),
                      Tab(text: 'Hoàn thành (${_completedBookings.length})'),
                      Tab(text: 'Đã huỷ (${_cancelledBookings.length})'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildBookingList(
                          _scheduledBookings,
                          'Bạn chưa có lịch đặt sắp tới.',
                        ),
                        _buildBookingList(
                          _completedBookings,
                          'Bạn chưa có lịch nào hoàn thành.',
                        ),
                        _buildBookingList(
                          _cancelledBookings,
                          'Bạn chưa có lịch đã huỷ.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  List<BookingEntity> get _scheduledBookings => _bookings
      .where(
        (b) =>
            b.status != BookingStatus.completed &&
            b.status != BookingStatus.cancelled,
      )
      .toList();

  List<BookingEntity> get _completedBookings =>
      _bookings.where((b) => b.status == BookingStatus.completed).toList();

  List<BookingEntity> get _cancelledBookings =>
      _bookings.where((b) => b.status == BookingStatus.cancelled).toList();

  Widget _buildBookingList(List<BookingEntity> bookings, String emptyMessage) {
    final tt = context.appTextStyles;
    if (bookings.isEmpty) {
      return Center(child: Text(emptyMessage, style: tt.bodyMuted));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: bookings.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (ctx, i) => _buildBookingCard(ctx, bookings[i]),
      ),
    );
  }

  Widget _buildBookingCard(BuildContext context, BookingEntity b) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;

    final (badgeBg, badgeStyle) = switch (b.status) {
      BookingStatus.completed => (
          cs.primaryContainer,
          tt.badgePrimary,
        ),
      BookingStatus.cancelled => (
          cs.errorContainer,
          tt.badgeDanger,
        ),
      BookingStatus.pending => (
          appColors.warningContainer,
          tt.badgeWarning,
        ),
      BookingStatus.confirmed => (
          appColors.infoContainer,
          tt.badgePrimary.copyWith(color: appColors.info),
        ),
    };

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
              Expanded(
                child: Text(
                  b.shopName,
                  style: tt.cardTitleLarge,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  b.status.label,
                  style: badgeStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Barber: ${b.barberName} • Ngày ${AppFormatters.formatDateDdMmYyyy(b.date)} (${b.timeRangeLabel})',
            style: tt.bodySmallMuted,
          ),
          const SizedBox(height: 4),
          Text(
            'Dịch vụ: ${b.services.map((s) => s.name).join(', ')}',
            style: tt.bodyRegular,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      AppFormatters.formatVnd(b.totalPrice),
                      style: tt.pricePrimary,
                    ),
                    Text(
                      '(${b.paymentMethod.label})',
                      style: tt.bodySmallMuted,
                    ),
                  ],
                ),
              ),
              if (b.canCancel) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.error,
                    side: BorderSide(color: cs.error),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _cancelBooking(b),
                  child: Text(
                    'Hủy lịch',
                    style: tt.bodySmallDanger,
                  ),
                ),
              ],
            ],
          ),
          if (b.status == BookingStatus.completed) ...[
            const SizedBox(height: 12),
            _buildBarberRating(context, b),
          ],
        ],
      ),
    );
  }

  Widget _buildBarberRating(BuildContext context, BookingEntity booking) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final appColors = context.appColors;
    final rating = booking.barberRating;
    final isSaving = _ratingSavingIds.contains(booking.id);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rating == null
                  ? 'Đánh giá Barber ${booking.barberName}'
                  : 'Bạn đã đánh giá Barber',
              style: tt.bodySmallStrong,
            ),
          ),
          if (isSaving)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            for (var star = 1; star <= 5; star++)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 34,
                ),
                padding: EdgeInsets.zero,
                tooltip: rating == null ? 'Đánh giá $star sao' : null,
                onPressed:
                    rating == null ? () => _rateBooking(booking, star) : null,
                icon: Icon(
                  rating != null && star <= rating
                      ? Icons.star_rounded
                      : rating == null
                          ? Icons.star_outline_rounded
                          : Icons.star_border_rounded,
                  color: appColors.starRating,
                  size: 24,
                ),
              ),
          if (rating != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text('$rating/5', style: tt.captionMuted),
            ),
        ],
      ),
    );
  }
}
