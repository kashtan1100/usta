import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'estimates.dart';
import 'http.dart';
import 'masters.dart';
import 'schedule.dart';

/// Кем человек пользуется приложением. У одного могут быть обе роли.
const roles = {'client', 'master'};

/// Те же имена, что в приложении: `Trade` и `Experience`.
const tradeNames = {
  'plumber', 'electrician', 'finishing', 'tiling', //
  'furniture', 'climate', 'welding',
};

/// Стаж мастера.
const experienceNames = {'under1', 'from1to3', 'from4to8', 'over9'};

/// Пока фото это рисунки из приложения, чужих имён быть не может.
/// Когда появится загрузка фото, проверять здесь, что файл загрузил сам мастер.
const images = {
  'before', 'bathroom', 'bathroom_cover', 'shower', 'sink', //
  'faucet', 'boiler', 'panel', 'lamps', 'sockets',
};

/// Свой аккаунт. Чей он, решает только ключ входа: номера человека
/// в запросах нет, поэтому чужие данные изменить нельзя.
/// Каждый адрес отвечает аккаунтом целиком.
void addAccountRoutes(Router router, Pool<void> db, Clock clock) {
  router.get(
    '/me',
    (Request request) async => json(
      await loadMe(
        db,
        await requireUser(request, db, allowBlocked: true),
        clock(),
      ),
    ),
  );

  // Роль, имя или и то и другое.
  router.patch('/me', (Request request) async {
    final user = await requireUser(request, db);
    final body = await readJson(request);
    await db.rows(
      'UPDATE users SET role = coalesce(@role, role), '
      'name = coalesce(@name, name) WHERE id = @id',
      {
        'role': body['role'] == null ? null : body.oneOf('role', roles),
        'name': body['name'] == null ? null : body.text('name', max: 80),
        'id': user,
      },
    );
    return json(await loadMe(db, user, clock()));
  });

  // Анкета мастера: первая и все правки.
  router.put('/me/master', (Request request) async {
    final user = await requireUser(request, db);
    final body = await readJson(request);
    final name = body.text('fullName', max: 80);
    final trades = body.texts('trades').toSet();
    final other = body['otherTrade'] == true;
    if (!tradeNames.containsAll(trades) || (trades.isEmpty && !other)) {
      throw ApiError.badRequest;
    }
    final hourPrice = body['hourPrice'] == null
        ? null
        : body.integer('hourPrice');
    if (hourPrice != null) checkHourPrice(hourPrice, await Settings.load(db));
    final point = body.point();
    final values = {
      'hourPrice': hourPrice,
      'hasHourPrice': body.containsKey('hourPrice'),
      'id': user,
      'name': name,
      'trades': textArray(trades),
      'other': other,
      'experience': body.oneOf('experience', experienceNames),
      'districts': body.text('districts'),
      'price': body.integer('priceFrom', min: 1),
      'lat': point?.lat,
      'lng': point?.lng,
      'hasPoint': body.containsKey('lat'),
    };
    await db.runTx((tx) async {
      await tx.rows('''
        INSERT INTO masters (id, full_name, trades, other_trade, experience,
          districts, price_from, hour_price, lat, lng)
        VALUES (@id, @name, @trades, @other, @experience, @districts, @price,
          @hourPrice::int, @lat::float8, @lng::float8)
        ON CONFLICT (id) DO UPDATE SET full_name = excluded.full_name,
          trades = excluded.trades, other_trade = excluded.other_trade,
          experience = excluded.experience, districts = excluded.districts,
          price_from = excluded.price_from,
          -- Старое приложение о цене за час не знает.
          hour_price = CASE WHEN @hasHourPrice THEN excluded.hour_price
            ELSE masters.hour_price END,
          -- Приложение без карты точку не присылает, стирать её нельзя.
          lat = CASE WHEN @hasPoint THEN excluded.lat ELSE masters.lat END,
          lng = CASE WHEN @hasPoint THEN excluded.lng ELSE masters.lng END
        ''', values);
      await tx.rows(
        "UPDATE users SET name = @name WHERE id = @id AND name = ''",
        {'name': name, 'id': user},
      );
    });
    return json(await loadMe(db, user, clock()));
  });

  router.post('/me/works', (Request request) async {
    final user = await requireUser(request, db);
    final body = await readJson(request);
    final before = body['before'] == null ? null : body.oneOf('before', images);
    final more = body.texts('morePhotos');
    if (!images.containsAll(more)) throw ApiError.badRequest;
    final values = {
      'id': user,
      'title': body.text('title', max: 60),
      'category': body.text('category', max: 30),
      'image': body.oneOf('image', images),
      'before': before,
      'more': textArray(more),
      'term': body.integer('termHours', min: 1, max: 24 * 999),
      'price': body.integer('price', min: 1),
      'done': textArray(body.texts('done', maxCount: 50, max: 500)),
    };
    // Без анкеты мастера вставлять некуда.
    final added = await db.row('''
      INSERT INTO works (master_id, title, category, image, before, more_photos,
        term_hours, price, done)
      SELECT id, @title, @category, @image, @before, @more, @term, @price, @done
      FROM masters WHERE id = @id RETURNING id
      ''', values);
    if (added == null) throw const ApiError(409, 'noMaster');
    return json(await loadMe(db, user, clock()));
  });
}

/// Кто вошёл: роль, имя, способы входа и анкета с работами, если она есть.
///
/// `staff`: сотрудник ли он, `blocked`: до какого времени и за что
/// заблокирован. По `staff` только показываем вход в панель, права проверяет
/// `requireStaff`.
Future<Row> loadMe(Session db, int user, DateTime now) async {
  final row = await db.row(
    '''
    SELECT u.id, u.role, u.name, u.avatar, coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'provider', provider, 'display', display) ORDER BY provider)
      FROM identities WHERE user_id = u.id), '[]') AS identities,
      (SELECT role FROM active_staff WHERE id = u.id) AS staff,
      current_block(u.id, @now::timestamptz) AS blocked
    FROM users u WHERE u.id = @id
    ''',
    {'id': user, 'now': now},
  );
  if (row == null) throw ApiError.unauthorized;
  final block = readBlock(row['blocked']);
  final master = await loadMasters(db, now, id: user, exact: true);
  return {
    ...row,
    'blocked': block == null
        ? null
        : {'until': block.until, 'reason': block.reason},
    'master': master.firstOrNull,
  };
}
