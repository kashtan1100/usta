import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Города, на которые можно сразу перевести карту. Название в переводах:
/// `city.<имя>`.
enum City {
  tashkent(LatLng(41.311, 69.279)),
  almalyk(LatLng(40.845, 69.598)),
  andijan(LatLng(40.783, 72.344)),
  angren(LatLng(41.017, 70.144)),
  bukhara(LatLng(39.775, 64.429)),
  chirchik(LatLng(41.469, 69.582)),
  fergana(LatLng(40.386, 71.786)),
  gulistan(LatLng(40.490, 68.784)),
  jizzakh(LatLng(40.116, 67.842)),
  karshi(LatLng(38.861, 65.789)),
  khiva(LatLng(41.378, 60.364)),
  kokand(LatLng(40.529, 70.943)),
  margilan(LatLng(40.471, 71.725)),
  namangan(LatLng(40.998, 71.673)),
  navoi(LatLng(40.103, 65.374)),
  nukus(LatLng(42.460, 59.617)),
  samarkand(LatLng(39.654, 66.960)),
  termez(LatLng(37.224, 67.278)),
  urgench(LatLng(41.550, 60.633));

  const City(this.point);

  /// Середина города.
  final LatLng point;

  String get textKey => 'city.$name';
}

/// Город, который человек выбрал на карте. Лежит только на устройстве
/// и к аккаунту не относится. Нужен, только чтобы открыть карту.
final homeCity = HomeCity();

/// Город, с которого открывается карта, пока нет места точнее.
class HomeCity extends ChangeNotifier {
  static const _key = 'city';

  City? _current;

  /// null, пока не выбрали.
  City? get current => _current;

  /// Откуда начинать карту, пока не знаем, где человек.
  LatLng get start => (_current ?? City.tashkent).point;

  /// Вспоминает выбор. Звать один раз до первого экрана.
  Future<void> restore() async {
    final storage = await SharedPreferences.getInstance();
    _current = City.values.asNameMap()[storage.getString(_key)];
    notifyListeners();
  }

  Future<void> choose(City city) async {
    _current = city;
    notifyListeners();
    final storage = await SharedPreferences.getInstance();
    await storage.setString(_key, city.name);
  }
}
