import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../models/review.dart';

/// Отзывы, которые оставил пользователь. Живут в памяти: отзыв никуда
/// не уходит и пропадает после перезапуска.
///
/// Мастер вместе с ними: `currentMaster` и `catalogMasters` в `catalog.dart`.
final reviews = Reviews();

class Reviews extends ChangeNotifier {
  final _byBooking = <int, ({int masterId, Review review})>{};

  /// Отзыв на эту запись. null, если его ещё нет.
  Review? forBooking(Booking booking) => _byBooking[booking.id]?.review;

  /// Отзывы пользователя о мастере, сначала новые.
  List<Review> forMaster(int masterId) => [
    for (final sent in _byBooking.values.toList().reversed)
      if (sent.masterId == masterId) sent.review,
  ];

  /// На одну запись один отзыв, второй не принимается.
  void send(Booking booking, Review review) {
    if (_byBooking.containsKey(booking.id)) return;
    _byBooking[booking.id] = (masterId: booking.masterId, review: review);
    notifyListeners();
  }

  /// Для тестов.
  void reset() {
    _byBooking.clear();
    notifyListeners();
  }
}
