import 'package:flutter/foundation.dart';

import '../models/order.dart';
import '../models/review.dart';

/// Отзывы, которые оставил пользователь. Живут в памяти, сервера нет:
/// отзыв никуда не уходит и пропадает после перезапуска.
///
/// Мастер вместе с ними: `currentMaster` и `catalogMasters` в `catalog.dart`.
final reviews = Reviews();

class Reviews extends ChangeNotifier {
  final _byOrder = Map<Order, Review>.identity();

  /// Отзыв на эту заявку. null, если его ещё нет.
  Review? forOrder(Order order) => _byOrder[order];

  /// Отзывы пользователя о мастере, сначала новые.
  List<Review> forMaster(int masterId) => [
    for (final MapEntry(key: order, value: review)
        in _byOrder.entries.toList().reversed)
      if (order.master.id == masterId) review,
  ];

  /// На одну заявку один отзыв, второй не принимается.
  void send(Order order, Review review) {
    if (_byOrder.containsKey(order)) return;
    _byOrder[order] = review;
    notifyListeners();
  }

  /// Для тестов.
  void reset() {
    _byOrder.clear();
    notifyListeners();
  }
}
