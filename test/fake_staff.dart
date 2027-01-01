import 'package:usta/data/json.dart';
import 'package:usta/models/avatar.dart';

/// Панель админа в памяти: `/staff/...`. Часть `FakeServer`.
///
/// Один заказ с деньгами за проезд и за работу, его клиент и мастер,
/// два обращения и журнал. Числа считает как настоящий сервер.
class FakeStaff {
  FakeStaff() {
    addTicket(user: 11, name: 'Мадина', text: 'Мастер не пришёл, а деньги');
    addTicket(user: 12, name: '', text: 'Не могу войти', booking: false);
  }

  static const bookingId = 501;
  static const clientId = 11;
  static const masterId = 12;

  static const long =
      'Мастер приехал на два часа позже, поменял смеситель, а на следующий '
      'день всё снова потекло. Деньги уже списались, трубку он не берёт.';

  /// Сколько модератор ещё может вернуть по заказу. null: без предела.
  int? refundLeft = 1000000;

  /// Что сейчас с заказом.
  String status = 'done';
  Json? dispute;
  Json? problem;
  bool reviewHidden = false;
  bool eventVoided = false;
  bool counted = true;
  List<String> actions = ['refund', 'hold', 'cancel'];

  /// Сколько осталось у мастера за работу и материалы.
  int labor = 800000;
  int materials = 150000;

  /// Возвраты по ключу: повтор второй раз не вернёт.
  final refunds = <String, Json>{};

  /// Проезд, который вернули вместе с отменой заказа.
  int? cancelledTravel;

  /// Сервер сделал, но ответ потерялся.
  bool loseAnswer = false;

  Json? block;
  String name = 'Мадина';
  bool avatarHidden = false;
  bool workHidden = false;
  String? otherRole;
  final log = <Json>[];
  final tickets = <Json>[];
  final messages = <int, List<Json>>{};

  /// Последнее тело запроса на изменение.
  Json? lastBody;

  static String ago(int minutes) => DateTime.now()
      .toUtc()
      .subtract(Duration(minutes: minutes))
      .toIso8601String();

  Json addTicket({
    required int user,
    required String name,
    required String text,
    bool booking = true,
  }) {
    final id = tickets.length + 1;
    final ticket = <String, dynamic>{
      'id': id,
      'side': user == masterId ? 'master' : 'client',
      'topic': booking ? 'noShow' : 'account',
      'state': 'support',
      'createdAt': ago(50),
      'user': {'id': user, 'name': name},
      'assignee': null,
      'booking': booking
          ? {
              'id': bookingId,
              'task': long,
              'startsAt': ago(3000),
              'status': 'done',
            }
          : null,
      'waitingSince': ago(50),
      'unread': 1,
    };
    tickets.add(ticket);
    addMessage(id, text, from: 'user');
    return ticket;
  }

  Json addMessage(
    int ticket,
    String text, {
    String from = 'staff',
    bool internal = false,
    String? key,
    Object? photo,
  }) {
    final list = messages[ticket] ??= [];
    final message = <String, dynamic>{
      'id': ticket * 1000 + list.length + 1,
      'key': key,
      'at': ago(0),
      'from': from,
      'text': text,
      'photo': photo,
      'internal': internal,
      'author': from == 'staff' ? {'id': 999, 'name': 'Олим'} : null,
    };
    list.add(message);
    tickets[ticket - 1]['last'] = message;
    return message;
  }

  void _write(String action, Json body, {Json after = const {}}) =>
      log.insert(0, {
        'id': log.length + 1,
        'action': action,
        'at': ago(0),
        'by': {'id': 999, 'name': 'Олим', 'role': 'moderator'},
        'bookingId': action.startsWith('user') ? null : bookingId,
        'userId': action.startsWith('user') ? clientId : null,
        'before': <String, dynamic>{},
        'after': after,
        'reason': body['reason'],
      });

  Json _person(int id) => {
    'id': id,
    'name': id == clientId ? name : 'Шерзод Каримов',
    'avatar': null,
    'blocked': id == clientId && block != null,
  };

  Json get booking => {
    'id': bookingId,
    'status': status,
    'closedReason': status == 'cancelled' ? 'service' : null,
    'task': long,
    'photos': <String>[],
    'work': {'title': 'Ванная под ключ'},
    'createdAt': ago(5000),
    'startsAt': ago(3000),
    'endsAt': ago(2820),
    'arrivedAt': ago(2990),
    'finishedAt': ago(2800),
    'acceptBy': null,
    'acceptedAt': ago(2700),
    'acceptedBy': 'server',
    'wrongCodes': 2,
    'reliabilityCounted': counted,
    'area': null,
    'client': _person(clientId),
    'master': _person(masterId),
    'events': [
      for (final (i, kind) in [
        'created',
        'travel_paid',
        'accepted',
        'arrived',
        'work_part_refunded',
        'newer_than_app',
      ].indexed)
        {'kind': kind, 'actor': i == 1 ? 'system' : 'client', 'at': ago(2900)},
    ],
    'travel': {
      'level': 'far',
      'distanceKm': 12.4,
      'price': 50000,
      'offers': [
        {'side': 'master', 'price': 50000, 'at': ago(4900)},
      ],
    },
    'workOffers': [
      {'side': 'client', 'price': 700000, 'accepted': true, 'at': ago(2800)},
    ],
    'estimates': [
      for (final (version, state) in [(1, 'replaced'), (2, 'approved')])
        {
          'number': 0,
          'version': version,
          'status': state,
          'minutes': 180,
          'hourPrice': 250000,
          'labor': 800000,
          'materials': 150000,
          'works': ['Снять старый смеситель', 'Поставить новый'],
          'note': 'Труба старая',
          'answer': version == 1 ? 'Слишком дорого' : '',
          'at': ago(2950),
        },
    ],
    'payments': [
      {
        'id': 71,
        'kind': 'travel',
        'status': dispute != null && dispute!['winner'] == null
            ? 'disputed'
            : 'released',
        'amount': 50000,
        'labor': 50000,
        'materials': 0,
        'returnedLabor': 0,
        'returnedMaterials': 0,
        'fee': 0,
        'feeBps': 0,
        'canRefund': null,
        'isTest': true,
        'createdAt': ago(4900),
        'refunds': <Object>[],
      },
      {
        'id': 72,
        'kind': 'work',
        'status': problem != null && problem!['winner'] == null
            ? 'disputed'
            : 'released',
        'amount': 950000,
        'labor': 800000,
        'materials': 150000,
        'returnedLabor': 800000 - labor,
        'returnedMaterials': 150000 - materials,
        'fee': labor ~/ 10,
        'feeBps': 1000,
        'canRefund': problem == null && labor + materials > 0
            ? {'labor': labor, 'materials': materials}
            : null,
        'isTest': true,
        'createdAt': ago(2850),
        'refunds': [
          for (final refund in refunds.values)
            {
              'amount': refund['labor'] + refund['materials'],
              'status': 'refunded',
              'at': ago(1),
            },
        ],
      },
    ],
    'decisions': [
      for (final refund in refunds.values)
        {
          'kind': 'refund',
          'paymentId': 72,
          'labor': refund['labor'],
          'materials': refund['materials'],
          'reason': refund['reason'],
          'at': ago(1),
          'by': {'id': 999, 'name': 'Олим'},
        },
      if (cancelledTravel case final travel?)
        {
          'kind': 'cancel',
          'paymentId': null,
          'labor': travel,
          'materials': 0,
          'reason': 'Мастер не приехал',
          'at': ago(1),
          'by': {'id': 999, 'name': 'Олим'},
        },
    ],
    'dispute': dispute,
    'workProblem': problem,
    'review': {
      'stars': 2,
      'text': long,
      'tags': <String>[],
      'photos': <String>[],
      'at': ago(1000),
      'hidden': reviewHidden,
    },
    'ratingEvents': [
      {'id': 31, 'kind': 'late', 'voided': eventVoided, 'at': ago(2990)},
    ],
    'refundLeft': refundLeft,
    'actions': [
      for (final action in actions)
        if (action != 'refund' || labor + materials > 0) action,
      if (dispute != null && dispute!['winner'] == null) 'resolveNoShow',
      if (problem != null && problem!['winner'] == null) 'resolveWork',
    ],
    'log': log,
  };

  /// Открытый спор о неявке.
  void openDispute() => dispute = {
    'reason': 'Я приходил, дверь не открыли',
    'at': ago(600),
    'amount': 50000,
    'winner': null,
    'resolvedAt': null,
  };

  /// Открытая проблема с работой.
  void openProblem() => problem = {
    'reason': long,
    'openedBy': 'client',
    'at': ago(600),
    'labor': labor,
    'materials': materials,
    'winner': null,
    'resolvedAt': null,
  };

  Json person(int id) {
    final isMaster = id == masterId;
    return {
      'id': id,
      'name': _person(id)['name'],
      'role': isMaster ? 'master' : 'client',
      'createdAt': ago(90000),
      'avatar': isMaster || avatarHidden
          ? null
          : 'preset/${AvatarPreset.values.first.name}',
      'avatarHidden': !isMaster && avatarHidden,
      'staff': id == 13 ? otherRole : null,
      'logins': [
        {'provider': 'phone', 'display': '•• ••• •• 67'},
      ],
      'blocked': isMaster ? null : block,
      'blocks': <Object>[],
      'counts': {
        'asClient': 3,
        'asMaster': isMaster ? 14 : 0,
        'disputes': 1,
        'workProblems': 0,
        'lateCancels': 2,
        'falseNoShows': 0,
      },
      'master': isMaster
          ? {
              'fullName': 'Шерзод Каримов',
              'trades': ['plumber'],
              'otherTrade': true,
              'experience': 'from3to9',
              'districts': 'Чиланзар, Юнусабад',
              'about': long,
              'priceFrom': 200000,
              'hourPrice': 250000,
              'rating': 4.6,
              'reviews': 12,
              'level': 'paused',
              'pausedUntil': DateTime.now()
                  .toUtc()
                  .add(const Duration(days: 2))
                  .toIso8601String(),
              'acceptsOf10': 6,
              'works': [
                {
                  'id': 91,
                  'title': 'Ванная под ключ с новой разводкой',
                  'category': 'Ванные',
                  'image': 'bathroom',
                  'morePhotos': <String>[],
                  'termHours': 120,
                  'price': 4500000,
                  'done': ['Поменяли трубы', 'Положили плитку'],
                  'hidden': workHidden,
                },
              ],
            }
          : null,
      'log': log,
    };
  }

  Json me(Json account) {
    final isAdmin = account['staff'] == 'admin';
    return {
      'id': account['id'],
      'role': account['staff'],
      'name': 'Олим',
      'limits': isAdmin
          ? null
          : {
              'refundMax': 1000000,
              'refundDayMax': 3000000,
              'refundDayLeft': 2100000,
              'blockDays': 7,
              'viewsPerDay': 50,
              'viewsLeft': 41,
            },
    };
  }

  Json _page(List<Object?> items) => {'items': items, 'next': null};

  /// Ответ или отказ: [error] и что к нему добавить.
  ({Object? result, String? error, Map<String, Object> details}) answer(
    String method,
    Uri url,
    Json body,
    Json account,
  ) {
    ({Object? result, String? error, Map<String, Object> details}) ok(
      Object? result,
    ) => (result: result, error: null, details: const {});
    ({Object? result, String? error, Map<String, Object> details}) no(
      String error, [
      Map<String, Object> details = const {},
    ]) => (result: null, error: error, details: details);

    final role = account['staff'];
    if (role == null) return no('staffOnly');
    final path = url.path.substring('/staff/'.length);
    final query = url.queryParameters;
    if (path.startsWith('support/')) {
      return _support(method, path.substring(8), query, body, ok, no);
    }
    if (path.startsWith('team') && role != 'admin') return no('adminOnly');
    if (method != 'GET' && path != 'notes') {
      lastBody = body;
      final reason = body['reason'] as String? ?? '';
      if (reason.length < 3) return no('reasonRequired');
    }
    final id = int.tryParse(path.split('/').elementAtOrNull(1) ?? '') ?? 0;
    switch ('$method ${path.replaceAll(RegExp(r'\d+'), '#')}') {
      case 'GET me':
        return ok(me(account));
      case 'GET summary':
        return ok({
          'noShows': dispute != null && dispute!['winner'] == null ? 1 : 0,
          'workProblems': problem != null && problem!['winner'] == null ? 1 : 0,
          'needHands': 0,
          'stuckPayments': 0,
          'blocked': block == null ? 0 : 1,
          'newTickets': tickets.where((t) => t['assignee'] == null).length,
          'myUnread': 0,
        });
      case 'GET bookings':
        final isFound = query['q'] == null || query['q'] == '$bookingId';
        return ok(
          _page([
            if (isFound) ...[
              {
                for (final key in [
                  'id',
                  'status',
                  'startsAt',
                  'task',
                  'client',
                  'master',
                ])
                  key: booking[key],
                'own': false,
                'issues': ['noShow', 'stuckPayment'],
              },
              {
                'id': 502,
                'status': 'accepted',
                'startsAt': ago(-3000),
                'task': 'Своя',
                'client': _person(clientId),
                'master': _person(masterId),
                'own': true,
                'issues': <String>[],
              },
            ],
          ]),
        );
      case 'GET disputes':
        final row = query['kind'] == 'work' ? problem : dispute;
        final isOpen = (query['state'] ?? 'open') == 'open';
        return ok(
          _page([
            if (row != null && (row['winner'] == null) == isOpen)
              {
                'bookingId': bookingId,
                'status': status,
                'task': long,
                'startsAt': ago(3000),
                'client': _person(clientId),
                'master': _person(masterId),
                'reason': row['reason'],
                'openedBy': row['openedBy'] ?? 'master',
                'winner': row['winner'],
                'at': row['at'],
                'resolvedAt': row['resolvedAt'],
                'own': false,
                'amount': row['amount'] ?? row['labor'] + row['materials'],
              },
          ]),
        );
      case 'GET bookings/#':
        return id == bookingId ? ok(booking) : no('notFound');
      case 'POST bookings/#/address':
        _write('booking.address', body);
        return ok({'address': 'Чиланзар, 9, дом 12', 'point': null});
      case 'POST bookings/#/messages':
        if (body['before'] == null) _write('booking.messages', body);
        return ok(
          _page([
            {'side': 'master', 'at': ago(2000), 'text': long},
            {
              'side': 'client',
              'at': ago(2001),
              'text': '',
              'call': {'seconds': 75},
            },
          ]),
        );
      case 'POST bookings/#/reliability':
        counted = body['counted'] as bool;
        _write('booking.reliability', body, after: {'counted': counted});
        return ok(booking);
      case 'POST notes':
        _write('${body['target']}.note', {'reason': body['text']});
        return ok({'ok': true});
      case 'POST bookings/#/cancel':
        status = 'cancelled';
        actions = [];
        _write('booking.cancel', body, after: {'status': 'cancelled'});
        return ok(booking);
      case 'POST bookings/#/hold':
        openProblem();
        problem!
          ..['openedBy'] = 'staff'
          ..['reason'] = body['reason'];
        actions = [];
        _write('booking.hold', body, after: {'labor': labor});
        return ok(booking);
      case 'POST bookings/#/resolve-no-show':
        dispute!
          ..['winner'] = body['winner']
          ..['resolvedAt'] = ago(0);
        _write(
          'booking.resolveNoShow',
          body,
          after: {'winner': body['winner'], 'travel': 50000},
        );
        return ok(booking);
      case 'POST bookings/#/resolve-work':
        if (body['total'] != labor + materials) {
          return no('refundChanged', {'left': labor + materials});
        }
        final back = body['laborBack'] + body['materialsBack'] as int;
        if (refundLeft != null && back > refundLeft!) {
          return no('refundLimit', {'max': refundLeft!});
        }
        problem!
          ..['winner'] = back == 0
              ? 'master'
              : back == labor + materials
              ? 'client'
              : 'both'
          ..['resolvedAt'] = ago(0);
        _write(
          'booking.resolveWork',
          body,
          after: {
            'laborBack': body['laborBack'],
            'materialsBack': body['materialsBack'],
          },
        );
        return ok(booking);
      case 'POST payments/#/refund':
        final key = body['key'] as String;
        if (!refunds.containsKey(key)) {
          if (body['left'] != labor + materials) {
            return no('refundChanged', {'left': labor + materials});
          }
          final back = body['labor'] + body['materials'] as int;
          if (refundLeft != null && back > refundLeft!) {
            return no('refundLimit', {'max': refundLeft!});
          }
          refunds[key] = body;
          labor -= body['labor'] as int;
          materials -= body['materials'] as int;
          if (refundLeft != null) refundLeft = refundLeft! - back;
          _write(
            'payment.refund',
            body,
            after: {'labor': body['labor'], 'materials': body['materials']},
          );
        }
        return ok(booking);
      case 'POST reviews/#/hide' || 'POST reviews/#/show':
        reviewHidden = path.endsWith('hide');
        _write(reviewHidden ? 'review.hide' : 'review.show', body);
        return ok(booking);
      case 'POST rating-events/#/void' || 'POST rating-events/#/restore':
        eventVoided = path.endsWith('void');
        _write('ratingEvent.${eventVoided ? 'void' : 'restore'}', body);
        return ok(booking);
      case 'GET users':
        final isBlocked = query['blocked'] == 'true';
        return ok(
          _page([
            for (final id in [clientId, masterId, 13])
              if (!isBlocked || id == clientId && block != null)
                {
                  'id': id,
                  'name': id == 13 ? '' : _person(id)['name'],
                  'avatar': null,
                  'masterName': id == masterId ? 'Шерзод Каримов' : null,
                  'createdAt': ago(90000),
                  'staff': id == 13 ? otherRole : null,
                  'blocked': _person(id)['blocked'],
                },
          ]),
        );
      case 'GET users/#':
        return ok(person(id));
      case 'POST users/#/contacts':
        _write('user.contacts', body);
        return ok({
          'identities': [
            {'provider': 'phone', 'display': '901234567'},
          ],
        });
      case 'PATCH users/#':
        name = body['name'] as String;
        _write('user.name', body, after: {'name': name});
        return ok(person(id));
      case 'POST users/#/avatar':
        avatarHidden = body['hidden'] as bool;
        _write('user.avatar', body, after: {'hidden': avatarHidden});
        return ok(person(id));
      case 'GET users/#/block-preview':
        Json item(int id) => {
          'id': id,
          'status': 'accepted',
          'task': 'Поменять кран',
          'startsAt': ago(-2000),
          'peer': 'Шерзод',
          'travel': 50000,
          'work': 950000,
        };
        return ok({
          'cancelled': [item(501), item(502)],
          'frozen': [item(503)],
          'needHands': [item(504)],
          'kept': [item(505)],
        });
      case 'POST users/#/block':
        final days = body['days'] as int?;
        final until = days == null ? null : ago(-days * 24 * 60);
        block = {
          'at': ago(0),
          'until': until,
          'reason': body['reason'],
          'note': body['note'] ?? '',
          'active': true,
          'by': {'id': 999, 'name': 'Олим'},
        };
        _write(
          'user.block',
          body,
          after: {
            'until': until,
            'cancelled': [501, 502],
            'frozen': [503],
          },
        );
        return ok(person(id));
      case 'POST users/#/unblock':
        block = null;
        _write('user.unblock', body);
        return ok(person(id));
      case 'PATCH masters/#' || 'POST masters/#/unpause':
        _write('master.edit', body);
        return ok(person(masterId));
      case 'PATCH works/#':
        _write('work.edit', body, after: {'title': body['title']});
        return ok(person(masterId)['master']);
      case 'POST works/#/hide' || 'POST works/#/show':
        workHidden = path.endsWith('hide');
        _write(workHidden ? 'work.hide' : 'work.show', body);
        return ok(person(masterId)['master']);
      case 'GET team':
        return ok({
          'items': [
            {'id': 999, 'name': 'Олим', 'role': 'admin', 'since': ago(9000)},
            if (otherRole case final role?)
              {'id': 13, 'name': 'Нигора', 'role': role, 'since': ago(90)},
          ],
        });
      case 'PUT team/#':
        otherRole = body['role'] as String;
        return ok({'ok': true});
      case 'POST team/#/remove':
        otherRole = null;
        return ok({'ok': true});
      case 'GET log':
        return ok(
          _page([
            for (final entry in log)
              if (query['action'] == null || query['action'] == entry['action'])
                entry,
          ]),
        );
    }
    return no('notFound');
  }

  ({Object? result, String? error, Map<String, Object> details}) _support(
    String method,
    String path,
    Map<String, String> query,
    Json body,
    ({Object? result, String? error, Map<String, Object> details}) Function(
      Object?,
    )
    ok,
    ({Object? result, String? error, Map<String, Object> details}) Function(
      String, [
      Map<String, Object>,
    ])
    no,
  ) {
    Json counts() => {
      'new': tickets
          .where((t) => t['assignee'] == null && t['state'] != 'closed')
          .length,
      'mine': tickets
          .where((t) => t['assignee']?['id'] == 999 && t['state'] != 'closed')
          .length,
      'mineUnread': 0,
    };
    if (path == 'agents') {
      return ok({
        'items': [
          {'id': 999, 'name': 'Олим', 'role': 'moderator', 'open': 1},
          {'id': 13, 'name': 'Нигора', 'role': 'admin', 'open': 4},
        ],
      });
    }
    if (path == 'tickets') {
      final list = query['list'];
      return ok({
        ..._page([
          for (final ticket in tickets)
            if (switch (list) {
              'closed' => ticket['state'] == 'closed',
              'mine' =>
                ticket['state'] != 'closed' && ticket['assignee']?['id'] == 999,
              'others' =>
                ticket['state'] != 'closed' &&
                    ticket['assignee'] != null &&
                    ticket['assignee']['id'] != 999,
              _ => ticket['state'] != 'closed' && ticket['assignee'] == null,
            })
              ticket,
        ]),
        'counts': counts(),
      });
    }
    final parts = path.split('/');
    final id = int.parse(parts[1]);
    final ticket = tickets[id - 1];
    final list = messages[id]!;
    switch ('$method ${parts.elementAtOrNull(2) ?? ''}') {
      case 'GET ':
        return ok({
          'ticket': ticket,
          'booking': ticket['booking'] == null
              ? null
              : {'openDispute': dispute != null, 'openProblem': false},
          'others': [
            for (final other in tickets)
              if (other != ticket)
                {
                  for (final key in ['id', 'topic', 'state', 'createdAt'])
                    key: other[key],
                },
          ],
          'events': [
            {'kind': 'take', 'by': 'Олим', 'to': null, 'at': ago(3)},
            {'kind': 'transfer', 'by': 'Олим', 'to': 'Нигора', 'at': ago(2)},
          ],
        });
      case 'GET messages':
        final after = int.tryParse(query['after'] ?? '');
        return ok({
          'items': [
            for (final message in list)
              if (after == null || message['id'] > after) message,
          ],
          'next': null,
          'ticket': ticket,
        });
      case 'POST read':
        ticket['unread'] = 0;
        return ok({'ticket': ticket});
      case 'POST take':
        if (ticket['assignee'] case final Json other? when other['id'] != 999) {
          return no('ticketTaken', {'name': other['name'] as String});
        }
        ticket['assignee'] = {'id': 999, 'name': 'Олим'};
        return ok({'ticket': ticket});
      case 'POST transfer':
        ticket['assignee'] = body['to'] == null
            ? null
            : {'id': body['to'], 'name': 'Нигора'};
        if (body['note'] case final String note?) {
          addMessage(id, note, internal: true);
        }
        return ok({'ticket': ticket});
      case 'POST close':
        final last = list.lastWhere((m) => m['from'] == 'user')['id'] as int;
        if (body['seen'] as int < last) return no('ticketChanged');
        ticket['state'] = 'closed';
        return ok({'ticket': ticket});
      case 'POST messages' || 'POST notes':
        final isNote = parts[2] == 'notes';
        if (!isNote && ticket['assignee']?['id'] != 999) {
          return no('ticketNotMine');
        }
        final message = addMessage(
          id,
          body['text'] as String? ?? '',
          internal: isNote,
          key: body['key'] as String,
          photo: body['photo'],
        );
        if (!isNote) {
          ticket
            ..['state'] = 'user'
            ..['waitingSince'] = null;
        }
        return ok({'message': message, 'ticket': ticket});
    }
    return no('notFound');
  }
}
