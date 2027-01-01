import '../models/booking.dart';
import '../models/estimate.dart';
import '../models/payment.dart';
import '../models/schedule.dart';
import '../models/travel.dart';
import 'booking_labels.dart';
import 'formats.dart';
import 'translations.dart';

/// Что сейчас с деньгами за работу. [isBad]: нужно вмешаться.
typedef MoneyState = ({String title, List<String> hints, bool isBad});

/// Из чего сложилась оплата записи: работа, материалы и проезд вместе.
/// Комиссию и остаток мастера знает только он, и только за то, что уже
/// заплатили.
typedef MoneyTotal = ({
  int? labor,
  int materials,
  int? travel,
  int returned,
  int? fee,
  int? payout,
  int total,
});

/// Смета, оплата работы и приёмка словами, глазами вошедшего человека.
extension MoneyLabels on Translations {
  /// «Сегодня, 10:40–12:00»: время работы по смете, с минутами.
  String workRange(DateTime starts, DateTime ends) {
    final day = dayAhead(dayOf(starts), today: dayOf(DateTime.now()));
    return '$day, ${tashkentTime(starts)}–${tashkentTime(ends)}';
  }

  /// «5 ч по 80 000 сум» или «5 ч». null: времени смета не добавляет.
  String? workHint(int minutes, int? hourPrice) => minutes == 0
      ? null
      : hourPrice == null
      ? workMinutes(minutes)
      : this('estimate.hourRow', {
          'time': workMinutes(minutes),
          'price': sum(hourPrice),
        });

  /// Состояние сметы коротко.
  String estimateStatus(Estimate estimate) =>
      estimateStatusName(estimate.status);

  String estimateStatusName(EstimateStatus status) => this(switch (status) {
    EstimateStatus.offered || EstimateStatus.change => 'booking.isWaiting',
    EstimateStatus.approved => 'estimate.agreedLabel',
    EstimateStatus.declined => 'estimate.declinedLabel',
    EstimateStatus.expired => 'estimate.expiredLabel',
    EstimateStatus.replaced => 'estimate.replacedLabel',
    EstimateStatus.cancelled || EstimateStatus.billed => 'estimate.closedLabel',
  });

  /// О деньгах одной строкой для карточки в списке: чего ждём и от кого.
  /// null, если добавить нечего.
  String? moneyNote(Booking booking) {
    final toMe = booking.toMe;
    final bill = booking.bill;
    final payment = bill?.payment;
    final acceptance = booking.acceptance;
    if (booking.status == BookingStatus.working) {
      final estimates = booking.estimates;
      final open = estimates?.open;
      if (open != null) {
        if (open.isPaying) return this('travel.charging');
        final answerBy = open.answerBy;
        if (answerBy == null) return null;
        final isMasterTurn = estimates?.masterTurn ?? false;
        return this(
          isMasterTurn
              ? (toMe ? 'estimate.noteChange' : 'estimate.noteWaitMaster')
              : (toMe ? 'estimate.noteWaitClient' : 'estimate.noteAnswer'),
          {'time': deadline(answerBy)},
        );
      }
      if (payment?.status == PaymentStatus.disputed) {
        return this('money.stopped');
      }
      if (estimates?.isUnfinished ?? false) {
        return this(
          toMe ? 'estimate.unfinishedToMe' : 'estimate.unfinishedMine',
        );
      }
      if (toMe && booking.can(BookingAction.estimate)) {
        return this('estimate.noteCreate');
      }
      if (!toMe && booking.isBeforeEstimate) return this('estimate.noteWait');
      return payment?.status == PaymentStatus.paid ? this('money.held') : null;
    }
    if (booking.status != BookingStatus.done) return null;
    final price = bill?.price;
    final acceptBy = acceptance?.acceptBy;
    return switch (payment?.status) {
      PaymentStatus.charging => this('travel.charging'),
      PaymentStatus.disputed => this('money.stopped'),
      PaymentStatus.paid when acceptBy != null => this(
        toMe ? 'money.noteAcceptToMe' : 'money.noteAccept',
        {'time': deadline(acceptBy)},
      ),
      _ when booking.can(BookingAction.workAccept) && price != null => this(
        'money.offerToMe',
        {'price': sum(price)},
      ),
      _ when booking.can(BookingAction.workOwn) => this('money.noteOwn'),
      _ when booking.can(BookingAction.workPay) && price != null => this(
        'money.notePay',
        {'price': sum(price)},
      ),
      _ when booking.needsPrice => this('money.noPriceToMe'),
      _ when bill?.masterTurn != null => this(
        toMe ? 'money.waitPay' : 'travel.turnMaster',
      ),
      _ => null,
    };
  }

  /// Что с деньгами за работу на экране записи. null: говорить ещё не о чём.
  MoneyState? moneyState(Booking booking) {
    final bill = booking.bill;
    if (bill == null) return null;
    final toMe = booking.toMe;
    final side = toMe ? 'ToMe' : 'Mine';
    final isDone = booking.status == BookingStatus.done;
    final payment = bill.payment;
    final acceptance = booking.acceptance;
    final problem = bill.problem;
    String? solved() => problem == null
        ? null
        : problem.isShared
        ? this('money.shared')
        : switch (problem.masterWon) {
            true => this('money.wonMaster'),
            false => this('money.wonClient'),
            null => null,
          };
    // Не согласованную смету объясняет её карточка.
    final isFailed = payment?.status == PaymentStatus.failed;
    if (!isDone && (payment == null || isFailed)) return null;
    final isTest = payment?.isTest ?? false;
    final hints = <String>[];
    final String title;
    var isBad = false;
    switch (payment?.status) {
      case PaymentStatus.charging:
        title = this('travel.charging');
        hints.add(this('money.chargingHint'));
      case PaymentStatus.disputed:
        title = this('money.stopped');
        hints.addAll([
          this(
            problem?.byStaff ?? false
                ? 'money.problemStaff'
                : problem?.byServer ?? false
                ? 'money.problemServer'
                : 'money.problem$side',
          ),
          if (problem != null && !problem.byServer && problem.reason.isNotEmpty)
            this('money.problemReason', {'text': problem.reason}),
        ]);
        isBad = true;
      case PaymentStatus.paid:
        title = this('money.held');
        final acceptBy = acceptance?.acceptBy;
        hints.add(
          acceptBy == null
              ? this('money.held$side')
              : this(toMe ? 'money.acceptByToMe' : 'money.acceptBy', {
                  'time': deadline(acceptBy),
                }),
        );
      case PaymentStatus.released:
        title = this('money.released');
        hints.addAll([
          ?solved(),
          if (acceptance?.isAuto ?? false)
            this(toMe ? 'money.acceptedAuto' : 'money.acceptedAutoMine'),
          if (problem == null) this('money.released$side'),
        ]);
      case PaymentStatus.refunding:
        title = this('travel.refunding');
        hints.addAll([?solved(), this('travel.refunding$side')]);
      case PaymentStatus.refunded:
        title = this('travel.refunded');
        hints.addAll([?solved(), this('travel.refunded$side')]);
      case PaymentStatus.failed || null:
        if (isFailed) {
          hints.addAll([this('travel.failed$side'), _billTitle(booking)]);
          isBad = true;
        }
        title = isFailed ? this('travel.failed') : _billTitle(booking);
        hints.addAll(_billHints(booking));
    }
    if (isDone && !toMe && booking.review == null) {
      if (payment == null || isFailed) {
        hints.add(this('money.reviewAfterPay'));
      } else if (payment.status == PaymentStatus.paid) {
        hints.add(this('money.reviewAfterAccept'));
      }
    }
    if (isTest) hints.add(this('travel.testHint'));
    return (title: title, hints: hints, isBad: isBad || bill.isOverdue);
  }

  /// Что сейчас с оплатой, заголовком.
  String _billTitle(Booking booking) {
    final bill = booking.bill!;
    final side = booking.toMe ? 'ToMe' : 'Mine';
    final price = bill.price;
    if (price == null) {
      return this(
        bill.openUntil == null ? 'money.closed' : 'money.noPrice$side',
      );
    }
    // После согласия мастера речь всё ещё о сумме клиента.
    return this(
      (bill.byMaster ?? true) && !bill.accepted
          ? 'money.ask$side'
          : 'money.offer$side',
      {'price': sum(price)},
    );
  }

  /// И что будет дальше: сроки, кто отвечает.
  List<String> _billHints(Booking booking) {
    final bill = booking.bill!;
    final toMe = booking.toMe;
    final payBy = bill.payBy;
    final payFrom = bill.payFrom;
    final openUntil = bill.openUntil;
    if (bill.price == null) {
      return [
        if (openUntil != null)
          this(toMe ? 'money.noPriceToMeHint' : 'money.noPriceMineHint', {
            'time': deadline(openUntil),
          }),
      ];
    }
    if (bill.masterTurn ?? false) {
      if (toMe) return [this('money.answerOffer')];
      // Мастер молчит слишком долго, и свою сумму уже можно заплатить.
      if (booking.can(BookingAction.workPay)) return [this('money.canPayOwn')];
      return [
        this('money.waitMaster'),
        if (payFrom != null) this('money.payFrom', {'time': deadline(payFrom)}),
      ];
    }
    if (toMe) return [this('money.waitPay')];
    return [
      if (bill.isOverdue)
        this('money.overdue')
      else if (payBy != null)
        this('money.payBy', {'time': deadline(payBy)}),
    ];
  }
}

/// Складывает работу и проезд. Что из этого уже заплатили, говорит
/// [MoneyLabels.moneyState]. null: сумм пока нет.
MoneyTotal? moneyTotal(Booking booking) {
  final bill = booking.bill;
  final agreed = booking.estimates?.agreed;
  final work = switch (bill?.payment) {
    final payment? when payment.status != PaymentStatus.failed => payment,
    _ => null,
  };
  final travel = switch (booking.travel?.payment) {
    final payment? when payment.status != PaymentStatus.failed => payment,
    _ => null,
  };
  final price = bill?.price;
  final labor =
      work?.labor ??
      agreed?.labor ??
      (price == null ? null : price - bill!.materials);
  if (labor == null && travel == null) return null;
  final materials =
      work?.materials ?? agreed?.materials ?? bill?.materials ?? 0;
  int back(Payment? payment) => switch (payment?.status) {
    PaymentStatus.refunding || PaymentStatus.refunded => payment!.amount,
    _ => payment?.returned ?? 0,
  };
  final returned = back(work) + back(travel);
  // Пока за работу не заплатили, комиссии за неё сервер не назвал.
  final isKnown = booking.toMe && (labor == null || work != null);
  return (
    labor: labor,
    materials: materials,
    travel: travel?.amount,
    returned: returned,
    fee: isKnown ? (work?.fee ?? 0) + (travel?.fee ?? 0) : null,
    payout: isKnown ? (work?.payout ?? 0) + (travel?.payout ?? 0) : null,
    total: (labor ?? 0) + materials + (travel?.amount ?? 0) - returned,
  );
}

/// Ключ сообщения после согласия на смету. Списание могло не пройти: это
/// не ошибка сервера.
String estimatePaidMessage(Booking changed, int estimateId) {
  final estimates = changed.estimates;
  final estimate = [
    ?estimates?.main,
    ...?estimates?.extras,
  ].where((item) => item.id == estimateId).firstOrNull;
  return _paidKey(
    estimate?.payment?.status,
    isPaying: estimate?.isPaying ?? false,
    paid: 'estimate.paid',
  );
}

/// То же после оплаты счёта.
String workPaidMessage(Booking changed) => _paidKey(
  changed.bill?.payment?.status,
  paid: changed.toMe
      ? 'money.paidToMe'
      : changed.can(BookingAction.review)
      ? 'money.paid'
      : 'money.released',
  failed: changed.toMe ? 'travel.acceptedUnpaid' : 'travel.failedClosed',
);

String _paidKey(
  PaymentStatus? status, {
  required String paid,
  bool isPaying = false,
  String failed = 'travel.failedClosed',
}) => isPaying
    ? 'travel.charging'
    : switch (status) {
        PaymentStatus.failed => failed,
        PaymentStatus.charging => 'travel.charging',
        _ => paid,
      };
