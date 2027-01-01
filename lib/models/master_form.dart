import 'package:latlong2/latlong.dart';

import 'trade.dart';

/// Опыт в анкете. У крайних вариантов подпись из переводов ([labelKey]),
/// у остальных только числа ([range]).
enum Experience {
  under1(labelKey: 'masterForm.expUnder1'),
  from1to3(range: '1–3'),
  from4to8(range: '4–8'),
  over9(labelKey: 'masterForm.expOver9');

  const Experience({this.labelKey, this.range});

  final String? labelKey;
  final String? range;
}

/// Что мастер рассказал о себе в анкете.
class MasterForm {
  const MasterForm({
    this.trades = const {},
    this.otherTrade = false,
    this.experience,
    this.fullName = '',
    this.districts = '',
    this.priceFrom,
    this.hourPrice,
    this.point,
  });

  final Set<Trade> trades;

  /// Чип «Другое»: профессии нет в списке.
  final bool otherTrade;
  final Experience? experience;
  final String fullName;

  /// Как написал мастер: «Чиланзар, Юнусабад».
  final String districts;
  final int? priceFrom;

  /// Цена за час, по желанию. Подставится в смету.
  final int? hourPrice;

  /// Где работает, на карте. По желанию: без неё не видно расстояния.
  final LatLng? point;

  /// Обязательное заполнено.
  bool get isComplete =>
      (trades.isNotEmpty || otherTrade) &&
      experience != null &&
      fullName.trim().isNotEmpty &&
      districts.trim().isNotEmpty &&
      (priceFrom ?? 0) > 0;

  MasterForm copyWith({
    Set<Trade>? trades,
    bool? otherTrade,
    Experience? experience,
    String? fullName,
    String? districts,
    int? Function()? priceFrom,
    int? Function()? hourPrice,
    LatLng? Function()? point,
  }) => MasterForm(
    trades: trades ?? this.trades,
    otherTrade: otherTrade ?? this.otherTrade,
    experience: experience ?? this.experience,
    fullName: fullName ?? this.fullName,
    districts: districts ?? this.districts,
    priceFrom: priceFrom == null ? this.priceFrom : priceFrom(),
    hourPrice: hourPrice == null ? this.hourPrice : hourPrice(),
    point: point == null ? this.point : point(),
  );
}
