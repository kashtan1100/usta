import 'package:flutter/foundation.dart';

import '../models/master.dart';
import 'api.dart';
import 'json.dart';

/// Мастера с сервера. Экраны показывают их через `CatalogView`.
final catalog = Catalog();

/// Все мастера с их работами.
class Catalog extends ChangeNotifier {
  List<Master>? _masters;

  /// Мастера, которых в каталоге нет: все работы убрали. Нужны, чтобы
  /// открыть его страницу или оставить отзыв из записи.
  final _hidden = <int, Master>{};
  ApiException? _error;
  int _request = 0;

  /// null, пока ни разу не загрузили.
  List<Master>? get masters => _masters;

  /// Почему не загрузили. Старый список при этом остаётся в [masters].
  ApiException? get error => _error;

  /// Обновляет каталог. Не вышло: прежний остаётся.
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

  /// Мастер по номеру. null, если его ещё не загрузили: тогда [ensure].
  Master? byId(int id) {
    for (final master in _masters ?? const <Master>[]) {
      if (master.id == id) return master;
    }
    return _hidden[id];
  }

  /// Загружает мастера, если без него не обойтись, а в каталоге его нет.
  /// Не получилось: останется как было.
  Future<void> ensure(int id) async {
    if (byId(id) != null) return;
    try {
      _hidden[id] = masterFromJson(
        await api.send('GET', '/masters/$id') as Json,
      );
      notifyListeners();
    } on ApiException {
      return;
    }
  }

  /// Узнаёт о мастере заново: данные могли устареть. Не получилось: остаётся
  /// как было.
  Future<void> refresh(int id) async {
    if (!_hidden.containsKey(id)) return load();
    try {
      _hidden[id] = masterFromJson(
        await api.send('GET', '/masters/$id') as Json,
      );
      notifyListeners();
    } on ApiException {
      return;
    }
  }

  /// Для тестов.
  void reset() {
    _request++;
    _hidden.clear();
    _masters = null;
    _error = null;
    notifyListeners();
  }
}

/// Загруженные мастера. Чтобы экран обновлялся, слушать `catalog`.
List<Master> get catalogMasters => catalog.masters ?? const [];

/// Тот же мастер со свежими данными. Нужен там, где мастера получили раньше:
/// из переписки или заявки.
Master currentMaster(Master master) => catalog.byId(master.id) ?? master;
