import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import 'api.dart';
import 'json.dart';
import 'session.dart';

/// Одна переписка: сообщения, черновик и то, что ещё не ушло. Менять только
/// через [Conversations], у которых она лежит.
class Conversation {
  Conversation(this.path);

  /// Адрес на сервере, например `/chats/master/9`.
  final String path;

  /// Набранное, но не отправленное.
  String get draft => _draft;
  String _draft = '';

  /// Отправленные, сначала старые.
  final _sent = <Message>[];

  /// Ещё не дошедшие до сервера, в том порядке, в каком писали.
  final _outbox = <Message>[];

  /// Отправленные и те, что ещё в пути.
  List<Message> get messages => [..._sent, ..._outbox];

  /// Последнее из списка переписок: сами сообщения могли ещё не загрузить.
  Message? _serverLast;

  Message? get last {
    if (_outbox.isNotEmpty) return _outbox.last;
    final own = _sent.lastOrNull;
    final server = _serverLast;
    return own != null && own.id! >= (server?.id ?? 0) ? own : server;
  }

  int get unread => _unread;
  int _unread = 0;

  /// До какого сообщения мы уже сказали серверу «прочитано».
  int _readTo = 0;

  /// До какого сообщения переписка загружена без пропусков. Своё сообщение
  /// сюда не считаем: чужое перед ним могло ещё не прийти.
  int _syncedTo = 0;

  /// Последнее сообщение, которое человек точно видел на экране.
  int get seen => _syncedTo;

  /// Сообщения уже загрузили хотя бы раз.
  bool get isLoaded => _loaded;
  bool _loaded = false;

  /// Почему не обновилось. Прежние сообщения остаются.
  ApiException? get error => _error;
  ApiException? _error;

  /// Почему не ушло последнее из неотправленного.
  ApiException? get sendError => _sendError;
  ApiException? _sendError;

  Object? _older;

  /// На сервере есть сообщения раньше.
  bool get hasOlder => _older != null;
  bool get loadingOlder => _loadingOlder;
  bool _loadingOlder = false;

  bool _syncing = false;
  bool _sending = false;
}

/// Переписки вошедшего человека: загрузка, «прочитано», отправка и повтор.
/// Наследники: `chats` и `support`, они добавляют свой список.
///
/// Черновики и неотправленное живут в памяти, пока приложение открыто.
abstract class Conversations<C extends Conversation> extends ChangeNotifier {
  Conversations() : _owner = session.account?.id {
    session.addListener(_onSession);
  }

  /// Чьи это переписки. null у гостя, у него бывают только черновики.
  int? _owner;
  bool _loaded = false;
  ApiException? _error;

  /// Ответ, который опоздал, не затирает более новый.
  int _request = 0;

  /// Вход мог устареть: тогда чужим глазам ничего не показываем, но
  /// набранное бережём до следующего входа.
  @protected
  bool get isMine => _owner != null && _owner == session.account?.id;

  /// false, пока список ни разу не загрузили.
  bool get isLoaded => isMine && _loaded;

  /// Почему список не обновился. Старый при этом остаётся.
  ApiException? get error => isMine ? _error : null;

  // Что добавляет наследник

  /// Как в ответе сервера называется сама переписка.
  @protected
  String get infoKey;

  /// Переносит ответ сервера в переписку. Звать [update] и ставить своё,
  /// только если он вернул true.
  @protected
  void readInfo(C chat, Json info);

  /// Эта переписка ещё наша: её не забыли при выходе.
  @protected
  bool has(C chat);

  /// Забывает все переписки: вышли или вошёл другой.
  @protected
  void forget();

  /// Чем отправить сообщение. Здесь же загружают фото.
  @protected
  Future<Map<String, Object?>> bodyOf(C chat, Message message) async => {
    'key': message.key,
    if (message.photo == null) 'text': message.text,
    'photo': ?message.photo,
  };

  /// Куда отправить: конец адреса после [Conversation.path].
  @protected
  String sendTo(C chat, Message message) => 'messages';

  /// Разбирает одно сообщение из ответа.
  @protected
  Message readMessage(Json json) => messageFromJson(json);

  /// Сообщение дошло.
  @protected
  void onSent(C chat, Map<String, Object?> body) {}

  // Загрузка

  /// Загружает список, [read] разбирает ответ.
  @protected
  Future<void> loadList(String path, void Function(Json json) read) async {
    _onSession();
    final owner = session.account?.id;
    if (owner == null) return;
    final request = ++_request;
    Json? json;
    ApiException? error;
    try {
      json = await session.request('GET', path) as Json;
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (request != _request || owner != _owner) return;
    _error = error;
    if (json != null) {
      read(json);
      _loaded = true;
    }
    notifyListeners();
  }

  /// Последние сообщения, а если они уже есть, только новые.
  Future<void> sync(C chat) async {
    _onSession();
    final owner = session.account?.id;
    if (owner == null || chat._syncing) return;
    chat._syncing = true;
    final before = _state(chat);
    try {
      // Долго не было связи: новых больше, чем в одном ответе.
      while (true) {
        final isFirst = !chat._loaded;
        final json = await session.request(
          'GET',
          isFirst
              ? '${chat.path}/messages'
              : '${chat.path}/messages?after=${chat._syncedTo}',
        ) as Json;
        if (owner != _owner || !has(chat)) return;
        _add(chat, _messages(json));
        if (isFirst) chat._older = json['next'];
        chat._loaded = true;
        chat._error = null;
        final info = json[infoKey] as Json?;
        if (info != null) readInfo(chat, info);
        if (isFirst || json['next'] == null) break;
      }
    } on ApiException catch (failure) {
      chat._error = failure;
    } catch (_) {
      chat._error = const ApiException(ApiException.server);
    } finally {
      chat._syncing = false;
    }
    // Раз в две секунды: без новостей экран не перерисовываем.
    if (before != _state(chat)) notifyListeners();
  }

  /// Что видно на экране. Поменялось: его перерисуем.
  Object _state(C chat) => (
    chat._loaded,
    chat._error?.code,
    chat._unread,
    chat._syncedTo,
    infoState(chat),
  );

  /// Что ещё видно на экране, кроме сообщений.
  @protected
  Object? infoState(C chat) => null;

  /// Догружает прошлые сообщения, когда долистали до начала.
  Future<void> loadOlder(C chat) async {
    if (chat._loadingOlder || !chat.hasOlder) return;
    chat._loadingOlder = true;
    notifyListeners();
    try {
      final json = await session.request(
        'GET',
        '${chat.path}/messages?before=${chat._older}',
      ) as Json;
      _insert(chat, _messages(json));
      chat._older = json['next'];
      chat._error = null;
    } on ApiException catch (failure) {
      chat._error = failure;
    } catch (_) {
      chat._error = const ApiException(ApiException.server);
    } finally {
      chat._loadingOlder = false;
      notifyListeners();
    }
  }

  // Прочитано

  /// Человек видит переписку на экране.
  Future<void> markRead(C chat) async {
    if (chat._unread == 0 || !chat._loaded || !isMine) return;
    // Только то, что загружено: остального он ещё не видел.
    final last = chat._syncedTo;
    final previous = chat._readTo;
    if (last <= previous || last < (chat._serverLast?.id ?? 0)) return;
    chat._readTo = last;
    chat._unread = 0;
    // Список, который запросили раньше, об этом ещё не знает.
    _request++;
    notifyListeners();
    try {
      await session.request('POST', '${chat.path}/read', {'upTo': last});
    } on ApiException {
      // Не дошло: следующее обновление вернёт число, и отметим ещё раз.
      if (chat._readTo == last) chat._readTo = previous;
    }
  }

  // Отправка

  /// Запоминает недописанное: вернётся, когда переписку откроют снова.
  void setDraft(C chat, String text) {
    if (chat._draft == text) return;
    chat._draft = text;
    notifyListeners();
  }

  /// Забирает набранное, чтобы отправить. Пустое остаётся на месте.
  @protected
  String? takeDraft(C chat) {
    final text = chat._draft.trim();
    if (text.isEmpty) return null;
    chat._draft = '';
    return text;
  }

  /// Отправляет заново всё, что в этой переписке не ушло.
  void retry(C chat) {
    for (final (index, message) in chat._outbox.indexed) {
      chat._outbox[index] = message.withState(MessageState.sending);
    }
    notifyListeners();
    unawaited(_flush(chat));
  }

  /// Убирает неотправленное сообщение.
  void discard(C chat, Message message) {
    chat._outbox.removeWhere(
      (other) => other.key == message.key && other.state == MessageState.failed,
    );
    notifyListeners();
  }

  /// Показывает сообщение сразу и отправляет его. [photo]: рисунок,
  /// [bytes]: настоящее фото, его ещё надо загрузить.
  @protected
  void post(
    C chat, {
    String text = '',
    String? photo,
    Uint8List? bytes,
    bool isInternal = false,
  }) {
    chat._outbox.add(
      Message(
        key: newKey(),
        time: DateTime.now(),
        fromMe: true,
        text: text,
        photo: photo,
        bytes: bytes,
        isInternal: isInternal,
        state: MessageState.sending,
      ),
    );
    notifyListeners();
    unawaited(_flush(chat));
  }

  /// Фото загрузили: при повторе второй раз не отправляем.
  @protected
  void setUploaded(C chat, Message message, String file) {
    final index = chat._outbox.indexWhere((other) => other.key == message.key);
    if (index >= 0) chat._outbox[index] = chat._outbox[index].withPhoto(file);
  }

  /// Отправляет по одному, чтобы сообщения не поменялись местами.
  Future<void> _flush(C chat) async {
    if (chat._sending) return;
    chat._sending = true;
    final owner = session.account?.id;
    try {
      while (true) {
        final message = chat._outbox
            .where((message) => message.state == MessageState.sending)
            .firstOrNull;
        if (message == null) return;
        ApiException? error;
        try {
          final body = await bodyOf(chat, message);
          if (owner != _owner) return;
          final json = await session.request(
            'POST',
            '${chat.path}/${sendTo(chat, message)}',
            body,
          ) as Json;
          if (owner != _owner) return;
          onSent(chat, body);
          _insert(chat, [readMessage(json['message'] as Json)]);
          readInfo(chat, json[infoKey] as Json);
          _request++;
        } on ApiException catch (failure) {
          error = failure;
        } catch (_) {
          error = const ApiException(ApiException.server);
        }
        if (error != null) {
          // Нет связи: остальные тоже не уйдут, ждать их по очереди незачем.
          final all = error.code == ApiException.offline;
          for (final (index, other) in chat._outbox.indexed) {
            if (all || other.key == message.key) {
              chat._outbox[index] = other.withState(MessageState.failed);
            }
          }
          chat._sendError = error;
        }
        notifyListeners();
      }
    } finally {
      chat._sending = false;
    }
  }

  // Общее

  List<Message> _messages(Json json) => [
    for (final item in json['items'] as List) readMessage(item as Json),
  ];

  /// Новые с сервера по порядку, без пропусков.
  void _add(C chat, List<Message> messages) {
    _insert(chat, messages);
    if (messages.isNotEmpty) {
      chat._syncedTo = max(chat._syncedTo, messages.last.id!);
    }
  }

  /// Добавляет сообщения сервера. Те, что уже есть, пропускает.
  void _insert(C chat, List<Message> messages) {
    final known = {for (final message in chat._sent) message.id};
    final keys = {for (final message in messages) ?message.key};
    // Ответ на отправку потерялся, а сообщение дошло.
    chat._outbox.removeWhere((message) => keys.contains(message.key));
    chat._sent
      ..addAll(messages.where((message) => !known.contains(message.id)))
      ..sort((a, b) => a.id!.compareTo(b.id!));
  }

  /// Обновляет последнее сообщение и число непрочитанных. false: ответ
  /// опоздал, остальное из него тоже не брать.
  @protected
  bool update(C chat, {required Message last, required int unread}) {
    if (last.id! < (chat._serverLast?.id ?? 0)) return false;
    chat
      .._serverLast = last
      // Мы уже отметили, а сервер в тот момент ещё не знал.
      .._unread = last.id! <= chat._readTo ? 0 : unread;
    return true;
  }

  /// Номер, который больше ни у кого не повторится: по нему сервер узнаёт
  /// повтор.
  static String newKey() {
    final random = Random.secure();
    // По 16 бит: в браузере сдвиг на 32 не работает.
    return [
      for (var i = 0; i < 8; i++)
        random.nextInt(0x10000).toRadixString(16).padLeft(4, '0'),
    ].join();
  }

  void _onSession() {
    final owner = session.account?.id;
    // Вышли сами (роль тоже забыта) или вошёл другой человек.
    final isOther = owner != null && _owner != null && owner != _owner;
    if (isOther || (session.role == null && _owner != null)) {
      _clear();
    }
    if (owner != null) _owner = owner;
  }

  void _clear() {
    _request++;
    _owner = null;
    _loaded = false;
    _error = null;
    forget();
    notifyListeners();
  }

  /// Для тестов.
  void reset() {
    _clear();
    _owner = session.account?.id;
  }
}
