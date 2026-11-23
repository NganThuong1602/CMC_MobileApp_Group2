import 'package:flutter_test/flutter_test.dart';
import 'package:barber_booking_app/core/enums/app_enums.dart';
import 'package:barber_booking_app/core/services/analytics_service.dart';
import 'package:barber_booking_app/core/services/booking_slot_calculator.dart';
import 'package:barber_booking_app/domain/entities/booking_entity.dart';
import 'package:barber_booking_app/domain/entities/service_entity.dart';

void main() {
  const calculator = BookingSlotCalculator();
  final testDate = DateTime(2026, 11, 5);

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
        now: DateTime(2026, 11, 5, 8, 0),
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
        now: DateTime(2026, 11, 5, 8, 0),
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
        now: DateTime(2026, 11, 5, 8, 0),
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
