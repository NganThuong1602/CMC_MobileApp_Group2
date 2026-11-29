import 'package:equatable/equatable.dart';
import '../../domain/entities/booking_entity.dart';
import '../../domain/entities/service_entity.dart';
import '../../domain/entities/time_slot_entity.dart';
import '../constants/app_constants.dart';
import '../enums/app_enums.dart';
import '../utils/formatters.dart';

class BookingCalculationSummary extends Equatable {
  final int totalPrice;
  final int totalDurationMinutes;
  final int serviceCount;

  const BookingCalculationSummary({
    required this.totalPrice,
    required this.totalDurationMinutes,
    required this.serviceCount,
  });

  @override
  List<Object?> get props => [totalPrice, totalDurationMinutes, serviceCount];
}

/// Xếp lịch theo ca, cách lịch trước 5 phút và cách thời điểm đặt ít nhất 30 phút.
/// Ca không còn đủ thời lượng dịch vụ sẽ bị khóa.
class BookingSlotCalculator {
  const BookingSlotCalculator();

  int earliestBookableStartMinutes({
    required DateTime date,
    required DateTime now,
  }) {
    final vietnamNow = now.toUtc().add(const Duration(hours: 7));
    final today = DateTime.utc(
      vietnamNow.year, vietnamNow.month, vietnamNow.day,
    );
    final bookingDay = DateTime.utc(date.year, date.month, date.day);
    if (bookingDay.isBefore(today)) return 24 * 60;
    if (bookingDay.isAfter(today)) return 0;
    return (vietnamNow.difference(today).inMilliseconds /
                Duration.millisecondsPerMinute +
            AppConstants.bookingLeadMinutes)
        .ceil();
  }

  BookingCalculationSummary calculateServicesSummary(
    List<ServiceEntity> selectedServices, {
    int discountPercent = 0,
  }) {
    final rawTotal = selectedServices.fold<int>(
      0,
      (sum, item) => sum + item.price,
    );
    final totalPrice = discountPercent > 0
        ? ((rawTotal * (100 - discountPercent)) / 100).round().clamp(0, rawTotal)
        : rawTotal;
    final totalDuration = selectedServices.fold<int>(
      0,
      (sum, item) => sum + item.durationMinutes,
    );
    return BookingCalculationSummary(
      totalPrice: totalPrice,
      totalDurationMinutes: totalDuration,
      serviceCount: selectedServices.length,
    );
  }

  bool isOverlapping({
    required int startA,
    required int endA,
    required int startB,
    required int endB,
  }) {
    return startA < endB && endA > startB;
  }

  bool hasConflict({
    required DateTime date,
    required int startMinutes,
    required int endMinutes,
    required int shopOpenMinutes,
    required int shopCloseMinutes,
    required List<BookingEntity> existingBookings,
    required List<SlotLockEntity> activeLocks,
    required DateTime now,
    String? ignoreUserId,
  }) {
    if (startMinutes < earliestBookableStartMinutes(date: date, now: now)) {
      return true;
    }
    final inMorningShift = startMinutes >= shopOpenMinutes &&
        endMinutes <= AppConstants.morningShiftEndMinutes;
    final inAfternoonShift = startMinutes >= AppConstants.afternoonShiftStartMinutes &&
        endMinutes <= shopCloseMinutes;

    if (!inMorningShift && !inAfternoonShift) {
      return true;
    }

    for (final booking in existingBookings) {
      if (booking.status == BookingStatus.cancelled) continue;
      if (!booking.isSameDay(date)) continue;
      if (isOverlapping(
        startA: startMinutes,
        endA: endMinutes,
        startB: booking.startMinutes,
        endB: booking.endMinutes,
      )) {
        return true;
      }
    }

    return false;
  }

  ShiftOptionEntity computeShiftOption({
    required BookingShift shift,
    required int shiftStart,
    required int shiftEnd,
    required int durationMinutes,
    required List<BookingEntity> dayBookings,
    required DateTime date,
    required DateTime now,
  }) {
    final shiftBookings = dayBookings.where((b) {
      if (b.shift != null) return b.shift == shift;
      return shift == BookingShift.morning
          ? b.endMinutes <= AppConstants.morningShiftEndMinutes
          : b.startMinutes >= AppConstants.afternoonShiftStartMinutes;
    }).toList();

    final maxEnd = shiftBookings.isEmpty
        ? null
        : shiftBookings
            .map((b) => b.endMinutes)
            .reduce((a, b) => a > b ? a : b);

    final queuedStart = maxEnd == null
        ? shiftStart
        : (shiftStart > maxEnd + AppConstants.bookingGapMinutes
            ? shiftStart
            : maxEnd + AppConstants.bookingGapMinutes);
    final earliestStart = earliestBookableStartMinutes(date: date, now: now);
    final startMinutes = queuedStart > earliestStart ? queuedStart : earliestStart;
    final endMinutes = startMinutes + durationMinutes;
    final isAvailable =
        shiftStart < shiftEnd && durationMinutes > 0 && endMinutes <= shiftEnd;

    final startStr = AppFormatters.minutesFromMidnightToHhMm(startMinutes);
    final endStr = AppFormatters.minutesFromMidnightToHhMm(endMinutes);
    final shiftRange =
        '${AppFormatters.minutesFromMidnightToHhMm(shiftStart)} - ${AppFormatters.minutesFromMidnightToHhMm(shiftEnd)}';

    return ShiftOptionEntity(
      shift: shift,
      label: shift.label,
      shiftRangeLabel: shiftRange,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      assignedRangeLabel: isAvailable ? '$startStr - $endStr' : null,
      bookedCount: shiftBookings.length,
      isAvailable: isAvailable,
      unavailableReason: earliestStart >= shiftEnd
          ? 'Ca đã qua giờ nhận lịch'
          : isAvailable
              ? null
              : 'Ca này đã đầy lịch hoặc không còn đủ $durationMinutes phút trước ${AppFormatters.minutesFromMidnightToHhMm(shiftEnd)}',
    );
  }

  DaySlotSchedule buildDaySchedule({
    required DateTime date,
    required String shopOpenTime,
    required String shopCloseTime,
    required int totalDurationMinutes,
    required List<BookingEntity> existingBookings,
    required List<SlotLockEntity> activeLocks,
    required DateTime now,
    String? currentUserId,
    int stepMinutes = AppConstants.slotIntervalMinutes,
  }) {
    final openMinutes = AppFormatters.hhMmToMinutesFromMidnight(shopOpenTime);
    final closeMinutes = AppFormatters.hhMmToMinutesFromMidnight(shopCloseTime);
    final effectiveDuration = totalDurationMinutes > 0 ? totalDurationMinutes : 15;

    final validBookings = existingBookings
        .where((b) => b.status != BookingStatus.cancelled && b.isSameDay(date))
        .toList();

    final morningStart = openMinutes < AppConstants.morningShiftEndMinutes
        ? openMinutes
        : 8 * 60 + 30;
    final afternoonEnd = closeMinutes > AppConstants.afternoonShiftStartMinutes
        ? closeMinutes
        : 20 * 60 + 30;

    final morningShift = computeShiftOption(
      shift: BookingShift.morning,
      shiftStart: morningStart,
      shiftEnd: AppConstants.morningShiftEndMinutes,
      durationMinutes: effectiveDuration,
      dayBookings: validBookings,
      date: date,
      now: now,
    );

    final afternoonShift = computeShiftOption(
      shift: BookingShift.afternoon,
      shiftStart: AppConstants.afternoonShiftStartMinutes,
      shiftEnd: afternoonEnd,
      durationMinutes: effectiveDuration,
      dayBookings: validBookings,
      date: date,
      now: now,
    );

    return DaySlotSchedule(
      date: DateTime(date.year, date.month, date.day),
      totalDurationMinutes: effectiveDuration,
      morningShift: morningShift,
      afternoonShift: afternoonShift,
    );
  }
}

