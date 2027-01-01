-- Работа сотрудников: блокировка, споры, возвраты и исправления.

INSERT INTO settings VALUES
  ('moderator_refund_max',     1000000, 'Сколько модераторы вместе могут вернуть по одному заказу, сум. Больше только админ'),
  ('moderator_refund_day_max', 5000000, 'Сколько один модератор может вернуть за сутки, сум'),
  ('moderator_block_days',          30, 'На сколько дней модератор может заблокировать человека. Дольше и бессрочно только админ'),
  ('moderator_views_per_day',       50, 'Сколько раз за сутки модератор может открыть телефон, адрес или переписку');

-- Кем был тот, кто заблокировал: модератор не снимает блокировку админа.
-- NULL: поставили прямо в базе, считаем, что админ.
ALTER TABLE user_blocks ADD COLUMN staff_role text CHECK (staff_role IN ('moderator', 'admin'));

-- ---------- Записи ----------

ALTER TABLE booking_events DROP CONSTRAINT booking_events_actor_check;
ALTER TABLE booking_events ADD CONSTRAINT booking_events_actor_check
  CHECK (actor IN ('client', 'master', 'system', 'staff'));

-- service: запись отменил сотрудник или она закрылась из-за блокировки.
ALTER TABLE bookings DROP CONSTRAINT bookings_closed_reason_check;
ALTER TABLE bookings
  ADD CONSTRAINT bookings_closed_reason_check
    CHECK (closed_reason IN ('estimateDeclined', 'estimateExpired', 'service')),
  -- Сотрудник решил, что эта запись в надёжность мастера не идёт.
  ADD COLUMN reliability_void boolean NOT NULL DEFAULT false;

-- staff: деньги остановил сотрудник.
ALTER TABLE work_problems DROP CONSTRAINT work_problems_opened_by_check;
ALTER TABLE work_problems ADD CONSTRAINT work_problems_opened_by_check
  CHECK (opened_by IN ('client', 'system', 'staff'));

-- ---------- Возвраты ----------

-- Одному платежу теперь можно вернуть несколько частей. Последняя, которая
-- возвращает весь остаток, идёт состоянием refunding самого платежа, и тогда
-- back_* это то, что вернули раньше неё.
ALTER TABLE refunds DROP CONSTRAINT refunds_payment_id_key;
CREATE INDEX refunds_payment ON refunds (payment_id);
ALTER TABLE payments DROP CONSTRAINT payments_check5;
ALTER TABLE payments ADD CONSTRAINT payments_back_status CHECK
  (back_labor + back_materials = 0 OR status IN ('released', 'refunding', 'refunded'));

CREATE OR REPLACE FUNCTION check_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.booking_id, NEW.key, NEW.provider, NEW.amount, NEW.kind, NEW.fee,
      NEW.estimate_id, NEW.materials, NEW.fee_bps)
      IS DISTINCT FROM (OLD.booking_id, OLD.key, OLD.provider, OLD.amount, OLD.kind, OLD.fee,
      OLD.estimate_id, OLD.materials, OLD.fee_bps) THEN
    RAISE EXCEPTION 'Сумму, комиссию и запись у платежа % менять нельзя', OLD.id;
  END IF;
  IF (NEW.back_labor, NEW.back_materials) IS DISTINCT FROM (OLD.back_labor, OLD.back_materials)
      AND (OLD.status, NEW.status) NOT IN (('disputed', 'released'), ('released', 'released')) THEN
    RAISE EXCEPTION 'Вернуть часть платежа % сейчас нельзя', OLD.id;
  END IF;
  IF NEW.back_labor < OLD.back_labor OR NEW.back_materials < OLD.back_materials THEN
    RAISE EXCEPTION 'Возврат по платежу % назад не взять', OLD.id;
  END IF;
  IF NEW.status <> OLD.status AND (OLD.status, NEW.status) NOT IN (
      ('charging', 'paid'), ('charging', 'failed'),
      ('paid', 'disputed'), ('paid', 'released'), ('paid', 'refunding'),
      ('disputed', 'released'), ('disputed', 'refunding'),
      -- Деньги уже были у мастера, но сотрудник вернул их клиенту.
      ('released', 'refunding'), ('refunding', 'refunded')) THEN
    RAISE EXCEPTION 'Платёж %: из % в % нельзя', OLD.id, OLD.status, NEW.status;
  END IF;
  RETURN NEW;
END $$;

-- Решения сотрудников о деньгах, только дописываются. По ним считаем пределы
-- модератора и узнаём повтор запроса.
--   refund: вернул вручную. noShow, work: решил спор. cancel: отменил запись.
CREATE TABLE staff_refunds (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind       text NOT NULL CHECK (kind IN ('refund', 'noShow', 'work', 'cancel')),
  -- Номер от приложения, есть у ручного возврата.
  key        text UNIQUE,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  payment_id bigint REFERENCES payments,
  -- Сколько вернуть клиенту. Нули: деньги достались мастеру.
  labor      int NOT NULL CHECK (labor >= 0),
  materials  int NOT NULL CHECK (materials >= 0),
  staff_id   bigint NOT NULL REFERENCES users,
  staff_role text NOT NULL CHECK (staff_role IN ('moderator', 'admin')),
  reason     text NOT NULL,
  at         timestamptz NOT NULL,
  CHECK (kind <> 'refund' OR key IS NOT NULL AND payment_id IS NOT NULL
    AND labor + materials > 0)
);
CREATE INDEX staff_refunds_booking ON staff_refunds (booking_id, id);
CREATE INDEX staff_refunds_staff ON staff_refunds (staff_id, at);

-- Возвращает деньги, которые уже достались мастеру: часть или весь остаток.
-- Вызывать под замком мастера и записи. Деньги отправит сервер.
CREATE FUNCTION refund_payment(payment bigint, labor_back int, materials_back int,
  moment timestamptz) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  p payments;
  labor_left int;
  materials_left int;
BEGIN
  SELECT * INTO p FROM payments WHERE id = payment FOR UPDATE;
  IF p.status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION 'Платёж % сейчас вернуть нельзя: %', payment, p.status;
  END IF;
  labor_left := p.amount - p.materials - p.back_labor;
  materials_left := p.materials - p.back_materials;
  IF labor_back NOT BETWEEN 0 AND labor_left OR materials_back NOT BETWEEN 0 AND materials_left
      OR labor_back + materials_back = 0 THEN
    RAISE EXCEPTION 'Вернуть можно за работу до %, за материалы до %', labor_left, materials_left;
  END IF;
  IF labor_back = labor_left AND materials_back = materials_left THEN
    UPDATE payments SET status = 'refunding', tried_at = NULL WHERE id = payment;
  ELSE
    UPDATE payments SET back_labor = back_labor + labor_back,
      back_materials = back_materials + materials_back WHERE id = payment;
    INSERT INTO refunds (payment_id, amount, created_at)
    VALUES (payment, labor_back + materials_back, moment);
  END IF;
  INSERT INTO booking_events (booking_id, kind, actor, at)
  VALUES (p.booking_id, p.kind || CASE WHEN labor_back = labor_left AND materials_back = materials_left
    THEN '_refunding' ELSE '_part_refunding' END, 'staff', moment);
END $$;

-- ---------- Исправления ----------

-- Ничего не удаляем: спрятанное можно вернуть.
ALTER TABLE reviews ADD COLUMN hidden_at timestamptz;
ALTER TABLE works ADD COLUMN hidden_at timestamptz;
ALTER TABLE rating_events ADD COLUMN voided_at timestamptz;
-- Какой аватар спрятали. Сам файл остаётся.
ALTER TABLE users ADD COLUMN hidden_avatar text;

-- Как в 012, но полностью возвращённое это ноль, а не «не платили»: иначе
-- возврат денег делал бы плохой отзыв тяжелее.
CREATE OR REPLACE FUNCTION paid_labor(booking bigint, moment timestamptz) RETURNS bigint
LANGUAGE sql STABLE AS $$
  SELECT sum(CASE WHEN status IN ('paid', 'released')
    THEN amount - materials - back_labor ELSE 0 END)::bigint FROM payments
  WHERE booking_id = booking AND kind = 'work'
    AND status IN ('paid', 'released', 'refunding', 'refunded') AND paid_at <= moment
$$;

-- Как в 012, но спрятанный отзыв и отменённое событие не считаются.
-- voided: так решил сотрудник.
CREATE OR REPLACE VIEW rating_votes AS
SELECT v.master_id, v.booking_id, 'review'::text AS kind, v.stars,
       rr.weight * v.multiplier AS weight, v.at, rr.enabled AND NOT v.hidden AS counted,
       rr.about, v.multiplier, v.hidden AS voided
FROM (
  SELECT b.master_id, r.booking_id, r.stars::numeric AS stars, r.created_at AS at,
    r.hidden_at IS NOT NULL AS hidden,
    CASE WHEN p.labor IS NULL THEN 1 ELSE round(
      least(setting('review_max_percent') / 100.0,
        greatest(setting('review_min_percent') / 100.0,
          sqrt(p.labor::numeric / setting('review_base'))))
      * power(setting('review_repeat_percent') / 100.0, count(*) FILTER (WHERE r.hidden_at IS NULL) OVER (
          PARTITION BY b.master_id, b.client_id ORDER BY r.created_at
          RANGE BETWEEN (SELECT make_interval(days => value) FROM settings
            WHERE key = 'review_repeat_days') PRECEDING AND CURRENT ROW
          EXCLUDE CURRENT ROW)), 6) END AS multiplier
  FROM reviews r
  JOIN bookings b ON b.id = r.booking_id
  -- Заплатили уже после отзыва: он остаётся с прежним весом.
  CROSS JOIN LATERAL (SELECT paid_labor(r.booking_id, r.created_at) AS labor) p
) v
JOIN rating_rules rr ON rr.kind = 'review'
UNION ALL
SELECT e.master_id, e.booking_id, e.kind, rr.stars, rr.weight, e.at,
       rr.enabled AND rr.stars IS NOT NULL AND e.voided_at IS NULL
         AND NOT (e.kind = 'no_show' AND EXISTS (
           SELECT 1 FROM disputes d WHERE d.booking_id = e.booking_id
             AND d.winner IS DISTINCT FROM 'client')),
       rr.about, 1, e.voided_at IS NOT NULL
FROM rating_events e
JOIN rating_rules rr USING (kind);

-- Как в 013, но без записей, которые сотрудник решил не считать.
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
      AND NOT b.reliability_void
      AND NOT (b.status = 'no_show' AND EXISTS (SELECT 1 FROM rating_events e
        WHERE e.booking_id = b.id AND e.kind = 'no_show' AND e.voided_at IS NOT NULL))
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
