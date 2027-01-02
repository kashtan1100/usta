import 'dart:async';
import 'dart:collection';

import 'http.dart';

/// Одновременно идёт не больше [max] дел, остальные ждут очереди по порядку.
class Limiter {
  Limiter(this.max, {this.maxWaiting});

  final int max;

  /// Сколько могут ждать. Лишним сразу отказ. null: сколько угодно.
  final int? maxWaiting;

  int _running = 0;
  final _queue = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() work) async {
    if (_running == max) {
      if (_queue.length == maxWaiting) throw const ApiError(503, 'server');
      final place = Completer<void>();
      _queue.add(place);
      await place.future;
    } else {
      _running++;
    }
    try {
      return await work();
    } finally {
      // Место сразу переходит следующему.
      if (_queue.isEmpty) {
        _running--;
      } else {
        _queue.removeFirst().complete();
      }
    }
  }
}
