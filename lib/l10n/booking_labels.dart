import '../models/booking.dart';
import '../models/estimate.dart';
import '../models/reliability.dart';
import '../models/schedule.dart';
import '../models/travel.dart';
import '../ui_kit/components/app_badges.dart';
import 'formats.dart';
import 'money_labels.dart';
import 'reliability_labels.dart';
import 'translations.dart';

/// Запись словами.
extension BookingLabels on Translations {
  /// «Завтра, 9–12», «5 января, 9–12», прошлая с годом, если он другой.
  /// С [inside] для середины фразы: «завтра, 9–12».
  String bookingWhen(Booking booking, {bool inside = false}) {
    final today = dayOf(DateTime.now());
    final day = booking.day;
    final text = day.isBefore(today)
        ? date(day, now: today)
        : dayAhead(day, today: today);
    return '${inside ? _insideDay(text) : text}, ${booking.window}';
  }

  /// «завтра», но «January 5» остаётся с большой буквы.
  static String _insideDay(String day) =>
      day.contains(RegExp(r'\d')) ? day : day.toLowerCase();

  /// «Завтра, 9–12»: время, которое предлагают.
  /// С [inside] для середины фразы.
  String timeRange(DateTime starts, DateTime ends, {bool inside = false}) {
    final day = dayAhead(dayOf(starts), today: dayOf(DateTime.now()));
    return '${inside ? _insideDay(day) : day}, ${rangeLabel(starts, ends)}';
  }

  /// Группа из [windowGroups]: «Завтра – 5 января, 9–21».
  String windowGroup(List<(DateTime, int)> group) {
    final today = dayOf(DateTime.now());
    final (from, to) = (group.first.$1, group.last.$1);
    final hours = [
      for (final (day, hour) in group)
        if (day == from) hour,
    ];
    return '${[dayAhead(from, today: today), if (to != from) _insideDay(dayAhead(to, today: today))].join(' – ')}, ${hoursLabel(hours)}';
  }

  /// Время до переноса: «завтра, 9–12». Сколько окон там было, не знаем.
  String _oldTime(DateTime starts) =>
      timeRange(starts, starts.add(const Duration(hours: 3)), inside: true);

  /// Мастер перенёс запись или поставил на запасное время. Клиенту это
  /// главное, что нужно знать.
  String? _newTime(Booking booking) {
    final to = bookingWhen(booking, inside: true);
    if (booking.movedFrom case final from?) {
      return this(booking.toMe ? 'spare.movedToMe' : 'spare.movedMine', {
        'from': _oldTime(from),
        'to': to,
      });
    }
    if (booking.wantedAt case final wanted?) {
      return this(booking.toMe ? 'spare.acceptedToMe' : 'spare.acceptedMine', {
        'from': _oldTime(wanted),
        'to': to,
      });
    }
    return null;
  }

  /// То же с часом приезда: «Завтра, 9–15, примерно в 10:30».
  String visitTime(VisitTime visit) => [
    timeRange(
      windowStart(visit.day, visit.hours.first),
      windowStart(visit.day, visit.hours.last + 3),
    ),
    if (visit.arriveAt case final time?)
      this('visit.about', {'time': time}).toLowerCase(),
  ].join(', ');

  /// «10:30» в Ташкенте.
  String tashkentTime(DateTime value) => time(toTashkent(value));

  /// Срок: «14:20», а если не сегодня, «09:00, завтра».
  String deadline(DateTime value) {
    final local = toTashkent(value);
    final today = dayOf(DateTime.now());
    if (dayOf(value) == today) return time(local);
    final day = dayAhead(dayOf(value), today: today);
    return '${time(local)}, ${_insideDay(day)}';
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

  /// Состояние коротко: «Ждёт ответа», «Подтверждена».
  String bookingStatus(Booking booking) => this(switch (booking.status) {
    BookingStatus.pending => switch (booking.travel) {
      Travel(isNegotiable: true, agreed: true) => 'travel.isPaying',
      Travel(isNegotiable: true, price: != null) when booking.needsAnswer =>
        'travel.isMyTurn',
      Travel(isNegotiable: true) when !booking.needsAnswer =>
        'booking.isWaiting',
      _ => booking.toMe ? 'booking.isNew' : 'booking.isWaiting',
    },
    BookingStatus.moving when !booking.needsAnswer => 'booking.isWaiting',
    BookingStatus.moving => booking.toMe ? 'move.isToMe' : 'travel.isMyTurn',
    BookingStatus.accepted
        when !booking.toMe && booking.isJustMoved(DateTime.now()) =>
      'spare.isMoved',
    BookingStatus.accepted => 'booking.isAccepted',
    BookingStatus.declined =>
      booking.toMe ? 'booking.declinedByMe' : 'booking.declinedByMaster',
    BookingStatus.cancelled when booking.closedReason == ClosedReason.service =>
      'booking.cancelledByService',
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
    if (booking.move case final move? when booking.isMoving) {
      return this(
        switch (booking.needsAnswer) {
          true when booking.toMe => 'move.noteToMe',
          false when booking.toMe => 'move.waitToMe',
          false => 'move.noteWait',
          true => move.free.isEmpty ? 'move.noteOwn' : 'move.noteOffer',
        },
        {'time': deadline(booking.respondBy)},
      );
    }
    if (moneyNote(booking) case final money?) return money;
    final onTimeUntil = booking.onTimeUntil;
    if (booking.can(BookingAction.arrive) && onTimeUntil != null) {
      return now.isAfter(onTimeUntil)
          ? this('booking.arriveLateNote')
          : this('booking.arriveNote', {'time': deadline(onTimeUntil)});
    }
    if (!booking.toMe && booking.isPast(now)) return this('booking.pastMine');
    if (booking.status == BookingStatus.accepted && !booking.toMe) {
      if (_newTime(booking) case final text?) return text;
    }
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
        if (toMe && booking.rivals > 0)
          this('move.rivals', {'count': booking.rivals}),
        if (!booking.isDeal)
          this(switch (booking.silence?.result) {
            _ when !toMe => 'booking.answerByHint',
            SilenceResult.moving => 'move.answerMeHint',
            _ => 'booking.answerMeHint',
          })
        else if (!booking.travel!.agreed)
          // Мастеру молчание идёт в счёт, клиенту бояться нечего.
          this(switch (booking.silence) {
            _ when !toMe => 'travel.noAuto',
            null => 'travel.clientSilent',
            final silence when silence.cost.cost > 0 => 'travel.silentCounts',
            _ => 'travel.silentFree',
          })
        else if (booking.travel?.payment?.status != PaymentStatus.charging)
          this(toMe ? 'travel.noPaymentToMe' : 'travel.noPayment'),
        ?silenceEffect(booking),
      ],
      BookingStatus.moving => _moveHints(booking),
      BookingStatus.accepted => [
        ?_newTime(booking),
        if (!toMe && booking.isJustMoved(now)) this('spare.movedHint'),
        if (booking.autoAccepted)
          this(toMe ? 'booking.autoToMe' : 'booking.autoMine'),
        if (booking.arriveAt case final arriveAt?)
          this(toMe ? 'visit.aboutToMe' : 'visit.aboutMine', {
            'time': tashkentTime(arriveAt),
          }),
        if (booking.windowEnds case final windowEnds?
            when windowEnds.isBefore(booking.ends))
          this('visit.long', {
            'arrive': tashkentTime(windowEnds),
            'end': tashkentTime(booking.ends),
          }),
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
      BookingStatus.cancelled => [
        if (booking.closedReason == ClosedReason.service)
          this('booking.cancelledByServiceHint')
        else if (toMe && booking.movedFrom != null)
          this('spare.cancelledToMe'),
      ],
      BookingStatus.working => [
        // Смету объясняет её карточка, здесь только чья очередь.
        moneyNote(booking) ??
            this(toMe ? 'booking.workingToMe' : 'booking.workingMine'),
        if (booking.estimates case Estimates(
          isUnfinished: true,
          :final stopsAt?,
        ))
          this('estimate.stopsAt', {'time': deadline(stopsAt)}),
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
      BookingStatus.closed => [
        this(switch (booking.closedReason) {
          null || ClosedReason.service => 'booking.closedHint',
          ClosedReason.estimateDeclined => 'booking.estimateDeclined',
          ClosedReason.estimateExpired => 'booking.estimateExpired',
        }),
      ],
      BookingStatus.expired => [
        this(switch (booking.move) {
          null when !toMe => 'booking.expiredHint',
          null =>
            booking.isMasterSilent
                ? 'booking.expiredByMe'
                : 'booking.expiredByClient',
          _ => toMe ? 'move.expiredToMe' : 'move.expiredMine',
        }),
      ],
    };
  }

  /// Почему время другое, кого ждём и до какого срока.
  List<String> _moveHints(Booking booking) {
    final move = booking.move;
    if (move == null) return const [];
    final toMe = booking.toMe;
    final side = toMe ? 'ToMe' : 'Mine';
    final time = {'time': deadline(booking.respondBy)};
    return [
      this('move.${move.reason.name}$side'),
      if (toMe && booking.needsAnswer) ?silenceEffect(booking),
      if (toMe)
        this(booking.needsAnswer ? 'move.untilToMe' : 'move.waitToMe', time)
      else if (move.masterTurn)
        this('move.waitMine', time)
      else ...[
        if (move.silent)
          this('move.silentMine')
        else if (move.free.isEmpty)
          this('move.ownMine')
        else
          this('move.pickMine'),
        this('move.untilMine', time),
      ],
    ];
  }

  /// Имя клиента. Не назвался: «Клиент».
  String clientName(Booking booking) =>
      booking.clientName.isEmpty ? this('booking.client') : booking.clientName;
}

/// Каким цветом показать состояние.
extension BookingTone on Booking {
  AppStatusTone get tone => switch (status) {
    BookingStatus.pending || BookingStatus.moving => AppStatusTone.waiting,
    BookingStatus.accepted when !toMe && isJustMoved(DateTime.now()) =>
      AppStatusTone.waiting,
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
