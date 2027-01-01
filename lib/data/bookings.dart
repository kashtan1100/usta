import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/booking.dart';
import '../models/estimate.dart';
import '../models/nearby.dart';
import '../models/master.dart';
import '../models/review.dart';
import '../models/schedule.dart';
import '../models/work.dart';
import 'api.dart';
import 'catalog.dart';
import 'json.dart';
import 'paged.dart';
import 'schedule.dart';
import 'session.dart';

/// Записи вошедшего человека: и те, что сделал он, и те, что к нему.
/// Хранит их сервер. Обновлять, пока экран открыт, умеет `LiveBookings`.
///
/// Всё, что меняет запись, при отказе сервера бросает [ApiException].
final bookings = Bookings();

class Bookings extends ChangeNotifier {
  List<Booking>? _list;
  ApiException? _error;

  /// Чей это список. После выхода чужое не показываем.
  int? _owner;

  /// Ответ, который опоздал, не затирает более новый.
  int _request = 0;

  bool get _isMine => _owner != null && _owner == session.account?.id;

  /// null, пока ни разу не загрузили.
  List<Booking>? get list => _isMine ? _list : null;

  /// Почему не обновилось. Старый список при этом остаётся в [list].
  ApiException? get error => _isMine ? _error : null;

  /// Сколько заявок ждут моего ответа, с обеих сторон.
  int get newCount => countNew(toMe: true) + countNew(toMe: false);

  /// Сколько заявок ждут моего ответа с одной стороны.
  int countNew({required bool toMe}) => (list ?? const [])
      .where(
        (booking) =>
            booking.toMe == toMe &&
            (booking.needsAnswer || booking.needsMoneyAnswer),
      )
      .length;

  final _sending = <int, BookingAction>{};

  /// Какое действие сейчас отправляем. Помнит список, а не кнопка: её
  /// могут нарисовать заново, пока ждём ответа, и нажать ещё раз.
  BookingAction? sending(int id) => _sending[id];

  /// Запись из [list]. null, если её там нет: тогда [find].
  Booking? byId(int id) {
    for (final booking in list ?? const <Booking>[]) {
      if (booking.id == id) return booking;
    }
    return null;
  }

  /// Обновляет список. Не вышло: прежний остаётся, причина в [error].
  Future<void> load() async {
    final owner = session.account?.id;
    if (owner == null) return;
    final request = ++_request;
    List<Booking>? loaded;
    ApiException? error;
    try {
      loaded = bookingsFromJson(await session.request('GET', '/bookings'));
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (request != _request) return;
    _list = loaded ?? list;
    _owner = owner;
    _error = error;
    notifyListeners();
  }

  /// Одна запись, даже если её нет в [list]: например, старая.
  Future<Booking> find(int id) async =>
      byId(id) ??
      bookingFromJson(await session.request('GET', '/bookings/$id') as Json);

  /// Все записи за [month] с одной стороны, для календаря.
  Future<BookingMonth> loadMonth(DateTime month, {required bool toMe}) async =>
      bookingMonthFromJson(
        await session.request(
          'GET',
          '/bookings/month?side=${_side(toMe)}'
              '&month=${dayText(month).substring(0, 7)}',
        ) as Json,
      );

  /// Закрытые записи, сначала новые. С [onlyDone] только законченные.
  Future<ListPage<Booking>> loadHistory(
    Object? before, {
    required bool toMe,
    required bool onlyDone,
  }) async {
    final json = await session.request(
      'GET',
      '/bookings/history?side=${_side(toMe)}&done=$onlyDone'
          '${before == null ? '' : '&before=$before'}',
    ) as Json;
    return (
      items: bookingsFromJson(json['items']),
      next: json['next'] as Object?,
    );
  }

  static String _side(bool toMe) => toMe ? 'master' : 'client';

  /// Заявка мастеру на окно [hour] в этот [day].
  Future<Booking> create({
    required Master master,
    required DateTime day,
    required int hour,
    required String task,
    required String address,
    LatLng? point,
    List<String> photos = const [],
    Work? work,

    /// Когда ещё удобно, кроме главного времени.
    Iterable<(DateTime, int)> spares = const [],
  }) => _send('/bookings', {
    'masterId': master.id,
    'workId': work?.id,
    'day': dayText(day),
    'hour': hour,
    'task': task,
    'address': address,
    ...pointToJson(point),
    'photos': photos,
    if (spares.isNotEmpty) 'spare': _windowsJson(spares),
  });

  /// Соглашается на то, что в [booking] видел человек. Если цену за это время
  /// назвали другую, сервер откажет: `priceChanged`.
  ///
  /// Мастер подтверждает и время: [visit].
  Future<Booking> accept(Booking booking, [VisitTime? visit]) {
    final price = booking.travel?.openPrice;
    return _act(booking, BookingAction.accept, {
      'price': ?price,
      ...?_visitJson(booking, visit),
    });
  }

  /// Называет цену за проезд. Клиент этим же соглашается на списание, если
  /// мастер её примет: экран обязан это сказать.
  ///
  /// Мастер вместе с ценой подтверждает и время: [visit].
  Future<Booking> offer(Booking booking, int price, [VisitTime? visit]) =>
      _act(booking, BookingAction.offer, {
        'price': price,
        if (!booking.toMe) 'agreeToPay': true,
        ...?_visitJson(booking, visit),
      });

  /// Мастер предлагает другое время, на выбор.
  Future<Booking> propose(Booking booking, List<VisitTime> options) =>
      _act(booking, BookingAction.propose, {
        'options': [
          for (final option in options)
            {'day': dayText(option.day), ...visitTimeToJson(option)},
        ],
      });

  /// Клиент согласен на [option]. Если цена проезда уже согласована, она
  /// сразу спишется: экран обязан это сказать.
  Future<Booking> take(Booking booking, MoveOption option) => _act(
    booking,
    BookingAction.take,
    {'optionId': option.id, ..._agreedPrice(booking)},
  );

  /// Клиент сам выбрал другое время. Согласованная цена проезда спишется,
  /// когда мастер его примет: экран обязан это сказать.
  Future<Booking> choose(Booking booking, DateTime day, int hour) => _act(
    booking,
    BookingAction.choose,
    {'day': dayText(day), 'hour': hour, ..._agreedPrice(booking)},
  );

  /// Клиент меняет запасные времена: [times] заменяют весь список.
  Future<Booking> setSpares(Booking booking, Iterable<(DateTime, int)> times) =>
      _act(booking, BookingAction.spare, {'times': _windowsJson(times)});

  /// Мастер ставит запись на запасное время клиента. Если цену за проезд
  /// клиент назвал сам, мастер этим же с ней соглашается, и она спишется.
  Future<Booking> shift(Booking booking, VisitTime visit) =>
      _act(booking, BookingAction.shift, {
        'day': dayText(visit.day),
        ...visitTimeToJson(visit),
        'price': ?booking.clientPrice,
      });

  /// Дни и окна для запроса.
  static List<Json> _windowsJson(Iterable<(DateTime, int)> windows) => [
    for (final (day, hour) in windows) {'day': dayText(day), 'hour': hour},
  ];

  /// День нужен, только если мастер берёт запасное время клиента.
  static Json? _visitJson(Booking booking, VisitTime? visit) => visit == null
      ? null
      : {
          if (!windowStart(
            visit.day,
            visit.hours.first,
          ).isAtSameMomentAs(booking.starts))
            'day': dayText(visit.day),
          ...visitTimeToJson(visit),
        };

  static Map<String, Object> _agreedPrice(Booking booking) =>
      switch (booking.agreedPrice) {
        null => const {},
        final price => {'price': price, 'agreeToPay': true},
      };

  /// Списание не прошло, пробуем ещё раз.
  Future<Booking> pay(Booking booking) => _act(booking, BookingAction.pay);

  Future<Booking> decline(Booking booking) =>
      _act(booking, BookingAction.decline);

  Future<Booking> cancel(Booking booking) =>
      _act(booking, BookingAction.cancel);

  /// Мастер на месте и ввёл код клиента.
  Future<Booking> arrive(Booking booking, String code) =>
      _act(booking, BookingAction.arrive, {'code': code});

  Future<Booking> finish(Booking booking) =>
      _act(booking, BookingAction.finish);

  Future<Booking> noShow(Booking booking) =>
      _act(booking, BookingAction.noShow);

  Future<Booking> dispute(Booking booking, String reason) =>
      _act(booking, BookingAction.dispute, {'reason': reason});

  /// Считает смету или дополнение, пока мастер заполняет форму: сумму,
  /// комиссию и время. Ничего не сохраняет.
  Future<EstimateQuote> quoteEstimate(
    Booking booking,
    EstimateForm form,
  ) async => estimateQuoteFromJson(
    await session.request(
      'POST',
      '/bookings/${booking.id}/estimate-draft',
      estimateFormToJson(form),
    ) as Json,
  );

  /// Отправляет смету, а если её уже согласовали, дополнение. Открытую
  /// заменит новой версией.
  Future<Booking> sendEstimate(Booking booking, EstimateForm form) => _act(
    booking,
    booking.can(BookingAction.extra)
        ? BookingAction.extra
        : BookingAction.estimate,
    estimateFormToJson(form),
  );

  /// Клиент согласен ровно на эту версию и эту сумму, и она сразу спишется:
  /// экран обязан это сказать. Не прошло: ответ обычный, а
  /// `estimate.payment` в состоянии failed, можно повторить.
  Future<Booking> acceptEstimate(Booking booking, Estimate estimate) => _act(
    booking,
    BookingAction.estimateAccept,
    {'estimateId': estimate.id, 'total': estimate.total, 'agreeToPay': true},
  );

  /// Клиент просит изменить: [comment].
  Future<Booking> changeEstimate(
    Booking booking,
    Estimate estimate,
    String comment,
  ) => _act(booking, BookingAction.estimateChange, {
    'estimateId': estimate.id,
    'comment': comment,
  });

  /// Отказ от сметы закрывает запись, от дополнения: нет, работа идёт дальше.
  Future<Booking> declineEstimate(Booking booking, Estimate estimate) =>
      _act(booking, BookingAction.estimateDecline, {'estimateId': estimate.id});

  /// Клиент принимает работу, деньги уходят мастеру.
  Future<Booking> acceptWork(Booking booking) =>
      _act(booking, BookingAction.acceptWork);

  /// Мастер цену не назвал, клиент платит свою сумму.
  Future<Booking> workOwn(Booking booking, int price) => _act(
    booking,
    BookingAction.workOwn,
    {'price': price, 'agreeToPay': true},
  );

  /// Называет цену работы. Клиент так возражает на цену мастера и этим же
  /// соглашается на списание, если мастер её примет: экран обязан это сказать.
  ///
  /// [materials]: сколько из [price] материалы, говорит только мастер.
  Future<Booking> workOffer(Booking booking, int price, {int? materials}) =>
      _act(booking, BookingAction.workOffer, {
        'price': price,
        'materials': ?materials,
        if (!booking.toMe) 'agreeToPay': true,
      });

  /// Мастер согласен на сумму клиента, и она сразу спишется.
  Future<Booking> workAccept(Booking booking) =>
      _act(booking, BookingAction.workAccept, {'price': booking.bill?.price});

  /// Платит за работу ровно [price]: человек видел эту сумму и согласился.
  /// Не прошло: ответ обычный, а `bill.payment` в состоянии failed.
  Future<Booking> workPay(Booking booking, int price) => _act(
    booking,
    BookingAction.workPay,
    {'price': price, 'agreeToPay': true},
  );

  /// Деньги ещё ждут, а с работой что-то не так.
  Future<Booking> workProblem(Booking booking, String reason) =>
      _act(booking, BookingAction.workProblem, {'reason': reason});

  Future<Booking> review(Booking booking, Review review) =>
      _act(booking, BookingAction.review, reviewToJson(review));

  Future<Booking> _act(
    Booking booking,
    BookingAction action, [
    Map<String, Object?>? body,
  ]) async {
    _sending[booking.id] = action;
    notifyListeners();
    final Booking changed;
    try {
      changed = await _send('/bookings/${booking.id}/${action.path}', body);
    } finally {
      _sending.remove(booking.id);
      notifyListeners();
    }
    // От этого меняется рейтинг или место в каталоге, на странице
    // и в кабинете.
    if (const {
      BookingAction.decline,
      BookingAction.arrive,
      BookingAction.finish,
      BookingAction.noShow,
      BookingAction.dispute,
      BookingAction.acceptWork,
      BookingAction.review,
    }.contains(action)) {
      unawaited(catalog.load());
      if (booking.toMe) unawaited(session.refresh());
    }
    // Остальным на это время теперь подбирают другое.
    if (action == BookingAction.accept && booking.rivals > 0) unawaited(load());
    return changed;
  }

  Future<Booking> _send(String path, [Map<String, Object?>? body]) async {
    final owner = session.account?.id;
    final booking = bookingFromJson(
      await session.request('POST', path, body) as Json,
    );
    // Список, который запросили раньше, об этом ещё не знает.
    _request++;
    final others = (list ?? const <Booking>[]).where(
      (other) => other.id != booking.id,
    );
    _list = [...others, booking]..sort((a, b) => a.starts.compareTo(b.starts));
    _owner = owner;
    notifyListeners();
    return booking;
  }

  /// Для тестов.
  void reset() {
    _request++;
    _sending.clear();
    _list = null;
    _error = null;
    _owner = null;
    notifyListeners();
  }
}

/// Сколько километров от мастера до клиента. null, если записался я сам,
/// заявка закрыта или кто-то из двоих не отметил себя на карте.
double? clientDistance(Booking booking) {
  final from = session.ownMaster?.point;
  final to = booking.point ?? booking.area;
  return !booking.toMe || !booking.status.isActive || from == null || to == null
      ? null
      : kilometers(from, to);
}
