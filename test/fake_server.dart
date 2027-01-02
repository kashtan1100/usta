import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/bookings.dart' as app;
import 'package:usta/data/call_socket.dart';
import 'package:usta/data/call_sounds.dart';
import 'package:usta/data/call_voice.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/city.dart';
import 'package:usta/data/chats.dart' as app_chats;
import 'package:usta/data/links.dart';
import 'package:usta/data/places.dart' as app_places;
import 'package:usta/data/schedule.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/staff/staff.dart' as app_staff;
import 'package:usta/data/staff/staff_support.dart';
import 'package:usta/data/support.dart' as app_support;
import 'package:usta/data/test_data.dart';
import 'package:usta/models/master.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/models/staff/staff_role.dart';
import 'package:usta/models/user_role.dart';

import 'fake_calls.dart';
import 'fake_staff.dart';
import 'fake_support.dart';

/// Сервер в памяти: отвечает как настоящий, но без сети и базы.
/// В каталоге мастера из `testMasters`.
class FakeServer {
  /// Подходит только этот код.
  static const code = '4817';

  final masters = [for (final master in testMasters) _masterJson(master)];

  /// Единственный аккаунт. null, пока никто не входил.
  Map<String, dynamic>? me;

  /// Какие способы входа подключены.
  Set<String> methods = {'phone', 'telegram', 'google'};

  /// Нет связи.
  bool offline = false;

  /// Код отказа на следующий запрос. Каталог, записи и чаты приложение
  /// обновляет само, поэтому они не в счёт.
  String? failWith;

  /// Что добавить к этому отказу.
  Map<String, Object> failDetails = const {};

  /// Фото, которые загрузили.
  final photos = <Uint8List>[];

  /// Имя фото, загруженного [number]-м.
  static String photoName(int number) => '$number'.padLeft(32, '0');

  /// Записи: и свои, и к вошедшему мастеру.
  final bookings = <Map<String, dynamic>>[];

  /// Переписки вошедшего человека, обе стороны.
  final chats = <FakeChat>[];

  /// Поддержка: обращения и ответы.
  final support = FakeSupport();

  /// Панель админа. Открыта, если в [me] есть `staff`.
  final staff = FakeStaff();

  /// Идущий звонок, как его видит вошедший. null, если звонка нет.
  Map<String, dynamic>? call;

  /// Чем сразу кончается новый звонок: `busy`, `offline`. null: звонит.
  String? callRefusal;

  /// Разрешён ли микрофон.
  bool hasMicrophone = true;

  /// Голос последнего звонка, соединение и звуки.
  FakeVoice? voice;
  FakeCallSocket? callSocket;
  final sounds = FakeSounds();
  int _nextCall = 1;

  /// Сообщение дошло, а ответ потерялся.
  bool loseAnswer = false;

  /// Избранное вошедшего человека, сначала новые.
  var favorites = <int>[];

  /// Места в аккаунте, сначала выбранное.
  var places = <Map<String, dynamic>>[];

  /// Код, который клиент называет мастеру.
  static const arrivalCode = '0482';

  /// Что повлияло на рейтинг вошедшего мастера, как в ответе сервера.
  final ratingEvents = <Map<String, dynamic>>[];

  /// Окна, занятые другими клиентами: «2027-01-05 9».
  final taken = <String>{};

  /// Сколько других клиентов просят окно: «2027-01-05 9».
  final wanted = <String, int>{};

  /// Расписание вошедшего мастера.
  Map<String, dynamic> schedule = {
    'hours': [
      for (var day = 0; day < 7; day++) [9, 12, 15, 18],
    ],
    'daysOff': <String>[],
  };

  /// Дни вошедшего мастера, занятые полностью.
  var fullDays = <String>[];

  /// Сколько заявок уйдёт в перенос, когда сохранят расписание.
  int moved = 0;

  /// Сколько запасных времён можно отметить.
  int spareMax = 60;

  /// Зона вошедшего мастера.
  Map<String, dynamic> zones = {
    'zones': <Object>[],
    'nearKm': 0,
    'onlyZone': false,
  };

  /// Дорога до мастера, как в ответе `/masters/<id>/travel`. Без уровня:
  /// зоны у мастера нет.
  Map<String, dynamic> travel = {
    'level': null,
    'negotiable': false,
    'distanceKm': null,
    'beyondKm': null,
    'suggestedPrice': null,
    'canPay': true,
  };

  /// Списание за проезд не проходит.
  bool failPayment = false;

  /// Надёжность вошедшего мастера, как в ответе `/me/reliability`.
  Map<String, dynamic> reliability = {
    'level': 'ok',
    'points': 0,
    'total': 6,
    'percent': 0,
    'days': 30,
    'pausedUntil': null,
    'nextPauseDays': 3,
    'next': {'level': 'warning', 'declines': 3},
    'levels': [
      {'level': 'warning', 'points': 2, 'percent': 30},
      {'level': 'lowered', 'points': 3, 'percent': 40},
      {'level': 'paused', 'points': 5, 'percent': 60},
    ],
    'acceptsOf10': 10,
    'items': <Object>[],
  };

  /// Заработок вошедшего мастера, как в ответе `/me/earnings`.
  Map<String, dynamic> earnings = {
    for (final key in ['earned', 'waiting'])
      key: {
        'amount': 0,
        'labor': 0,
        'materials': 0,
        'travel': 0,
        'fee': 0,
        'payout': 0,
      },
    'feeBps': 100,
    'canWithdraw': false,
    'items': <Object>[],
    'next': null,
  };

  /// Какие окна предложить вместо занятых. Не пусто: смете не хватает времени.
  List<Map<String, Object>> estimateSuggested = [];

  /// Мастер на паузе: свободных окон нет до этого времени.
  DateTime? pausedUntil;

  /// Почему новую заявку не принять: `masterPaused` или `unpaidWork`
  /// и что к этому добавить.
  ({String error, Map<String, Object> details})? blockBooking;

  /// Дорогу до мастера сейчас не узнать.
  bool failTravel = false;

  /// Что прислали с запросами на запись: цена, согласие.
  final bodies = <Map<String, dynamic>>[];

  /// Ссылки, которые приложение открыло.
  final opened = <Uri>[];

  /// Подключены, но только на компьютере с сервером.
  List<String> onComputer = [];

  /// Чем ответить вместо обычного: сбой, чужая программа на этом адресе.
  http.Response Function(http.Request request)? answerWith;

  /// Что запрашивали: «POST /auth/start».
  final requests = <String>[];

  int _nextPlace = 1;
  int _nextMessage = 1;
  String? _provider;
  String? _phone;

  /// Чистое приложение, подключённое к этому серверу. По умолчанию это клиент,
  /// который не входил. С [role] null: самый первый запуск.
  static Future<FakeServer> install({UserRole? role = UserRole.client}) async {
    final server = FakeServer();
    SharedPreferences.setMockInitialValues({'role': ?role?.name});
    api = Api(client: MockClient(server._answer), url: 'http://test');
    openCallSocket = () =>
        server.callSocket = FakeCallSocket((socket, message) {
          // Первым приходит ключ входа.
          if (message.containsKey('token')) {
            socket.emit({'type': 'ready', 'call': server.call});
          }
        });
    createCallVoice = () =>
        server.voice = FakeVoice(hasMicrophone: server.hasMicrophone);
    callSounds = server.sounds;
    calls.reset();
    openLink = (url) async {
      server.opened.add(url);
      return true;
    };
    catalog.reset();
    app.bookings.reset();
    await restart();
    app_chats.chats.reset();
    app_support.support.reset();
    app_staff.staff.reset();
    staffSupport.reset();
    return server;
  }

  /// День через [days] от сегодняшнего по Ташкенту.
  static DateTime day(int days) =>
      dayOf(DateTime.now()).add(Duration(days: days));

  /// Запись вошедшего человека, с [toMe] это заявка к нему.
  Map<String, dynamic> addBooking({
    bool toMe = false,
    int days = 1,
    int hour = 9,
    String status = 'pending',
    bool auto = false,
    int master = 3,
    Duration answer = const Duration(minutes: 42, seconds: 30),
    List<String>? actions,
    Map<String, dynamic> body = const {},
  }) {
    final start = windowStart(day(days), hour);
    final end = start.add(const Duration(hours: 3));
    String after(Duration time) => end.add(time).toIso8601String();
    final isAccepted = status == 'accepted';
    final hidden = toMe && _hidesAddress(status);
    final booking = {
      'id': bookings.length + 1,
      'side': toMe ? 'master' : 'client',
      'status': status,
      'autoAccepted': auto,
      'startsAt': start.toIso8601String(),
      'endsAt': end.toIso8601String(),
      'respondBy': DateTime.now().toUtc().add(answer).toIso8601String(),
      'task': 'Течёт кран на кухне',
      'photos': <String>[],
      'address': hidden ? '' : 'Чиланзар, дом 12',
      'point': hidden ? null : exactPoint,
      'area': hidden && const {'pending', 'moving'}.contains(status)
          ? {'lat': 41.28, 'lng': 69.2}
          : null,
      'masterId': toMe ? 999 : master,
      'masterName': toMe ? me!['name'] : testMasters[master].name,
      'clientId': toMe ? 5 : 999,
      'clientName': toMe ? 'Нигора' : '',
      'arrivalCode': !toMe && isAccepted ? arrivalCode : null,
      'work': null,
      // Какие кнопки показать, решает сервер. Без [actions] самое простое.
      'actions':
          actions ??
          [
            if (!toMe && (isAccepted || status == 'pending')) 'cancel',
            if (!toMe && status == 'pending') 'spare',
            if (!toMe && status == 'done') 'review',
            if (toMe && status == 'pending') ...['accept', 'decline'],
          ],
      'arrival': null,
      'arrivedAt': null,
      'finishedAt': status == 'done' ? after(Duration.zero) : null,
      'arriveFrom': isAccepted ? after(const Duration(hours: -4)) : null,
      'onTimeUntil': isAccepted ? after(const Duration(minutes: 15)) : null,
      'noShowFrom': isAccepted ? after(const Duration(minutes: 30)) : null,
      'disputeBy': status == 'no_show' ? after(const Duration(days: 2)) : null,
      'reviewBy': status == 'done' ? after(const Duration(days: 14)) : null,
      'dispute': null,
      'review': null,
      'turn': status == 'pending' ? 'master' : null,
      'travel': null,
      // Сметы ещё нет, но пределы для неё мастер уже знает.
      'estimate': toMe && (actions?.contains('estimate') ?? false)
          ? estimateJson(const [], toMe: true)
          : null,
      'acceptance': null,
      'closedReason': null,
      'bill': const {'working', 'done'}.contains(status) ? billJson() : null,
      'declineCost': toMe && status == 'pending' ? 1 : null,
      'declineLevel': toMe && status == 'pending' ? 'ok' : null,
      'declinePauseDays': null,
      'silence': toMe && status == 'pending'
          ? {'result': 'accepted', 'cost': 0, 'level': 'ok', 'pauseDays': null}
          : null,
      'windowEndsAt': end.toIso8601String(),
      'arriveAt': null,
      'rivals': 0,
      'move': null,
      'spares': <Object>[],
      'wantedAt': null,
      'movedFrom': null,
      'shiftUntil': null,
      'phone': isAccepted || status == 'working' ? '901112233' : null,
      ...body,
    };
    bookings.add(booking);
    return booking;
  }

  /// Запасные времена клиента: день от сегодня и час. Занятые в [taken]
  /// видны занятыми, первое свободное ближайшее.
  List<Map<String, dynamic>> sparesJson(List<(int, int)> times) =>
      _spares([for (final (days, hour) in times) windowStart(day(days), hour)]);

  List<Map<String, dynamic>> _spares(List<DateTime> times) {
    bool isFree(DateTime time) =>
        !taken.contains('${dayText(dayOf(time))} ${toTashkent(time).hour}');
    final best = times.where(isFree).firstOrNull;
    return [
      for (final time in times)
        {
          'startsAt': time.toIso8601String(),
          'endsAt': time.add(const Duration(hours: 3)).toIso8601String(),
          'free': isFree(time),
          'best': time == best,
        },
    ];
  }

  static List<DateTime> _spareTimes(Map<String, dynamic> booking) => [
    for (final spare in booking['spares'] as List)
      DateTime.parse(spare['startsAt'] as String),
  ];

  static DateTime _windowOf(dynamic json) => windowStart(
    DateTime.parse('${json['day']}T00:00:00Z'),
    (json['hour'] ?? json['hours'][0]) as int,
  );

  /// Мастер ставит запись на запасное время. Возвращает код отказа.
  String? _takeSpare(Map<String, dynamic> booking, Map<String, dynamic> body) {
    final start = _windowOf(body);
    final others = _spareTimes(booking);
    if (!others.remove(start)) return 'spareGone';
    if (taken.contains('${body['day']} ${body['hours'][0]}')) {
      booking['spares'] = _spares([...others, start]);
      return 'slotTaken';
    }
    final old = DateTime.parse('${booking['startsAt']}');
    booking.addAll({
      ..._visitJson(body),
      'windowEndsAt': start.add(const Duration(hours: 3)).toIso8601String(),
      'wantedAt': booking['wantedAt'] ?? old.toIso8601String(),
      'spares': _spares([old, ...others]),
    });
    return null;
  }

  /// Мастер переносит на запасное время: из переноса или принятую.
  String? _shift(Map<String, dynamic> booking, Map<String, dynamic> body) {
    final old = booking['startsAt'];
    final wasAccepted = booking['status'] == 'accepted';
    final error = _takeSpare(booking, body);
    if (error != null) return error;
    booking.addAll({
      'status': 'accepted',
      'turn': null,
      'move': null,
      'spares': <Object>[],
      if (wasAccepted) 'movedFrom': old,
      'shiftUntil': null,
      'actions': <String>[],
      'address': 'Чиланзар, дом 12',
      'point': exactPoint,
      'area': null,
    });
    return null;
  }

  /// Заявка, которой подбирают другое время: её окно отдали другому.
  /// [turn]: кого ждём. [options]: что предложил мастер, день от сегодня,
  /// час и свободно ли ещё.
  Map<String, dynamic> addMoving({
    bool toMe = false,
    int days = 1,
    int hour = 9,
    String turn = 'client',
    String reason = 'taken',
    bool silent = false,
    int roundsLeft = 2,
    List<(int, int, bool)> options = const [],
    List<(int, int)> suggested = const [(1, 12), (1, 15), (1, 18)],
    Map<String, dynamic> body = const {},
  }) {
    Map<String, Object> time(int days, int hour) {
      final start = windowStart(day(days), hour);
      return {
        'startsAt': start.toIso8601String(),
        'endsAt': start.add(const Duration(hours: 3)).toIso8601String(),
      };
    }

    final side = toMe ? 'master' : 'client';
    return addBooking(
      toMe: toMe,
      days: days,
      hour: hour,
      status: 'moving',
      body: {
        'turn': turn,
        'actions': toMe
            ? ['decline', if (turn == side) 'propose']
            : [
                'cancel',
                if (options.any((option) => option.$3)) 'take',
                'choose',
                'spare',
              ],
        'move': {
          'reason': reason,
          'silent': silent,
          'round': options.isEmpty ? 0 : 1,
          'roundsLeft': roundsLeft,
          'options': [
            for (final (index, (days, hour, free)) in options.indexed)
              {
                'id': index + 1,
                ...time(days, hour),
                'arriveAt': windowStart(day(days), hour + 1).toIso8601String(),
                'free': free,
              },
          ],
          'suggested': [
            if (toMe && turn == side)
              for (final (days, hour) in suggested) time(days, hour),
          ],
        },
        ...body,
      },
    );
  }

  /// Мастер или клиент решает, какое время взять. Возвращает код отказа.
  String? _move(
    Map<String, dynamic> booking,
    String action,
    Map<String, dynamic> body,
  ) {
    final move = booking['move'] as Map<String, dynamic>;
    void set(DateTime start, DateTime end) => booking.addAll({
      'startsAt': start.toIso8601String(),
      'endsAt': end.toIso8601String(),
      'windowEndsAt': start.add(const Duration(hours: 3)).toIso8601String(),
    });
    final price = booking['travel']?['price'] as int?;
    final isAgreed = booking['travel']?['agreed'] == true && price != 0;
    if (isAgreed && action != 'propose') {
      if (body['price'] != price) return 'priceChanged';
      if (body['agreeToPay'] != true) return 'agreeToPay';
    }
    switch (action) {
      case 'propose':
        final options = (body['options'] as List).cast<Map<String, dynamic>>();
        if (options.any(
          (o) => taken.contains('${o['day']} ${o['hours'][0]}'),
        )) {
          return 'slotTaken';
        }
        booking.addAll({
          'turn': 'client',
          'actions': ['decline'],
          'move': {
            ...move,
            'suggested': <Object>[],
            'options': [
              for (final (index, option) in options.indexed)
                {'id': index + 1, ..._visitJson(option), 'free': true},
            ],
          },
        });
      case 'take':
        final option = (move['options'] as List).firstWhere(
          (option) => option['id'] == body['optionId'],
        ) as Map<String, dynamic>;
        final start = DateTime.parse(option['startsAt'] as String);
        if (taken.contains(
          '${dayText(dayOf(start))} ${toTashkent(start).hour}',
        )) {
          option['free'] = false;
          return 'optionTaken';
        }
        set(start, DateTime.parse(option['endsAt'] as String));
        booking.addAll({
          'status': 'accepted',
          'arriveAt': option['arriveAt'],
          'turn': null,
          'move': null,
          'actions': ['cancel'],
          'arrivalCode': arrivalCode,
        });
      case 'choose':
        if (taken.contains('${body['day']} ${body['hour']}')) {
          return 'slotTaken';
        }
        final start = windowStart(
          DateTime.parse('${body['day']}T00:00:00Z'),
          body['hour'] as int,
        );
        set(start, start.add(const Duration(hours: 3)));
        booking.addAll({
          'status': 'pending',
          'turn': 'master',
          'move': null,
          'actions': ['cancel'],
        });
    }
    return null;
  }

  /// День, часы и час приезда из запроса мастера.
  static Map<String, Object?> _visitJson(Map<String, dynamic> body) {
    final date = DateTime.parse('${body['day']}T00:00:00Z');
    final hours = (body['hours'] as List).cast<int>();
    final arrive = (body['arriveAt'] as String?)?.split(':').map(int.parse);
    return {
      'startsAt': windowStart(date, hours.first).toIso8601String(),
      'endsAt': windowStart(date, hours.last + 3).toIso8601String(),
      'arriveAt': arrive == null
          ? null
          : windowStart(
              date,
              arrive.first,
            ).add(Duration(minutes: arrive.last)).toIso8601String(),
    };
  }

  /// `travel` записи: адрес за пределами зоны. [offers] начинает мастер,
  /// дальше цены называют по очереди.
  static Map<String, dynamic> travelJson({
    String level = 'outside',
    List<int> offers = const [],
    bool agreed = false,
    String? payment,
    DateTime? refundUntil,
    DateTime? refundAt,
  }) {
    final isNegotiable = level == 'outside' || level == 'unknown';
    final isOpen = isNegotiable && !agreed;
    final isUnknown = level == 'unknown';
    return {
      'level': level,
      'negotiable': isNegotiable,
      'distanceKm': isUnknown ? null : 20,
      'beyondKm': isUnknown ? null : (isNegotiable ? 12 : 0),
      'price': offers.lastOrNull ?? (agreed && isNegotiable ? 0 : null),
      'agreed': agreed,
      'offers': [
        for (final (index, price) in offers.indexed)
          {
            'side': index.isEven ? 'master' : 'client',
            'price': price,
            'at': DateTime.now().toUtc().toIso8601String(),
          },
      ],
      'offersLeft': isOpen ? 6 - offers.length : 0,
      'suggestedPrice': isOpen && !isUnknown ? 70000 : null,
      'minPrice': isOpen ? 10000 : null,
      'maxPrice': isOpen ? 500000 : null,
      'chargeOnAccept': isOpen && offers.isNotEmpty && offers.length.isEven,
      'payment': payment == null
          ? null
          : {
              'status': payment,
              'amount': offers.last,
              'paidAt': null,
              'settledAt': null,
              'isTest': true,
              'refundUntil': refundUntil?.toUtc().toIso8601String(),
              'refundAt': refundAt?.toUtc().toIso8601String(),
            },
    };
  }

  /// `bill` записи. [offers]: кто и сколько назвал по порядку,
  /// [payment]: состояние оплаты последней суммы или [amount].
  static Map<String, dynamic> billJson({
    List<(String side, int price)> offers = const [],
    bool accepted = false,
    String? payment,
    int? amount,
    bool toMe = false,
    bool overdue = false,
    String? problem,
  }) {
    final isOpen = payment == null || payment == 'failed';
    final last = offers.lastOrNull;
    final now = DateTime.now().toUtc();
    String after(int days) => now.add(Duration(days: days)).toIso8601String();
    final paid = amount ?? last?.$2 ?? 0;
    final isBack = payment == 'refunding' || payment == 'refunded';
    final fee = isBack ? 0 : (paid / 100).round();
    return {
      'price': last?.$2,
      'accepted': accepted,
      'turn': !isOpen || last == null
          ? null
          : (last.$1 == 'client' ? 'master' : 'client'),
      'offers': [
        for (final (index, (side, price)) in offers.indexed)
          {
            'side': side,
            'price': price,
            'accepted': accepted && index == offers.length - 1,
            'at': now.toIso8601String(),
          },
      ],
      'offersLeft': isOpen
          ? 3 - offers.where((offer) => offer.$1 == 'master').length
          : 0,
      'minPrice': isOpen ? 10000 : null,
      'maxPrice': isOpen ? 100000000 : null,
      'openUntil': isOpen && last == null ? after(14) : null,
      'payFrom': isOpen && last?.$1 == 'client' ? after(3) : null,
      'payBy': isOpen && last?.$1 == 'master' ? after(overdue ? -1 : 3) : null,
      'overdue': overdue,
      'payment': payment == null
          ? null
          : {
              'status': payment,
              'amount': paid,
              'labor': paid,
              'materials': 0,
              'returned': 0,
              'paidAt': isOpen ? null : now.toIso8601String(),
              'settledAt': null,
              'isTest': true,
              if (toMe) ...{'fee': fee, 'payout': isBack ? 0 : paid - fee},
            },
      'materials': 0,
      'problem': problem == null
          ? null
          : {'reason': problem, 'winner': null, 'openedBy': 'client'},
    };
  }

  /// Одна версия сметы или, с [number] больше 0, дополнения.
  static Map<String, dynamic> estimateItem({
    int id = 1,
    int number = 0,
    int version = 1,
    String status = 'offered',
    int minutes = 300,
    int? hourPrice = 80000,
    int labor = 400000,
    int materials = 150000,
    List<String> works = const ['Заменить смеситель'],
    String note = '',
    String? answer,
    String? payment,
    bool timeOk = true,
    bool toMe = false,
  }) {
    final now = DateTime.now().toUtc();
    final isOpen = const {'offered', 'change'}.contains(status);
    final end = now.add(Duration(minutes: minutes));
    final fee = (labor * 100 + 5000) ~/ 10000;
    return {
      'id': id,
      'kind': number == 0 ? 'main' : 'extra',
      'number': number,
      'version': version,
      'status': status,
      'pricing': hourPrice == null ? 'fixed' : 'hourly',
      'minutes': minutes,
      'hourPrice': hourPrice,
      'labor': labor,
      'materials': materials,
      'total': labor + materials,
      'works': works,
      'note': note,
      'at': now.toIso8601String(),
      'paying': payment == 'charging',
      'answerBy': isOpen
          ? now.add(const Duration(hours: 24)).toIso8601String()
          : null,
      'answer': answer,
      'answeredAt': null,
      'timeOk': isOpen ? timeOk : null,
      'suggested': null,
      'times': [
        {'startsAt': now.toIso8601String(), 'endsAt': end.toIso8601String()},
      ],
      'endsAt': end.toIso8601String(),
      'payment': payment == null
          ? null
          : {
              'status': payment,
              'amount': labor + materials,
              'labor': labor,
              'materials': materials,
              'returned': 0,
              'paidAt': payment == 'paid' ? now.toIso8601String() : null,
              'settledAt': null,
              'isTest': true,
              if (toMe) ...{'fee': fee, 'payout': labor + materials - fee},
            },
      if (toMe) ...{'fee': fee, 'payout': labor + materials - fee},
    };
  }

  /// `estimate` записи. [items]: все версии по порядку, из [estimateItem].
  static Map<String, dynamic> estimateJson(
    List<Map<String, dynamic>> items, {
    bool toMe = false,
  }) {
    final latest = {for (final item in items) item['number'] as int: item};
    final open = latest.values
        .where((item) => const {'offered', 'change'}.contains(item['status']))
        .firstOrNull;
    final agreed = [
      for (final item in latest.values)
        if (item['status'] == 'approved') item,
    ];
    int sum(String key) =>
        agreed.fold(0, (total, item) => total + (item[key] as int));
    return {
      'main': latest[0],
      'extras': [
        for (final MapEntry(:key, :value) in latest.entries)
          if (key > 0) value,
      ],
      'history': [
        for (final item in items)
          if (!latest.values.contains(item)) item,
      ],
      'openId': open?['id'],
      'turn': switch (open) {
        null => null,
        {'status': 'change'} || {'timeOk': false} => 'master',
        _ => 'client',
      },
      'versionsLeft': 5 - (open?['version'] as int? ?? 0),
      'extrasLeft': agreed.isEmpty ? 0 : 3 - (latest.length - 1),
      'approved': agreed.isEmpty
          ? null
          : {
              for (final key in ['labor', 'materials', 'total', 'minutes'])
                key: sum(key),
              'times': [for (final item in agreed) ...item['times'] as List],
              'endsAt': agreed.last['endsAt'],
            },
      'unfinished': false,
      'stopsAt': null,
      'limits': toMe
          ? {
              'hourPrice': 80000,
              'minHourPrice': 5000,
              'maxHourPrice': 10000000,
              'minTotal': 10000,
              'maxTotal': 100000000,
              'stepMinutes': 30,
              'maxMinutes': 12000,
              'maxWorks': 20,
            }
          : null,
    };
  }

  /// Считает форму сметы, как сервер.
  Map<String, dynamic> _quote(Map<String, dynamic> body) {
    final isHourly = body['pricing'] == 'hourly';
    final minutes = body['minutes'] as int;
    final hourPrice = isHourly ? body['hourPrice'] as int? ?? 80000 : null;
    final item = estimateItem(
      minutes: minutes,
      hourPrice: hourPrice,
      labor: isHourly
          ? (hourPrice! * minutes + 30) ~/ 60
          : body['labor'] as int,
      materials: body['materials'] as int? ?? 0,
      toMe: true,
    );
    final isOk = estimateSuggested.isEmpty || body['times'] != null;
    return {
      for (final key in [
        'labor', 'materials', 'total', 'fee', 'payout', //
        'hourPrice', 'times', 'endsAt',
      ])
        key: item[key],
      'timeOk': isOk,
      'missingMinutes': 0,
      'suggested': isOk ? null : estimateSuggested,
    };
  }

  /// Смета, дополнение и ответ на них. Возвращает код отказа.
  String? _estimate(
    Map<String, dynamic> booking,
    String action,
    Map<String, dynamic> body,
  ) {
    final toMe = booking['side'] == 'master';
    final old = booking['estimate'] as Map<String, dynamic>?;
    final items = <Map<String, dynamic>>[
      if (old != null)
        for (final item in [
          ...old['history'] as List,
          ?old['main'],
          ...old['extras'] as List,
        ])
          item as Map<String, dynamic>,
    ];
    final open = items
        .where((item) => item['id'] == old?['openId'])
        .firstOrNull;
    void save(List<String> actions) {
      booking['estimate'] = estimateJson(items, toMe: toMe);
      booking['actions'] = actions;
    }

    if (action == 'estimate' || action == 'extra') {
      final quote = _quote(body);
      if (quote['timeOk'] != true) return 'timeBusy';
      open?['status'] = 'replaced';
      items.add(
        estimateItem(
          id: items.length + 1,
          number:
              open?['number'] as int? ??
              (action == 'extra' ? (items.last['number'] as int) + 1 : 0),
          version: (open?['version'] as int? ?? 0) + 1,
          minutes: body['minutes'] as int,
          hourPrice: quote['hourPrice'] as int?,
          labor: quote['labor'] as int,
          materials: quote['materials'] as int,
          works: (body['works'] as List).cast<String>(),
          note: body['note'] as String? ?? '',
          toMe: true,
        ),
      );
      save(['finish', action]);
      return null;
    }
    if (open == null) return 'bookingChanged';
    if (body['estimateId'] != open['id']) return 'estimateChanged';
    final isMain = open['number'] == 0;
    switch (action) {
      case 'estimate-accept':
        if (body['total'] != open['total']) return 'priceChanged';
        if (body['agreeToPay'] != true) return 'agreeToPayWork';
        final paid = estimateItem(
          labor: open['labor'] as int,
          materials: open['materials'] as int,
          payment: failPayment ? 'failed' : 'paid',
        )['payment'];
        open['payment'] = paid;
        if (failPayment) return null;
        open.addAll({'status': 'approved', 'answerBy': null, 'timeOk': null});
        save(['finish', 'work-problem']);
        final agreed = booking['estimate']['approved'];
        booking['bill'] = billJson(
          payment: 'paid',
          amount: agreed['total'] as int,
        );
        (booking['bill']['payment'] as Map<String, dynamic>).addAll({
          'labor': agreed['labor'],
          'materials': agreed['materials'],
        });
      case 'estimate-change':
        open.addAll({'status': 'change', 'answer': body['comment']});
        save(['finish', 'estimate-accept', 'estimate-decline']);
      case 'estimate-decline':
        open.addAll({'status': 'declined', 'answer': body['comment']});
        save(isMain ? [] : ['finish', 'work-problem']);
        if (isMain) {
          booking.addAll({
            'status': 'closed',
            'closedReason': 'estimateDeclined',
            'bill': null,
          });
        }
    }
    return null;
  }

  static Map<String, Object?> _accepted(String? by) {
    final now = DateTime.now().toUtc();
    return {
      'state': by == null ? 'waiting' : 'accepted',
      'acceptBy': by == null
          ? now.add(const Duration(hours: 24)).toIso8601String()
          : null,
      'at': by == null ? null : now.toIso8601String(),
      'by': by,
    };
  }

  /// Оплата работы: цена, согласие, списание и проблема. Возвращает код отказа.
  String? _work(
    Map<String, dynamic> booking,
    String action,
    Map<String, dynamic> body,
  ) {
    final side = booking['side'] as String;
    final toMe = side == 'master';
    final old = booking['bill'] as Map<String, dynamic>?;
    if (old == null) return 'bookingChanged';
    final offers = [
      for (final offer in old['offers'] as List)
        (offer['side'] as String, offer['price'] as int),
    ];
    final isDone = booking['status'] == 'done';
    if (action == 'work-problem') {
      booking['bill'] = billJson(
        offers: offers,
        payment: 'disputed',
        amount: old['payment']['amount'] as int,
        problem: body['reason'] as String,
      );
      booking['actions'] = [if (!isDone) 'finish'];
      return null;
    }
    final price = body['price'] as int;
    if (price < 10000 || price > 100000000) return 'workPrice';
    if (!toMe && body['agreeToPay'] != true) return 'agreeToPayWork';
    if (action == 'work-offer') {
      booking['bill'] = billJson(offers: [...offers, (side, price)]);
      booking['actions'] = [if (!isDone) 'finish', if (toMe) 'work-offer'];
      return null;
    }
    if (offers.isNotEmpty && price != offers.last.$2) return 'priceChanged';
    final status = failPayment ? 'failed' : (isDone ? 'released' : 'paid');
    booking['bill'] = billJson(
      offers: [...offers, if (action == 'work-accept') ('master', price)],
      accepted: action == 'work-accept',
      payment: status,
      amount: price,
      toMe: toMe,
    );
    booking['actions'] = [
      if (!isDone) 'finish',
      if (!toMe) ...[
        if (failPayment) 'work-pay' else isDone ? 'review' : 'work-problem',
      ],
    ];
    if (isDone && !failPayment) {
      booking['reviewBy'] = DateTime.now()
          .toUtc()
          .add(const Duration(days: 14))
          .toIso8601String();
    }
    return null;
  }

  /// Ответ в договоре о проезде: цена, согласие или повтор оплаты.
  /// Возвращает код отказа.
  String? _deal(
    Map<String, dynamic> booking,
    String action,
    Map<String, dynamic> body,
  ) {
    final side = booking['side'] as String;
    final old = booking['travel'] as Map<String, dynamic>;
    final level = old['level'] as String;
    final offers = [
      for (final offer in old['offers'] as List) offer['price'] as int,
    ];
    if (action != 'pay' && booking['turn'] != side) return 'notYourTurn';
    if (action == 'offer') {
      final price = body['price'] as int;
      if (price < 10000 || price > 500000) return 'travelPrice';
      if (offers.length == 6) return 'offersLimit';
      if (side == 'client' && body['agreeToPay'] != true) return 'agreeToPay';
      booking.addAll({
        'travel': travelJson(level: level, offers: [...offers, price]),
        'turn': side == 'client' ? 'master' : 'client',
        'actions': [side == 'client' ? 'cancel' : 'decline'],
      });
      return null;
    }
    if (action == 'accept' &&
        offers.isNotEmpty &&
        body['price'] != offers.last) {
      return 'priceChanged';
    }
    final isFailed = offers.isNotEmpty && failPayment;
    booking.addAll({
      'travel': travelJson(
        level: level,
        offers: offers,
        agreed: true,
        payment: offers.isEmpty ? null : (isFailed ? 'failed' : 'paid'),
      ),
      'status': isFailed ? 'pending' : 'accepted',
      'turn': isFailed ? 'client' : null,
      'actions': [
        if (side == 'client') ...[if (isFailed) 'pay', 'cancel'],
      ],
    });
    if (side == 'master' && !isFailed) {
      booking.addAll({
        'address': 'Чиланзар, дом 12',
        'point': exactPoint,
        'area': null,
      });
    }
    return null;
  }

  /// Переписка с мастером [id], с [toMe] с клиентом.
  FakeChat addChat({
    bool toMe = false,
    int id = 3,
    String? name,
    Map<String, dynamic>? work,
  }) {
    final chat = FakeChat(
      toMe: toMe,
      id: id,
      name: name ?? (toMe ? 'Нигора' : testMasters[id].name),
      work: work,
    );
    chats.add(chat);
    return chat;
  }

  /// Сообщение в переписке. С [mine] его отправил вошедший человек.
  Map<String, dynamic> addMessage(
    FakeChat chat,
    String text, {
    bool mine = false,
    String? photo,
    String? key,
    DateTime? at,
    Map<String, dynamic>? call,
  }) {
    final message = {
      'id': _nextMessage++,
      'mine': mine,
      'text': text,
      'photo': photo,
      'call': call,
      'at': (at ?? DateTime.now()).toUtc().toIso8601String(),
      'key': key,
    };
    chat.messages.add(message);
    return message;
  }

  Map<String, dynamic> _newCall({
    required bool toMe,
    required int id,
    required bool outgoing,
  }) => call = {
    'id': _nextCall++,
    'state': 'ringing',
    'status': null,
    'lost': false,
    'outgoing': outgoing,
    'side': toMe ? 'master' : 'client',
    'peerId': id,
    'peerName': toMe ? 'Нигора' : testMasters[id].name,
    'ice': <Object>[],
  };

  /// Вошедшему звонят: мастер [id] или, с [toMe], клиент.
  void ring({bool toMe = false, int id = 3}) {
    _newCall(toMe: toMe, id: id, outgoing: false);
    callSocket!.emit({'type': 'call', 'call': call});
  }

  /// Со звонком что-то случилось. [status]: он закончился.
  void changeCall(String state, {String? status, bool lost = false}) {
    final changed = {...call!, 'state': state, 'status': status, 'lost': lost};
    call = status == null ? changed : null;
    callSocket!.emit({'type': 'call', 'call': changed});
  }

  /// Три переписки клиента: два непрочитанных у Алишера, рисунок у Бахтиёра
  /// и вчерашняя с Дильшодом. С Жасуром нет.
  void addClientChats() {
    final now = DateTime.now();
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
    final yesterday = DateTime(now.year, now.month, now.day - 1, 18, 5);

    final dilshod = addChat(id: testMasters[2].id);
    addMessage(dilshod, 'Когда посмотрите душевую?', mine: true, at: yesterday);
    addMessage(dilshod, 'Позвоните, обсудим.', at: yesterday);
    dilshod.read = dilshod.lastId;

    final bakhtiyor = addChat(id: testMasters[1].id);
    addMessage(bakhtiyor, 'Как дела со щитком?', mine: true, at: ago(9));
    addMessage(bakhtiyor, '', photo: 'panel', at: ago(8));
    addMessage(bakhtiyor, 'Щиток готов, фото отправил', at: ago(7));
    bakhtiyor.read = bakhtiyor.lastId;

    final alisher = addChat(
      id: testMasters[0].id,
      work: _works(testMasters[0].id).first,
    );
    addMessage(alisher, 'Хочу такую же ванную', mine: true, at: ago(6));
    addMessage(alisher, '', mine: true, photo: 'before', at: ago(5));
    addMessage(alisher, 'Сделаю. Трубы лучше поменять сразу.', at: ago(4));
    addMessage(alisher, 'Приеду на замер, это бесплатно.', at: ago(3));
  }

  /// Где живёт клиент из [addBooking].
  static const exactPoint = {'lat': 41.2756, 'lng': 69.2034};

  /// Мастеру адрес виден, только пока он к клиенту едет или уже был.
  static bool _hidesAddress(String status) => const {
    'pending', 'moving', 'declined', 'cancelled', 'expired', //
  }.contains(status);

  /// Приложение закрыли и открыли: в памяти ничего, на устройстве всё.
  static Future<void> restart() async {
    app_places.places.reset();
    session.reset();
    await session.restore();
    await homeCity.restore();
    await app_places.places.restore();
  }

  /// Уже вошёл этот человек, с [form] он мастер.
  Future<void> signIn({
    MasterForm? form,
    UserRole? role,
    StaffRole? staff,
  }) async {
    me = {
      'id': 999,
      'role': (role ?? (form == null ? UserRole.client : UserRole.master)).name,
      'name': form?.fullName ?? '',
      'staff': ?staff?.name,
      'identities': [
        {'provider': 'phone', 'display': '901234567'},
      ],
      'master': form == null
          ? null
          : _newMaster({
              'fullName': form.fullName,
              'trades': [for (final trade in form.trades) trade.name],
              'otherTrade': form.otherTrade,
              'experience': form.experience!.name,
              'districts': form.districts,
              'lat': form.point?.latitude,
              'lng': form.point?.longitude,
              'priceFrom': form.priceFrom,
            }),
    };
    SharedPreferences.setMockInitialValues({
      'role': me!['role'] as String,
      'token': 'token',
      'account': jsonEncode(me),
    });
    await restart();
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add('${request.method} ${request.url.path}');
    if (offline) throw http.ClientException('нет связи');
    if (answerWith case final answer?) return answer(request);
    final isFile = request.url.path == '/files';
    final body = isFile || request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final isBackground =
        const {'GET /masters', 'GET /bookings'}.contains(requests.last) ||
        requests.last.startsWith('GET /chats') ||
        requests.last.startsWith('GET /support') ||
        requests.last.startsWith('GET /staff') ||
        RegExp(r'^GET /bookings/\d+/slots$').hasMatch(requests.last);
    final signedIn = request.headers['authorization'] == 'Bearer token';
    var error = isBackground ? null : failWith;
    if (error != null) failWith = null;

    Object? result;
    // Что ещё сервер добавляет к отказу.
    var details = error == null ? const <String, Object>{} : failDetails;
    if (error != null) failDetails = const {};
    final query = request.url.queryParameters;
    switch (requests.last) {
      case _ when error != null:
        break;
      // Доступ закрыт: остались только свой аккаунт и поддержка.
      case final path
          when (me?['blocked']) != null &&
              signedIn &&
              !path.contains(' /support') &&
              path != 'GET /me' &&
              path != 'POST /auth/signout' &&
              query['kind'] != 'support':
        error = 'blocked';
      case final path when signedIn && path.contains(' /staff/'):
        final answer = staff.answer(request.method, request.url, body, me!);
        result = answer.result;
        error = answer.error;
        details = answer.details;
        if (staff.loseAnswer && request.method == 'POST') {
          staff.loseAnswer = false;
          throw http.ClientException('нет связи');
        }
      case final path when signedIn && path.contains(' /support/'):
        result = support.answer(request.method, request.url, body, bookings);
        if (result == null) error = 'notFound';
      case 'GET /masters':
        final own = me?['master'] as Map<String, dynamic>?;
        result = [
          ...masters,
          if (own != null && (own['works'] as List).isNotEmpty) own,
        ];
      case 'GET /auth/methods':
        result = {
          for (final name in ['phone', 'telegram', 'google'])
            name: methods.contains(name),
          'onComputer': onComputer,
        };
      case 'POST /auth/start':
        _provider = body['provider'] as String;
        _phone = body['phone'] as String?;
        result = {
          'loginId': 'login',
          if (_provider == 'phone') ...{'wait': 60, 'devCode': code},
          if (_provider == 'telegram') 'url': 'https://t.me/usta?start=1',
          if (_provider == 'google') 'url': 'https://accounts.google.com/',
        };
      case 'POST /auth/verify' || 'POST /auth/link' when body['code'] != code:
        error = 'wrongCode';
      case 'POST /auth/verify':
        me ??= {
          'id': 999,
          'role': 'client',
          'name': _provider == 'phone' ? '' : 'Лола',
          'identities': [_identity()],
          'master': null,
        };
        me!['role'] = body['role'] ?? me!['role'];
        result = {'token': 'token', 'me': me};
      case 'POST /auth/signout':
        result = {'ok': true};
      case final path when path.endsWith('/slots'):
        result = {
          'from': dayText(day(0)),
          'to': dayText(day(60)),
          'pausedUntil': pausedUntil?.toUtc().toIso8601String(),
          'answerBy': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 1))
              .toIso8601String(),
          'days': _windows(taken: false),
          'busy': _windows(taken: true),
          'spareMax': spareMax,
          'wanted': [
            for (final MapEntry(key: window, value: count) in wanted.entries)
              {
                'day': window.split(' ').first,
                'hour': int.parse(window.split(' ').last),
                'count': count,
              },
          ],
        };
      case final path when path.endsWith('/travel'):
        if (failTravel) {
          error = 'server';
        } else {
          result = travel;
        }
      case final path when path.endsWith('/reviews'):
        final id = int.parse(request.url.path.split('/')[2]);
        final all = [
          for (final master in masters)
            if (master['id'] == id) ...master['reviews'] as List,
        ];
        result = {
          'items': [
            for (final review in all)
              if (query['stars'] == null ||
                  '${review['stars']}' == query['stars'])
                review,
          ],
          'next': null,
          'byStars': {
            for (final stars in {for (final review in all) review['stars']})
              '$stars': all.where((r) => r['stars'] == stars).length,
          },
        };
      case final path when RegExp(r'^GET /masters/\d+$').hasMatch(path):
        result = masters.firstWhere(
          (master) => path.endsWith('/${master['id']}'),
        );
      case _ when !signedIn:
        error = 'unauthorized';
      case 'POST /auth/link':
        (me!['identities'] as List).add(_identity());
        result = me;
      case 'GET /me':
        result = me;
      case 'PATCH /me':
        result = me!..addAll(body);
      case 'POST /files':
        photos.add(request.bodyBytes);
        result = {'file': photoName(photos.length)};
      case 'PUT /me/avatar' || 'DELETE /me/avatar':
        final avatar =
            body['file'] ??
            switch (body['preset']) {
              null => null,
              final preset => 'preset/$preset',
            };
        me!['avatar'] = avatar;
        me!['master']?['avatar'] = avatar;
        result = me;
      case 'PUT /me/master':
        result = me!
          ..['master'] = {
            ..._newMaster(body),
            'avatar': me!['avatar'],
            'works': me!['master']?['works'] ?? <Object>[],
          };
      case 'POST /me/works':
        final works = me!['master']['works'] as List;
        works.insert(0, {...body, 'id': works.length + 1, 'place': null});
        result = me;
      case 'GET /bookings':
        result = bookings;
      case 'GET /bookings/month':
        final month = [
          for (final booking in _side(query['side']!))
            if (dayText(dayOf(DateTime.parse(booking['startsAt'] as String)))
                .startsWith(query['month']!))
              booking,
        ];
        result = {'items': month, 'first': null, 'last': null};
      case 'GET /bookings/history':
        // По две на странице, чтобы было что листать.
        final closed = [
          for (final booking in _side(query['side']!))
            if (query['done'] == 'true'
                ? booking['status'] == 'done'
                : !const {
                    'pending',
                    'moving',
                    'accepted',
                    'working',
                  }.contains(booking['status']))
              booking,
        ]..sort((a, b) => '${b['startsAt']}'.compareTo('${a['startsAt']}'));
        final from = query['before'] == null
            ? 0
            : closed.indexWhere((b) => '${b['id']}' == query['before']) + 1;
        final items = closed.skip(from).take(2).toList();
        result = {
          'items': items,
          'next': closed.length > from + 2 ? items.last['id'] : null,
        };
      case 'GET /chats':
        final limit = int.parse(query['limit']!);
        final shown = <FakeChat>[];
        final more = <String, bool>{};
        final unread = <String, int>{};
        for (final toMe in [false, true]) {
          final side = [
            for (final chat in chats)
              if (chat.toMe == toMe && chat.messages.isNotEmpty) chat,
          ]..sort((a, b) => b.lastId.compareTo(a.lastId));
          shown.addAll(side.take(limit));
          final name = toMe ? 'master' : 'client';
          more[name] = side.length > limit;
          unread[name] = side.fold(0, (sum, chat) => sum + chat.unread);
        }
        result = {
          'items': [for (final chat in shown) chat.toJson()],
          'more': more,
          'unread': unread,
        };
      case 'POST /calls':
        _newCall(
          toMe: body['peer'] == 'client',
          id: body['id'] as int,
          outgoing: true,
        );
        result = {...call!};
        if (callRefusal case final status?) {
          result = {...call!, 'state': 'ended', 'status': status};
          call = null;
        }
      case final path when path.endsWith('/accept') && path.contains('/calls/'):
        if (call == null) {
          error = 'callEnded';
          break;
        }
        result = call = {...call!, 'state': 'connecting'};
      case final path when path.endsWith('/end') && path.contains('/calls/'):
        call = null;
        result = {'ok': true};
      case final path when path.contains(' /chats/'):
        final [_, _, peer, id, action] = request.url.path.split('/');
        final toMe = peer == 'client';
        final found = chats
            .where((chat) => chat.toMe == toMe && chat.id == int.parse(id))
            .firstOrNull;
        if (action == 'read') {
          found!.read = body['upTo'] as int;
          result = {'ok': true};
        } else if (request.method == 'POST') {
          final chat = found ?? addChat(toMe: toMe, id: int.parse(id));
          final work = _works(chat.id)
              .where((work) => work['id'] == body['workId'])
              .firstOrNull;
          if (work != null) chat.work = work;
          final message =
              chat.messages
                  .where((message) => message['key'] == body['key'])
                  .firstOrNull ??
              addMessage(
                chat,
                body['text'] as String? ?? '',
                mine: true,
                photo: body['photo'] as String?,
                key: body['key'] as String,
              );
          if (loseAnswer) throw http.ClientException('ответ потерялся');
          result = {'chat': chat.toJson(), 'message': message};
        } else {
          final before = int.tryParse(query['before'] ?? '');
          final after = int.tryParse(query['after'] ?? '');
          final all = [
            for (final message in found?.messages ?? const [])
              if ((message['id'] as int) < (before ?? 1 << 30) &&
                  (message['id'] as int) > (after ?? 0))
                message,
          ];
          final hasMore = all.length > 20;
          final items = after == null
              ? all.skip(hasMore ? all.length - 20 : 0).toList()
              : all.take(20).toList();
          result = {
            'chat': found == null || found.messages.isEmpty
                ? null
                : found.toJson(),
            'items': items,
            'next': !hasMore
                ? null
                : (after == null ? items.first : items.last)['id'],
          };
        }
      case 'GET /me/rating':
        result = {'items': ratingEvents, 'next': null};
      case 'GET /me/reliability':
        result = reliability;
      case 'GET /me/earnings':
        result = earnings;
      case final path when RegExp(r'^GET /bookings/\d+$').hasMatch(path):
        result = bookings[int.parse(path.split('/').last) - 1];
      case 'POST /bookings' when blockBooking != null:
        error = blockBooking!.error;
        details = blockBooking!.details;
      case 'POST /bookings':
        final start = '${body['day']} ${body['hour']}';
        if (taken.contains(start)) {
          error = 'slotTaken';
          break;
        }
        final work = _works(body['masterId'] as int)
            .where((work) => work['id'] == body['workId'])
            .firstOrNull;
        result = addBooking(
          master: body['masterId'] as int,
          days: DateTime.parse('${body['day']}T00:00:00Z')
              .difference(day(0))
              .inDays,
          hour: body['hour'] as int,
          body: {
            'task': body['task'],
            'address': body['address'],
            'point': _point(body),
            'photos': body['photos'],
            'spares': _spares([
              for (final time in body['spare'] as List? ?? const [])
                _windowOf(time),
            ]),
            'work': work,
            if (travel['negotiable'] == true)
              'travel': travelJson(level: travel['level'] as String),
          },
        );
      case 'GET /me/favorites':
        result = favorites;
      case final path when path.contains(' /me/favorites/'):
        final id = int.parse(path.split('/').last);
        favorites = [
          if (request.method == 'PUT') id,
          for (final other in favorites)
            if (other != id) other,
        ];
        result = favorites;
      case 'GET /me/places':
        result = places;
      case 'POST /me/places':
        places = [
          {...body, 'id': _nextPlace++},
          ...places,
        ];
        result = places;
      case final path when path.contains(' /me/places/'):
        final id = int.parse(path.split('/')[3]);
        final place = places.where((place) => place['id'] == id).firstOrNull;
        if (place == null) {
          error = 'notFound';
          break;
        }
        final others = places.where((place) => place['id'] != id);
        places = switch (request.method) {
          'DELETE' => [...others],
          'POST' => [place, ...others],
          _ => [
            for (final other in places)
              if (other['id'] == id) {...body, 'id': id} else other,
          ],
        };
        result = places;
      case 'GET /me/zones':
        result = _zones();
      case 'PUT /me/zones':
        // Центр хранится округлённым, как на сервере.
        double round(dynamic degrees) => ((degrees as num) * 100).round() / 100;
        zones = {
          'zones': [
            for (final zone in body['zones'] as List)
              {
                'lat': round(zone['lat']),
                'lng': round(zone['lng']),
                'radiusKm': zone['radiusKm'],
              },
          ],
          'nearKm': body['nearKm'],
          'onlyZone': body['onlyZone'],
        };
        (me!['master'] as Map<String, dynamic>).addAll(zones);
        result = _zones();
      case 'GET /me/schedule':
        result = _schedule();
      case 'PUT /me/schedule':
        schedule = body;
        result = {..._schedule(), 'moved': moved};
      case final path when path.startsWith('POST /bookings/'):
        final [_, _, id, action] = request.url.path.split('/');
        final booking = bookings[int.parse(id) - 1];
        bodies.add(body);
        final isDeal = booking['travel']?['negotiable'] == true;
        if (action == 'spare') {
          final times = [
            for (final time in body['times'] as List) _windowOf(time),
          ];
          booking['spares'] = _spares(times);
          result = booking;
          break;
        }
        if (action == 'shift') {
          error = _shift(booking, body);
          result = booking;
          break;
        }
        if (body['hours'] != null && body['day'] != null) {
          error = _takeSpare(booking, body);
          if (error != null) break;
        } else if (action == 'accept' && body['hours'] != null) {
          final visit = _visitJson({
            ...body,
            'day': dayText(dayOf(DateTime.parse('${booking['startsAt']}'))),
          });
          booking.addAll({
            'endsAt': visit['endsAt'],
            'arriveAt': visit['arriveAt'],
          });
        }
        if (isDeal && const {'accept', 'offer', 'pay'}.contains(action)) {
          error = _deal(booking, action, body);
          if (error == 'travelPrice') details = {'min': 10000, 'max': 500000};
          result = booking;
          break;
        }
        if (const {'propose', 'take', 'choose'}.contains(action)) {
          error = _move(booking, action, body);
          if (error == 'optionTaken') {
            final options = booking['move']['options'] as List;
            final left = options.where((o) => o['free'] == true).length;
            details = {'left': left};
            (booking['actions'] as List).removeWhere(
              (action) => action == 'take' && left == 0,
            );
          }
          result = booking;
          break;
        }
        if (action == 'estimate-draft') {
          result = _quote(body);
          break;
        }
        if (action == 'extra' || action.startsWith('estimate')) {
          error = _estimate(booking, action, body);
          if (error == 'timeBusy') details = {'suggested': estimateSuggested};
          result = booking;
          break;
        }
        if (action == 'accept-work') {
          (booking['bill']['payment'] as Map)['status'] = 'released';
          booking.addAll({
            'acceptance': _accepted('client'),
            'actions': ['review'],
            'reviewBy': DateTime.now()
                .toUtc()
                .add(const Duration(days: 14))
                .toIso8601String(),
          });
          result = booking;
          break;
        }
        if (action.startsWith('work-')) {
          error = _work(booking, action, body);
          if (error == 'workPrice') {
            details = {'min': 10000, 'max': 100000000};
          }
          result = booking;
          break;
        }
        if (action == 'arrive' && body['code'] != arrivalCode) {
          error = 'wrongArrivalCode';
          details = {'left': 4};
          break;
        }
        final toMe = booking['side'] == 'master';
        final now = DateTime.now().toUtc().toIso8601String();
        booking['status'] =
            const {
              'accept': 'accepted',
              'decline': 'declined',
              'cancel': 'cancelled',
              'arrive': 'working',
              'finish': 'done',
              'no-show': 'no_show',
            }[action] ??
            booking['status'];
        booking['arrivalCode'] = null;
        booking['turn'] = null;
        // Отменили: деньги возвращаем, если срок не вышел.
        final payment = booking['travel']?['payment'] as Map<String, dynamic>?;
        if (action == 'cancel' && payment?['status'] == 'paid') {
          final until = payment!['refundUntil'] as String?;
          final isRefund =
              until != null && DateTime.parse(until).isAfter(DateTime.now());
          payment.addAll({
            'status': isRefund ? 'refunded' : 'released',
            'refundUntil': null,
          });
        }
        if (toMe) {
          final hidden = _hidesAddress(booking['status'] as String);
          booking.addAll({
            'address': hidden ? '' : 'Чиланзар, дом 12',
            'point': hidden ? null : exactPoint,
            'area': null,
          });
        }
        // Отзыв сервер разрешает только после оплаты работы.
        final bill = booking['bill'] as Map<String, dynamic>?;
        final isPaid = bill?['payment']?['status'] == 'paid';
        // Закончил мастер: клиент ещё должен принять работу.
        if (action == 'finish' && isPaid) {
          if (!toMe) (bill!['payment'] as Map)['status'] = 'released';
          booking['acceptance'] = _accepted(toMe ? null : 'client');
        }
        booking['actions'] = [
          if (action == 'arrive') ...['finish', 'estimate'],
          if (action == 'finish' && !isPaid)
            ...toMe
                ? ['work-offer']
                // Цены нет: клиент вводит свою сумму.
                : ['work-pay', if (bill?['price'] == null) 'work-own'],
          if (action == 'finish' && isPaid && !toMe) 'review',
        ];
        booking.addAll({
          'declineCost': null,
          'declineLevel': null,
          'declinePauseDays': null,
          'silence': null,
        });
        switch (action) {
          case 'arrive':
            booking.addAll({
              'arrival': 'on_time',
              'arrivedAt': now,
              'estimate': estimateJson(const [], toMe: true),
              'bill': billJson(),
            });
          case 'finish':
            booking.addAll({
              'finishedAt': now,
              'reviewBy': isPaid && !toMe ? now : null,
              'bill': bill ?? billJson(),
            });
          case 'dispute':
            booking['dispute'] = {'reason': body['reason'], 'winner': null};
          case 'review':
            final review = {...body, 'author': me!['name'], 'at': now};
            booking['review'] = review;
            final master = masters.firstWhere(
              (master) => master['id'] == booking['masterId'],
            );
            master['reviewsCount'] = (master['reviewsCount'] as int) + 1;
            master['rating'] = 4.2;
            (master['reviews'] as List).insert(0, review);
        }
        result = booking;
      default:
        error = 'notFound';
    }
    return http.Response.bytes(
      utf8.encode(
        jsonEncode(
          error == null
              ? result
              : {
                  'error': error,
                  if (error == 'unauthorized') 'session': 'none',
                  ...details,
                },
        ),
      ),
      switch (error) {
        null => 200,
        'unauthorized' => 401,
        _ => 400,
      },
    );
  }

  Map<String, dynamic> _schedule() => {
    ...schedule,
    'from': dayText(day(0)),
    'to': dayText(day(60)),
    'bookedDays': [
      for (final booking in bookings)
        if (booking['side'] == 'master' && booking['status'] == 'accepted')
          dayText(dayOf(DateTime.parse(booking['startsAt'] as String))),
    ],
    'fullDays': fullDays,
    'waiting': [
      for (final booking in bookings)
        if (booking['side'] == 'master' && booking['status'] == 'pending')
          {
            'day': dayText(
              dayOf(DateTime.parse(booking['startsAt'] as String)),
            ),
            'hour': toTashkent(DateTime.parse(booking['startsAt'] as String))
                .hour,
            'count': 1,
          },
    ],
  };

  /// Свободные или занятые окна по дням, дней без них нет.
  List<Map<String, Object>> _windows({required bool taken}) => [
    for (var i = 1; i <= (pausedUntil == null ? 60 : 0); i++)
      if ([
            for (final hour in windowHours)
              if (this.taken.contains('${dayText(day(i))} $hour') == taken)
                hour,
          ]
          case final hours when hours.isNotEmpty)
        {'day': dayText(day(i)), 'hours': hours},
  ];

  Map<String, dynamic> _zones() => {
    ...zones,
    'limits': {'zones': 5, 'minKm': 1, 'maxKm': 100, 'nearMaxKm': 50},
  };

  Iterable<Map<String, dynamic>> _side(String side) =>
      bookings.where((booking) => booking['side'] == side);

  List<Map<String, dynamic>> _works(int master) => [
    for (final json in masters)
      if (json['id'] == master)
        ...(json['works'] as List).cast<Map<String, dynamic>>(),
  ];

  Map<String, dynamic> _identity() => {
    'provider': _provider,
    'display': _phone ?? '$_provider@example.com',
  };

  static Map<String, dynamic>? _point(Map<String, dynamic> json) =>
      json['lat'] == null ? null : {'lat': json['lat'], 'lng': json['lng']};

  static Map<String, dynamic> _newMaster(Map<String, dynamic> form) => {
    'id': 999,
    'name': form['fullName'],
    'trades': form['trades'],
    'otherTrade': form['otherTrade'],
    'experience': form['experience'],
    'districts': form['districts'],
    'point': _point(form),
    'priceFrom': form['priceFrom'],
    'hourPrice': form['hourPrice'],
    'about': '',
    'searchWords': <String>[],
    'cover': '',
    'rating': null,
    'reviewsCount': 0,
    'works': <Object>[],
    'reviews': <Object>[],
    'freeThisWeek': true,
    'zones': <Object>[],
    'nearKm': 0,
  };

  static Map<String, dynamic> _masterJson(Master master) => {
    'id': master.id,
    'name': master.name,
    'trades': [for (final trade in master.trades) trade.name],
    'otherTrade': false,
    'experience': switch (master.experienceYears!) {
      >= 9 => 'over9',
      >= 4 => 'from4to8',
      _ => 'from1to3',
    },
    'districts': master.district,
    'point': {'lat': master.point?.latitude, 'lng': master.point?.longitude},
    'priceFrom': master.priceFrom,
    'about': master.about,
    'searchWords': master.searchWords,
    'cover': master.cover,
    'rating': master.rating,
    'reviewsCount': master.reviewsCount,
    'freeThisWeek': master.freeThisWeek,
    'zones': <Object>[],
    'nearKm': 0,
    'onlyZone': false,
    'doneCount': master.reviewsCount + 3,
    'onTime': master.reviewsCount,
    'late': 2,
    'noShow': 1,
    'noAnswer': 1,
    'openDisputes': 0,
    'acceptsOf10': 9,
    'paused': false,
    'listGroup': 0,
    'works': [
      for (final (index, work) in master.works.indexed)
        {
          'id': master.id * 100 + index,
          'title': work.title,
          'category': work.category,
          'image': work.image,
          'before': work.before,
          'morePhotos': work.morePhotos,
          'termHours': work.term.inHours,
          'price': work.price,
          'place': work.place,
          'done': work.done,
        },
    ],
    'reviews': [
      for (final review in master.reviews)
        {
          'author': review.author,
          'stars': review.stars,
          'text': review.text,
          'tags': <String>[],
          'photos': <String>[],
        },
    ],
  };
}

/// Переписка на стороне сервера, глазами вошедшего человека.
class FakeChat {
  FakeChat({
    required this.toMe,
    required this.id,
    required this.name,
    this.work,
  });

  final bool toMe;

  /// Собеседник.
  final int id;
  final String name;
  Map<String, dynamic>? work;
  final messages = <Map<String, dynamic>>[];

  /// До какого сообщения прочитал вошедший.
  int read = 0;

  int get lastId => messages.last['id'] as int;
  int get unread => messages
      .where((message) => message['mine'] == false)
      .where((message) => (message['id'] as int) > read)
      .length;

  Map<String, dynamic> toJson() => {
    'side': toMe ? 'master' : 'client',
    'masterId': toMe ? 999 : id,
    'masterName': toMe ? 'Я' : name,
    'clientId': toMe ? id : 999,
    'clientName': toMe ? name : '',
    'work': work,
    'last': messages.last,
    'unread': unread,
  };
}
