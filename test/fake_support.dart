import 'package:http/http.dart' as http;

/// Обращение на стороне сервера, глазами вошедшего человека.
class FakeTicket {
  FakeTicket({
    required this.id,
    required this.topic,
    this.key,
    this.side,
    this.booking,
  });

  final int id;
  final String topic;

  /// По нему сервер узнаёт повтор.
  final String? key;

  /// `client` или `master`.
  final String? side;
  final Map<String, dynamic>? booking;
  final createdAt = DateTime.now();
  final messages = <Map<String, dynamic>>[];

  /// `support`, `user`, `closed`.
  String state = 'support';

  /// Имя сотрудника.
  String? agent;
  int read = 0;

  int get unread => messages
      .where((m) => m['mine'] == false && (m['id'] as int) > read)
      .length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'topic': topic,
    'state': state,
    'agent': agent,
    'booking': booking == null
        ? null
        : {
            for (final key in ['id', 'task', 'startsAt']) key: booking![key],
          },
    'createdAt': createdAt.toUtc().toIso8601String(),
    'last': messages.last,
    'unread': unread,
  };
}

/// Поддержка в памяти: `/support/...`. Часть `FakeServer`.
class FakeSupport {
  /// Сколько обращений на странице.
  static const pageSize = 20;

  final tickets = <FakeTicket>[];
  int _nextMessage = 1;

  /// Сообщение дошло, а ответ потерялся.
  bool loseAnswer = false;

  /// Обращение вошедшего человека с первым сообщением [text].
  FakeTicket add({
    String topic = 'other',
    String text = 'Не приходит код',
    String? key,
    String? side,
    Map<String, dynamic>? booking,
    List<Object?> photos = const [],
  }) {
    final ticket = FakeTicket(
      id: tickets.length + 1,
      topic: topic,
      key: key,
      side: side,
      booking: booking,
    );
    tickets.add(ticket);
    _message(ticket, mine: true, text: text, key: key);
    for (final photo in photos) {
      _message(ticket, mine: true, photo: photo as String);
    }
    return ticket;
  }

  /// Ответил сотрудник.
  void reply(FakeTicket ticket, String text, {String agent = 'Азиз'}) {
    ticket
      ..agent = agent
      ..state = 'user';
    _message(ticket, mine: false, text: text, agent: agent);
  }

  Map<String, dynamic> _message(
    FakeTicket ticket, {
    required bool mine,
    String text = '',
    String? photo,
    String? key,
    String? agent,
  }) {
    final message = {
      'id': _nextMessage++,
      'mine': mine,
      'text': text,
      'photo': photo,
      'agent': agent,
      'at': DateTime.now().toUtc().toIso8601String(),
      'key': key,
    };
    ticket.messages.add(message);
    return message;
  }

  /// Ответ на запрос. null: такого обращения нет.
  Object? answer(
    String method,
    Uri url,
    Map<String, dynamic> body,
    List<Map<String, dynamic>> bookings,
  ) {
    final parts = url.pathSegments;
    final before = int.tryParse(url.queryParameters['before'] ?? '');
    if (parts.length == 2) {
      return method == 'POST' ? _create(body, bookings) : _list(before);
    }
    final ticket = tickets
        .where((ticket) => '${ticket.id}' == parts[2])
        .firstOrNull;
    if (ticket == null) return null;
    switch ((method, parts.last)) {
      case ('POST', 'read'):
        ticket.read = body['upTo'] as int;
        return {'ok': true};
      case ('POST', 'close'):
        ticket.state = 'closed';
        return {'ticket': ticket.toJson()};
      case ('POST', _):
        final sent = ticket.messages
            .where((message) => message['key'] == body['key'])
            .firstOrNull;
        final message =
            sent ??
            _message(
              ticket,
              mine: true,
              text: body['text'] as String? ?? '',
              photo: body['photo'] as String?,
              key: body['key'] as String,
            );
        ticket.state = 'support';
        _lose();
        return {'ticket': ticket.toJson(), 'message': message};
      default:
        final after = int.tryParse(url.queryParameters['after'] ?? '');
        return {
          'ticket': ticket.toJson(),
          'items': [
            for (final message in ticket.messages)
              if ((message['id'] as int) > (after ?? 0)) message,
          ],
          'next': null,
        };
    }
  }

  Object _create(
    Map<String, dynamic> body,
    List<Map<String, dynamic>> bookings,
  ) {
    final sent = tickets.where((one) => one.key == body['key']).firstOrNull;
    final ticket =
        sent ??
        add(
          topic: body['topic'] as String,
          text: body['text'] as String,
          key: body['key'] as String,
          side: body['side'] as String,
          booking: bookings
              .where((booking) => booking['id'] == body['bookingId'])
              .firstOrNull,
          photos: body['photos'] as List,
        );
    _lose();
    return {'ticket': ticket.toJson()};
  }

  Object _list(int? before) {
    int last(FakeTicket ticket) => ticket.messages.last['id'] as int;
    final all = [...tickets]..sort((a, b) => last(b).compareTo(last(a)));
    final rest = [
      for (final ticket in all)
        if (last(ticket) < (before ?? 1 << 30)) ticket,
    ];
    final items = rest.take(pageSize).toList();
    return {
      'items': [for (final ticket in items) ticket.toJson()],
      'next': rest.length > pageSize ? last(items.last) : null,
      'unread': tickets.fold(0, (sum, ticket) => sum + ticket.unread),
    };
  }

  void _lose() {
    if (!loseAnswer) return;
    loseAnswer = false;
    throw http.ClientException('ответ потерялся');
  }
}
