import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'session.dart';

/// Избранные мастера вошедшего человека. Хранит их сервер.
final favorites = Favorites();

/// Избранные мастера вошедшего человека.
class Favorites extends ChangeNotifier {
  Favorites() {
    session.addListener(_onSession);
  }

  /// Как на сервере, сначала новые. null, пока не загрузили.
  List<int>? _saved;
  int? _owner;
  ApiException? _error;
  int _request = 0;

  /// Нажали, а сервер ещё не ответил: true добавить, false убрать.
  final _wanted = <int, bool>{};
  Future<void>? _sending;

  /// Номера мастеров с учётом того, что ещё отправляется.
  /// null, пока ни разу не загрузили.
  List<int>? get ids {
    final saved = _saved;
    if (saved == null && _wanted.isEmpty) return null;
    return [
      for (final MapEntry(key: id, value: add) in _wanted.entries)
        if (add && !(saved?.contains(id) ?? false)) id,
      for (final id in saved ?? const <int>[])
        if (_wanted[id] != false) id,
    ];
  }

  /// Почему не обновилось. Старый список при этом остаётся.
  ApiException? get error => _error;

  /// Закрашено ли сердечко. Нажатие видно сразу, сервер отвечает потом.
  bool contains(int master) =>
      _wanted[master] ?? _saved?.contains(master) ?? false;

  void _onSession() {
    final owner = session.account?.id;
    if (owner == _owner) return;
    _clear(owner);
    if (owner != null) unawaited(load());
  }

  void _clear(int? owner) {
    _owner = owner;
    _request++;
    _saved = null;
    _error = null;
    _wanted.clear();
    notifyListeners();
  }

  Future<void> load() async {
    final owner = session.account?.id;
    if (owner != _owner) _clear(owner);
    // Ответ на нажатие и так принесёт весь список.
    if (owner == null || _sending != null) return;
    final request = ++_request;
    if (_saved == null && _error != null) {
      _error = null;
      notifyListeners();
    }
    List<int>? loaded;
    ApiException? error;
    try {
      loaded = _ids(await session.request('GET', '/me/favorites'));
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (request != _request) return;
    _saved = loaded ?? _saved;
    _error = error;
    notifyListeners();
  }

  /// Добавляет или убирает. Видно сразу, а если сервер откажет, вернётся
  /// как было и будет [ApiException].
  Future<void> set(int master, {required bool add}) async {
    _wanted[master] = add;
    notifyListeners();
    // Нажатия идут по одному: последнее всегда и на сервере последнее.
    while (_sending != null) {
      try {
        await _sending;
      } on ApiException {
        // Об этом скажет тот, кто нажимал.
      }
    }
    // Пока ждали, нажали ещё раз или вышли из аккаунта.
    if (_wanted[master] != add) return;
    final sending = _send(master, add: add);
    _sending = sending;
    try {
      await sending;
    } finally {
      _sending = null;
    }
  }

  Future<void> _send(int master, {required bool add}) async {
    final owner = _owner;
    _request++;
    try {
      final ids = _ids(
        await session.request(add ? 'PUT' : 'DELETE', '/me/favorites/$master'),
      );
      if (owner != _owner) return;
      _saved = ids;
      _error = null;
    } on ApiException {
      // Загрузку, которую мы опередили, надо повторить.
      if (owner == _owner && _saved == null) scheduleMicrotask(load);
      rethrow;
    } finally {
      if (_wanted[master] == add) _wanted.remove(master);
      notifyListeners();
    }
  }

  static List<int> _ids(dynamic json) => (json as List).cast<int>();
}
