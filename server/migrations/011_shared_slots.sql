-- Одно время могут хотеть несколько клиентов. Занимает его только принятая
-- запись, остальным подбирают другое (статус moving).

INSERT INTO settings VALUES
  ('move_rounds_max',   3, 'Сколько раз мастер может предлагать другое время в одной заявке'),
  ('move_options_max',  3, 'Сколько вариантов времени мастер предлагает за раз'),
  ('move_choose_hours', 24, 'Сколько часов клиент выбирает новое время. Потом заявка закрывается без последствий');

-- moving: время занято или закрыто, подбирают другое. starts_at остаётся тем
-- временем, которое хотел клиент. turn: master предлагает, client выбирает.
ALTER TABLE bookings DROP CONSTRAINT bookings_status_check;
ALTER TABLE bookings ADD CONSTRAINT bookings_status_check CHECK (status IN
  ('pending', 'moving', 'accepted', 'declined', 'cancelled', 'working', 'done',
   'no_show', 'closed', 'expired'));

ALTER TABLE bookings
  -- Стороны договорились, плата за проезд списывается: держим время, хотя
  -- запись ещё pending.
  ADD COLUMN holds boolean NOT NULL DEFAULT false,
  -- Примерно во сколько мастер приедет. Опоздание считается не от этого,
  -- а от конца первого окна.
  ADD COLUMN arrive_at timestamptz,
  -- Когда попросили именно это время: кто раньше, за тем оно и закрепится.
  ADD COLUMN requested_at timestamptz NOT NULL DEFAULT now(),
  -- Почему подбираем другое время: taken, отдал другому, или schedule, закрыл сам.
  ADD COLUMN move_reason text CHECK (move_reason IN ('taken', 'schedule')),
  ADD COLUMN move_round int NOT NULL DEFAULT 0 CHECK (move_round >= 0),
  -- Мастер вовремя не предложил другое время.
  ADD COLUMN move_silent_at timestamptz;
UPDATE bookings SET requested_at = created_at;
UPDATE bookings b SET holds = true WHERE status = 'pending' AND EXISTS (
  SELECT 1 FROM payments p WHERE p.booking_id = b.id AND p.kind = 'travel'
    AND p.status = 'charging');

-- Варианты мастера, нужны только пока клиент выбирает.
CREATE TABLE move_options (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  round      int NOT NULL,
  starts_at  timestamptz NOT NULL,
  ends_at    timestamptz NOT NULL CHECK (ends_at > starts_at),
  arrive_at  timestamptz,
  UNIQUE (booking_id, round, starts_at)
);

-- ---------- Занятое время ----------

-- Всё занятое время мастера, отрезками. Один мастер в двух местах сразу быть
-- не может, за этим следит busy_times_no_overlap.
--   visit: время самой записи, одно на запись. Ведёт его триггер ниже.
--   work:  добавочное время этой же записи в другие часы и дни, сколько угодно.
--          Пока его никто не пишет, место для сметы.
-- Запись закрылась или работа закончена: её отрезки удаляются все.
CREATE TABLE busy_times (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  master_id  bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  kind       text NOT NULL CHECK (kind IN ('visit', 'work')),
  starts_at  timestamptz NOT NULL,
  ends_at    timestamptz NOT NULL CHECK (ends_at > starts_at),
  -- Деньги ещё в пути: могут не прийти, и время снова станет свободным.
  held       boolean NOT NULL DEFAULT false,
  CONSTRAINT busy_times_no_overlap EXCLUDE USING gist
    (master_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
);
CREATE UNIQUE INDEX busy_times_visit ON busy_times (booking_id) WHERE kind = 'visit';
CREATE INDEX busy_times_booking ON busy_times (booking_id);

CREATE FUNCTION keep_busy_time() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status IN ('accepted', 'working') OR NEW.status = 'pending' AND NEW.holds THEN
    INSERT INTO busy_times (booking_id, master_id, kind, starts_at, ends_at, held)
    VALUES (NEW.id, NEW.master_id, 'visit', NEW.starts_at, NEW.ends_at, NEW.status = 'pending')
    ON CONFLICT (booking_id) WHERE kind = 'visit' DO UPDATE
      SET starts_at = EXCLUDED.starts_at, ends_at = EXCLUDED.ends_at, held = EXCLUDED.held;
  ELSE
    DELETE FROM busy_times WHERE booking_id = NEW.id;
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER bookings_busy_time
  AFTER INSERT OR UPDATE OF status, holds, starts_at, ends_at ON bookings
  FOR EACH ROW EXECUTE FUNCTION keep_busy_time();

-- Раньше заявка без ответа тоже занимала время, теперь нет.
ALTER TABLE bookings DROP CONSTRAINT bookings_no_overlap;
INSERT INTO busy_times (booking_id, master_id, kind, starts_at, ends_at, held)
SELECT id, master_id, 'visit', starts_at, ends_at, status = 'pending' FROM bookings
WHERE status IN ('accepted', 'working') OR status = 'pending' AND holds;

-- Второй раз то же время у того же мастера один клиент не просит.
CREATE UNIQUE INDEX bookings_one_request ON bookings (client_id, master_id, starts_at)
  WHERE status IN ('pending', 'accepted', 'working');

CREATE INDEX bookings_moving ON bookings (respond_by) WHERE status = 'moving';

-- ---------- Надёжность ----------

-- Как в 008, и ещё: перенос и отказ из-за времени, отданного другому, не
-- считаются нигде, а не предложить ничего это молчание. Закрыл время сам
-- (schedule) и отказал: обычный отказ, иначе выходным уходили бы от заявок.
CREATE OR REPLACE FUNCTION reliability_answers(moment timestamptz, only_master bigint DEFAULT NULL)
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
        WHEN 'silent' THEN CASE WHEN b.status = 'expired' AND b.turn = 'master'
          THEN (SELECT max(e.at) FROM booking_events e
            WHERE e.booking_id = b.id AND e.kind = 'expired')
          ELSE b.move_silent_at END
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
        -- Сначала промолчал, потом отказал: молчание уже случилось.
        WHEN b.status = 'declined' AND b.move_silent_at IS NOT NULL THEN 'silent'
        WHEN b.status = 'declined' AND b.travel_level IN ('outside', 'unknown')
          THEN 'declined_far'
        WHEN b.status = 'declined' THEN 'declined'
        WHEN b.status = 'expired' AND b.turn = 'master' THEN 'silent'
        -- Подтверждена: спор проигран или время на него вышло.
        WHEN b.status = 'no_show' AND (d.winner = 'client'
          OR d.booking_id IS NULL AND x.dispute_by < moment) THEN 'no_show'
        -- Не предложил новое время и заявку потом так и не принял.
        WHEN b.status IN ('pending', 'moving', 'expired', 'cancelled')
          AND b.move_silent_at IS NOT NULL THEN 'silent'
        ELSE 'answered' END AS kind
      FROM (SELECT b.no_show_at + rules.to_dispute AS dispute_by) x
    ) k
    WHERE (only_master IS NULL OR b.master_id = only_master)
      AND (b.status NOT IN ('pending', 'moving') OR b.move_silent_at IS NOT NULL)
      -- Время уже отдал другому: отказать такому клиенту не стоит ничего.
      AND NOT (b.status = 'declined' AND b.move_reason IS NOT DISTINCT FROM 'taken'
        AND b.move_silent_at IS NULL)
      -- Ответ всегда раньше начала окна, позже бывает только неявка.
      AND (b.status = 'no_show'
        OR b.starts_at > rules.since OR b.move_silent_at > rules.since)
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
