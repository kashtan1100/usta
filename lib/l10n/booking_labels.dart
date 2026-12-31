import '../models/booking.dart';
import '../models/schedule.dart';
import '../models/travel.dart';
import '../ui_kit/components/app_badges.dart';
import 'formats.dart';
import 'translations.dart';

extension BookingLabels on Translations {
  /// «Завтра, 9–12», «5 января, 9–12», прошлая с годом, если он другой.
  String bookingWhen(Booking booking) {
    final today = dayOf(DateTime.now());
    final day = booking.day;
    return '${day.isBefore(today) ? date(day, now: today) : dayAhead(day, today: today)}, '
        '${booking.window}';
  }

  /// Срок: «14:20», а если не сегодня, «09:00, завтра».
  String deadline(DateTime value) {
    final local = toTashkent(value);
    final today = dayOf(DateTime.now());
    if (dayOf(value) == today) return time(local);
    final day = dayAhead(dayOf(value), today: today);
    // «January 5» остаётся с большой буквы.
    final isDate = day.contains(RegExp(r'\d'));
    return '${time(local)}, ${isDate ? day : day.toLowerCase()}';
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
    BookingStatus.pending => switch (booking.travel) {
      Travel(isNegotiable: true, agreed: true) => 'travel.isPaying',
      Travel(isNegotiable: true, price: != null) when booking.needsAnswer =>
        'travel.isMyTurn',
      Travel(isNegotiable: true) when !booking.needsAnswer =>
        'booking.isWaiting',
      _ => booking.toMe ? 'booking.isNew' : 'booking.isWaiting',
    },
    BookingStatus.accepted => 'booking.isAccepted',
    BookingStatus.declined =>
      booking.toMe ? 'booking.declinedByMe' : 'booking.declinedByMaster',
    BookingStatus.cancelled =>
      booking.toMe ? 'booking.cancelledByClient' : 'booking.cancelledByMe',
    BookingStatus.working => 'booking.isWorking',
    BookingStatus.done => 'booking.isDone',
    BookingStatus.noShow => switch (booking.dispute) {
      Dispute(masterWon: null) => 'booking.isDisputed',
      Dispute(masterWon: true) => 'booking.isDismissed',
      _ => 'booking.isNoShow',
    },
    BookingStatus.closed => 'booking.isClosed',
    BookingStatus.expired => 'booking.isExpired',
  });

  /// Что сейчас важно, одной строкой: для карточки в списке.
  /// null, если добавить к статусу нечего.
  String? bookingNote(Booking booking) {
    final now = DateTime.now();
    if (booking.isWaiting) {
      final time = deadline(booking.respondBy);
      if (booking.travel case Travel(isNegotiable: true, agreed: true)) {
        // Пока списываем, срок ни при чём.
        if (booking.travel?.payment?.status == PaymentStatus.charging) {
          return this('travel.charging');
        }
        return this(booking.toMe ? 'travel.payByToMe' : 'travel.payByMine', {
          'time': time,
        });
      }
      if (booking.isDeal ? !booking.needsAnswer : !booking.toMe) {
        return this(
          booking.toMe ? 'travel.answerByClient' : 'booking.answerBy',
          {'time': time},
        );
      }
      final left = timeLeft(booking.respondBy);
      return left == null
          ? this('booking.answerMe', {'time': time})
          : this('booking.answerMeLeft', {'time': time, 'left': left});
    }
    final onTimeUntil = booking.onTimeUntil;
    if (booking.can(BookingAction.arrive) && onTimeUntil != null) {
      return now.isAfter(onTimeUntil)
          ? this('booking.arriveLateNote')
          : this('booking.arriveNote', {'time': deadline(onTimeUntil)});
    }
    if (!booking.toMe && booking.isPast(now)) return this('booking.pastMine');
    if (booking.toMe && booking.can(BookingAction.finish)) {
      return this('booking.finishNote');
    }
    if (booking.can(BookingAction.review)) return this('booking.reviewNote');
    final disputeBy = booking.disputeBy;
    if (booking.can(BookingAction.dispute) && disputeBy != null) {
      return this('booking.disputeNote', {'time': deadline(disputeBy)});
    }
    if (booking.status == BookingStatus.accepted && booking.autoAccepted) {
      return this(booking.toMe ? 'booking.autoToMe' : 'booking.autoMine');
    }
    return null;
  }

  /// Пояснения на экране записи: что происходит и что делать дальше.
  List<String> bookingHints(Booking booking) {
    final toMe = booking.toMe;
    final now = DateTime.now();
    String? time(DateTime? value) => value == null ? null : deadline(value);
    final arriveFrom = time(booking.arriveFrom);
    final onTimeUntil = time(booking.onTimeUntil);
    final noShowFrom = time(booking.noShowFrom);
    final disputeBy = time(booking.disputeBy);
    final reviewBy = time(booking.reviewBy);
    return switch (booking.status) {
      BookingStatus.pending => [
        ?bookingNote(booking),
        if (!booking.isDeal)
          this(toMe ? 'booking.answerMeHint' : 'booking.answerByHint')
        else if (!booking.travel!.agreed)
          this('travel.noAuto')
        else if (booking.travel?.payment?.status != PaymentStatus.charging)
          this('travel.noPayment'),
      ],
      BookingStatus.accepted => [
        if (booking.autoAccepted)
          this(toMe ? 'booking.autoToMe' : 'booking.autoMine'),
        if (toMe &&
            !booking.can(BookingAction.arrive) &&
            arriveFrom != null &&
            onTimeUntil != null)
          this('booking.arriveFrom', {
            'time': arriveFrom,
            // День тот же, второй раз его не пишем.
            'until': this.time(toTashkent(booking.onTimeUntil!)),
          }),
        if (!toMe && booking.isPast(now)) ...[
          this('booking.pastHint'),
          if (!booking.can(BookingAction.noShow) && noShowFrom != null)
            this('booking.pastWait', {'time': noShowFrom}),
        ],
      ],
      BookingStatus.declined => [if (!toMe) this('booking.declinedHint')],
      BookingStatus.cancelled => const [],
      BookingStatus.working => [
        this(toMe ? 'booking.workingToMe' : 'booking.workingMine'),
      ],
      BookingStatus.done => [
        if (booking.can(BookingAction.review) && reviewBy != null)
          this('booking.reviewUntil', {'time': reviewBy}),
      ],
      BookingStatus.noShow => switch (booking.dispute) {
        null => [
          this(toMe ? 'booking.noShowToMe' : 'booking.noShowMine'),
          if (booking.can(BookingAction.dispute) && disputeBy != null)
            this('booking.disputeUntil', {'time': disputeBy}),
        ],
        Dispute(masterWon: null) => [
          this(toMe ? 'booking.disputeOpenToMe' : 'booking.disputeOpen'),
        ],
        Dispute(masterWon: true) => [this('booking.disputeWon')],
        Dispute() => [this('booking.disputeLost')],
      },
      BookingStatus.closed => [this('booking.closedHint')],
      BookingStatus.expired => [this('booking.expiredHint')],
    };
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
    BookingStatus.declined => AppStatusTone.bad,
    BookingStatus.noShow => switch (dispute) {
      Dispute(masterWon: null) => AppStatusTone.waiting,
      Dispute(masterWon: true) => AppStatusTone.neutral,
      _ => AppStatusTone.bad,
    },
    BookingStatus.cancelled ||
    BookingStatus.closed ||
    BookingStatus.expired => AppStatusTone.neutral,
  };
}
