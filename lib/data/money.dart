import 'package:flutter/foundation.dart';

import '../models/earnings.dart';
import '../models/reliability.dart';
import 'api.dart';
import 'json.dart';
import 'paged.dart';
import 'session.dart';

/// Заработок и надёжность вошедшего мастера. Считает всё сервер.
/// При отказе бросают [ApiException].

/// Уровень, за что он такой и сколько осталось до следующего.
Future<Reliability> loadReliability() async => reliabilityFromJson(
  await session.request('GET', '/me/reliability') as Json,
);

/// Записи, за которые платили, сначала новые. [onTotal]: итог, он один
/// на все страницы.
Future<ListPage<EarningItem>> loadEarnings(
  Object? before, {
  required void Function(Earnings total) onTotal,
}) async {
  final json = await session.request(
    'GET',
    '/me/earnings${before == null ? '' : '?before=$before'}',
  ) as Json;
  onTotal(earningsFromJson(json));
  return (
    items: [
      for (final item in json['items'] as List)
        earningItemFromJson(item as Json),
    ],
    next: json['next'] as Object?,
  );
}

/// Надёжность вошедшего мастера для карточек в кабинете и в записях.
final reliability = ReliabilityData();

/// Надёжность вошедшего мастера.
class ReliabilityData extends ChangeNotifier {
  Reliability? _value;
  ApiException? _error;

  /// Чья она. После выхода чужую не показываем.
  int? _owner;
  int _request = 0;

  bool get _isMine => _owner != null && _owner == session.account?.id;

  /// null, пока ни разу не загрузили.
  Reliability? get value => _isMine ? _value : null;

  /// Почему не обновилась. Прежняя при этом остаётся в [value].
  ApiException? get error => _isMine ? _error : null;

  Future<void> load() async {
    final owner = session.account?.id;
    if (owner == null || session.ownMaster == null) return;
    final request = ++_request;
    Reliability? loaded;
    ApiException? error;
    try {
      loaded = await loadReliability();
    } on ApiException catch (failure) {
      error = failure;
    }
    // Пока ждали, запросили ещё раз: тот ответ новее.
    if (request != _request) return;
    _value = loaded ?? value;
    _owner = owner;
    _error = error;
    notifyListeners();
  }
}
