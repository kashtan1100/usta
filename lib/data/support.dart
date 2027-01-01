import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/support.dart';
import 'api.dart';
import 'conversation.dart';
import 'json.dart';
import 'session.dart';

/// Обращения вошедшего человека в поддержку. Работают и у заблокированного.
final support = Support();

/// Одно обращение. Менять только через [support].
class Ticket extends Conversation {
  Ticket._(this._info) : super('/support/tickets/${_info.id}');

  TicketInfo get info => _info;
  TicketInfo _info;
}

/// Фото к новому обращению. Загруженное второй раз не отправляем.
class TicketPhoto {
  TicketPhoto(this.bytes);

  final Uint8List bytes;
  String? _file;
}

class Support extends Conversations<Ticket> {
  final _all = <int, Ticket>{};

  /// Откуда продолжить список. null: дальше пусто.
  Object? _next;
  bool _hasPages = false;
  bool _loadingMore = false;

  /// Непрочитанное в обращениях, до которых ещё не долистали.
  int _unreadBeyond = 0;

  /// Сначала свежие.
  List<Ticket> get list => !isMine
      ? const []
      : (_all.values.toList()
          ..sort((a, b) => b.last!.time.compareTo(a.last!.time)));

  bool get hasMore => _next != null;
  bool get loadingMore => _loadingMore;

  int get unreadCount => !isMine ? 0 : _unreadBeyond + _unreadLoaded;

  int get _unreadLoaded =>
      _all.values.fold(0, (sum, ticket) => sum + ticket.unread);

  /// Незакрытое обращение об этой записи. null, если его нет.
  Ticket? about(int bookingId) => list
      .where((t) => !t.info.isClosed && t.info.booking?.id == bookingId)
      .firstOrNull;

  Future<void> load() => loadList('/support/tickets', (json) {
    _read(json);
    // Дальше уже листали: своё место не теряем.
    if (!_hasPages) _next = json['next'];
  });

  /// Следующая страница. Нет связи: [ApiException].
  Future<void> loadMore() async {
    if (_loadingMore || _next == null) return;
    _loadingMore = true;
    notifyListeners();
    final owner = session.account?.id;
    try {
      final json = await session.request(
        'GET',
        '/support/tickets?before=$_next',
      ) as Json;
      if (owner != session.account?.id) return;
      _read(json);
      _next = json['next'];
      _hasPages = true;
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  void _read(Json json) {
    for (final item in json['items'] as List) {
      _put(ticketFromJson(item as Json));
    }
    _unreadBeyond = max(0, (json['unread'] as int) - _unreadLoaded);
  }

  Ticket _put(TicketInfo info) {
    final ticket = _all[info.id] ??= Ticket._(info);
    _update(ticket, info);
    return ticket;
  }

  void _update(Ticket ticket, TicketInfo info) {
    if (update(ticket, last: info.last, unread: info.unread)) {
      ticket._info = info;
    }
  }

  /// Новое обращение. С тем же [key] второе не появится, поэтому после обрыва
  /// можно звать ещё раз. [toMe]: пишет мастер.
  Future<Ticket> create({
    required String key,
    required bool toMe,
    required SupportTopic topic,
    int? bookingId,
    required String text,
    List<TicketPhoto> photos = const [],
  }) async {
    for (final photo in photos) {
      photo._file ??= await session.upload(photo.bytes, kind: 'support');
    }
    final json = await session.request('POST', '/support/tickets', {
      'key': key,
      'side': toMe ? 'master' : 'client',
      'topic': topic.name,
      'bookingId': ?bookingId,
      'text': text,
      'photos': [for (final photo in photos) photo._file],
    }) as Json;
    final ticket = _put(ticketFromJson(json['ticket'] as Json));
    notifyListeners();
    return ticket;
  }

  /// Отправляет набранное. Закрытое обращение это открывает снова.
  void sendDraft(Ticket ticket) {
    final text = takeDraft(ticket);
    if (text != null) post(ticket, text: text);
  }

  void sendPhoto(Ticket ticket, Uint8List bytes) => post(ticket, bytes: bytes);

  /// Вопрос решён.
  Future<void> close(Ticket ticket) async {
    final json = await session.request('POST', '${ticket.path}/close') as Json;
    _update(ticket, ticketFromJson(json['ticket'] as Json));
    notifyListeners();
  }

  @override
  String get infoKey => 'ticket';

  @override
  void readInfo(Ticket chat, Json info) => _update(chat, ticketFromJson(info));

  @override
  Object? infoState(Ticket chat) => (chat._info.state, chat._info.agent);

  @override
  bool has(Ticket chat) => _all[chat.info.id] == chat;

  /// Фото сначала загружаем. Загрузили, а сообщение не ушло: повтор начнёт
  /// со второго шага.
  @override
  Future<Map<String, Object?>> bodyOf(Ticket chat, Message message) async {
    final bytes = message.bytes;
    if (bytes == null || message.photo != null) {
      return super.bodyOf(chat, message);
    }
    final file = await session.upload(bytes, kind: 'support');
    setUploaded(chat, message, file);
    return super.bodyOf(chat, message.withPhoto(file));
  }

  @override
  void forget() {
    _all.clear();
    _next = null;
    _hasPages = false;
    _unreadBeyond = 0;
  }
}
