import 'dart:math';

import '../models/chat.dart';
import '../models/work.dart';
import 'conversation.dart';
import 'json.dart';

/// Переписки вошедшего человека, и с мастерами, и с клиентами. Хранит их
/// сервер. Обновлять, пока экран открыт, умеет `LiveData`.
final chats = Chats();

/// Открытая переписка с одним человеком. Менять только через [chats].
class Chat extends Conversation {
  Chat._(this.peer)
    : super('/chats/${peer.toMe ? 'client' : 'master'}/${peer.id}');

  ChatPeer peer;
  Work? _work;

  /// Работа, о которой спрашивают. Есть не всегда.
  Work? get work => _work;

  /// О какой работе скажем серверу со следующим сообщением.
  Work? _newWork;
}

/// Переписки обеих ролей.
class Chats extends Conversations<Chat> {
  static const _pageSize = 50;

  final _all = <ChatPeer, Chat>{};
  int _limit = _pageSize;
  ({bool toMe, bool mine}) _more = (toMe: false, mine: false);

  /// Непрочитанное в переписках, которые в список не поместились.
  ({int toMe, int mine}) _unreadBeyond = (toMe: 0, mine: 0);

  /// Переписки, где уже что-то есть, сначала свежие. [toMe]: с клиентами.
  List<Chat> list({required bool toMe}) => !isMine
      ? const []
      : (_all.values
            .where((chat) => chat.peer.toMe == toMe && chat.last != null)
            .toList()
          ..sort((a, b) => b.last!.time.compareTo(a.last!.time)));

  bool hasMore({required bool toMe}) => toMe ? _more.toMe : _more.mine;

  /// Сколько непрочитанных с одной стороны.
  int unread({required bool toMe}) => !isMine
      ? 0
      : _all.values
            .where((chat) => chat.peer.toMe == toMe)
            .fold(
              toMe ? _unreadBeyond.toMe : _unreadBeyond.mine,
              (sum, chat) => sum + chat.unread,
            );

  /// Непрочитанное в обеих ролях, для меню.
  int get unreadCount => unread(toMe: true) + unread(toMe: false);

  /// Переписка с этим человеком. Новая начинается пустой и попадает
  /// в [list] после первого сообщения.
  Chat of(ChatPeer peer) => _all[peer] ??= Chat._(peer);

  Future<void> load() => loadList('/chats?limit=$_limit', (json) {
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
  });

  /// Список длиннее, чем загрузили.
  Future<void> loadMore() {
    _limit += _pageSize;
    return load();
  }

  /// Отправляет набранное. Пустое не отправляется.
  /// [work]: о какой работе речь, если чат открыли из неё.
  void sendDraft(Chat chat, {Work? work}) {
    final text = takeDraft(chat);
    if (text == null) return;
    if (work != null) chat._newWork = work;
    post(chat, text: text);
  }

  void sendPhoto(Chat chat, String photo, {Work? work}) {
    if (work != null) chat._newWork = work;
    post(chat, photo: photo);
  }

  @override
  String get infoKey => 'chat';

  @override
  void readInfo(Chat chat, Json info) => _update(chat, chatFromJson(info));

  /// Обновляет переписку по ответу сервера, если он не опоздал.
  void _update(Chat chat, ChatInfo info) {
    if (!update(chat, last: info.last, unread: info.unread)) return;
    chat
      ..peer = info.peer
      .._work = info.work;
  }

  @override
  bool has(Chat chat) => _all[chat.peer] == chat;

  @override
  Future<Map<String, Object?>> bodyOf(Chat chat, Message message) async => {
    ...await super.bodyOf(chat, message),
    'workId': ?chat._newWork?.id,
  };

  @override
  void onSent(Chat chat, Map<String, Object?> body) {
    // Пока отправляли, могли начать спрашивать о другой.
    if (chat._newWork?.id == body['workId']) chat._newWork = null;
  }

  @override
  void forget() {
    _all.clear();
    _limit = _pageSize;
    _more = (toMe: false, mine: false);
    _unreadBeyond = (toMe: 0, mine: 0);
  }
}
