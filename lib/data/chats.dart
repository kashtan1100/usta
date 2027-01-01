import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/work.dart';
import 'api.dart';
import 'json.dart';
import 'session.dart';

/// Переписки вошедшего человека, и с мастерами, и с клиентами. Хранит их
/// сервер. Обновлять, пока экран открыт, умеет `LiveData`.
///
/// Черновики и неотправленное живут в памяти, пока приложение открыто.
final chats = Chats();

/// Открытая переписка: сообщения, черновик и то, что ещё не ушло.
/// Менять только через [chats].
class Chat {
  Chat._(this.peer);

  ChatPeer peer;
  Work? _work;

  /// Работа, о которой спрашивают. Есть не всегда.
  Work? get work => _work;

  /// Набранное, но не отправленное.
  String get draft => _draft;
  String _draft = '';

  /// Отправленные, сначала старые.
  final _sent = <Message>[];

  /// Ещё не дошедшие до сервера, в том порядке, в каком писали.
  final _outbox = <Message>[];

  /// О какой работе скажем серверу со следующим сообщением.
  Work? _newWork;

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

/// Переписки обеих ролей.
class Chats extends ChangeNotifier {
  Chats() : _owner = session.account?.id {
    session.addListener(_onSession);
  }

  static const _pageSize = 50;

  final _all = <ChatPeer, Chat>{};

  /// Чьи это переписки. null у гостя, у него бывают только черновики.
  int? _owner;
  bool _loaded = false;
  ApiException? _error;
  int _limit = _pageSize;
  ({bool toMe, bool mine}) _more = (toMe: false, mine: false);

  /// Непрочитанное в переписках, которые в список не поместились.
  ({int toMe, int mine}) _unreadBeyond = (toMe: 0, mine: 0);

  /// Ответ, который опоздал, не затирает более новый.
  int _request = 0;

  /// Вход мог устареть: тогда чужим глазам ничего не показываем, но
  /// набранное бережём до следующего входа.
  bool get _isMine => _owner != null && _owner == session.account?.id;

  /// false, пока ни разу не загрузили.
  bool get isLoaded => _isMine && _loaded;

  /// Почему список не обновился. Старый при этом остаётся.
  ApiException? get error => _isMine ? _error : null;

  /// Переписки, где уже что-то есть, сначала свежие. [toMe]: с клиентами.
  List<Chat> list({required bool toMe}) => !_isMine
      ? const []
      : (_all.values
            .where((chat) => chat.peer.toMe == toMe && chat.last != null)
            .toList()
          ..sort((a, b) => b.last!.time.compareTo(a.last!.time)));

  bool hasMore({required bool toMe}) => toMe ? _more.toMe : _more.mine;

  /// Сколько непрочитанных с одной стороны.
  int unread({required bool toMe}) => !_isMine
      ? 0
      : _all.values
            .where((chat) => chat.peer.toMe == toMe)
            .fold(
              toMe ? _unreadBeyond.toMe : _unreadBeyond.mine,
              (sum, chat) => sum + chat._unread,
            );

  /// Непрочитанное в обеих ролях, для меню.
  int get unreadCount => unread(toMe: true) + unread(toMe: false);

  /// Переписка с этим человеком. Новая начинается пустой и попадает
  /// в [list] после первого сообщения.
  Chat of(ChatPeer peer) => _all[peer] ??= Chat._(peer);

  // Загрузка

  Future<void> load() async {
    _onSession();
    final owner = session.account?.id;
    if (owner == null) return;
    final request = ++_request;
    Json? json;
    ApiException? error;
    try {
      json = await session.request('GET', '/chats?limit=$_limit') as Json;
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (request != _request || owner != _owner) return;
    _error = error;
    if (json != null) {
      var toMe = json['unread']['master'] as int;
      var mine = json['unread']['client'] as int;
      for (final item in json['items'] as List) {
        final info = chatFromJson(item as Json);
        _update(of(info.peer), info);
        info.peer.toMe ? toMe -= info.unread : mine -= info.unread;
      }
      _unreadBeyond = (toMe: max(0, toMe), mine: max(0, mine));
      _more = (
        toMe: json['more']['master'] as bool,
        mine: json['more']['client'] as bool,
      );
      _loaded = true;
    }
    notifyListeners();
  }

  /// Список длиннее, чем загрузили.
  Future<void> loadMore() {
    _limit += _pageSize;
    return load();
  }

  /// Последние сообщения, а если они уже есть, только новые.
  Future<void> sync(ChatPeer peer) async {
    _onSession();
    final chat = of(peer);
    final owner = session.account?.id;
    if (owner == null || chat._syncing) return;
    chat._syncing = true;
    final before = (
      chat._loaded,
      chat._error?.code,
      chat._unread,
      chat._syncedTo,
    );
    try {
      // Долго не было связи: новых больше, чем в одном ответе.
      while (true) {
        final isFirst = !chat._loaded;
        final json = await session.request(
          'GET',
          isFirst
              ? '${_path(peer)}/messages'
              : '${_path(peer)}/messages?after=${chat._syncedTo}',
        ) as Json;
        if (owner != _owner || _all[peer] != chat) return;
        _add(chat, _messages(json));
        if (isFirst) chat._older = json['next'];
        chat._loaded = true;
        chat._error = null;
        final info = json['chat'] as Json?;
        if (info != null) _update(chat, chatFromJson(info));
        if (isFirst || json['next'] == null) break;
      }
    } on ApiException catch (failure) {
      chat._error = failure;
    } catch (_) {
      chat._error = const ApiException(ApiException.server);
    } finally {
      chat._syncing = false;
    }
    final after = (
      chat._loaded,
      chat._error?.code,
      chat._unread,
      chat._syncedTo,
    );
    // Раз в две секунды: без новостей экран не перерисовываем.
    if (before != after) notifyListeners();
  }

  /// Догружает прошлые сообщения, когда долистали до начала.
  Future<void> loadOlder(Chat chat) async {
    if (chat._loadingOlder || !chat.hasOlder) return;
    chat._loadingOlder = true;
    notifyListeners();
    try {
      final json = await session.request(
        'GET',
        '${_path(chat.peer)}/messages?before=${chat._older}',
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
  Future<void> markRead(Chat chat) async {
    if (chat._unread == 0 || !chat._loaded || !_isMine) return;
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
      await session.request('POST', '${_path(chat.peer)}/read', {'upTo': last});
    } on ApiException {
      // Не дошло: следующее обновление вернёт число, и отметим ещё раз.
      if (chat._readTo == last) chat._readTo = previous;
    }
  }

  // Отправка

  /// Запоминает недописанное: вернётся, когда чат откроют снова.
  void setDraft(Chat chat, String text) {
    if (chat._draft == text) return;
    chat._draft = text;
    notifyListeners();
  }

  /// Отправляет набранное. Пустое не отправляется.
  /// [work]: о какой работе речь, если чат открыли из неё.
  void sendDraft(Chat chat, {Work? work}) {
    final text = chat._draft.trim();
    if (text.isEmpty) return;
    chat._draft = '';
    _post(chat, work, text: text);
  }

  void sendPhoto(Chat chat, String photo, {Work? work}) =>
      _post(chat, work, photo: photo);

  /// Отправляет заново всё, что в этой переписке не ушло.
  void retry(Chat chat) {
    for (final (index, message) in chat._outbox.indexed) {
      chat._outbox[index] = message.withState(MessageState.sending);
    }
    notifyListeners();
    unawaited(_flush(chat));
  }

  /// Убирает неотправленное сообщение.
  void discard(Chat chat, Message message) {
    chat._outbox.removeWhere(
      (other) => other.key == message.key && other.state == MessageState.failed,
    );
    notifyListeners();
  }

  /// Показывает сообщение сразу и отправляет его.
  void _post(Chat chat, Work? work, {String text = '', String? photo}) {
    if (work != null) chat._newWork = work;
    chat._outbox.add(
      Message(
        key: _newKey(),
        time: DateTime.now(),
        fromMe: true,
        text: text,
        photo: photo,
        state: MessageState.sending,
      ),
    );
    notifyListeners();
    unawaited(_flush(chat));
  }

  /// Отправляет по одному, чтобы сообщения не поменялись местами.
  Future<void> _flush(Chat chat) async {
    if (chat._sending) return;
    chat._sending = true;
    final owner = session.account?.id;
    try {
      while (true) {
        final message = chat._outbox
            .where((message) => message.state == MessageState.sending)
            .firstOrNull;
        if (message == null) return;
        final work = chat._newWork;
        ApiException? error;
        try {
          final json = await session.request(
            'POST',
            '${_path(chat.peer)}/messages',
            {
              'key': message.key,
              if (message.photo == null) 'text': message.text,
              'photo': ?message.photo,
              'workId': ?work?.id,
            },
          ) as Json;
          if (owner != _owner) return;
          if (chat._newWork == work) chat._newWork = null;
          _insert(chat, [messageFromJson(json['message'] as Json)]);
          _update(chat, chatFromJson(json['chat'] as Json));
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

  static String _path(ChatPeer peer) =>
      '/chats/${peer.toMe ? 'client' : 'master'}/${peer.id}';

  static List<Message> _messages(Json json) => [
    for (final item in json['items'] as List) messageFromJson(item as Json),
  ];

  /// Новые с сервера по порядку, без пропусков.
  void _add(Chat chat, List<Message> messages) {
    _insert(chat, messages);
    if (messages.isNotEmpty) {
      chat._syncedTo = max(chat._syncedTo, messages.last.id!);
    }
  }

  /// Добавляет сообщения сервера. Те, что уже есть, пропускает.
  void _insert(Chat chat, List<Message> messages) {
    final known = {for (final message in chat._sent) message.id};
    final keys = {for (final message in messages) ?message.key};
    // Ответ на отправку потерялся, а сообщение дошло.
    chat._outbox.removeWhere((message) => keys.contains(message.key));
    chat._sent
      ..addAll(messages.where((message) => !known.contains(message.id)))
      ..sort((a, b) => a.id!.compareTo(b.id!));
  }

  /// Обновляет переписку по ответу сервера, если он не опоздал.
  void _update(Chat chat, ChatInfo info) {
    if (info.last.id! < (chat._serverLast?.id ?? 0)) return;
    chat
      ..peer = info.peer
      .._work = info.work
      .._serverLast = info.last
      // Мы уже отметили, а сервер в тот момент ещё не знал.
      .._unread = info.last.id! <= chat._readTo ? 0 : info.unread;
  }

  /// Номер сообщения, который больше ни у кого не повторится.
  static String _newKey() {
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
    _all.clear();
    _owner = null;
    _loaded = false;
    _error = null;
    _limit = _pageSize;
    _more = (toMe: false, mine: false);
    _unreadBeyond = (toMe: 0, mine: 0);
    notifyListeners();
  }

  /// Для тестов.
  void reset() {
    _clear();
    _owner = session.account?.id;
  }
}
