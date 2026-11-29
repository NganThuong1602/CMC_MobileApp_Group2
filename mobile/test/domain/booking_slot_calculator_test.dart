import 'package:flutter_test/flutter_test.dart';
import 'package:barber_booking_app/core/enums/app_enums.dart';
import 'package:barber_booking_app/core/services/analytics_service.dart';
import 'package:barber_booking_app/core/services/booking_slot_calculator.dart';
import 'package:barber_booking_app/domain/entities/booking_entity.dart';
import 'package:barber_booking_app/domain/entities/service_entity.dart';

void main() {
  const calculator = BookingSlotCalculator();
  final testDate = DateTime(2026, 11, 5);

  test('Lịch hôm nay xếp sau ít nhất 30 phút cho cả hai ca', () {
    for (final hour in [8, 14]) {
      final schedule = calculator.buildDaySchedule(
        date: testDate,
        shopOpenTime: '08:00',
        shopCloseTime: '21:30',
        totalDurationMinutes: 20,
        existingBookings: const [],
        activeLocks: const [],
        now: DateTime.utc(2026, 11, 5, hour - 7, 30),
      );
      final option = hour == 8 ? schedule.morningShift! : schedule.afternoonShift!;
      expect(option.isAvailable, isTrue);
      expect(option.startMinutes, (hour + 1) * 60);
    }
  });

  test('20:53 khóa ca sáng và ca chiều không còn đủ thời lượng', () {
    final schedule = calculator.buildDaySchedule(
      date: testDate,
      shopOpenTime: '08:00',
      shopCloseTime: '21:30',
      totalDurationMinutes: 20,
      existingBookings: const [],
      activeLocks: const [],
      now: DateTime.utc(2026, 11, 5, 13, 53),
    );
    expect(schedule.morningShift!.isAvailable, isFalse);
    expect(schedule.morningShift!.assignedRangeLabel, isNull);
    expect(schedule.afternoonShift!.isAvailable, isFalse);
    expect(schedule.afternoonShift!.assignedRangeLabel, isNull);
  });

  test('Chỉ nhận ca khi còn đủ thời gian chờ và thời lượng dịch vụ', () {
    for (final minute in [10, 11]) {
      final schedule = calculator.buildDaySchedule(
        date: testDate,
        shopOpenTime: '08:00',
        shopCloseTime: '21:30',
        totalDurationMinutes: 20,
        existingBookings: const [],
        activeLocks: const [],
        now: DateTime.utc(2026, 11, 5, 4, minute),
      );
      expect(schedule.morningShift!.isAvailable, minute == 10);
      expect(schedule.afternoonShift!.isAvailable, isTrue);
    }
  });

  test('Làm tròn lên phút để bảo đảm đủ 30 phút, kể cả gần nửa đêm', () {
    expect(
      calculator.earliestBookableStartMinutes(
        date: testDate,
        now: DateTime.utc(2026, 11, 5, 1, 30, 1),
      ),
      9 * 60 + 1,
    );
    expect(
      calculator.earliestBookableStartMinutes(
        date: testDate,
        now: DateTime.utc(2026, 11, 5, 16, 50),
      ),
      24 * 60 + 20,
    );
  });

  test('Khóa ngày đã qua, giữ giờ mở ca cho ngày mai theo giờ Việt Nam', () {
    final now = DateTime.utc(2026, 11, 5, 17, 5); // 00:05 ngày 06/11.
    final past = calculator.buildDaySchedule(
      date: testDate,
      shopOpenTime: '08:00',
      shopCloseTime: '21:30',
      totalDurationMinutes: 20,
      existingBookings: const [],
      activeLocks: const [],
      now: now,
    );
    expect(past.morningShift!.isAvailable, isFalse);
    expect(past.afternoonShift!.isAvailable, isFalse);
    final future = calculator.buildDaySchedule(
      date: DateTime(2026, 11, 7),
      shopOpenTime: '08:00',
      shopCloseTime: '21:30',
      totalDurationMinutes: 20,
      existingBookings: const [],
      activeLocks: const [],
      now: now,
    );
    expect(future.morningShift!.startMinutes, 8 * 60);
    expect(future.afternoonShift!.startMinutes, 13 * 60 + 30);
  });

  test('Chặn khung giờ cũ khi xác nhận đặt lịch trực tiếp', () {
    for (final start in [8 * 60 + 30, 9 * 60]) {
      expect(
        calculator.hasConflict(
          date: testDate,
          startMinutes: start,
          endMinutes: start + 20,
          shopOpenMinutes: 8 * 60,
          shopCloseMinutes: 21 * 60 + 30,
          existingBookings: const [],
          activeLocks: const [],
          now: DateTime.utc(2026, 11, 5, 1, 30),
        ),
        start < 9 * 60,
      );
    }
  });

  test(
    'Tự động xếp ca sáng/chiều & Chặn tràn giờ qua cuối ca',
    () {
      const services = [
        ServiceEntity(
          id: 's1',
          shopId: 'shop_1',
          name: 'Cắt tạo kiểu',
          price: 100000,
          durationMinutes: 30,
        ),
        ServiceEntity(
          id: 's2',
          shopId: 'shop_1',
          name: 'Gội đầu dưỡng sinh',
          price: 70000,
          durationMinutes: 20,
        ),
      ];
      final summary = calculator.calculateServicesSummary(services);
      expect(summary.totalDurationMinutes, 50);
      expect(summary.totalPrice, 170000);

      final schedule = calculator.buildDaySchedule(
        date: testDate,
        shopOpenTime: '08:30',
        shopCloseTime: '20:30',
        totalDurationMinutes: summary.totalDurationMinutes,
        existingBookings: const [],
        activeLocks: const [],
        now: DateTime.utc(2026, 11, 5, 1, 0),
      );

      expect(schedule.morningShift, isNotNull);
      expect(schedule.morningShift!.isAvailable, isTrue);
      expect(schedule.morningShift!.startMinutes, 8 * 60 + 30);
      expect(schedule.morningShift!.endMinutes, 8 * 60 + 30 + 50);

      expect(schedule.afternoonShift, isNotNull);
      expect(schedule.afternoonShift!.isAvailable, isTrue);
    },
  );

  test(
    'Khóa các mốc giờ bị chồng lấn với lịch đã đặt trước & Xếp khách tiếp theo cách 5 phút',
    () {
      final existing = [
        BookingEntity(
          id: 'b1',
          shopId: 'shop_1',
          shopName: 'Vũ Trí Barber',
          barberId: 'barber_1',
          barberName: 'Lê Hoàng Phúc',
          customerId: 'u1',
          customerName: 'Nguyễn Tuấn Anh',
          customerPhone: '0908123456',
          services: const [],
          date: testDate,
          startMinutes: 8 * 60 + 30, // 08:30
          endMinutes: 9 * 60 + 15, // 09:15
          totalPrice: 120000,
          totalDurationMinutes: 45,
          paymentMethod: PaymentMethod.atShop,
          status: BookingStatus.confirmed,
          isPaid: false,
          createdAt: testDate,
        ),
      ];

      final schedule = calculator.buildDaySchedule(
        date: testDate,
        shopOpenTime: '08:30',
        shopCloseTime: '20:30',
        totalDurationMinutes: 45,
        existingBookings: existing,
        activeLocks: const [],
        now: DateTime.utc(2026, 11, 5, 1, 0),
      );

      // Khách thứ 2 trong ca sáng tự động xếp lúc 09:15 + 5p = 09:20 -> 10:05
      expect(schedule.morningShift!.isAvailable, isTrue);
      expect(schedule.morningShift!.startMinutes, 9 * 60 + 20);
      expect(schedule.morningShift!.endMinutes, 10 * 60 + 5);

      // Kiểm tra xung đột trực tiếp với khung giờ 08:30 - 09:15
      final conflict = calculator.hasConflict(
        date: testDate,
        startMinutes: 8 * 60 + 45,
        endMinutes: 9 * 60 + 30,
        shopOpenMinutes: 8 * 60 + 30,
        shopCloseMinutes: 20 * 60 + 30,
        existingBookings: existing,
        activeLocks: const [],
        now: DateTime.utc(2026, 11, 5, 1, 0),
      );
      expect(conflict, isTrue);
    },
  );

  test(
    'AnalyticsService tạo mã nội bộ ẩn danh một chiều và chuẩn hóa route không lộ PII',
    () {
      const rawUuid = '550e8400-e29b-41d4-a716-446655440000';
      final analyticsId1 =
          AnalyticsService.deriveInternalAnalyticsUserId(rawUuid);
      final analyticsId2 =
          AnalyticsService.deriveInternalAnalyticsUserId(rawUuid);

      expect(analyticsId1, equals(analyticsId2));
      expect(analyticsId1.startsWith('bs_usr_'), isTrue);
      expect(analyticsId1.contains(rawUuid), isFalse);

      expect(
        AnalyticsService.normalizeRouteForAnalytics(
          '/booking/shop-123?barberId=b1',
        ),
        equals('/booking/:shopId'),
      );
      expect(
        AnalyticsService.normalizeRouteForAnalytics(
          '/chat/room-999',
        ),
        equals('/chat/:roomId'),
      );
      expect(
        AnalyticsService.mapAccountRoleProperty(UserRole.user),
        equals('customer'),
      );
      expect(
        AnalyticsService.mapAccountRoleProperty(UserRole.barber),
        equals('barber'),
      );
      expect(
        AnalyticsService.mapAccountRoleProperty(UserRole.manager),
        equals('manager'),
      );
    },
  );
}
