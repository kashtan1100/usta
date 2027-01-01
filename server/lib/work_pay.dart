import 'db.dart';
import 'payments.dart';
import 'schedule.dart';

/// Счёт за работу в одной записи: кто какую сумму назвал и оплачена ли она.
/// Здесь только чтение, менять его умеет `booking_actions.dart`.
///
/// В [row] нужны колонки из [billColumns]. Счёт есть, только когда мастер
/// на месте или уже закончил.
class Bill {
  Bill(this.row, this._settings);

  final Row row;
  final Settings _settings;

  bool get isOpen => const {'working', 'done'}.contains(row['status']);

  late final offers = (row['work_offers'] as List? ?? const []).cast<Row>();
  late final Row? _last = offers.lastOrNull;

  /// Сумма, о которой сейчас речь, и кто её назвал.
  int? get price => _last?['price'] as int?;
  String? get offeredBy => _last?['side'] as String?;

  /// Мастер согласился на сумму клиента.
  bool get isAccepted => _last?['accepted'] == true;
  DateTime? get _offeredAt => switch (_last?['at']) {
    final String at => DateTime.parse(at),
    _ => null,
  };

  /// Сколько раз мастер ещё может назвать цену. Согласие не в счёт.
  /// Клиент может ответить на каждую: возразить должно быть можно всегда.
  int get offersLeft {
    final used = offers.where(
      (offer) => offer['side'] == 'master' && offer['accepted'] != true,
    );
    final left = _settings['work_offers_max'] - used.length;
    return left < 0 ? 0 : left;
  }

  /// Все попытки: за смету, за дополнения или за работу без сметы.
  late final payments = (row['work_payments'] as List? ?? const []).cast<Row>();
  late final Row? _payment = sumPayments(payments);

  /// Сколько в названной сумме материалов.
  int get materials => _last?['materials'] as int? ?? 0;

  /// Состояние последней попытки, как в таблице `payments`.
  String? get payment => _payment?['status'] as String?;
  bool get isCharging =>
      payments.any((payment) => payment['status'] == 'charging');

  /// Вторую попытку начать нельзя: списали, списываем или уже вернули.
  bool get isTaken => payment != null && payment != 'failed';

  /// Деньги у мастера или ждут его.
  bool get isPaid => payment == 'paid' || payment == 'released';

  Row? get problem => row['work_problem'] as Row?;

  Duration _days(String key) => Duration(days: _settings[key]);

  DateTime? get _finishedAt => row['finished_at'] as DateTime?;

  /// До какого времени можно начать: мастеру назвать цену, клиенту заплатить
  /// самому. Названную раньше сумму оплатить можно всегда. null у работы,
  /// которая ещё идёт.
  DateTime? get openUntil => _finishedAt?.add(_days('work_bill_days'));

  /// Начинать уже поздно. У старых записей времени окончания может не быть.
  bool isLate(DateTime now) =>
      row['status'] == 'done' && !(openUntil?.isAfter(now) ?? false);

  /// С какого времени клиент платит свою сумму, не дожидаясь мастера.
  DateTime? get payFrom =>
      offeredBy == 'client' ? _offeredAt?.add(_days('work_answer_days')) : null;

  /// Когда неоплаченный счёт закроет клиенту новые заявки.
  /// То же условие в запросе [unpaidBill].
  DateTime? get payBy =>
      offeredBy == 'master' ? _offeredAt?.add(_days('work_pay_days')) : null;

  /// От какого времени считать срок отзыва. null, пока не оплачено.
  DateTime? get reviewFrom {
    // Деньги ещё ждут приёмки.
    if (payment != 'released') return null;
    DateTime? latest;
    for (final at in [
      _finishedAt,
      DateTime.tryParse('${_payment!['paidAt']}'),
      // Пока решали, что с деньгами, отзыв оставить было нельзя.
      DateTime.tryParse('${problem?['resolvedAt']}'),
      row['work_accepted_at'] as DateTime?,
    ]) {
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    return latest;
  }

  /// `bill` в JSON записи. Комиссию видит только мастер.
  Row? toJson(String side, DateTime now) {
    if (!isOpen) return null;
    final isWaiting = !isTaken && (_last != null || !isLate(now));
    final due = isWaiting ? payBy : null;
    return {
      'price': price,
      'accepted': isAccepted,
      'turn': !isWaiting || _last == null
          ? null
          : (offeredBy == 'client' ? 'master' : 'client'),
      'materials': materials,
      'offers': [
        for (final offer in offers)
          {
            for (final MapEntry(:key, :value) in offer.entries)
              if (key != 'materials') key: value,
          },
      ],
      'offersLeft': isWaiting ? offersLeft : 0,
      'minPrice': isWaiting ? _settings['work_price_min'] : null,
      'maxPrice': isWaiting ? _settings['work_price_max'] : null,
      'openUntil': isWaiting && _last == null ? openUntil : null,
      'payFrom': isWaiting ? payFrom : null,
      'payBy': due,
      'overdue': due != null && !now.isBefore(due),
      'payment': paymentJson(_payment, side),
      'problem': problem == null
          ? null
          : {
              'reason': problem!['reason'],
              'winner': problem!['winner'],
              // client или system: мастер не закончил, остановил сервер.
              'openedBy': problem!['openedBy'],
            },
    };
  }
}

/// Запись, за которую клиент [client] слишком долго не платит названную
/// сумму. Ответил своей: не считается. null, если такой нет.
Future<int?> unpaidBill(
  Session db,
  int client,
  Settings settings,
  DateTime now,
) async {
  final row = await db.row(
    '''
    SELECT b.id FROM bookings b
    JOIN LATERAL (SELECT side, at FROM work_offers
      WHERE booking_id = b.id ORDER BY id DESC LIMIT 1) o ON o.side = 'master'
    WHERE b.client_id = @client AND b.status IN ('working', 'done')
      AND o.at <= @since::timestamptz
      AND NOT EXISTS (SELECT 1 FROM payments WHERE booking_id = b.id
        AND kind = 'work' AND status <> 'failed')
    ORDER BY o.at LIMIT 1
    ''',
    {
      'client': client,
      'since': now.subtract(Duration(days: settings['work_pay_days'])),
    },
  );
  return row?['id'] as int?;
}

/// Колонки для [Bill]. В запросе запись называется `b`, её `status`
/// и `finished_at` уже выбраны.
final billColumns =
    '''
  (SELECT jsonb_agg(jsonb_build_object('side', side, 'price', price,
    'accepted', accepted, 'materials', materials, 'at', at) ORDER BY id)
    FROM work_offers WHERE booking_id = b.id) AS work_offers,
  $workPayments,
  (SELECT jsonb_build_object('reason', reason, 'winner', winner,
    'openedBy', opened_by, 'resolvedAt', resolved_at) FROM work_problems WHERE booking_id = b.id)
    AS work_problem''';
