import 'package:flutter/foundation.dart';

import '../../models/chat.dart';
import '../../models/staff/staff_role.dart';
import '../../models/staff/staff_ticket.dart';
import '../conversation.dart';
import '../json.dart';
import '../paged.dart';
import '../session.dart';
import 'staff.dart';
import 'staff_json.dart';
import 'staff_people.dart';

/// Обращения людей глазами сотрудника.
final staffSupport = StaffSupport();

/// Одно обращение. Менять только через [staffSupport].
///
/// Ответ человеку и заметку для своих набирают отдельно: переключатель меняет
/// весь черновик, и заметка не уйдёт человеку.
class StaffTicket extends Conversation {
  StaffTicket._(this._info) : super('/staff/support/tickets/${_info.id}');

  StaffTicketInfo get info => _info;
  StaffTicketInfo _info;

  /// Заказ, другие обращения и история. null, пока не загрузили.
  TicketCase? get details => _details;
  TicketCase? _details;

  /// Сейчас пишут заметку для своих.
  bool get isNote => _isNote;
  bool _isNote = false;

  /// Черновик второго поля: ответа, пока пишут заметку, и наоборот.
  String _otherDraft = '';

  /// Отвечает вошедший сотрудник.
  bool get isMine => _info.assignee?.id == session.account?.id;
}

class StaffSupport extends Conversations<StaffTicket> {
  final _all = <int, StaffTicket>{};

  TicketCounts? _counts;

  /// Сколько обращений ждёт. null, пока не загрузили.
  TicketCounts? get counts => isMine ? _counts : null;

  /// Страница списка вместе с числами на вкладках.
  Future<ListPage<StaffTicket>> loadPage(
    Object? before,
    TicketList list,
  ) async {
    final json = await staff.request(
      'GET',
      staffPath('/staff/support/tickets', {
        'list': list.path,
        'before': ?before,
      }),
    );
    _counts = ticketCountsFromJson(json['counts'] as Json);
    final page = staffPage(json, (json) => _put(staffTicketFromJson(json)));
    notifyListeners();
    return page;
  }

  /// Открывает обращение: оно и всё, что нужно знать рядом с перепиской.
  Future<StaffTicket> open(int id) async {
    final json = await staff.request('GET', '/staff/support/tickets/$id');
    final ticket = _put(staffTicketFromJson(json['ticket'] as Json));
    ticket._details = ticketCaseFromJson(json as Json);
    notifyListeners();
    return ticket;
  }

  StaffTicket _put(StaffTicketInfo info) {
    final ticket = _all[info.id] ??= StaffTicket._(info);
    _update(ticket, info);
    return ticket;
  }

  void _update(StaffTicket ticket, StaffTicketInfo info) {
    if (update(ticket, last: info.last, unread: info.unread)) {
      ticket._info = info;
    }
  }

  /// Кому можно передать.
  Future<List<StaffMember>> agents() async =>
      staffMembersFromJson(await staff.request('GET', '/staff/support/agents'));

  Future<void> take(StaffTicket ticket) => _change(ticket, 'take', const {});

  /// [to] null: вернуть в общую очередь. [note] останется заметкой.
  Future<void> transfer(StaffTicket ticket, int? to, {String note = ''}) =>
      _change(ticket, 'transfer', {
        'to': to,
        if (note.isNotEmpty) 'note': note,
      });

  /// Вопрос решён. Человек успел написать ещё: `ticketChanged`.
  Future<void> close(StaffTicket ticket) =>
      _change(ticket, 'close', {'seen': ticket.seen});

  Future<void> _change(
    StaffTicket ticket,
    String action,
    Map<String, Object?> body,
  ) async {
    final json = await staff.change('POST', '${ticket.path}/$action', body);
    _update(ticket, staffTicketFromJson(json['ticket'] as Json));
    notifyListeners();
    // История и новая заметка. Не дошло: обновит сам экран.
    try {
      await open(ticket.info.id);
    } catch (_) {}
    await sync(ticket);
  }

  /// Ответ или заметка. У каждого свой черновик.
  void setNote(StaffTicket ticket, {required bool isNote}) {
    if (ticket._isNote == isNote) return;
    final other = ticket._otherDraft;
    ticket
      .._otherDraft = ticket.draft
      .._isNote = isNote;
    setDraft(ticket, other);
    notifyListeners();
  }

  /// Отправляет набранное туда, что выбрано: человеку или в заметки.
  void sendDraft(StaffTicket ticket) {
    final text = takeDraft(ticket);
    if (text != null) post(ticket, text: text, isInternal: ticket._isNote);
  }

  void sendPhoto(StaffTicket ticket, Uint8List bytes) =>
      post(ticket, bytes: bytes, isInternal: ticket._isNote);

  @override
  String get infoKey => 'ticket';

  @override
  void readInfo(StaffTicket chat, Json info) =>
      _update(chat, staffTicketFromJson(info));

  @override
  Object? infoState(StaffTicket chat) =>
      (chat._info.state, chat._info.assignee);

  @override
  bool has(StaffTicket chat) => _all[chat.info.id] == chat;

  @override
  Message readMessage(Json json) => ticketMessageFromJson(json);

  @override
  String sendTo(StaffTicket chat, Message message) =>
      message.isInternal ? 'notes' : 'messages';

  /// К ответу прикладываем последнее, что видел сотрудник: человек написал
  /// ещё, и обращение останется ждать.
  @override
  Future<Map<String, Object?>> bodyOf(StaffTicket chat, Message message) async {
    final bytes = message.bytes;
    if (bytes != null && message.photo == null) {
      final file = await session.upload(bytes, kind: 'support');
      setUploaded(chat, message, file);
      message = message.withPhoto(file);
    }
    return {
      ...await super.bodyOf(chat, message),
      if (!message.isInternal) 'seen': chat.seen,
    };
  }

  @override
  void forget() {
    _all.clear();
    _counts = null;
  }
}
