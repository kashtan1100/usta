import 'master.dart';
import 'work.dart';

/// Когда нужен мастер.
enum OrderDay {
  today('common.today'),
  tomorrow('common.tomorrow'),
  thisWeek('order.thisWeek'),
  notUrgent('order.notUrgent');

  const OrderDay(this.labelKey);

  final String labelKey;

  /// Точный день, если он известен. [now]: когда заявку отправили.
  DateTime? date(DateTime now) => switch (this) {
    today => DateTime(now.year, now.month, now.day),
    tomorrow => DateTime(now.year, now.month, now.day + 1),
    thisWeek || notUrgent => null,
  };

  /// Если не срочно, время можно не выбирать.
  bool get needsTime => this != notUrgent;
}

/// Удобное время, часы от и до.
enum OrderTime {
  morning(9, 12),
  noon(12, 15),
  afternoon(15, 18),
  evening(18, 21);

  const OrderTime(this.from, this.to);

  final int from;
  final int to;

  String get label => '$from–$to';

  /// Можно ли выбрать: сегодня нельзя назначить на время, которое прошло.
  bool isFree(OrderDay? day, DateTime now) =>
      day != OrderDay.today || now.hour < to;
}

/// Заявка мастеру. На каждую можно оставить один отзыв.
class Order {
  const Order({
    required this.master,
    required this.task,
    required this.day,
    required this.address,
    required this.created,
    this.time,
    this.work,
    this.photos = const [],
  });

  final Master master;

  /// Работа из каталога, если просят «так же».
  final Work? work;
  final String task;

  /// Как сейчас, имена рисунков для `AppImage`.
  final List<String> photos;
  final OrderDay day;

  /// Бывает null, только если не срочно.
  final OrderTime? time;
  final String address;
  final DateTime created;
}
