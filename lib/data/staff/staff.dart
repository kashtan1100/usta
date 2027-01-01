import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/staff/staff_role.dart';
import '../api.dart';
import '../json.dart';
import '../session.dart';
import 'staff_json.dart';

/// Панель админа: кто вошёл, что ему можно и сколько чего его ждёт.
final staff = Staff();

/// Все запросы панели идут через [request] и [change]: они замечают, что роль
/// забрали, и тогда панель закрывается сама (`StaffGate`).
class Staff extends ChangeNotifier {
  int? _owner;
  StaffMe? _me;
  StaffSummary? _summary;
  ApiException? _error;

  /// Сервер ответил, что роли больше нет.
  bool _isRejected = false;

  /// Ответ, который опоздал, не затирает более новый.
  int _request = 0;

  bool get _isMine => _owner == session.account?.id;

  /// Можно ли показывать панель. Действие всё равно проверит сервер.
  bool get isOpen =>
      session.account?.staff != null && !(_isMine && _isRejected);

  /// null, пока не загрузили.
  StaffMe? get me => _isMine ? _me : null;
  StaffSummary? get summary => _isMine ? _summary : null;

  /// Почему не обновилось. Прежние числа остаются.
  ApiException? get error => _isMine ? _error : null;

  bool get isAdmin => (me?.role ?? session.account?.staff) == StaffRole.admin;

  /// Растёт после каждого изменения: открытые списки себя обновляют.
  int get version => _version;
  int _version = 0;

  /// Панель открывают заново: роль могли вернуть.
  Future<void> open() {
    _isRejected = false;
    return load();
  }

  /// Роль, пределы и числа сводки.
  Future<void> load() async {
    final owner = session.account?.id;
    if (owner == null) return;
    if (owner != _owner) _forget(owner);
    final number = ++_request;
    try {
      final [me, summary] = await Future.wait<dynamic>([
        request('GET', '/staff/me'),
        request('GET', '/staff/summary'),
      ]);
      if (number != _request || !_isMine) return;
      _me = staffMeFromJson(me as Json);
      _summary = staffSummaryFromJson(summary as Json);
      _error = null;
    } on ApiException catch (failure) {
      if (number != _request || !_isMine) return;
      _error = failure;
    } catch (_) {
      if (number != _request || !_isMine) return;
      _error = const ApiException(ApiException.server);
    }
    notifyListeners();
  }

  /// Запрос от имени сотрудника.
  Future<dynamic> request(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final owner = session.account?.id;
    try {
      return await session.request(method, path, body);
    } on ApiException catch (error) {
      if (owner == session.account?.id) _onRefused(error.code);
      rethrow;
    }
  }

  void _onRefused(String code) {
    switch (code) {
      case 'staffOnly':
        _owner = session.account?.id;
        _isRejected = true;
        notifyListeners();
        unawaited(session.refresh());
      // Был админом, стал модератором: лишнее прячем.
      case 'adminOnly':
        unawaited(session.refresh());
        unawaited(load());
    }
  }

  /// Запрос, который что-то меняет. После него числа и списки уже другие.
  Future<dynamic> change(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final json = await request(method, path, body);
    _version++;
    notifyListeners();
    unawaited(load());
    return json;
  }

  void _forget(int? owner) {
    _owner = owner;
    _me = null;
    _summary = null;
    _error = null;
    _isRejected = false;
  }

  /// Для тестов.
  void reset() {
    _request++;
    _forget(null);
    notifyListeners();
  }
}
