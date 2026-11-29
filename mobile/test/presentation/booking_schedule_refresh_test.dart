import 'package:barber_booking_app/core/services/booking_slot_calculator.dart';
import 'package:barber_booking_app/core/utils/result.dart';
import 'package:barber_booking_app/domain/entities/barber_entity.dart';
import 'package:barber_booking_app/domain/entities/shop_entity.dart';
import 'package:barber_booking_app/domain/entities/time_slot_entity.dart';
import 'package:barber_booking_app/domain/repositories/booking_repository.dart';
import 'package:barber_booking_app/domain/repositories/shop_repository.dart';
import 'package:barber_booking_app/presentation/blocs/booking/booking_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _ShopRepository implements ShopRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BookingRepository implements BookingRepository {
  DateTime now = DateTime.utc(2026, 11, 29, 4, 0); // 11:00 ở Việt Nam.

  @override
  Future<Result<DaySlotSchedule>> getDaySlotSchedule({
    required String shopId,
    required String barberId,
    required DateTime date,
    required int totalDurationMinutes,
    String? currentUserId,
  }) async {
    return Result.success(const BookingSlotCalculator().buildDaySchedule(
      date: date,
      shopOpenTime: '08:00',
      shopCloseTime: '21:30',
      totalDurationMinutes: totalDurationMinutes,
      existingBookings: const [],
      activeLocks: const [],
      now: now,
    ));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Cập nhật ca đang chọn và bỏ chọn khi ca không còn đủ thời gian',
      (tester) async {
    final repository = _BookingRepository();
    final bloc = BookingBloc(
      shopRepository: _ShopRepository(),
      bookingRepository: repository,
      calculator: const BookingSlotCalculator(),
    );
    addTearDown(bloc.close);
    final date = DateTime(2026, 11, 29);
    final schedule = (await repository.getDaySlotSchedule(
      shopId: 'shop',
      barberId: 'barber',
      date: date,
      totalDurationMinutes: 20,
    )).data!;
    bloc.emit(BookingState(
      selectedDate: date,
      shop: const ShopEntity(
        id: 'shop',
        ownerId: 'manager',
        name: 'Shop',
        address: '',
        phone: '',
        description: '',
        coverImageUrl: '',
        galleryUrls: [],
        latitude: 0,
        longitude: 0,
        openTime: '08:00',
        closeTime: '21:30',
        rating: 0,
        reviewCount: 0,
      ),
      selectedBarber: const BarberEntity(
        id: 'barber',
        userId: 'barber-user',
        shopId: 'shop',
        fullName: 'Barber',
        email: '',
        phone: '',
      ),
      totalDurationMinutes: 20,
      daySchedule: schedule,
      selectedShift: schedule.morningShift,
    ));
    expect(bloc.state.selectedShift!.startMinutes, 11 * 60 + 30);

    repository.now = DateTime.utc(2026, 11, 29, 4, 5);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(bloc.state.selectedShift!.startMinutes, 11 * 60 + 35);

    repository.now = DateTime.utc(2026, 11, 29, 4, 11);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(bloc.state.daySchedule!.morningShift!.isAvailable, isFalse);
    expect(bloc.state.selectedShift, isNull);

    bloc.add(BookingShiftSelected(schedule.morningShift!));
    await tester.pump();
    expect(bloc.state.selectedShift, isNull);
  });
}
