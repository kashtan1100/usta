import 'db.dart';
import 'payments.dart';
import 'schedule.dart';
import 'zones.dart';

/// Договор о проезде в одной заявке: чья очередь, что предложили, оплачено ли.
/// Здесь только чтение, менять его умеет `booking_actions.dart`.
///
/// В [row] нужны колонки из [dealColumns].
class Deal {
  Deal(this.row, this._settings);

  final Row row;
  final Settings _settings;

  /// null: у мастера не было зоны, договариваться не о чем.
  late final level = TravelLevel.values.asNameMap()[row['travel_level']];
  bool get isNegotiable => level?.isNegotiable ?? false;

  /// Чей ответ ждём, пока заявка без ответа.
  String get turn => row['travel_turn'] as String;

  late final offers = (row['travel_offers'] as List? ?? const []).cast<Row>();

  /// Чья очередь по самим ценам: время могли перенести посередине.
  String get turnByOffers => offeredBy == 'master' ? 'client' : 'master';

  /// Цена, о которой сейчас речь, и кто её назвал.
  int? get offered => offers.lastOrNull?['price'] as int?;
  String? get offeredBy => offers.lastOrNull?['side'] as String?;
  int get offersLeft {
    final left = _settings['travel_offers_max'] - offers.length;
    return left < 0 ? 0 : left;
  }

  /// На чём сошлись, 0 без доплаты. null, пока не сошлись.
  int? get agreed => row['travel_price'] as int?;

  Row? get _payment => row['travel_payment'] as Row?;

  /// Состояние последней попытки, как в таблице `payments`.
  String? get payment => _payment?['status'] as String?;
  bool get isCharging => payment == 'charging';
  bool get isPaid => payment == 'paid';

  /// `travel` в JSON записи. [refundUntil]: до какого времени отмена вернёт
  /// деньги, [refundAt]: когда вернём сами, если мастер не откроет спор.
  Row? toJson(
    String side, {
    required bool isPending,
    required DateTime? refundUntil,
    required DateTime? refundAt,
  }) {
    if (level == null) return null;
    final isOpen = isPending && isNegotiable && agreed == null;
    return {
      'level': level!.name,
      'negotiable': isNegotiable,
      'distanceKm': row['travel_km'],
      'beyondKm': row['travel_beyond_km'],
      'price': agreed ?? offered,
      'agreed': agreed != null,
      'offers': offers,
      'offersLeft': isOpen ? offersLeft : 0,
      'suggestedPrice': isOpen
          ? suggestedPrice(row['travel_beyond_km'] as int?, _settings)
          : null,
      'minPrice': isOpen ? _settings['travel_min'] : null,
      'maxPrice': isOpen ? _settings['travel_max'] : null,
      // Клиент назвал цену сам и этим уже согласился на списание.
      'chargeOnAccept': isOpen && offeredBy == 'client',
      // Не прошло за прежнее время, а о новом ещё не сошлись: уже не важно.
      'payment': agreed == null && payment == 'failed'
          ? null
          : paymentJson(_payment, side, {
              'refundUntil': refundUntil,
              'refundAt': refundAt,
            }),
    };
  }
}

/// Колонки для [Deal]. В запросе запись называется `b`.
final dealColumns = '''
  b.travel_level, b.travel_km, b.travel_beyond_km, b.travel_price,
  b.turn AS travel_turn,
  (SELECT jsonb_agg(jsonb_build_object('side', side, 'price', price, 'at', at)
    ORDER BY id) FROM travel_offers WHERE booking_id = b.id) AS travel_offers,
  ${lastPayment(PaymentKind.travel)} AS travel_payment''';
