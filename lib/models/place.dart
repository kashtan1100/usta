import 'package:latlong2/latlong.dart';

/// Место клиента: «Дом», «Работа». Куда приехать мастеру.
class Place {
  const Place({
    this.id,
    this.title = '',
    required this.address,
    this.details = '',
    this.point,
  });

  /// null у нового. Отрицательный: место пока только на этом устройстве.
  final int? id;

  /// Может быть пустым, тогда вместо него показываем адрес: [label].
  final String title;

  /// Улица и дом.
  final String address;

  /// Подъезд, квартира, как пройти.
  final String details;

  /// null, если на карте не отметили.
  final LatLng? point;

  /// «Дом», а без названия адрес.
  String get label => title.isEmpty ? address : title;

  /// Что увидит мастер: «Чиланзар, дом 12, подъезд 3».
  String get fullAddress => details.isEmpty ? address : '$address, $details';

  Place withId(int? id) => Place(
    id: id,
    title: title,
    address: address,
    details: details,
    point: point,
  );
}
