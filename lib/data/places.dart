import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/place.dart';
import 'api.dart';
import 'json.dart';
import 'session.dart';

/// Места человека: «Дом», «Работа». Первое выбрано сейчас: от него считаем
/// расстояние, оно же подставляется в заявку.
///
/// Без входа места лежат на устройстве, после входа переезжают в аккаунт.
/// Места аккаунта тоже запоминаем: без связи видно, что выбрано.
/// После выхода они с устройства исчезают.
final places = Places();

/// Места человека. Без входа лежат на устройстве, после входа на сервере.
class Places extends ChangeNotifier {
  Places() {
    session.addListener(_onSession);
  }

  static const _key = 'places';

  /// Только на этом устройстве. Номера отрицательные.
  List<Place> _local = [];

  /// Места аккаунта [_owner].
  List<Place> _saved = [];
  int? _owner;

  /// До [restore] вход не в счёт: иначе он стёр бы то, что ещё не прочитали.
  bool _restored = false;

  /// Под каким номером место с устройства попало в аккаунт.
  final _moved = <int, int>{};
  int _request = 0;
  Future<void>? _moving;

  /// Все места, выбранное первым.
  List<Place> get list => List.unmodifiable([..._local, ..._saved]);

  /// Выбранное место: к нему едет мастер и от него считаем расстояние.
  Place? get current => _local.firstOrNull ?? _saved.firstOrNull;

  /// То же место со свежими данными. null, если его удалили.
  Place? fresh(Place place) {
    final id = _moved[place.id] ?? place.id;
    for (final other in list) {
      if (other.id == id) return other;
    }
    return null;
  }

  /// Вспоминает места. Звать один раз после `session.restore`.
  Future<void> restore() async {
    final storage = await SharedPreferences.getInstance();
    _owner = session.account?.id;
    _restored = true;
    try {
      final json = jsonDecode(storage.getString(_key) ?? '{}') as Json;
      _local = placesFromJson(json['local'] ?? const <dynamic>[]);
      _saved = json['owner'] == _owner && _owner != null
          ? placesFromJson(json['saved'])
          : [];
    } catch (_) {
      // Запись от другой версии приложения: выберут ещё раз.
      _local = [];
      _saved = [];
    }
    notifyListeners();
  }

  /// Приложение закрыли: в памяти ничего, на устройстве всё. Для тестов.
  @visibleForTesting
  void reset() {
    _restored = false;
    _request++;
    _local = [];
    _saved = [];
    _owner = null;
    _moved.clear();
  }

  void _onSession() {
    final owner = session.account?.id;
    if (!_restored || owner == _owner) return;
    _owner = owner;
    _request++;
    _saved = [];
    _changed();
    if (owner != null) unawaited(load());
  }

  /// Свежие места с сервера. Нет связи: остаются прежние.
  Future<void> load() async {
    if (!session.isSignedIn) return;
    try {
      await _move();
      final request = ++_request;
      final json = await session.request('GET', '/me/places');
      if (request != _request) return;
      _saved = placesFromJson(json);
      _changed();
    } on ApiException {
      return;
    }
  }

  /// Новое место сразу выбрано.
  Future<Place> add(Place place) async {
    if (session.isSignedIn) {
      await _move();
      await _send('POST', '/me/places', placeToJson(place));
      return _saved.first;
    }
    final added = place.withId(_nextId());
    _local = [added, ..._local];
    _changed();
    return added;
  }

  Future<Place> update(Place place) async {
    if (session.isSignedIn) {
      await _move();
      final id = _moved[place.id] ?? place.id;
      await _send('PUT', '/me/places/$id', placeToJson(place));
      return fresh(place) ?? place;
    }
    _local = [for (final other in _local) other.id == place.id ? place : other];
    _changed();
    return place;
  }

  Future<void> remove(Place place) async {
    if (session.isSignedIn) {
      await _move();
      final id = _moved[place.id] ?? place.id;
      await _send('DELETE', '/me/places/$id');
      return;
    }
    _local = [
      for (final other in _local)
        if (other.id != place.id) other,
    ];
    _changed();
  }

  /// Выбирает место. Видно сразу, сервер узнаёт следом: без связи выбор
  /// всё равно работает на этом устройстве.
  void choose(Place place) {
    List<Place> first(List<Place> list) => [
      for (final other in list)
        if (other.id == place.id) other,
      for (final other in list)
        if (other.id != place.id) other,
    ];
    _local = first(_local);
    _saved = first(_saved);
    _changed();
    if (session.isSignedIn) unawaited(_use(place));
  }

  Future<void> _use(Place place) async {
    try {
      await _move();
      await _send('POST', '/me/places/${_moved[place.id] ?? place.id}/use');
    } on ApiException {
      return;
    }
  }

  Future<void> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final owner = _owner;
    // Загрузка, которую начали раньше, об этом ещё не знает.
    _request++;
    final json = await session.request(method, path, body);
    if (owner != _owner) return;
    _request++;
    _saved = placesFromJson(json);
    _changed();
  }

  /// Переносит места с устройства в аккаунт. Второй раз сервер такое же
  /// место не добавит, поэтому повторять можно.
  Future<void> _move() =>
      _moving ??= _moveAll().whenComplete(() => _moving = null);

  /// После входа переносит места с устройства на сервер.
  Future<void> _moveAll() async {
    // С конца: выбранное добавляем последним, и оно останется выбранным.
    while (_local.isNotEmpty && session.isSignedIn) {
      final place = _local.last;
      void done() =>
          _local = [..._local.where((other) => other.id != place.id)];
      try {
        final owner = _owner;
        _request++;
        final json = await session.request(
          'POST',
          '/me/places',
          placeToJson(place),
        );
        if (owner != _owner) return;
        _saved = placesFromJson(json);
        _moved[place.id!] = _saved.first.id!;
        done();
        _changed();
      } on ApiException catch (error) {
        // В аккаунте уже полно мест: это перенести некуда.
        if (error.code != 'tooManyPlaces' && error.code != 'badRequest') {
          rethrow;
        }
        done();
        _changed();
      }
    }
  }

  int _nextId() {
    final ids = [0, ..._local.map((place) => place.id!), ..._moved.keys];
    return ids.reduce((a, b) => a < b ? a : b) - 1;
  }

  void _changed() {
    notifyListeners();
    unawaited(_store());
  }

  Future<void> _store() async {
    // Что записать, решаем до ожидания: записи идут по порядку.
    final text = _local.isEmpty && _saved.isEmpty
        ? null
        : jsonEncode({
            'local': _local.map(_toStorage).toList(),
            'owner': _owner,
            'saved': _saved.map(_toStorage).toList(),
          });
    final storage = await SharedPreferences.getInstance();
    await (text == null ? storage.remove(_key) : storage.setString(_key, text));
  }

  static Json _toStorage(Place place) => {
    ...placeToJson(place),
    'id': place.id,
  };
}
