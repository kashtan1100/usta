import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/zones.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute, second);

/// Столько километров на север от [lat].
double north(double km, [double lat = 41.28]) => lat + km / 111.31949;

void main() {
  group('уровень точки', () {
    const home = (lat: 41.28, lng: 69.2, radiusKm: 5.0);
    Travel to(double km, {List<Zone> zones = const [home], double near = 3}) =>
        travelTo((lat: north(km), lng: 69.2), zones, near)!;

    test('границы круга и пояса', () {
      expect(to(0).level, TravelLevel.inside);
      expect(to(4.999).level, TravelLevel.inside);
      expect(to(5.001).level, TravelLevel.near);
      expect(to(7.999).level, TravelLevel.near);
      expect(to(8.001).level, TravelLevel.outside);
      // Пояса нет: сразу за кругом.
      expect(to(5.001, near: 0).level, TravelLevel.outside);
    });

    test('километры целые, дальше пояса всегда вверх', () {
      expect((to(4.6).km, to(4.6).beyondKm), (5, 0));
      expect((to(7).km, to(7).beyondKm), (7, 0));
      expect((to(8.001).km, to(8.001).beyondKm), (8, 1));
      expect((to(12.5).km, to(12.5).beyondKm), (13, 5));
    });

    test('лучший из кругов: ближе край, а не центр', () {
      final far = (lat: north(40), lng: 69.2, radiusKm: 25.0);
      expect(to(16, zones: [home, far]).level, TravelLevel.inside);
      expect(to(12.5, zones: [far, home]).level, TravelLevel.near);
      // До центра первого 11, до второго 29, но до края второго меньше.
      final between = to(11, zones: [home, far], near: 1);
      expect((between.level, between.km), (TravelLevel.outside, 29));
    });

    test('без точки и без зоны', () {
      expect(travelTo(null, const [home], 3)!.level, TravelLevel.unknown);
      expect(travelTo(null, const [], 3), isNull);
      expect(travelTo((lat: 41, lng: 69), const [], 3), isNull);
    });
  });

  late Pool<void> db;
  late DateTime now;
  late Bank bank;
  late Payments payments;
  late Handler handler, handlerOff;
  late TestClient client, other, master;
  late int masterId;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = at(4, 10);
    bank = Bank();
    payments = Payments(bank, clock: () => now);
    final config = Config.load(overrides: {'DEV': 'true'});
    Handler create(Payments payments) =>
        createHandler(db, config, payments: payments, clock: () => now);
    handler = create(payments);
    handlerOff = create(Payments(null, clock: () => now));
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    await client.signIn('901234561');
    await other.signIn('901234562');
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    await master.ok('PUT', '/me/master', {
      'fullName': 'Шерзод Каримов',
      'trades': ['plumber'],
      'experience': 'over9',
      'districts': 'Чиланзар',
      'priceFrom': 150000,
    });
  });

  Future<Map<String, dynamic>> setZone({List<Object?>? zones, num near = 3}) =>
      master.ok('PUT', '/me/zones', {
        'zones':
            zones ??
            [
              {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
            ],
        'nearKm': near,
      });

  /// Заявка на точку в [km] километрах от центра зоны, на 5 января, 9–12.
  Future<Map<String, dynamic>> book({
    double? km = 19.9,
    String day = '2027-01-05',
    int hour = 9,
    TestClient? by,
  }) => (by ?? client).ok('POST', '/bookings', {
    'masterId': masterId,
    'task': 'Течёт кран',
    'address': 'Чиланзар, дом 12',
    'day': day,
    'hour': hour,
    if (km != null) ...{'lat': north(km), 'lng': 69.2},
  });

  /// Заявка за пределами зоны, её номер.
  Future<int> far({String day = '2027-01-05'}) async {
    await setZone();
    return (await book(day: day))['id'] as int;
  }

  Future<Map<String, dynamic>> see(TestClient app, int id) =>
      app.ok('GET', '/bookings/$id');
  Future<Map<String, dynamic>> offer(TestClient app, int id, int price) =>
      app.ok('POST', '/bookings/$id/offer', {
        'price': price,
        if (app != master) 'agreeToPay': true,
      });
  Future<Map<String, dynamic>> accept(TestClient app, int id, [int? price]) =>
      app.ok(
        'POST',
        '/bookings/$id/accept',
        price == null ? null : {'price': price},
      );
  Future<Map<String, dynamic>> act(TestClient app, int id, String action) =>
      app.ok('POST', '/bookings/$id/$action');

  /// Договорились на 50 000 и оплатили.
  Future<int> paid() async {
    final id = await far();
    await offer(master, id, 50000);
    await accept(client, id, 50000);
    return id;
  }

  Future<List<String>> journal(int id) async => [
    for (final row in await db.rows(
      'SELECT kind FROM booking_events WHERE booking_id = @id ORDER BY id',
      {'id': id},
    ))
      row['kind'] as String,
  ];
  Future<List<String>> statuses(int id) async => [
    for (final row in await db.rows(
      'SELECT status FROM payments WHERE booking_id = @id ORDER BY id',
      {'id': id},
    ))
      row['status'] as String,
  ];
  Future<int> ratingEvents() async =>
      (await db.row('SELECT count(*)::int AS n FROM rating_events'))!['n']
          as int;
  Future<bool> isFree(String day, int hour) async {
    final slots = await other.ok('GET', '/masters/$masterId/slots');
    return (slots['days'] as List).any(
      (item) => item['day'] == day && (item['hours'] as List).contains(hour),
    );
  }

  group('зона', () {
    test('сохраняется, центр округлён для всех', () async {
      expect((await master.ok('GET', '/me/zones'))['zones'], isEmpty);
      final saved = await setZone(
        zones: [
          {'lat': 41.27561, 'lng': 69.20344, 'radiusKm': 7.26},
          {'lat': 41.36, 'lng': 69.29, 'radiusKm': 3},
        ],
        near: 2.5,
      );
      const zones = [
        {'lat': 41.28, 'lng': 69.2, 'radiusKm': 7.3},
        {'lat': 41.36, 'lng': 69.29, 'radiusKm': 3},
      ];
      expect(saved['zones'], zones);
      expect(saved['nearKm'], 2.5);
      expect(saved['limits'], {
        'zones': 5,
        'minKm': 1,
        'maxKm': 100,
        'nearMaxKm': 50,
      });
      final seen = await other.ok('GET', '/masters/$masterId');
      expect(seen['zones'], zones);
      expect(seen['nearKm'], 2.5);
      expect(jsonEncode(seen), isNot(contains('41.2756')));
      final me = await master.ok('GET', '/me');
      expect(me['master']['zones'], zones);
      // Анкета зону не стирает, пустой список стирает.
      expect((await setZone(zones: []))['zones'], isEmpty);
    });

    test('неправильную не принимаем, прежняя остаётся', () async {
      await setZone();
      const good = {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5};
      Future<String> fail(Object? zones, [Object? near = 0]) =>
          master.fail('PUT', '/me/zones', {'zones': zones, 'nearKm': near});
      expect(await fail(List.filled(6, good)), 'tooManyZones');
      expect(
        await fail([
          {...good, 'radiusKm': 0.9},
        ]),
        'zoneSize',
      );
      expect(
        await fail([
          {...good, 'radiusKm': 101},
        ]),
        'zoneSize',
      );
      expect(await fail([good], -1), 'zoneSize');
      expect(await fail([good], 51), 'zoneSize');
      expect(
        await fail([
          {...good, 'radiusKm': '5'},
        ]),
        'badRequest',
      );
      expect(
        await fail([
          {...good, 'lat': 91},
        ]),
        'badRequest',
      );
      expect(
        await fail([
          {'radiusKm': 5},
        ]),
        'badRequest',
      );
      expect(await fail(['круг']), 'badRequest');
      expect(await fail(null), 'badRequest');
      expect(await fail([good], null), 'badRequest');
      expect((await master.ok('GET', '/me/zones'))['zones'], [good]);
      expect(await client.fail('GET', '/me/zones'), 'noMaster');
      expect(
        await client.fail('PUT', '/me/zones', {'zones': <Object>[]}),
        'noMaster',
      );
      client.token = null;
      expect(await client.fail('GET', '/me/zones'), 'unauthorized');
    });

    test('клиент узнаёт уровень и цену до заявки', () async {
      final path = '/masters/$masterId/travel';
      client.token = null;
      Future<Map<String, dynamic>> ask(double km) =>
          client.ok('GET', '$path?lat=${north(km)}&lng=69.2');
      expect((await ask(19.9))['level'], isNull, reason: 'зоны нет');
      await setZone();
      expect((await ask(4))['level'], 'inside');
      final near = await ask(6);
      expect((near['level'], near['suggestedPrice']), ('near', null));
      expect(await ask(19.9), {
        'level': 'outside',
        'negotiable': true,
        'distanceKm': 20,
        'beyondKm': 12,
        // 20 000 + 12 × 4000 = 68 000, вверх до 5000.
        'suggestedPrice': 70000,
        'canPay': true,
        'onlyZone': false,
      });
      expect((await ask(1000))['suggestedPrice'], 500000);
      await db.execute(
        "UPDATE settings SET value = 95000 WHERE key = 'travel_min'",
      );
      expect((await ask(19.9))['suggestedPrice'], 95000);
      await db.execute(
        "UPDATE settings SET value = 10000 WHERE key = 'travel_min'",
      );
      final unknown = await client.ok('GET', path);
      expect((unknown['level'], unknown['suggestedPrice']), ('unknown', null));
      for (final query in [
        'lat=41',
        'lat=NaN&lng=69',
        'lat=95&lng=69',
        'lat=a&lng=b',
      ]) {
        expect(await client.fail('GET', '$path?$query'), 'badRequest');
      }
      expect(await client.fail('GET', '/masters/999999/travel'), 'notFound');
    });
  });

  group('только мой район', () {
    Future<Map<String, dynamic>> only(Object? value, {num near = 3}) =>
        master.ok('PUT', '/me/zones', {
          'zones': [
            {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
          ],
          'nearKm': near,
          'onlyZone': ?value,
        });
    Future<(int, Map<String, dynamic>)> send(double? km, {int hour = 9}) =>
        client.send('POST', '/bookings', {
          'masterId': masterId,
          'task': 'Течёт кран',
          'address': 'Чиланзар, дом 12',
          if (km != null) ...{'lat': north(km), 'lng': 69.2},
          'day': '2027-01-05',
          'hour': hour,
        });

    test('сохраняется и виден всем, пояса нет', () async {
      expect((await setZone())['onlyZone'], false);
      final saved = await only(true);
      expect((saved['onlyZone'], saved['nearKm']), (true, 0));
      final seen = await other.ok('GET', '/masters/$masterId');
      expect((seen['onlyZone'], seen['nearKm']), (true, 0));
      // Прежнее приложение поля не шлёт: запрет остаётся.
      expect((await only(null))['onlyZone'], true);
      expect(
        await master.fail('PUT', '/me/zones', {
          'zones': <Object>[],
          'nearKm': 0,
          'onlyZone': 'да',
        }),
        'badRequest',
      );
      final off = await only(false);
      expect((off['onlyZone'], off['nearKm']), (false, 3));
      // Без кругов района нет, и запрещать нечего.
      await only(true);
      expect((await setZone(zones: []))['onlyZone'], false);
    });

    test('за пределы и без точки заявку не принимаем', () async {
      await only(true);
      for (final (km, error) in [
        (5.5, 'outOfZone'),
        (19.9, 'outOfZone'),
        (null, 'zoneNeedsPoint'),
      ]) {
        final (status, json) = await send(km);
        expect((status, json['error']), (409, error));
      }
      final (status, booking) = await send(4);
      expect((status, booking['travel']['level']), (200, 'inside'));
      client.token = null;
      final path = '/masters/$masterId/travel';
      expect(await client.ok('GET', '$path?lat=${north(19.9)}&lng=69.2'), {
        'level': 'outside',
        'negotiable': false,
        'distanceKm': 20,
        'beyondKm': 15,
        'suggestedPrice': null,
        'canPay': true,
        'onlyZone': true,
      });
      final unknown = await client.ok('GET', path);
      expect((unknown['level'], unknown['negotiable']), ('unknown', false));
    });

    test('прежняя дальняя заявка живёт по своим правилам', () async {
      await setZone();
      final id = (await book())['id'] as int;
      await only(true);
      final booking = await see(master, id);
      expect(booking['travel']['negotiable'], true);
      expect(booking['actions'], contains('offer'));
      await master.ok('POST', '/bookings/$id/offer', {'price': 50000});
    });
  });

  group('прежние правила', () {
    test('мастер без зоны: заявка закрепляется, о проезде ни слова', () async {
      final id = (await book())['id'] as int;
      expect(
        await master.fail('POST', '/bookings/$id/offer', {'price': 50000}),
        'notFound',
      );
      now = at(4, 11);
      final booking = await see(client, id);
      expect((booking['status'], booking['autoAccepted']), ('accepted', true));
      expect((booking['travel'], booking['turn']), (null, null));
      expect(await ratingEvents(), 1);
    });

    test('внутри и в поясе тоже, и уровень потом не меняется', () async {
      await setZone();
      final inside = (await book(km: 4))['id'] as int;
      final near = await book(km: 6, hour: 12);
      expect(near['turn'], 'master');
      expect(near['travel'], containsPair('level', 'near'));
      expect(near['travel'], containsPair('distanceKm', 6));
      expect(near['travel'], containsPair('negotiable', false));
      expect((await see(master, inside))['actions'], ['accept', 'decline']);
      // Зону сдвинули: на эти заявки это не влияет.
      await setZone(
        zones: [
          {'lat': 39.6, 'lng': 66.9, 'radiusKm': 5},
        ],
      );
      now = at(4, 11);
      for (final id in [inside, near['id'] as int]) {
        final booking = await see(master, id);
        expect(booking['autoAccepted'], true);
        expect(booking['travel']['price'], isNull);
      }
      expect((await see(client, inside))['travel']['level'], 'inside');
      expect(await client.fail('POST', '/bookings/$inside/accept'), 'notFound');
    });
  });

  group('договор', () {
    test('мастер принял без доплаты', () async {
      final id = await far();
      final booking = await see(master, id);
      expect(booking['actions'], ['accept', 'offer', 'decline']);
      expect(booking['turn'], 'master');
      expect(booking['address'], '', reason: 'адрес откроется потом');
      expect(booking['point'], isNull);
      expect(booking['area'], isNotNull);
      expect(booking['travel'], {
        'level': 'outside',
        'negotiable': true,
        'distanceKm': 20,
        'beyondKm': 12,
        'price': null,
        'agreed': false,
        'offers': <Object>[],
        'offersLeft': 6,
        'suggestedPrice': 70000,
        'minPrice': 10000,
        'maxPrice': 500000,
        'chargeOnAccept': false,
        'payment': null,
      });
      expect((await see(client, id))['actions'], ['cancel', 'spare']);
      final accepted = await accept(master, id);
      expect(accepted['status'], 'accepted');
      expect(accepted['address'], isNotEmpty);
      expect(accepted['travel']['price'], 0);
      expect(await statuses(id), isEmpty);
    });

    test('мастер назвал цену, клиент согласился: списали один раз', () async {
      final id = await far();
      now = at(4, 10, 30);
      final offered = await offer(master, id, 50000);
      expect((offered['turn'], offered['status']), ('client', 'pending'));
      expect(offered['actions'], ['decline']);
      expect(DateTime.parse(offered['respondBy'] as String), at(4, 11, 30));
      final mine = await see(client, id);
      expect(mine['actions'], ['accept', 'offer', 'cancel', 'spare']);
      expect(mine['travel']['price'], 50000);
      expect(mine['travel']['offers'][0], containsPair('side', 'master'));
      // Согласие на другую цену не согласие.
      for (final body in [
        null,
        {'price': 40000},
      ]) {
        expect(
          await client.fail('POST', '/bookings/$id/accept', body),
          'priceChanged',
        );
      }
      expect(bank.calls, 0);
      final booking = await accept(client, id, 50000);
      expect((booking['status'], booking['turn']), ('accepted', null));
      expect(booking['travel']['agreed'], true);
      final payment = booking['travel']['payment'] as Map;
      expect((payment['status'], payment['amount']), ('paid', 50000));
      expect(DateTime.parse(payment['refundUntil'] as String), at(5, 7));
      expect((await see(master, id))['address'], isNotEmpty);
      // Повтор после обрыва связи.
      await accept(client, id, 50000);
      expect((bank.calls, bank.balance), (1, 50000));
      expect(await journal(id), [
        'created',
        'travel_offer',
        'travel_agreed',
        'travel_paid',
        'accepted', //
      ]);
    });

    test('клиент назвал свою цену: мастер принял, и списалось сразу', () async {
      final id = await far();
      await offer(master, id, 50000);
      expect(
        await client.fail('POST', '/bookings/$id/offer', {'price': 30000}),
        'agreeToPay',
      );
      final mine = await offer(client, id, 30000);
      expect(mine['travel']['chargeOnAccept'], true);
      expect(mine['travel']['offersLeft'], 4);
      // Повтор того же не ошибка, а второй раз подряд цену не назвать.
      expect((await offer(client, id, 30000))['travel']['offersLeft'], 4);
      expect(
        await client.fail('POST', '/bookings/$id/offer', {
          'price': 35000,
          'agreeToPay': true,
        }),
        'notYourTurn',
      );
      expect(
        await client.fail('POST', '/bookings/$id/accept', {'price': 30000}),
        'notYourTurn',
      );
      final booking = await accept(master, id, 30000);
      expect(booking['status'], 'accepted');
      expect(bank.balance, 30000);
    });

    test('предложений не больше шести, цена в пределах', () async {
      final id = await far();
      for (final price in [9999, 500001]) {
        final (status, json) = await master.send(
          'POST',
          '/bookings/$id/offer',
          {'price': price},
        );
        expect(status, 409);
        expect(json, {'error': 'travelPrice', 'min': 10000, 'max': 500000});
      }
      expect(
        await master.fail('POST', '/bookings/$id/offer', {'price': '50000'}),
        'badRequest',
      );
      expect(await client.fail('POST', '/bookings/$id/pay'), 'bookingChanged');
      for (var i = 0; i < 6; i++) {
        await offer(i.isEven ? master : client, id, 50000 - i * 1000);
      }
      final last = await see(master, id);
      expect(last['actions'], ['accept', 'decline']);
      expect(last['travel']['offersLeft'], 0);
      expect(
        await master.fail('POST', '/bookings/$id/offer', {'price': 48000}),
        'offersLimit',
      );
      await accept(master, id, 45000);
      expect(bank.balance, 45000);
    });

    test('отказы: мастер в любой момент, клиент отменой', () async {
      final first = await far();
      await offer(master, first, 50000);
      expect((await act(master, first, 'decline'))['status'], 'declined');
      expect(
        await client.fail('POST', '/bookings/$first/accept', {'price': 50000}),
        'bookingChanged',
      );
      final second = await far();
      await offer(master, second, 50000);
      expect((await act(client, second, 'cancel'))['status'], 'cancelled');
      expect((await see(master, second))['address'], '');
      expect(await isFree('2027-01-05', 9), true);
      expect((bank.calls, await ratingEvents()), (0, 0));
    });

    test('адрес без точки: можно всё, само не закрепится', () async {
      await setZone();
      final booking = await book(km: null);
      final id = booking['id'] as int;
      expect(booking['travel'], containsPair('level', 'unknown'));
      expect(booking['travel'], containsPair('distanceKm', null));
      expect((await see(master, id))['travel']['suggestedPrice'], isNull);
      await offer(master, id, 40000);
      now = at(4, 11);
      expect((await see(client, id))['status'], 'expired');
    });

    test('чужому нельзя', () async {
      final id = await far();
      await offer(master, id, 50000);
      for (final action in ['accept', 'offer', 'pay']) {
        expect(
          await other.fail('POST', '/bookings/$id/$action', {
            'price': 50000,
            'agreeToPay': true,
          }),
          'notFound',
        );
      }
      expect(await master.fail('POST', '/bookings/$id/pay'), 'notFound');
    });
  });

  group('молчание', () {
    test('мастера: тихо закрыта, рейтинг прежний, время свободно', () async {
      final id = await far();
      now = at(4, 10, 59, 59);
      expect((await see(master, id))['status'], 'pending');
      now = at(4, 11);
      final booking = await see(master, id);
      expect((booking['status'], booking['autoAccepted']), ('expired', false));
      expect(booking['actions'], isEmpty);
      expect(booking['turn'], isNull);
      expect((booking['address'], booking['area']), ('', null));
      expect(
        await master.fail('POST', '/bookings/$id/accept'),
        'requestExpired',
      );
      expect(
        await client.fail('POST', '/bookings/$id/cancel'),
        'requestExpired',
      );
      expect(await ratingEvents(), 0);
      expect(await isFree('2027-01-05', 9), true);
      expect(await closeOverdue(db, now), 0);
      expect(await journal(id), ['created', 'expired']);
      final history = await client.ok('GET', '/bookings/history?side=client');
      expect(history['items'], hasLength(1));
    });

    test('клиента после цены мастера', () async {
      final id = await far();
      now = at(4, 10, 50);
      await offer(master, id, 50000);
      now = at(4, 11, 49);
      expect((await see(client, id))['status'], 'pending');
      now = at(4, 11, 50);
      expect(
        await client.fail('POST', '/bookings/$id/accept', {'price': 50000}),
        'requestExpired',
      );
      expect(bank.calls, 0);
    });

    test('ночью срок стоит, но всё до начала окна', () async {
      final id = await far(day: '2027-01-06');
      now = at(4, 10, 40);
      await offer(master, id, 50000);
      now = at(4, 11, 20);
      await offer(client, id, 30000);
      now = at(4, 12, 10);
      await offer(master, id, 45000);
      now = at(4, 13);
      await offer(client, id, 40000);
      await db.rows(
        'UPDATE bookings SET respond_by = @t::timestamptz WHERE id = @id',
        {'id': id, 't': at(4, 21)},
      );
      now = at(4, 20, 40);
      final late = await offer(master, id, 42000);
      expect(DateTime.parse(late['respondBy'] as String), at(5, 8, 40));
      now = at(5, 8, 30);
      expect((await see(client, id))['status'], 'pending');

      // На сегодня в 12: времени до окна меньше часа.
      now = at(5, 11, 20);
      final soon = await book(day: '2027-01-05', hour: 12);
      now = at(5, 11, 40);
      final answered = await offer(master, soon['id'] as int, 50000);
      expect(DateTime.parse(answered['respondBy'] as String), at(5, 12));
    });

    test('база не даёт закрепить дальнюю заявку самой', () async {
      final id = await far();
      await expectLater(
        db.rows(
          "UPDATE bookings SET status = 'accepted', auto_accepted = true "
          'WHERE id = @id',
          {'id': id},
        ),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('списание', () {
    test('не прошло: ждём до срока, со второго раза прошло', () async {
      final id = await far();
      await offer(master, id, 50000);
      bank.answer = ChargeResult.failed;
      final booking = await accept(client, id, 50000);
      expect((booking['status'], booking['turn']), ('pending', 'client'));
      expect(booking['travel']['payment']['status'], 'failed');
      expect(booking['actions'], ['pay', 'cancel']);
      final seen = await see(master, id);
      expect(seen['actions'], isEmpty);
      expect(seen['address'], '');
      expect(
        await master.fail('POST', '/bookings/$id/decline'),
        'bookingChanged',
      );
      await act(client, id, 'pay');
      bank.answer = ChargeResult.paid;
      expect((await act(client, id, 'pay'))['status'], 'accepted');
      await act(client, id, 'pay');
      expect(await statuses(id), ['failed', 'failed', 'paid']);
      expect(bank.balance, 50000);
    });

    test('не заплатил до срока: заявка закрылась', () async {
      final id = await far();
      await offer(master, id, 50000);
      await offer(client, id, 30000);
      now = at(4, 10, 30);
      bank.answer = ChargeResult.failed;
      final booking = await accept(master, id, 30000);
      // У клиента свежий час, и повтор его не продлевает.
      expect(DateTime.parse(booking['respondBy'] as String), at(4, 11, 30));
      now = at(4, 11);
      await act(client, id, 'pay');
      now = at(4, 11, 30);
      expect(await client.fail('POST', '/bookings/$id/pay'), 'requestExpired');
      expect(bank.balance, 0);
    });

    test('ответ потерялся: повтор с тем же ключом, списано один раз', () async {
      final id = await far();
      await offer(master, id, 50000);
      bank.loseAnswer = true;
      final booking = await accept(client, id, 50000);
      expect(booking['status'], 'pending');
      expect(booking['travel']['payment']['status'], 'charging');
      expect(booking['actions'], isEmpty);
      expect(await client.fail('POST', '/bookings/$id/cancel'), 'paymentBusy');
      expect(await master.fail('POST', '/bookings/$id/decline'), 'paymentBusy');
      await act(client, id, 'pay');
      // Срок ответа прошёл, но согласились вовремя: заявка ждёт банк.
      now = at(4, 12);
      expect((await see(client, id))['status'], 'pending');
      bank.loseAnswer = false;
      await Future.wait([for (var i = 0; i < 4; i++) payments.settle(db)]);
      expect((await see(client, id))['status'], 'accepted');
      expect(bank.charged, hasLength(1));
      expect(await statuses(id), ['paid']);
    });

    test('банк ответил после начала окна: деньги вернулись', () async {
      final id = await far();
      await offer(master, id, 50000);
      bank.answer = ChargeResult.waiting;
      await accept(client, id, 50000);
      now = at(5, 9);
      expect((await see(client, id))['status'], 'expired');
      bank.answer = ChargeResult.paid;
      await payments.settle(db);
      expect(await statuses(id), ['refunding']);
      await payments.settle(db);
      expect(await statuses(id), ['refunded']);
      expect((bank.charged.length, bank.balance), (1, 0));
      expect((await see(client, id))['status'], 'expired');
    });

    test('оплаты нет: понятная ошибка, заявка на месте', () async {
      final id = await far();
      final masterOff = TestClient(handlerOff)..token = master.token;
      final clientOff = TestClient(handlerOff)..token = client.token;
      expect((await see(masterOff, id))['actions'], ['accept', 'decline']);
      expect(
        await masterOff.fail('POST', '/bookings/$id/offer', {'price': 50000}),
        'paymentUnavailable',
      );
      expect(
        (await clientOff.ok('GET', '/masters/$masterId/travel'))['canPay'],
        false,
      );
      // Цену назвали, пока оплата была.
      await offer(master, id, 50000);
      expect(
        await clientOff.fail('POST', '/bookings/$id/accept', {'price': 50000}),
        'paymentUnavailable',
      );
      final booking = await see(client, id);
      expect((booking['status'], booking['turn']), ('pending', 'client'));
      expect(booking['travel']['agreed'], false);
      await accept(client, id, 50000);
    });

    test('тестовый провайдер только при DEV=true', () async {
      Config config(String dev) => Config.load(overrides: {'DEV': dev});
      expect(paymentsFrom(config('true')), isA<TestPayments>());
      expect(paymentsFrom(config('false')), isNull);
      final test = TestPayments();
      const charge = (key: 'a', bookingId: 1, estimateId: null, amount: 50013);
      expect(await test.charge(charge), ChargeResult.failed);
      expect(await test.charge(charge), ChargeResult.paid);
    });
  });

  group('одновременно', () {
    test('клиент нажал четыре раза: одно списание', () async {
      final id = await far();
      await offer(master, id, 50000);
      final results = await Future.wait([
        for (var i = 0; i < 4; i++)
          client.send('POST', '/bookings/$id/accept', {'price': 50000}),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect((await see(client, id))['status'], 'accepted');
      expect((bank.calls, bank.balance), (1, 50000));
      expect(await statuses(id), ['paid']);
    });

    test('повтор оплаты четыре раза: одно списание', () async {
      final id = await far();
      await offer(master, id, 50000);
      bank.answer = ChargeResult.failed;
      await accept(client, id, 50000);
      bank.answer = ChargeResult.paid;
      final results = await Future.wait([
        for (var i = 0; i < 4; i++) client.send('POST', '/bookings/$id/pay'),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect(bank.charged, hasLength(1));
      expect(await statuses(id), ['failed', 'paid']);
    });

    test('клиент согласен, мастер отказывает: что-то одно', () async {
      for (var day = 5; day < 11; day++) {
        final id = await far(day: '2027-01-${'$day'.padLeft(2, '0')}');
        await offer(master, id, 50000);
        final [yes, no] = await Future.wait([
          client.send('POST', '/bookings/$id/accept', {'price': 50000}),
          master.send('POST', '/bookings/$id/decline'),
        ]);
        expect({yes.$1, no.$1}, {200, 409});
        final status = (await see(client, id))['status'];
        expect(status, yes.$1 == 200 ? 'accepted' : 'declined');
        expect(await statuses(id), yes.$1 == 200 ? ['paid'] : isEmpty);
      }
    });

    test('цена и согласие с двух устройств: спишется то, что видели', () async {
      final id = await far();
      await offer(master, id, 50000);
      await Future.wait([
        client.send('POST', '/bookings/$id/accept', {'price': 50000}),
        client.send('POST', '/bookings/$id/offer', {
          'price': 30000,
          'agreeToPay': true,
        }),
      ]);
      final booking = await see(client, id);
      if (booking['status'] == 'accepted') {
        expect(bank.balance, 50000);
      } else {
        expect((booking['turn'], bank.balance), ('master', 0));
      }
    });

    test('база сама не даёт второго платежа и шага назад', () async {
      final id = await paid();
      await expectLater(
        db.runTx((tx) => payments.begin(tx, id, 50000, now)),
        throwsA(isA<ServerException>()),
      );
      for (final change in ["status = 'charging'", 'amount = 1']) {
        await expectLater(
          db.rows('UPDATE payments SET $change WHERE booking_id = @id', {
            'id': id,
          }),
          throwsA(isA<ServerException>()),
        );
      }
    });
  });

  group('что будет с деньгами', () {
    Future<Map> payment(int id) async =>
        (await see(client, id))['travel']['payment'] as Map;

    test('клиент отменил вовремя: вернули всё один раз', () async {
      final id = await paid();
      now = at(5, 6, 59, 59);
      final results = await Future.wait([
        for (var i = 0; i < 3; i++) client.send('POST', '/bookings/$id/cancel'),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect((await payment(id))['status'], 'refunded');
      expect(bank.refunded, hasLength(1));
      expect((await journal(id)).where((kind) => kind.contains('refund')), [
        'travel_refunding',
        'travel_refunded',
      ]);
    });

    test('поздняя отмена: плата мастеру', () async {
      final id = await paid();
      now = at(5, 7);
      await act(client, id, 'cancel');
      expect((await payment(id))['status'], 'released');
      expect(bank.balance, 50000);
    });

    test('мастер ввёл код: плата его', () async {
      final id = await paid();
      now = at(5, 9);
      final code = (await see(client, id))['arrivalCode'];
      final booking = await master.ok('POST', '/bookings/$id/arrive', {
        'code': code,
      });
      expect(booking['travel']['payment']['status'], 'released');
      await act(master, id, 'finish');
      now = at(25, 9);
      await see(client, id);
      expect(await statuses(id), ['released']);
    });

    test('клиент закрыл работу без кода: плата мастеру', () async {
      final id = await paid();
      now = at(5, 12);
      await act(client, id, 'finish');
      expect(await statuses(id), ['released']);
    });

    test('никто ничего не отметил: вернули', () async {
      final id = await paid();
      now = at(7, 12);
      expect((await see(client, id))['status'], 'closed');
      expect(await statuses(id), ['refunding']);
      await payments.settle(db);
      expect(await statuses(id), ['refunded']);
      expect(bank.balance, 0);
    });

    test('неявка без спора: вернули, когда вышло время на спор', () async {
      final id = await paid();
      now = at(5, 12, 30);
      final booking = await act(client, id, 'no-show');
      final before = booking['travel']['payment'] as Map;
      expect((before['status'], before['refundUntil']), ('paid', null));
      expect(DateTime.parse(before['refundAt'] as String), at(7, 12, 30));
      now = at(7, 12, 30);
      await see(client, id);
      expect(await statuses(id), ['paid'], reason: 'спорить ещё можно');
      now = at(7, 12, 30, 1);
      await see(client, id);
      await payments.settle(db);
      expect((await payment(id))['status'], 'refunded');
      expect(
        await master.fail('POST', '/bookings/$id/dispute', {'reason': 'Был'}),
        'disputeClosed',
      );
    });

    Future<int> disputed() async {
      final id = await paid();
      now = at(5, 12, 30);
      await act(client, id, 'no-show');
      await master.ok('POST', '/bookings/$id/dispute', {'reason': 'Был'});
      // Спор важнее срока возврата.
      now = at(20, 12);
      expect((await payment(id))['status'], 'disputed');
      return id;
    }

    test('спор выиграл мастер: плата его', () async {
      final id = await disputed();
      await db.execute("SELECT resolve_dispute($id, 'master')");
      expect((await payment(id))['status'], 'released');
      await payments.settle(db);
      expect(bank.balance, 50000);
      expect(await journal(id), contains('travel_released'));
      await expectLater(
        db.execute("SELECT resolve_dispute($id, 'client')"),
        throwsA(isA<ServerException>()),
      );
    });

    test('спор выиграл клиент: вернули', () async {
      final id = await disputed();
      await db.execute("SELECT resolve_dispute($id, 'client')");
      await payments.settle(db);
      expect((await payment(id))['status'], 'refunded');
      expect(bank.balance, 0);
    });

    test('возврат сломался: повторяем раз в минуту, пока не выйдет', () async {
      final id = await paid();
      bank.refundsBroken = true;
      final booking = await act(client, id, 'cancel');
      expect(booking['status'], 'cancelled');
      expect(booking['travel']['payment']['status'], 'refunding');
      bank.refundsBroken = false;
      await payments.settle(db);
      expect(await statuses(id), ['refunding'], reason: 'минута не прошла');
      now = now.add(const Duration(minutes: 1));
      await payments.settle(db);
      expect(await statuses(id), ['refunded']);
    });
  });
}
