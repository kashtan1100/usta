import '../models/booking.dart';
import '../models/schedule.dart';
import '../ui_kit/components/app_badges.dart';
import 'formats.dart';
import 'translations.dart';

extension BookingLabels on Translations {
  /// «Завтра, 9–12», «5 января, 9–12»
  String bookingWhen(Booking booking) =>
      '${dayAhead(booking.day, today: dayOf(DateTime.now()))}, '
      '${booking.window}';

  /// Срок ответа: «14:20», а если не сегодня, «09:00, завтра».
  String deadline(DateTime value) {
    final local = toTashkent(value);
    final today = dayOf(DateTime.now());
    return dayOf(value) == today
        ? time(local)
        : '${time(local)}, ${dayAhead(dayOf(value), today: today).toLowerCase()}';
  }

  /// Сколько осталось на ответ: «42 минуты», «меньше минуты».
  /// null, если больше часа: ночью часы стоят, и считать минуты незачем.
  String? timeLeft(DateTime deadline) {
    final left = deadline.difference(DateTime.now());
    if (left.inMinutes >= 60) return null;
    return left.inMinutes < 1
        ? this('booking.lessMinute')
        : this('common.minutes', {'count': left.inMinutes});
  }

  String bookingStatus(Booking booking) => this(switch (booking.status) {
    BookingStatus.pending =>
      booking.toMe ? 'booking.isNew' : 'booking.isWaiting',
    BookingStatus.accepted => 'booking.isAccepted',
    BookingStatus.declined =>
      booking.toMe ? 'booking.declinedByMe' : 'booking.declinedByMaster',
    BookingStatus.cancelled =>
      booking.toMe ? 'booking.cancelledByClient' : 'booking.cancelledByMe',
    BookingStatus.working => 'booking.isWorking',
    BookingStatus.done => 'booking.isDone',
    BookingStatus.noShow => 'booking.isNoShow',
  });

  /// Что сейчас важно: срок ответа или то, что запись подтвердилась сама.
  /// null, если добавить к статусу нечего.
  String? bookingNote(Booking booking) {
    if (booking.isWaiting) {
      final time = deadline(booking.respondBy);
      if (!booking.toMe) return this('booking.answerBy', {'time': time});
      final left = timeLeft(booking.respondBy);
      return left == null
          ? this('booking.answerMe', {'time': time})
          : this('booking.answerMeLeft', {'time': time, 'left': left});
    }
    if (booking.status == BookingStatus.accepted && booking.autoAccepted) {
      return this(booking.toMe ? 'booking.autoToMe' : 'booking.autoMine');
    }
    return null;
  }

  String clientName(Booking booking) =>
      booking.clientName.isEmpty ? this('booking.client') : booking.clientName;
}

extension BookingTone on Booking {
  AppStatusTone get tone => switch (status) {
    BookingStatus.pending => AppStatusTone.waiting,
    BookingStatus.accepted ||
    BookingStatus.working ||
    BookingStatus.done => AppStatusTone.good,
    // Свой отказ мастеру выделять незачем.
    BookingStatus.declined when toMe => AppStatusTone.neutral,
    BookingStatus.declined || BookingStatus.noShow => AppStatusTone.bad,
    BookingStatus.cancelled => AppStatusTone.neutral,
  };
}
