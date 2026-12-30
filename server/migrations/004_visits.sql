-- Приход, завершение, неявка, спор и отзыв.

INSERT INTO settings VALUES
  ('early_minutes',       60, 'За сколько минут до начала окна принимается код прихода'),
  ('code_attempts',        5, 'Сколько неверных кодов подряд до паузы'),
  ('code_pause_minutes',  15, 'Первая пауза после неверных кодов, каждая следующая длиннее на столько же'),
  ('auto_close_hours',    48, 'Через сколько часов после окна закрывается запись, где не ввели код и не отметили неявку'),
  ('auto_done_days',      14, 'Через сколько дней после прихода работа считается законченной сама'),
  ('review_days',         14, 'Сколько дней после окончания работы можно оставить отзыв'),
  ('dispute_hours',       48, 'Сколько часов мастер может оспорить неявку'),
  ('disputes_max',         3, 'Сколько споров (открытых и проигранных) может быть у мастера за срок disputes_days'),
  ('disputes_days',       90, 'За сколько дней считаем споры для предела disputes_max'),
  ('late_cancel_minutes', 120, 'Отмена позже чем за столько минут до начала записывается как поздняя');

-- closed: время прошло, кода не было, и неявку никто не отметил.
-- Что случилось, неизвестно, поэтому на рейтинг это не влияет.
ALTER TABLE bookings DROP CONSTRAINT bookings_status_check;
ALTER TABLE bookings ADD CONSTRAINT bookings_status_check CHECK (status IN
  ('pending', 'accepted', 'declined', 'cancelled', 'working', 'done', 'no_show', 'closed'));
ALTER TABLE bookings
  ADD COLUMN code_locked_until timestamptz,
  ADD COLUMN no_show_at timestamptz;
CREATE INDEX bookings_open ON bookings (ends_at) WHERE status IN ('accepted', 'working');

-- ---------- Споры о неявке ----------

-- Пока winner пустой, спор не решён и неявка в рейтинг не идёт.
--   Что ждёт решения:   SELECT * FROM open_disputes;
--   Прав мастер:        SELECT resolve_dispute(123, 'master');
--   Прав клиент:        SELECT resolve_dispute(123, 'client');
CREATE TABLE disputes (
  booking_id  bigint PRIMARY KEY REFERENCES bookings ON DELETE CASCADE,
  reason      text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  winner      text CHECK (winner IN ('master', 'client')),
  resolved_at timestamptz,
  CHECK ((winner IS NULL) = (resolved_at IS NULL))
);

-- Проиграть спор хуже, чем не спорить: иначе спорили бы о каждой неявке.
INSERT INTO rating_rules VALUES
  ('dispute_lost', 1, 1, true, 'Оспорил неявку, но она подтвердилась');

-- ---------- Нарушения клиента ----------

-- Пока только записываем, на клиента это никак не влияет.
-- Новое нарушение: строка в client_rules и запись в client_events.
CREATE TABLE client_rules (
  kind  text PRIMARY KEY,
  about text NOT NULL
);
INSERT INTO client_rules VALUES
  ('late_cancel',   'Отменил подтверждённую запись незадолго до начала или позже'),
  ('false_no_show', 'Отметил неявку, но спор выиграл мастер');

CREATE TABLE client_events (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_id  bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  kind       text NOT NULL REFERENCES client_rules,
  at         timestamptz NOT NULL DEFAULT now(),
  UNIQUE (booking_id, kind)
);
CREATE INDEX client_events_client ON client_events (client_id);

-- ---------- Решение спора вручную ----------

CREATE VIEW open_disputes AS
SELECT d.booking_id, m.full_name AS master, c.name AS client, b.starts_at,
       b.no_show_at, d.created_at AS disputed_at, d.reason, b.task, b.address,
       b.code_attempts AS wrong_codes
FROM disputes d
JOIN bookings b ON b.id = d.booking_id
JOIN masters m ON m.id = b.master_id
JOIN users c ON c.id = b.client_id
WHERE d.winner IS NULL
ORDER BY d.created_at;

CREATE FUNCTION resolve_dispute(booking bigint, right_side text) RETURNS void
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
END $$;

-- ---------- Рейтинг ----------

CREATE INDEX rating_events_latest ON rating_events (master_id, at DESC);

-- Всё, что могло повлиять на рейтинг, по одной строке на событие.
-- counted: влияет ли сейчас. Правило выключено, спор открыт или выигран
-- мастером: не влияет.
CREATE VIEW rating_votes AS
SELECT b.master_id, r.booking_id, 'review'::text AS kind, r.stars::numeric AS stars,
       rr.weight, r.created_at AS at, rr.enabled AS counted, rr.about
FROM reviews r
JOIN bookings b ON b.id = r.booking_id
JOIN rating_rules rr ON rr.kind = 'review'
UNION ALL
SELECT e.master_id, e.booking_id, e.kind, rr.stars, rr.weight, e.at,
       rr.enabled AND rr.stars IS NOT NULL
         AND NOT (e.kind = 'no_show' AND EXISTS (
           SELECT 1 FROM disputes d WHERE d.booking_id = e.booking_id
             AND d.winner IS DISTINCT FROM 'client')),
       rr.about
FROM rating_events e
JOIN rating_rules rr USING (kind);

-- Рейтинг по-прежнему считается заново из событий, вписать его нельзя.
CREATE OR REPLACE VIEW master_ratings AS
SELECT master_id,
       round(sum(stars * weight) / nullif(sum(weight), 0), 2)::float8 AS rating,
       count(*) FILTER (WHERE kind = 'review')::int    AS reviews,
       count(*) FILTER (WHERE kind = 'on_time')::int   AS on_time,
       count(*) FILTER (WHERE kind = 'late')::int      AS late,
       count(*) FILTER (WHERE kind = 'no_show')::int   AS no_show,
       count(*) FILTER (WHERE kind = 'no_answer')::int AS no_answer
FROM rating_votes WHERE counted GROUP BY master_id;
