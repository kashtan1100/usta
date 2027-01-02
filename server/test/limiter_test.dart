import 'dart:async';

import 'package:test/test.dart';
import 'package:usta_server/http.dart';
import 'package:usta_server/limiter.dart';

void main() {
  test('лишние ждут и идут по порядку', () async {
    final limiter = Limiter(1);
    final first = Completer<void>();
    final done = <int>[];
    final all = [
      limiter.run(() => first.future.then((_) => done.add(1))),
      limiter.run(() async => done.add(2)),
      limiter.run(() async => done.add(3)),
    ];
    await pumpEventQueue();
    expect(done, isEmpty);
    first.complete();
    await Future.wait(all);
    expect(done, [1, 2, 3]);
  });

  test('ошибка освобождает место', () async {
    final limiter = Limiter(1);
    await expectLater(
      limiter.run<void>(() async => throw StateError('нет')),
      throwsStateError,
    );
    expect(await limiter.run(() async => 5), 5);
  });

  test('очередь полна: сразу отказ', () async {
    final limiter = Limiter(1, maxWaiting: 1);
    final first = Completer<void>();
    final all = [limiter.run(() => first.future), limiter.run(() async {})];
    await expectLater(limiter.run(() async {}), throwsA(isA<ApiError>()));
    first.complete();
    await Future.wait(all);
  });
}
