import '../../models/staff/staff_booking.dart';
import '../json.dart';
import '../paged.dart';
import 'staff.dart';
import 'staff_json.dart';
import 'staff_people.dart';

/// Какие заказы показать. Статусы сгруппированы: семи чипов хватает.
enum BookingFilter {
  all(null),
  pending('pending'),
  accepted('accepted'),
  working('working'),
  done('done'),
  cancelled('cancelled'),
  noShow('no_show');

  const BookingFilter(this.status);

  /// Имя на сервере.
  final String? status;

  String get labelKey => status == null ? 'common.all' : 'staff.status.$name';
}

/// Страница заказов. [number]: номер заказа целиком.
Future<ListPage<StaffBookingRow>> loadStaffBookings(
  Object? before, {
  int? number,
  int? userId,
  BookingFilter filter = BookingFilter.all,
  BookingIssue? issue,
}) async {
  final json = await staff.request(
    'GET',
    staffPath('/staff/bookings', {
      'q': ?number,
      'userId': ?userId,
      'status': ?filter.status,
      'issue': ?issue?.name,
      'before': ?before,
    }),
  );
  return staffPage(json, staffBookingRowFromJson);
}

/// Страница споров. Открытые: сначала те, кто ждёт дольше.
Future<ListPage<DisputeRow>> loadDisputes(
  Object? before, {
  required bool isWork,
  required bool isOpen,
}) async {
  final json = await staff.request(
    'GET',
    staffPath('/staff/disputes', {
      'kind': isWork ? 'work' : 'noShow',
      'state': isOpen ? 'open' : 'closed',
      'before': ?before,
    }),
  );
  return staffPage(json, disputeRowFromJson);
}

Future<StaffBooking> loadStaffBooking(int id) async => staffBookingFromJson(
  await staff.request('GET', '/staff/bookings/$id') as Json,
);

/// Адрес клиента. Просмотр остаётся в журнале.
Future<StaffAddress> openAddress(int id, String reason) async =>
    staffAddressFromJson(
      await staff.change('POST', '/staff/bookings/$id/address', {
        'reason': reason,
      }) as Json,
    );

/// Переписка клиента и мастера, сначала новые. Следующие страницы просят
/// с той же причиной, второй раз просмотр не считается.
Future<ListPage<PairMessage>> openPairMessages(
  int id,
  Object? before, {
  required String reason,
}) async {
  final json = await staff.request('POST', '/staff/bookings/$id/messages', {
    'reason': reason,
    'before': ?before,
  });
  final page = staffPage(json, pairMessageFromJson);
  // Сервер отдаёт страницу от старых к новым.
  return (items: page.items.reversed.toList(), next: page.next);
}

/// Всё ниже отвечает заказом целиком, каким он стал.
Future<StaffBooking> _change(String path, Map<String, Object?> body) async =>
    staffBookingFromJson(await staff.change('POST', path, body) as Json);

/// Считать ли отказ или молчание мастера в его надёжность.
Future<StaffBooking> setReliabilityCounted(
  int id, {
  required bool isCounted,
  required String reason,
}) => _change('/staff/bookings/$id/reliability', {
  'counted': isCounted,
  'reason': reason,
});

/// Отменяет без последствий для обоих. [travelToMaster]: плату за проезд
/// получит мастер, иначе она вернётся клиенту.
Future<StaffBooking> cancelBooking(
  int id, {
  required bool travelToMaster,
  required String reason,
}) => _change('/staff/bookings/$id/cancel', {
  'travelTo': travelToMaster ? 'master' : 'client',
  'reason': reason,
});

/// Останавливает деньги за работу до решения.
Future<StaffBooking> holdMoney(int id, String reason) =>
    _change('/staff/bookings/$id/hold', {'reason': reason});

Future<StaffBooking> resolveNoShow(
  int id, {
  required bool isMasterRight,
  required String reason,
}) => _change('/staff/bookings/$id/resolve-no-show', {
  'winner': isMasterRight ? 'master' : 'client',
  'reason': reason,
});

/// [back]: сколько вернуть клиенту. [stake]: сколько было на кону, когда
/// сотрудник смотрел на экран. Сумма успела измениться: `refundChanged`.
Future<StaffBooking> resolveWork(
  int id, {
  required MoneyParts back,
  required MoneyParts stake,
  required String reason,
}) => _change('/staff/bookings/$id/resolve-work', {
  'laborBack': back.labor,
  'materialsBack': back.materials,
  'total': stake.total,
  'reason': reason,
});

/// Возврат денег, которые уже у мастера. С тем же [key] второй раз
/// не вернёт, поэтому после обрыва можно звать ещё раз. [left]: сколько можно
/// было вернуть, когда сотрудник смотрел на экран.
Future<StaffBooking> refundPayment(
  int paymentId, {
  required String key,
  required MoneyParts back,
  required MoneyParts left,
  required String reason,
}) => _change('/staff/payments/$paymentId/refund', {
  'key': key,
  'labor': back.labor,
  'materials': back.materials,
  'left': left.total,
  'reason': reason,
});

/// Спрятанный отзыв не видят и не считают в рейтинге.
Future<StaffBooking> setReviewHidden(
  int bookingId, {
  required bool isHidden,
  required String reason,
}) => _change('/staff/reviews/$bookingId/${isHidden ? 'hide' : 'show'}', {
  'reason': reason,
});

/// Отменённое событие в рейтинг не идёт.
Future<StaffBooking> setRatingVoided(
  int eventId, {
  required bool isVoided,
  required String reason,
}) => _change(
  '/staff/rating-events/$eventId/${isVoided ? 'void' : 'restore'}',
  {'reason': reason},
);
