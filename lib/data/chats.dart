import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/master.dart';
import '../models/order.dart';
import 'test_chats.dart';

/// Переписки клиента с мастерами. Живут в памяти, сервера нет:
/// отправленное никуда не уходит, и мастер не отвечает.
final chats = Chats();

class Chats extends ChangeNotifier {
  late List<Chat> _all = testChats(DateTime.now());

  /// Переписки, где уже что-то есть, сначала свежие.
  List<Chat> get list =>
      _all.where((chat) => chat.messages.isNotEmpty).toList()
        ..sort((a, b) => b.messages.last.time.compareTo(a.messages.last.time));

  /// Переписка с мастером, она всегда одна. Новая начинается пустой
  /// и попадает в [list] после первого сообщения.
  Chat withMaster(Master master) {
    for (final chat in _all) {
      if (chat.master.id == master.id) return chat;
    }
    final chat = Chat(master: master);
    _all.add(chat);
    return chat;
  }

  /// Отправляет набранное. Пустое не отправляется.
  void sendDraft(Chat chat) {
    final text = chat.draft.trim();
    if (text.isEmpty) return;
    chat.draft = '';
    _add(chat, TextMessage(text, time: DateTime.now(), fromMe: true));
  }

  void sendPhoto(Chat chat, String photo) =>
      _add(chat, PhotoMessage(photo, time: DateTime.now(), fromMe: true));

  /// Заявка становится сообщением в переписке с её мастером.
  void sendOrder(Order order) => _add(
    withMaster(order.master),
    OrderMessage(order, time: order.created, fromMe: true),
  );

  void addCall(Chat chat, Duration duration) =>
      _add(chat, CallMessage(duration, time: DateTime.now(), fromMe: true));

  void setDraft(Chat chat, String text) {
    if (chat.draft == text) return;
    chat.draft = text;
    notifyListeners();
  }

  void markRead(Chat chat) {
    if (chat.unread == 0) return;
    chat.unread = 0;
    notifyListeners();
  }

  /// Для тестов: начать с этих переписок, без [list] с тестовых.
  void reset([List<Chat>? list]) {
    _all = [...list ?? testChats(DateTime.now())];
    notifyListeners();
  }

  void _add(Chat chat, Message message) {
    chat.messages.add(message);
    notifyListeners();
  }
}
