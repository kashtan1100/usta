-- Надёжность мастера, оплата работы с комиссией и отзыв после оплаты.

INSERT INTO settings VALUES
  -- Надёжность. Очки здесь в сотых: 100 это один балл.
  ('reliability_days',    30, 'За сколько последних дней считаем отказы мастера'),
  ('reliability_from', extract(epoch FROM now())::int,
    'С какого момента считаем отказы (секунды Unix): раньше этих правил не было'),
  ('decline_points',     100, 'Отказ от заявки в зоне, чуть дальше или у мастера без зоны, сотые балла'),
  ('decline_far_points',  50, 'Отказ от заявки за пределами зоны, сотые балла'),
  ('silent_points',      100, 'Промолчал, когда договаривались о проезде и была его очередь, сотые балла'),
  ('no_show_points',     200, 'Подтверждённая неявка, сотые балла'),
  ('warning_points',     200, 'Предупреждение: от скольких очков, сотые балла'),
  ('warning_percent',     30, 'Предупреждение: и от какой доли, %'),
  ('lowered_points',     300, 'Ниже в каталоге: от скольких очков, сотые балла'),
  ('lowered_percent',     40, 'Ниже в каталоге: и от какой доли, %'),
  ('paused_points',      500, 'Пауза без новых заявок: от скольких очков, сотые балла'),
  ('paused_percent',      60, 'Пауза без новых заявок: и от какой доли, %'),
  ('pause_days',           3, 'Сколько дней длится первая пауза'),
  ('pause_days_second',    7, 'Сколько дней длится вторая пауза'),
  ('pause_days_next',     14, 'Сколько дней длится третья пауза и все следующие'),
  ('pause_memory_days',   90, 'Сколько дней помним прошлую паузу, чтобы следующая была длиннее'),
  ('accept_rate_min',      5, 'Клиент видит «принимает N из 10», когда заявок не меньше этого'),
  -- Оплата работы.
  ('fee_bps',            100, 'Комиссия сервиса с мастера, сотые процента: 100 это 1%'),
  ('work_price_min',   10000, 'Меньше этой суммы за работу назвать нельзя, сум'),
  ('work_price_max', 100000000, 'Больше этой суммы за работу назвать нельзя, сум'),
  ('work_offers_max',      3, 'Сколько раз мастер может назвать цену одной работы'),
  ('work_bill_days',      14, 'Сколько дней после окончания работы можно назвать цену или заплатить самому'),
  ('work_answer_days',     3, 'Сколько дней мастер отвечает на сумму клиента. Потом клиент платит её без ответа'),
  ('work_pay_days',        3, 'Через сколько дней неоплаченный счёт закрывает клиенту новые заявки'),
  -- Вес отзыва.
  ('review_base',     200000, 'Отзыв о работе за такую сумму весит ровно 1, сум'),
  ('review_min_percent',  50, 'Меньше этого размер заказа вес отзыва не сделает, %'),
  ('review_max_percent', 300, 'Больше этого размер заказа вес отзыва не сделает, %'),
  ('review_repeat_days', 180, 'За сколько дней отзывы одного клиента одному мастеру считаются повторными'),
  ('review_repeat_percent', 50, 'Во сколько раз легче каждый следующий повторный отзыв, %'),
  ('review_large_from', 1000000, 'С какой суммы у отзыва есть отметка «крупный заказ», сум');

CREATE FUNCTION setting(name text) RETURNS int LANGUAGE sql STABLE AS $$
  SELECT value FROM settings WHERE key = name
$$;

-- ---------- Надёжность мастера ----------

-- Паузы: новых заявок нет, всё уже принятое идёт своим чередом.
-- Снять раньше: UPDATE master_pauses SET ends_at = now() WHERE master_id = 9 AND ends_at > now();
CREATE TABLE master_pauses (
  id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  master_id bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  starts_at timestamptz NOT NULL,
  ends_at   timestamptz NOT NULL,
  -- С чем ушёл на паузу: очки в сотых и сколько было заявок.
  points    int NOT NULL,
  total     int NOT NULL,
  CHECK (ends_at >= starts_at),
  -- Две паузы сразу не бывает, даже если их посчитали одновременно.
  CONSTRAINT master_pauses_one EXCLUDE USING gist
    (master_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
);

-- Уровень по очкам (в сотых) и числу заявок. Долю не делим, а сравниваем
-- умножением: так граница точная. paused здесь значит «пора на паузу».
CREATE FUNCTION reliability_level(points bigint, total bigint)
RETURNS text LANGUAGE sql STABLE AS $$
  SELECT coalesce((
    SELECT level FROM (VALUES (1, 'paused'), (2, 'lowered'), (3, 'warning')) AS l (n, level)
    WHERE points > 0 AND points >= setting(level || '_points')
      AND points >= total * setting(level || '_percent')
    ORDER BY n LIMIT 1), 'ok')
$$;

-- Все заявки, на которые мастер ответил или должен был ответить, по одной
-- строке на заявку.
--   kind: answered (в очки не идёт), declined, declined_far, silent, no_show.
--   once: false у второго и следующих отказов одному клиенту, их не считаем
--         нигде, иначе один человек утопил бы мастера заявками.
--   counted: идёт в нынешний счёт. После паузы счёт начинается заново.
CREATE FUNCTION reliability_answers(moment timestamptz, only_master bigint DEFAULT NULL)
RETURNS TABLE (master_id bigint, client_id bigint, booking_id bigint, kind text,
  at timestamptz, points int, once boolean, counted boolean)
LANGUAGE sql STABLE AS $$
  -- Настройки читаем один раз, а не на каждую заявку.
  WITH rules AS MATERIALIZED (
    SELECT setting('decline_points') AS declined,
      setting('decline_far_points') AS far, setting('silent_points') AS silent,
      setting('no_show_points') AS no_show,
      make_interval(hours => setting('dispute_hours')) AS to_dispute,
      moment - make_interval(days => setting('reliability_days')) AS since,
      to_timestamp(setting('reliability_from')) AS start
  ), pauses AS MATERIALIZED (
    SELECT p.master_id, max(p.ends_at) AS ends_at FROM master_pauses p
    WHERE p.starts_at < moment GROUP BY p.master_id
  ), found AS (
    SELECT b.master_id, b.client_id, b.id, k.kind, CASE k.kind
        WHEN 'silent' THEN (SELECT max(e.at) FROM booking_events e
          WHERE e.booking_id = b.id AND e.kind = 'expired')
        WHEN 'no_show' THEN coalesce(d.resolved_at, k.dispute_by)
        WHEN 'answered' THEN (SELECT min(e.at) FROM booking_events e
          WHERE e.booking_id = b.id AND (e.kind IN ('accepted', 'auto_accepted')
            OR e.kind = 'travel_offer' AND e.actor = 'master'))
        ELSE (SELECT max(e.at) FROM booking_events e
          WHERE e.booking_id = b.id AND e.kind = 'declined')
      END AS at
    FROM rules
    CROSS JOIN bookings b
    LEFT JOIN disputes d ON d.booking_id = b.id
    CROSS JOIN LATERAL (
      SELECT x.dispute_by, CASE
        WHEN b.status = 'declined' AND b.travel_level IN ('outside', 'unknown')
          THEN 'declined_far'
        WHEN b.status = 'declined' THEN 'declined'
        WHEN b.status = 'expired' AND b.turn = 'master' THEN 'silent'
        -- Подтверждена: спор проигран или время на него вышло.
        WHEN b.status = 'no_show' AND (d.winner = 'client'
          OR d.booking_id IS NULL AND x.dispute_by < moment) THEN 'no_show'
        ELSE 'answered' END AS kind
      FROM (SELECT b.no_show_at + rules.to_dispute AS dispute_by) x
    ) k
    WHERE (only_master IS NULL OR b.master_id = only_master)
      AND b.status <> 'pending'
      -- Ответ всегда раньше начала окна, позже бывает только неявка.
      AND (b.status = 'no_show'
        OR b.starts_at > rules.since)
  ), fresh AS (
    SELECT f.*, f.kind IN ('declined', 'declined_far', 'silent') AS refused,
      CASE f.kind WHEN 'declined' THEN rules.declined
        WHEN 'declined_far' THEN rules.far
        WHEN 'silent' THEN rules.silent
        WHEN 'no_show' THEN rules.no_show ELSE 0 END AS points,
      f.at >= coalesce(p.ends_at, '-infinity') AS is_fresh
    FROM rules
    CROSS JOIN found f
    LEFT JOIN pauses p ON p.master_id = f.master_id
    WHERE f.at <= moment
      AND f.at > rules.since AND f.at >= rules.start
  ), ranked AS (
    SELECT f.*, NOT f.refused OR row_number() OVER (
      PARTITION BY f.master_id, f.client_id, f.is_fresh, f.refused
      ORDER BY f.points DESC, f.at, f.id) = 1 AS once
    FROM fresh f
  )
  SELECT r.master_id, r.client_id, r.id, r.kind, r.at, r.points, r.once,
    r.once AND r.is_fresh
  FROM ranked r
$$;

-- Итог по мастерам. Пока идёт пауза, уровень paused и paused_until.
-- accepts_of_10: сколько из 10 заявок принимает, вниз до целого. NULL: мало заявок.
CREATE FUNCTION master_reliability(moment timestamptz, only_master bigint DEFAULT NULL)
RETURNS TABLE (master_id bigint, points bigint, total bigint, level text,
  paused_until timestamptz, accepts_of_10 int)
LANGUAGE sql STABLE AS $$
  SELECT m.id, coalesce(a.points, 0), coalesce(a.total, 0),
    CASE WHEN p.ends_at IS NOT NULL THEN 'paused'
      ELSE reliability_level(coalesce(a.points, 0), coalesce(a.total, 0)) END,
    p.ends_at,
    CASE WHEN a.seen > 0 AND a.seen >= setting('accept_rate_min')
      THEN (a.taken * 10 / a.seen)::int END
  FROM masters m
  LEFT JOIN (
    SELECT r.master_id,
      sum(r.points) FILTER (WHERE r.counted) AS points,
      count(*) FILTER (WHERE r.counted) AS total,
      count(*) FILTER (WHERE r.once) AS seen,
      count(*) FILTER (WHERE r.kind IN ('answered', 'no_show')) AS taken
    FROM reliability_answers(moment, only_master) r GROUP BY r.master_id
  ) a ON a.master_id = m.id
  LEFT JOIN LATERAL (SELECT max(x.ends_at) AS ends_at FROM master_pauses x
    WHERE x.master_id = m.id AND x.ends_at > moment) p ON true
  WHERE only_master IS NULL OR m.id = only_master
$$;

-- Сколько дней будет длиться следующая пауза.
CREATE FUNCTION next_pause_days(master bigint, moment timestamptz)
RETURNS int LANGUAGE sql STABLE AS $$
  SELECT setting(CASE count(*) WHEN 0 THEN 'pause_days'
    WHEN 1 THEN 'pause_days_second' ELSE 'pause_days_next' END)
  FROM master_pauses
  WHERE master_id = master
    AND ends_at > moment - make_interval(days => setting('pause_memory_days'))
$$;

-- ---------- Оплата работы ----------

-- Цены работы по порядку, только дописываются. Последняя сейчас обсуждается.
-- accepted: мастер согласился на сумму клиента, цена та же.
CREATE TABLE work_offers (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  side       text NOT NULL CHECK (side IN ('client', 'master')),
  price      int  NOT NULL CHECK (price > 0),
  accepted   boolean NOT NULL DEFAULT false CHECK (NOT accepted OR side = 'master'),
  at         timestamptz NOT NULL
);
CREATE INDEX work_offers_booking ON work_offers (booking_id, id);

-- За что платёж и сколько из него комиссия. Со списанного раньше её не было.
ALTER TABLE payments
  ADD COLUMN kind text NOT NULL DEFAULT 'travel' CHECK (kind IN ('travel', 'work')),
  ADD COLUMN fee  int  NOT NULL DEFAULT 0 CHECK (fee >= 0 AND fee <= amount);
ALTER TABLE payments ALTER COLUMN kind DROP DEFAULT, ALTER COLUMN fee DROP DEFAULT;

-- До целого сума, половина вверх: с 50 сум это 1, с 49 это 0.
CREATE FUNCTION service_fee(amount int) RETURNS int LANGUAGE sql STABLE AS $$
  SELECT round(amount::numeric * setting('fee_bps') / 10000)::int
$$;

-- Проезд и работу за одну запись можно списать по одному разу.
DROP INDEX payments_once;
CREATE UNIQUE INDEX payments_once ON payments (booking_id, kind) WHERE status <> 'failed';

CREATE OR REPLACE FUNCTION check_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.booking_id, NEW.key, NEW.provider, NEW.amount, NEW.kind, NEW.fee)
      IS DISTINCT FROM (OLD.booking_id, OLD.key, OLD.provider, OLD.amount, OLD.kind, OLD.fee) THEN
    RAISE EXCEPTION 'Сумму, комиссию и запись у платежа % менять нельзя', OLD.id;
  END IF;
  IF NEW.status <> OLD.status AND (OLD.status, NEW.status) NOT IN (
      ('charging', 'paid'), ('charging', 'failed'),
      ('paid', 'disputed'), ('paid', 'released'), ('paid', 'refunding'),
      ('disputed', 'released'), ('disputed', 'refunding'),
      ('refunding', 'refunded')) THEN
    RAISE EXCEPTION 'Платёж %: из % в % нельзя', OLD.id, OLD.status, NEW.status;
  END IF;
  RETURN NEW;
END $$;

-- Клиент заплатил, а с работой что-то не так. Решается вручную:
--   Что ждёт решения:  SELECT * FROM open_work_problems;
--   Прав мастер:       SELECT resolve_work_problem(123, 'master');  -- деньги ему
--   Прав клиент:       SELECT resolve_work_problem(123, 'client');  -- вернём всё
CREATE TABLE work_problems (
  booking_id  bigint PRIMARY KEY REFERENCES bookings ON DELETE CASCADE,
  reason      text NOT NULL,
  created_at  timestamptz NOT NULL,
  winner      text CHECK (winner IN ('master', 'client')),
  resolved_at timestamptz,
  CHECK ((winner IS NULL) = (resolved_at IS NULL))
);

CREATE VIEW open_work_problems AS
SELECT w.booking_id, m.full_name AS master, c.name AS client, b.starts_at,
       b.status, p.amount, w.created_at, w.reason, b.task, b.address
FROM work_problems w
JOIN bookings b ON b.id = w.booking_id
JOIN masters m ON m.id = b.master_id
JOIN users c ON c.id = b.client_id
LEFT JOIN payments p ON p.booking_id = b.id AND p.kind = 'work' AND p.status = 'disputed'
WHERE w.winner IS NULL
ORDER BY w.created_at;

-- Деньги возвращает сервер: он сам найдёт платёж в refunding.
CREATE FUNCTION settle_dispute(booking bigint, right_side text, what text) RETURNS void
LANGUAGE sql AS $$
  WITH decided AS (
    UPDATE payments
    SET status = CASE right_side WHEN 'master' THEN 'released' ELSE 'refunding' END,
        settled_at = CASE right_side WHEN 'master' THEN now() END,
        tried_at = NULL
    WHERE booking_id = booking AND kind = what AND status = 'disputed'
    RETURNING booking_id, kind, status
  )
  INSERT INTO booking_events (booking_id, kind, actor)
  SELECT booking_id, kind || '_' || status, 'system' FROM decided
$$;

CREATE FUNCTION resolve_work_problem(booking bigint, right_side text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE work_problems SET winner = right_side, resolved_at = now()
  WHERE booking_id = booking AND winner IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Открытой проблемы с работой по записи % нет', booking;
  END IF;
  PERFORM settle_dispute(booking, right_side, 'work');
END $$;

-- Как раньше, но спор о неявке решает судьбу только платы за проезд.
CREATE OR REPLACE FUNCTION resolve_dispute(booking bigint, right_side text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE disputes SET winner = right_side, resolved_at = now()
  WHERE booking_id = booking AND winner IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Открытого спора по записи % нет', booking;
  END IF;
  INSERT INTO booking_events (booking_id, kind, actor)
  VALUES (booking, CASE right_side WHEN 'master' THEN 'dispute_won' ELSE 'dispute_lost' END, 'system');
  IF right_side = 'client' THEN
    INSERT INTO rating_events (master_id, booking_id, kind)
    SELECT master_id, id, 'dispute_lost' FROM bookings WHERE id = booking;
  ELSE
    INSERT INTO client_events (client_id, booking_id, kind)
    SELECT client_id, id, 'false_no_show' FROM bookings WHERE id = booking;
  END IF;
  PERFORM settle_dispute(booking, right_side, 'travel');
END $$;

-- ---------- Вес отзыва ----------

-- multiplier: во сколько раз отзыв весит больше или меньше обычного. Размер
-- заказа, и ещё вдвое легче за каждый прошлый отзыв того же клиента.
-- Отзывы без оплаты (до этих правил) весят как раньше, 1.
-- weight уже с множителем, поэтому рейтинг и `/me/rating` считают одинаково.
CREATE OR REPLACE VIEW rating_votes AS
SELECT v.master_id, v.booking_id, 'review'::text AS kind, v.stars,
       rr.weight * v.multiplier AS weight, v.at, rr.enabled AS counted, rr.about,
       v.multiplier
FROM (
  SELECT b.master_id, r.booking_id, r.stars::numeric AS stars, r.created_at AS at,
    CASE WHEN p.amount IS NULL THEN 1 ELSE round(
      least(setting('review_max_percent') / 100.0,
        greatest(setting('review_min_percent') / 100.0,
          sqrt(p.amount::numeric / setting('review_base'))))
      * power(setting('review_repeat_percent') / 100.0, count(*) OVER (
          PARTITION BY b.master_id, b.client_id ORDER BY r.created_at
          RANGE BETWEEN (SELECT make_interval(days => value) FROM settings
            WHERE key = 'review_repeat_days') PRECEDING AND CURRENT ROW
          EXCLUDE CURRENT ROW)), 6) END AS multiplier
  FROM reviews r
  JOIN bookings b ON b.id = r.booking_id
  -- Заплатили уже после отзыва: он остаётся с прежним весом.
  LEFT JOIN payments p ON p.booking_id = r.booking_id AND p.kind = 'work'
    AND p.status IN ('paid', 'released') AND p.paid_at <= r.created_at
) v
JOIN rating_rules rr ON rr.kind = 'review'
UNION ALL
SELECT e.master_id, e.booking_id, e.kind, rr.stars, rr.weight, e.at,
       rr.enabled AND rr.stars IS NOT NULL
         AND NOT (e.kind = 'no_show' AND EXISTS (
           SELECT 1 FROM disputes d WHERE d.booking_id = e.booking_id
             AND d.winner IS DISTINCT FROM 'client')),
       rr.about, 1
FROM rating_events e
JOIN rating_rules rr USING (kind);

COMMENT ON COLUMN rating_rules.weight IS
  'Сила события. У отзыва ещё умножается на множитель из rating_votes';
