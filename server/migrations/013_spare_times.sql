-- Клиент отмечает, когда ещё ему удобно. Мастер ставит запись на любое такое
-- время без второго согласия.

INSERT INTO settings VALUES
  ('spare_times_max', 10, 'Сколько запасных времён клиент может отметить в одной заявке'),
  ('shift_hours',     12, 'Перенести принятую запись можно не позже чем за столько часов до визита, и новое время не раньше чем через столько же');

-- Запасные времена, начала окон. Ничего не занимают. Занятые и прошедшие
-- не удаляем: время может и освободиться, а свободно ли оно, считаем при чтении.
-- Поставили запись на запасное: прежнее время встаёт сюда вместо него.
CREATE TABLE spare_times (
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  starts_at  timestamptz NOT NULL,
  PRIMARY KEY (booking_id, starts_at)
);

ALTER TABLE bookings
  -- Главное время клиента, если мастер поставил запись на запасное.
  ADD COLUMN wanted_at timestamptz,
  -- Мастер перенёс уже принятую запись: когда и с какого времени. Один раз.
  ADD COLUMN moved_at timestamptz,
  ADD COLUMN moved_from timestamptz,
  ADD CHECK ((moved_at IS NULL) = (moved_from IS NULL)),
  -- После такого переноса клиент отказался.
  ADD COLUMN shift_refused_at timestamptz CHECK (shift_refused_at IS NULL OR moved_at IS NOT NULL);

-- Как в 011, и ещё: отказ клиента после переноса принятой записи это отказ
-- мастера. Иначе неудобное время помогало бы уйти от принятой работы.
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
        ELSE coalesce(b.shift_refused_at, (SELECT max(e.at) FROM booking_events e
          WHERE e.booking_id = b.id AND e.kind = 'declined'))
      END AS at
    FROM rules
    CROSS JOIN bookings b
    LEFT JOIN disputes d ON d.booking_id = b.id
    CROSS JOIN LATERAL (
      SELECT x.dispute_by, CASE
        -- Перенёс принятую запись, и клиент из-за этого отказался.
        WHEN b.shift_refused_at IS NOT NULL THEN 'declined'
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
