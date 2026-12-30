import '../models/master.dart';
import 'session.dart';
import 'test_data.dart';

/// Все мастера, которых видят клиенты: тестовые и вошедший мастер, как только
/// он выложит первую работу. Главная и поиск берут мастеров только отсюда.
List<Master> get catalogMasters => [
  if (session.works.isNotEmpty) ?session.ownMaster,
  ...testMasters,
];
