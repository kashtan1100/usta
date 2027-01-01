import '../models/booking.dart';
import '../models/payment.dart';
import '../models/schedule.dart';
import '../models/staff/log_entry.dart';
import '../models/staff/person.dart';
import '../models/staff/staff_booking.dart';
import '../models/staff/staff_ticket.dart';
import '../models/support.dart';
import '../ui_kit/components/app_badges.dart';
import 'formats.dart';
import 'translations.dart';

/// Панель админа словами: люди, заказы, события и журнал. Здесь говорим
/// о клиенте и мастере со стороны, а не «вы», как в самом приложении.
extension StaffLabels on Translations {
  /// Имя или «Без имени, №12».
  String personName(PersonRef person) => nameOr(person.name, person.id);

  String nameOr(String name, int id) =>
      name.isEmpty ? this('staff.noName', {'id': '$id'}) : name;

  /// «5 января, 14:05» по Ташкенту.
  String staffTime(DateTime value) {
    final local = toTashkent(value);
    return '${date(local, now: toTashkent(DateTime.now()))}, ${time(local)}';
  }

  String staffDay(DateTime value) =>
      date(toTashkent(value), now: toTashkent(DateTime.now()));

  /// Состояние заказа. null: сервер новее приложения.
  String bookingState(BookingStatus? status) =>
      status == null ? '—' : this('staff.status.${status.name}');

  /// Что с платежом: «оплачено», «вернули».
  String paymentState(PaymentStatus? status) =>
      status == null ? '—' : this('travel.${status.name}Short');

  /// Что случилось с заказом. Незнакомое событие показываем, как есть:
  /// в споре важна каждая строка.
  String bookingEvent(String kind) {
    // Деньги за проезд и за работу: одни и те же события.
    for (final (prefix, label) in [
      ('travel_', 'travel.title'),
      ('work_', 'money.labor'),
    ]) {
      if (!kind.startsWith(prefix)) continue;
      final money = 'staff.event.money_${kind.substring(prefix.length)}';
      if (has(money)) return '${this(label)}: ${this(money)}';
    }
    final key = 'staff.event.$kind';
    return has(key) ? this(key) : kind;
  }

  String ratingEventName(String kind) {
    final key = 'staff.rating.$kind';
    return has(key) ? this(key) : kind;
  }

  /// Что сделал сотрудник.
  String logAction(LogEntry entry) {
    final key = 'staff.log.${entry.action.replaceAll('.', '_')}';
    return has(key) ? this(key) : entry.action;
  }

  /// Что именно поменялось, по строке на поле: «Имя: Олег → Олим».
  List<String> logDetails(LogEntry entry) => [
    for (final MapEntry(:key, :value) in entry.after.entries)
      if (has('staff.field.$key'))
        if (_logValue(key, value) case final text?)
          [
            '${this('staff.field.$key')}: ',
            if (_logValue(key, entry.before[key]) case final old?
                when old != text)
              '$old → ',
            text,
          ].join(),
  ];

  static const _sums = {
    'labor',
    'materials',
    'laborBack',
    'materialsBack',
    'travel',
    'price',
  };

  /// null: показать нечего.
  String? _logValue(String key, Object? value) => switch (value) {
    null || '' || [] || 0 => null,
    final bool isOn => this(isOn ? 'staff.yes' : 'staff.no'),
    final int amount when _sums.contains(key) => sum(amount),
    final String name when key == 'travelTo' => this(
      name == 'master' ? 'booking.master' : 'booking.client',
    ),
    final String name when key == 'winner' => this('staff.winner.$name'),
    final String kind when key == 'kind' => ratingEventName(kind),
    final List<dynamic> trades when key == 'trades' =>
      trades.map((name) => this('trade.$name')).join(', '),
    final String role when key == 'role' => this('staff.role.$role'),
    'no_show' when key == 'status' => this('staff.status.noShow'),
    final String status when key == 'status' =>
      has('staff.status.$status') ? this('staff.status.$status') : status,
    final String text when key == 'until' => switch (DateTime.tryParse(text)) {
      final time? => staffTime(time),
      null => null,
    },
    // Номера заказов, а не их число.
    final List<dynamic> items =>
      items.map((item) => item is int ? '№$item' : '$item').join(', '),
    _ => '$value',
  };

  /// Чей ход в обращении, глазами сотрудника.
  String staffTicketState(StaffTicketInfo info) => switch (info.state) {
    TicketState.support => this('staff.ticket.waiting'),
    TicketState.user => this('staff.ticket.answered'),
    TicketState.closed => this('support.state.closed'),
  };

  String ticketEvent(TicketEvent event) => [
    switch (event.kind) {
      'transfer' when event.to != null => this('staff.ticket.toName', {
        'name': event.to!,
      }),
      'transfer' => this('staff.ticket.toQueue'),
      'take' => this('staff.ticket.taken'),
      'close' => this('staff.ticket.closedEvent'),
      'reopen' => this('staff.ticket.reopened'),
      _ => event.kind,
    },
    ?event.by,
    staffTime(event.at),
  ].join(', ');

  /// «Работа 100 000 сум, Материалы 50 000 сум» или «Проезд 85 000 сум».
  String moneyParts(MoneyParts parts, {bool isTravel = false}) => [
    if (parts.labor > 0 || parts.materials == 0)
      '${this(isTravel ? 'travel.title' : 'money.labor')} ${sum(parts.labor)}',
    if (parts.materials > 0)
      '${this('money.materials')} ${sum(parts.materials)}',
  ].join(', ');
}

extension StaffBookingTone on BookingStatus? {
  AppStatusTone get tone => switch (this) {
    BookingStatus.pending || BookingStatus.moving => AppStatusTone.waiting,
    BookingStatus.accepted ||
    BookingStatus.working ||
    BookingStatus.done => AppStatusTone.good,
    BookingStatus.noShow => AppStatusTone.bad,
    _ => AppStatusTone.neutral,
  };
}

extension StaffTicketTone on StaffTicketInfo {
  /// Медовый: ход за сотрудником.
  AppStatusTone get tone => switch (state) {
    TicketState.support => AppStatusTone.waiting,
    TicketState.user => AppStatusTone.good,
    TicketState.closed => AppStatusTone.neutral,
  };
}
