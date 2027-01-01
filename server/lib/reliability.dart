import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'deadlines.dart';
import 'db.dart';
import 'http.dart';
import 'schedule.dart';

/// Надёжность мастера: сколько заявок он берёт и что бывает за отказы.
///
/// Очки, доли и уровни считает база, функции в миграции 008. На звёзды это
/// не влияет. Здесь паузы и то, что видит сам мастер.

/// Отправляет на паузу всех, кому пора. С [master] только его.
///
/// Вызывать можно сколько угодно раз и одновременно: вторую паузу поверх
/// идущей не даст база.
Future<void> startPauses(Session db, DateTime now, {int? master}) => db.rows(
  '''
  INSERT INTO master_pauses (master_id, starts_at, ends_at, points, total)
  SELECT master_id, @now::timestamptz, @now::timestamptz
    + make_interval(days => next_pause_days(master_id, @now::timestamptz)),
    points, total
  FROM master_reliability(@now::timestamptz, @master::bigint)
  WHERE level = 'paused' AND paused_until IS NULL
  ON CONFLICT DO NOTHING
  ''',
  {'now': now, 'master': master},
);

/// До какого времени у мастера нет новых заявок. null: паузы нет.
Future<DateTime?> pausedUntil(Session db, int master, DateTime now) async {
  final row = await db.row(
    'SELECT max(ends_at) AS until FROM master_pauses '
    'WHERE master_id = @master AND ends_at > @now::timestamptz',
    {'master': master, 'now': now},
  );
  return row!['until'] as DateTime?;
}

/// Сколько баллов прибавит ответ, какой станет уровень и на сколько дней
/// пауза, если дойдёт до неё.
typedef AnswerCost = ({double cost, String level, int? pauseDays});

/// Чем для мастера кончится отказ от заявки и чем молчание до конца срока.
/// [silenceResult]: что станет с заявкой, `accepted`, `expired`, `moving`
/// (время достанется тому, кто попросил раньше) или `clientChooses`.
typedef Answers = ({
  AnswerCost decline,
  AnswerCost silence,
  String silenceResult,
});

/// Все заявки мастера без ответа. Считает теми же правилами, что и сами
/// ответы: второй отказ одному клиенту ничего не добавит, а во время паузы
/// счёта нет.
Future<Map<int, Answers>> answerResults(
  Session db,
  int master,
  DateTime now,
) async {
  final rows = await db.rows(
    '''
    WITH waiting AS (
      SELECT id, client_id,
        coalesce(travel_level IN ('outside', 'unknown'), false) AS is_far,
        status = 'moving' AS is_moving,
        -- Отдал это время другому: отказать ничего не стоит.
        status = 'moving' AND move_reason = 'taken' AS is_free,
        -- Кто просил то же время раньше. За пределами зоны заявка
        -- сама не закрепляется, такие не в счёт.
        status = 'pending' AND EXISTS (SELECT 1 FROM bookings o
          WHERE o.master_id = b.master_id AND o.status = 'pending'
            AND NOT o.holds AND o.starts_at = b.starts_at
            AND coalesce(o.travel_level, 'inside') IN ('inside', 'near')
            AND (o.requested_at, o.id) < (b.requested_at, b.id)) AS is_second
      FROM bookings b WHERE master_id = @master AND status IN ('pending', 'moving')
    ), before AS (
      SELECT client_id, max(points) AS points
      FROM reliability_answers(@now::timestamptz, @master)
      WHERE counted AND kind IN ('declined', 'declined_far', 'silent')
      GROUP BY client_id
    )
    SELECT w.id, a.answer, w.is_far, w.is_moving, w.is_second, x.cost, CASE WHEN r.paused_until IS NULL
        THEN reliability_level(r.points + x.cost, r.total + x.added)
        ELSE 'paused' END AS level,
      r.paused_until IS NULL AS counts,
      next_pause_days(@master, @now::timestamptz) AS days
    FROM waiting w
    -- Молчание у своей зоны это согласие, оно ничего не стоит.
    CROSS JOIN LATERAL (VALUES
      ('decline', CASE WHEN w.is_free THEN 0
        ELSE setting(CASE WHEN w.is_far THEN 'decline_far_points'
          ELSE 'decline_points' END) END),
      ('silence', CASE WHEN w.is_far OR w.is_moving THEN setting('silent_points') ELSE 0 END)
    ) a (answer, cost)
    CROSS JOIN master_reliability(@now::timestamptz, @master) r
    LEFT JOIN before b ON b.client_id = w.client_id
    CROSS JOIN LATERAL (SELECT
      CASE WHEN r.paused_until IS NULL
        THEN greatest(a.cost - coalesce(b.points, 0), 0) ELSE 0 END AS cost,
      -- Отказ, который не считается, не попадает и в число заявок.
      CASE WHEN a.answer = 'decline' AND w.is_free THEN 0
        WHEN b.client_id IS NULL OR a.cost = 0 THEN 1 ELSE 0 END AS added) x
    ''',
    {'master': master, 'now': now},
  );
  final costs = {
    for (final row in rows)
      (row['id'], row['answer']): (
        cost: _points(row['cost']),
        level: row['level'] as String,
        pauseDays: row['counts'] as bool && row['level'] == 'paused'
            ? row['days'] as int
            : null,
      ),
  };
  return {
    for (final row in rows)
      row['id'] as int: (
        decline: costs[(row['id'], 'decline')]!,
        silence: costs[(row['id'], 'silence')]!,
        silenceResult: switch (row) {
          {'is_moving': true} => 'clientChooses',
          {'is_far': true} => 'expired',
          {'is_second': true} => 'moving',
          _ => 'accepted',
        },
      ),
  };
}

/// В базе сотые балла, наружу баллы.
double _points(Object? hundredths) => (hundredths as int) / 100;

/// Отказы мастера: уровень, пауза и что на них повлияло.
void addReliabilityRoutes(Router router, Pool<void> db, Clock clock) {
  /// Уровень вошедшего мастера и всё, что к нему привело.
  router.get('/me/reliability', (Request request) async {
    final user = await requireMaster(request, db);
    final now = clock();
    await closeOverdue(db, now);
    await startPauses(db, now, master: user);
    return json(await _load(db, user, now));
  });
}

/// Всё для экрана «Надёжность».
Future<Row> _load(Session db, int master, DateTime now) async {
  final settings = await Settings.load(db);
  final pause = await db.row(
    'SELECT starts_at, ends_at, points, total FROM master_pauses '
    'WHERE master_id = @master AND ends_at > @now::timestamptz '
    'ORDER BY ends_at DESC LIMIT 1',
    {'master': master, 'now': now},
  );
  // Пока идёт пауза, показываем, с чем мастер на неё ушёл.
  final moment = pause == null ? now : pause['starts_at'] as DateTime;
  final values = {'master': master, 'moment': moment};
  final totals = (await db.row(
    '''
    SELECT r.points::int AS points, r.total::int AS total,
      reliability_level(r.points, r.total) AS level,
      next_pause_days(@master, @now::timestamptz) AS days,
      -- Сколько ещё отказов новым клиентам до уровня хуже нынешнего.
      (SELECT n FROM generate_series(1, 1000) n
        WHERE reliability_level(r.points + n * setting('decline_points'),
          r.total + n) NOT IN (reliability_level(r.points, r.total), 'ok')
        ORDER BY n LIMIT 1) AS declines
    FROM master_reliability(@moment::timestamptz, @master) r
    ''',
    {...values, 'now': now},
  ))!;
  final declines = totals['declines'] as int?;
  final next = pause != null || declines == null
      ? null
      : await db.row(
          'SELECT reliability_level(@points::bigint, @total::bigint) AS level',
          {
            'points':
                (totals['points'] as int) +
                declines * settings['decline_points'],
            'total': (totals['total'] as int) + declines,
          },
        );
  final public = await db.row(
    'SELECT accepts_of_10 FROM master_reliability(@now::timestamptz, @master)',
    {'master': master, 'now': now},
  );
  final items = await db.rows('''
    SELECT r.booking_id AS "bookingId", r.kind, r.at, r.points, r.once, r.counted,
      b.starts_at AS "startsAt", c.name AS "clientName", b.task
    FROM reliability_answers(@moment::timestamptz, @master) r
    JOIN bookings b ON b.id = r.booking_id
    JOIN users c ON c.id = b.client_id
    WHERE r.kind <> 'answered'
    ORDER BY r.at DESC, r.booking_id DESC LIMIT 100
    ''', values);
  final points = (pause ?? totals)['points'] as int;
  final total = (pause ?? totals)['total'] as int;
  return {
    'level': pause == null ? totals['level'] : 'paused',
    'points': _points(points),
    'total': total,
    // Вниз: 29,9% это ещё не 30.
    'percent': total == 0 ? 0 : points ~/ total,
    'days': settings['reliability_days'],
    'pausedUntil': pause?['ends_at'],
    'nextPauseDays': totals['days'],
    'next': next == null
        ? null
        : {'level': next['level'], 'declines': declines},
    'levels': [
      for (final level in ['warning', 'lowered', 'paused'])
        {
          'level': level,
          'points': _points(settings['${level}_points']),
          'percent': settings['${level}_percent'],
        },
    ],
    'acceptsOf10': public!['accepts_of_10'],
    'items': [
      for (final row in items)
        {
          for (final MapEntry(:key, :value) in row.entries)
            if (key != 'once' && key != 'points') key: value,
          'points': _points(row['points']),
          // Почему не считается: `sameClient` или осталось до прошлой паузы.
          'reason': row['counted'] as bool
              ? null
              : (row['once'] as bool ? 'beforePause' : 'sameClient'),
        },
    ],
  };
}
