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
