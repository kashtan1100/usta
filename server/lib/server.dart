import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'auth.dart';
import 'avatars.dart';
import 'blocks.dart';
import 'bookings.dart';
import 'calls.dart';
import 'chats.dart';
import 'config.dart';
import 'favorites.dart';
import 'files.dart';
import 'google.dart';
import 'http.dart';
import 'logins.dart';
import 'map.dart';
import 'masters.dart';
import 'earnings.dart';
import 'payments.dart';
import 'places.dart';
import 'reliability.dart';
import 'reviews.dart';
import 'schedule.dart';
import 'sms.dart';
import 'staff.dart';
import 'staff_bookings.dart';
import 'staff_fixes.dart';
import 'staff_money.dart';
import 'staff_people.dart';
import 'support.dart';
import 'telegram.dart';
import 'zones.dart';

/// Все адреса сервера. Новый раздел: свой файл в `lib` и строка здесь.
///
/// [telegram] запускает тот, кто его создал. [payments] общие с таймером
/// `watchOverdue`. [calls]: идущие звонки, [files]: фото. [sms], [google], [mapClient] и [clock] нужны тестам.
Handler createHandler(
  Pool<void> db,
  Config config, {
  TelegramBot? telegram,
  SmsSender? sms,
  GoogleLogin? google,
  http.Client? mapClient,
  Payments? payments,
  Calls? calls,
  Files? files,
  Clock clock = DateTime.now,
}) {
  final logins = Logins(db);
  payments ??= Payments(paymentsFrom(config), clock: clock);
  final router = Router(notFoundHandler: (_) => throw ApiError.notFound);
  router.get('/health', (_) async {
    await db.execute('SELECT 1');
    return json({'ok': true});
  });
  addMasterRoutes(router, db, clock);
  addScheduleRoutes(router, db, clock);
  addBookingRoutes(router, db, payments, clock);
  addZoneRoutes(router, db, payments);
  addReviewRoutes(router, db);
  addReliabilityRoutes(router, db, clock);
  addEarningsRoutes(router, db, clock);
  addChatRoutes(router, db, clock);
  calls ??= Calls(db, config, clock: clock);
  addCallRoutes(router, db, calls);
  addAccountRoutes(router, db, clock);
  files ??= Files(db, config, clock: clock);
  addFileRoutes(router, files);
  addAvatarRoutes(router, db, files, clock);
  addPlaceRoutes(router, db);
  addStaffRoutes(router, db, clock);
  addBlockRoutes(router, db, payments, calls, clock);
  addStaffBookingRoutes(router, db, payments, clock);
  addStaffPeopleRoutes(router, db, clock);
  addStaffMoneyRoutes(router, db, payments, clock);
  addStaffFixRoutes(router, db, payments, clock);
  addSupportRoutes(router, db, files, clock);
  addFavoriteRoutes(router, db);
  addMapRoutes(router, config, client: mapClient);
  addAuthRoutes(
    router,
    logins,
    config,
    sms: sms ?? smsFrom(config),
    telegram: telegram,
    google: google ?? GoogleLogin(config, logins),
    clock: clock,
  );
  return const Pipeline()
      .addMiddleware(apiMiddleware(clock: clock))
      .addHandler(router.call);
}
