import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../models/master.dart';
import '../models/work.dart';
import 'api.dart';
import 'json.dart';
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

  /// Сколько заявок ждут моего ответа.
  int get newCount => (list ?? const [])
      .where((booking) => booking.toMe && booking.isWaiting)
      .length;

  Booking? byId(int id) {
    for (final booking in list ?? const <Booking>[]) {
      if (booking.id == id) return booking;
    }
    return null;
  }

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

  /// Заявка мастеру на окно [hour] в этот [day].
  Future<Booking> create({
    required Master master,
    required DateTime day,
    required int hour,
    required String task,
    required String address,
    List<String> photos = const [],
    Work? work,
  }) => _send('/bookings', {
    'masterId': master.id,
    'workId': work?.id,
    'day': dayText(day),
    'hour': hour,
    'task': task,
    'address': address,
    'photos': photos,
  });

  Future<Booking> accept(Booking booking) =>
      _send('/bookings/${booking.id}/accept');

  Future<Booking> decline(Booking booking) =>
      _send('/bookings/${booking.id}/decline');

  Future<Booking> cancel(Booking booking) =>
      _send('/bookings/${booking.id}/cancel');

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
    _list = null;
    _error = null;
    _owner = null;
    notifyListeners();
  }
}
