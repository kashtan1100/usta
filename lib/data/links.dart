import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Открывает ссылку вне приложения. false: открыть нечем. Тесты подменяют.
Future<bool> Function(Uri url) openLink = (url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Как доехать до [point]: карты телефона, а в браузере и на Windows сайт
/// OpenStreetMap. Точка уходит из приложения только здесь, по нажатию мастера.
Future<bool> openRoute(LatLng point) async {
  final place = '${point.latitude},${point.longitude}';
  final url = switch (defaultTargetPlatform) {
    _ when kIsWeb => _webRoute(place),
    // Телефон сам спросит, какими картами открыть.
    TargetPlatform.android => Uri.parse('geo:$place?q=$place'),
    TargetPlatform.iOS => Uri.https('maps.apple.com', '/', {'daddr': place}),
    _ => _webRoute(place),
  };
  try {
    return await openLink(url);
  } on Exception {
    return false;
  }
}

/// Открывает звонилку с номером [digits], 9 цифр. Звонит сам человек.
Future<bool> openDialer(String digits) async {
  try {
    return await openLink(Uri(scheme: 'tel', path: '+998$digits'));
  } on Exception {
    return false;
  }
}

/// Маршрут в браузере, если приложения с картой нет.
Uri _webRoute(String place) =>
    Uri.https('www.openstreetmap.org', '/directions', {'to': place});
