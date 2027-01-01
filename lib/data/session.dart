import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import '../models/avatar.dart';
import '../models/master.dart';
import '../models/master_form.dart';
import '../models/user_role.dart';
import '../models/work.dart';
import 'api.dart';
import 'auth.dart';
import 'catalog.dart';
import 'json.dart';

/// Кто вошёл и в какой роли. Данные хранит сервер, на устройстве лежат роль,
/// ключ входа и последний ответ: без связи приложение помнит, кто это.
///
/// Вошедший остаётся вошедшим, пока сам не выйдет. Ключ стираем, только когда
/// наш сервер точно ответил, что такого больше нет. Обрыв, сбой сервера
/// и непонятная запись на устройстве это не выход.
///
/// Всё, что меняет данные, спрашивает сервер и при отказе бросает
/// [ApiException].
final session = Session();

/// Кто вошёл: аккаунт, роль, анкета и работы мастера.
class Session extends ChangeNotifier {
  static const _roleKey = 'role';
  static const _tokenKey = 'token';
  static const _accountKey = 'account';

  UserRole? _role;
  String? _token;
  Account? _account;
  MasterForm? _draft;

  /// Повтор, пока ключ есть, а чей он, ещё не узнали.
  Timer? _retry;
  int _retries = 0;

  /// Номера запросов: ответ, который опоздал, не затирает более новый.
  int _request = 0;
  int _applied = 0;

  /// null, пока роль не выбрали. Клиент может смотреть каталог без входа.
  UserRole? get role => _role;

  /// null, если не вошли.
  Account? get account => _account;
  bool get isSignedIn => _account != null;

  /// Вход сохранён, но данные человека ещё не пришли: нет связи. Войти заново
  /// не нужно, приложение само спрашивает сервер.
  bool get isWaiting => _token != null && _account == null;

  /// Доступ закрыт: открыта только поддержка. null, если всё хорошо.
  AccountBlock? get block => _account?.block;

  /// Ключ входа, для соединения звонков. Остальным хватает [request].
  String? get token => _token;

  /// Вошёл мастер с анкетой: у него есть кабинет.
  bool get isMasterReady => _role == UserRole.master && ownMaster != null;

  /// Вошедший в том виде, в каком его видят клиенты. null, пока нет анкеты.
  Master? get ownMaster => _account?.master;

  /// Работы вошедшего мастера, сначала новые.
  List<Work> get works => ownMaster?.works ?? const [];

  /// Анкета. Пока её не отправили, здесь ответы из формы.
  MasterForm get masterForm =>
      _draft ??
      _account?.masterForm ??
      MasterForm(fullName: _account?.name ?? '');
  set masterForm(MasterForm form) {
    _draft = form;
    notifyListeners();
  }

  /// Это страница самого вошедшего: себе не звонят, не пишут
  /// и заявок не отправляют.
  bool isOwn(Master master) => master.id == ownMaster?.id;

  /// Вспоминает роль и вход. Звать один раз до первого экрана.
  Future<void> restore() async {
    final storage = await SharedPreferences.getInstance();
    _role = UserRole.values.asNameMap()[storage.getString(_roleKey)];
    _token = storage.getString(_tokenKey);
    if (_token == null) return;
    final saved = storage.getString(_accountKey);
    if (saved != null) {
      try {
        _account = accountFromJson(jsonDecode(saved) as Json);
        _role = _account!.role;
      } catch (_) {
        // Запись от другой версии приложения. Ключ верный, спросим сервер.
      }
    }
    if (isWaiting) {
      // Сервер рядом: первый экран сразу покажет, что человек вошёл.
      await refresh().timeout(_restoreWait, onTimeout: () {});
    }
  }

  static const _restoreWait = Duration(seconds: 2);

  /// Свежие данные с сервера. Нет связи: остаются прежние, а если их ещё
  /// не было, спросим снова.
  Future<void> refresh() async {
    _retry?.cancel();
    if (_token == null) return;
    try {
      await _send('GET', '/me');
      _retries = 0;
    } on ApiException {
      if (!isWaiting) return;
      _retry?.cancel();
      final wait = min(30, 2 << min(_retries++, 4));
      _retry = Timer(Duration(seconds: wait), refresh);
    }
  }

  /// Код верный: вошли. [role]: что выбрали на экране «Кто вы?».
  Future<void> signIn(LoginAttempt login, String code, {UserRole? role}) async {
    final json = await api.send(
      'POST',
      '/auth/verify',
      body: {'loginId': login.id, 'code': code, 'role': ?(role ?? _role)?.name},
    );
    _token = json['token'] as String;
    // Ключ сразу и отдельно: код уже потрачен, второй раз он не подойдёт.
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_accountKey);
    await storage.setString(_tokenKey, _token!);
    await _apply(++_request, json['me']);
  }

  /// Ещё один способ входа в этот же аккаунт.
  Future<void> link(LoginAttempt login, String code) =>
      _send('POST', '/auth/link', {'loginId': login.id, 'code': code});

  /// Меняет, кем человек пользуется приложением.
  Future<void> setRole(UserRole role) async {
    if (role == _role) return;
    if (isSignedIn) {
      await _send('PATCH', '/me', {'role': role.name});
      return;
    }
    _role = role;
    await _save();
  }

  Future<void> setName(String name) => _send('PATCH', '/me', {'name': name});

  /// Своё фото: квадрат PNG или JPEG.
  Future<void> setPhoto(Uint8List bytes) async =>
      _setAvatar('PUT', {'file': await upload(bytes, kind: 'avatar')});

  /// Загружает фото и возвращает его имя на сервере. [kind]: `avatar`,
  /// `photo` или `support`.
  Future<String> upload(Uint8List bytes, {required String kind}) async {
    final json = await _authorized(
      (token) => api.sendFile('/files?kind=$kind', bytes, token: token),
    );
    return json['file'] as String;
  }

  Future<void> setAvatarPreset(AvatarPreset preset) =>
      _setAvatar('PUT', {'preset': preset.name});

  Future<void> removeAvatar() => _setAvatar('DELETE');

  Future<void> _setAvatar(String method, [Map<String, Object?>? body]) async {
    await _send(method, '/me/avatar', body);
    if (ownMaster != null) unawaited(catalog.load());
  }

  Future<void> saveMasterForm(MasterForm form) async {
    await _send('PUT', '/me/master', masterFormToJson(form));
    _draft = null;
    unawaited(catalog.load());
  }

  /// Добавляет работу в коллекцию мастера.
  Future<void> publishWork(Work work) async {
    await _send('POST', '/me/works', workToJson(work));
    unawaited(catalog.load());
  }

  /// Выход с этого устройства. Работает и без связи.
  Future<void> signOut() async {
    final token = _token;
    if (token != null) {
      unawaited(
        api
            .send('POST', '/auth/signout', token: token)
            .then<void>((_) {}, onError: (_) {}),
      );
    }
    _role = null;
    await _forget();
  }

  /// Запрос от имени вошедшего. Ответ это уже разобранный JSON.
  Future<dynamic> request(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) =>
      _authorized((token) => api.send(method, path, body: body, token: token));

  Future<dynamic> _authorized(
    Future<dynamic> Function(String token) send,
  ) async {
    final token = _token;
    if (token == null) throw const ApiException('unauthorized');
    try {
      return await send(token);
    } on ApiException catch (error) {
      if (error.isSignedOut && token == _token) await _onRejected(token);
      // Заблокировали, пока приложение открыто: узнаём причину и срок.
      if (error.code == 'blocked' && block == null) unawaited(refresh());
      rethrow;
    }
  }

  /// Сервер больше не знает этот ключ. Роль остаётся, войти попросим снова.
  Future<void> _onRejected(String token) async {
    final storage = await SharedPreferences.getInstance();
    // В соседней вкладке могли выйти и войти заново: там лежит новый ключ.
    await storage.reload();
    if (token != _token) return;
    final saved = storage.getString(_tokenKey);
    if (saved == null || saved == token) return _forget();
    _applied = ++_request;
    _account = null;
    await restore();
    notifyListeners();
  }

  /// То же для адресов, которые отвечают аккаунтом целиком.
  Future<void> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final number = ++_request;
    await _apply(number, await request(method, path, body));
  }

  Future<void> _apply(int request, dynamic json) async {
    if (request < _applied) return;
    final Account account;
    try {
      account = accountFromJson(json as Json);
    } catch (_) {
      // Более новый или вовсе не наш сервер: вход остаётся.
      throw const ApiException(ApiException.server);
    }
    _applied = request;
    _account = account;
    _role = _account!.role;
    await _save(account: json);
  }

  /// Забывает вошедшего на этом устройстве.
  Future<void> _forget() async {
    // Ответы на старые запросы больше не нужны.
    _applied = ++_request;
    _retry?.cancel();
    _token = null;
    _account = null;
    _draft = null;
    await _save();
  }

  /// [account] пишем, только если он изменился.
  Future<void> _save({Json? account}) async {
    notifyListeners();
    final role = _role;
    final token = _token;
    final storage = await SharedPreferences.getInstance();
    await (role == null
        ? storage.remove(_roleKey)
        : storage.setString(_roleKey, role.name));
    if (token == null) {
      await storage.remove(_tokenKey);
      await storage.remove(_accountKey);
    } else if (account != null) {
      await storage.setString(_tokenKey, token);
      await storage.setString(_accountKey, jsonEncode(account));
    }
  }

  /// Для тестов: как только что установленное приложение.
  void reset() {
    _retry?.cancel();
    _retries = 0;
    _role = null;
    _token = null;
    _account = null;
    _draft = null;
    _applied = ++_request;
    notifyListeners();
  }
}
