import '../models/master.dart';
import 'reviews.dart';
import 'session.dart';
import 'test_data.dart';

/// Все мастера, которых видят клиенты: тестовые и вошедший мастер, как только
/// он выложит первую работу. Главная и поиск берут мастеров только отсюда.
///
/// Отзывы пользователя уже учтены. Чтобы экран обновлялся, слушать `session`
/// и `reviews`.
List<Master> get catalogMasters => [
  for (final master in [
    if (session.works.isNotEmpty) ?session.ownMaster,
    ...testMasters,
  ])
    master.withReviews(reviews.forMaster(master.id)),
];

/// Тот же мастер со свежими отзывами. Нужен там, где мастера получили раньше:
/// из переписки или заявки.
Master currentMaster(Master master) => catalogMasters.firstWhere(
  (current) => current.id == master.id,
  orElse: () => master,
);
