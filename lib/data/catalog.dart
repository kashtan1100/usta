import 'package:flutter/foundation.dart';

import '../models/master.dart';
import 'api.dart';
import 'json.dart';
import 'reviews.dart';

/// Мастера с сервера. Экраны показывают их через `CatalogView`.
final catalog = Catalog();

class Catalog extends ChangeNotifier {
  List<Master>? _masters;
  ApiException? _error;
  int _request = 0;

  /// null, пока ни разу не загрузили.
  List<Master>? get masters => _masters;

  /// Почему не загрузили. Старый список при этом остаётся в [masters].
  ApiException? get error => _error;

  Future<void> load() async {
    final request = ++_request;
    if (_masters == null && _error != null) {
      _error = null;
      notifyListeners();
    }
    List<Master>? loaded;
    ApiException? error;
    try {
      loaded = mastersFromJson(await api.send('GET', '/masters'));
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    // Пока ждали, запросили ещё раз: тот ответ новее.
    if (request != _request) return;
    _masters = loaded ?? _masters;
    _error = error;
    notifyListeners();
  }

  /// Для тестов.
  void reset() {
    _request++;
    _masters = null;
    _error = null;
    notifyListeners();
  }
}

/// Загруженные мастера, отзывы пользователя уже учтены.
/// Чтобы экран обновлялся, слушать `catalog` и `reviews`.
List<Master> get catalogMasters => [
  for (final master in catalog.masters ?? const <Master>[])
    master.withReviews(reviews.forMaster(master.id)),
];

/// Тот же мастер со свежими данными. Нужен там, где мастера получили раньше:
/// из переписки или заявки.
Master currentMaster(Master master) => catalogMasters.firstWhere(
  (current) => current.id == master.id,
  orElse: () => master,
);
