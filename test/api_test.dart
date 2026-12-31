import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/json.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';

import 'fake_server.dart';

void main() {
  /// Код отказа, если сервер ответил [body].
  Future<String> failure(String body, int status) async {
    final api = Api(
      client: MockClient(
        (_) async => http.Response.bytes(utf8.encode(body), status),
      ),
    );
    try {
      await api.send('GET', '/masters');
    } on ApiException catch (error) {
      return error.code;
    }
    return 'прошло';
  }

  test('что бы ни ответил сервер, ошибка понятная', () async {
    expect(await failure('{"error":"wrongCode"}', 400), 'wrongCode');
    expect(await failure('<html>', 502), 'server');
    expect(await failure('', 200), 'server');
    expect(await failure('[]', 500), 'server');
    expect(await failure('[]', 200), 'прошло');
  });

  test('мастер из ответа сервера: коллекции и незнакомые значения', () {
    final json = FakeServer().masters.first;
    final master = masterFromJson({
      ...json,
      'trades': ['tiling', 'будущая', 'plumber'],
      'cover': '',
    });
    expect(master.trades, [Trade.plumber, Trade.tiling]);
    expect(master.cover, 'bathroom_cover');
    final bathrooms = master.collections.first;
    expect((bathrooms.title, bathrooms.worksCount), ('Ванные', 3));
    expect(master.worksCount, testMasters.first.works.length);
  });

  test('договор о проезде приложение понимает', () async {
    final server = await FakeServer.install();
    await server.signIn();
    server.addBooking(
      body: {
        'turn': 'client',
        'travel': FakeServer.travelJson(offers: [50000]),
        'actions': ['accept', 'offer', 'cancel', 'будущее'],
      },
    );
    server.addBooking(status: 'expired', days: -1);
    Future<Booking> send(String action, [Map<String, Object?>? body]) async =>
        bookingFromJson(
          await session.request('POST', '/bookings/1/$action', body) as Json,
        );

    final [far, expired] = bookingsFromJson(
      await session.request('GET', '/bookings'),
    );
    expect(far.actions, {
      BookingAction.accept,
      BookingAction.offer,
      BookingAction.cancel,
    });
    expect(expired.status, BookingStatus.expired);
    expect((expired.status.isActive, expired.isVisit), (false, false));

    server.failPayment = true;
    final waiting = await send('accept', {'price': 50000});
    expect(waiting.status, BookingStatus.pending);
    expect(waiting.can(BookingAction.pay), true);
    server.failPayment = false;
    expect((await send('pay')).status, BookingStatus.accepted);
  });

  test('зона мастера: центр возвращается округлённым', () async {
    final server = await FakeServer.install();
    await server.signIn(
      form: const MasterForm(
        trades: {Trade.plumber},
        experience: Experience.over9,
        fullName: 'Шерзод Каримов',
        districts: 'Чиланзар',
        priceFrom: 150000,
      ),
    );
    final saved = await session.request('PUT', '/me/zones', {
      'zones': [
        {'lat': 41.2756, 'lng': 69.2034, 'radiusKm': 5},
      ],
      'nearKm': 3,
    });
    expect(saved['zones'], [
      {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
    ]);
    expect(await session.request('GET', '/me/zones'), saved);
  });

  test('каталог: ошибка не стирает то, что уже загружено', () async {
    final server = await FakeServer.install();
    server.offline = true;
    await catalog.load();
    expect(catalog.masters, isNull);
    expect(catalog.error!.code, 'offline');

    server.offline = false;
    await catalog.load();
    expect(catalog.masters, hasLength(4));
    expect(catalog.error, isNull);

    server.offline = true;
    await catalog.load();
    expect(catalog.masters, hasLength(4));
  });

  test('каталог: непонятный ответ это ошибка, а не вечная загрузка', () async {
    await FakeServer.install();
    api = Api(
      client: MockClient((_) async => http.Response('[{"id":1}]', 200)),
    );
    await catalog.load();
    expect(catalog.error!.code, 'server');
  });
}
