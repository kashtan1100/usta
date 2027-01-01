-- Смета, дополнения к ней, приёмка работы и частичный возврат.

INSERT INTO settings VALUES
  ('hour_price_min',      5000, 'Меньше этой суммы цену за час назвать нельзя, сум'),
  ('hour_price_max',  10000000, 'Больше этой суммы цену за час назвать нельзя, сум'),
  ('estimate_step_minutes', 30, 'С каким шагом указывают время в смете, минут'),
  ('estimate_max_minutes', 12000, 'Самая долгая работа в одной смете, минут'),
  ('estimates_max',          5, 'Сколько версий может быть у сметы и у каждого дополнения'),
  ('estimate_answer_hours', 24, 'Сколько часов ждём ответа на смету. Потом визит закрывается без оплаты, а у дополнения действует прежняя смета'),
  ('extras_max',             3, 'Сколько дополнений может быть к одной смете'),
  ('extra_price_min',     1000, 'Меньше этой суммы дополнение к смете быть не может, сум'),
  ('accept_hours',          24, 'Сколько часов клиент принимает работу. Потом она принимается сама'),
  ('accept_morning_minutes', 120, 'Срок приёмки или ответа на смету выпал на ночь: переносим на утро, на столько минут после respond_from'),
  ('unfinished_days',        7, 'Через сколько дней после времени по смете сервер сам останавливает деньги, если мастер не закончил');

-- Сколько мастер берёт за час. NULL: не указал.
ALTER TABLE masters ADD COLUMN hour_price int CHECK (hour_price > 0);

-- ---------- Смета ----------

-- Строка это одна версия. Менять её нельзя, правка это новая строка.
--   number: 0 сама смета, 1, 2, 3 дополнения к ней.
--   status:
--     offered:   ждёт ответа клиента (и пока идёт списание)
--     change:    клиент просит изменить, что именно, в answer
--     replaced:  мастер прислал следующую версию
--     declined:  клиент отказался
--     expired:   ответа не дождались
--     cancelled: дополнение не успели согласовать, работа закончена
--     billed:    смету не согласовали, а работа сделана: дальше это счёт в work_offers
--     approved:  согласована и оплачена
CREATE TABLE estimates (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id  bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  number      int  NOT NULL CHECK (number >= 0),
  version     int  NOT NULL CHECK (version > 0),
  -- hourly: часы на цену за час. fixed: одна сумма за всё.
  pricing     text NOT NULL CHECK (pricing IN ('hourly', 'fixed')),
  minutes     int  NOT NULL CHECK (minutes >= 0),
  hour_price  int  CHECK (hour_price > 0),
  labor       int  NOT NULL CHECK (labor >= 0),
  -- С материалов комиссии нет.
  materials   int  NOT NULL CHECK (materials >= 0),
  works       text[] NOT NULL CHECK (cardinality(works) > 0),
  note        text NOT NULL DEFAULT '',
  -- Окна, которые мастер выбрал сам: «2027-01-06 9». NULL: время считает сервер.
  chosen      text[],
  status      text NOT NULL DEFAULT 'offered' CHECK (status IN ('offered', 'change',
    'replaced', 'declined', 'expired', 'cancelled', 'billed', 'approved')),
  at          timestamptz NOT NULL,
  -- До какого времени ждём ответа, чей бы он ни был.
  answer_by   timestamptz NOT NULL,
  answer      text NOT NULL DEFAULT '',
  answered_at timestamptz,
  UNIQUE (booking_id, number, version),
  CHECK (labor + materials > 0),
  CHECK ((pricing = 'hourly') = (hour_price IS NOT NULL)),
  -- У самой сметы всегда есть и работа, и время.
  CHECK (number > 0 OR labor > 0 AND minutes > 0)
);
-- Обсуждают всегда одну, и согласованная версия у каждого номера одна.
CREATE UNIQUE INDEX estimates_open ON estimates (booking_id) WHERE status IN ('offered', 'change');
CREATE UNIQUE INDEX estimates_approved ON estimates (booking_id, number) WHERE status = 'approved';
CREATE INDEX estimates_waiting ON estimates (answer_by) WHERE status IN ('offered', 'change');

CREATE FUNCTION check_estimate() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.booking_id, NEW.number, NEW.version, NEW.pricing, NEW.minutes, NEW.hour_price,
      NEW.labor, NEW.materials, NEW.works, NEW.note, NEW.chosen, NEW.at)
      IS DISTINCT FROM (OLD.booking_id, OLD.number, OLD.version, OLD.pricing, OLD.minutes,
      OLD.hour_price, OLD.labor, OLD.materials, OLD.works, OLD.note, OLD.chosen, OLD.at) THEN
    RAISE EXCEPTION 'Смету % менять нельзя, нужна новая версия', OLD.id;
  END IF;
  IF OLD.status NOT IN ('offered', 'change') THEN
    RAISE EXCEPTION 'Смета % уже закрыта: %', OLD.id, OLD.status;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER estimates_fixed BEFORE UPDATE ON estimates
  FOR EACH ROW EXECUTE FUNCTION check_estimate();

-- Когда мастер будет это делать. Появляется, когда клиент согласился.
-- Первая часть обычно внутри времени самого визита.
CREATE TABLE estimate_times (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  estimate_id bigint NOT NULL REFERENCES estimates ON DELETE CASCADE,
  starts_at   timestamptz NOT NULL,
  ends_at     timestamptz NOT NULL CHECK (ends_at > starts_at)
);
CREATE INDEX estimate_times_estimate ON estimate_times (estimate_id);

-- Под какую смету занято время: не прошла оплата, и его отпускаем.
ALTER TABLE busy_times
  ADD COLUMN estimate_id bigint REFERENCES estimates ON DELETE CASCADE,
  ADD CHECK (kind = 'work' OR estimate_id IS NULL);
CREATE INDEX busy_times_estimate ON busy_times (estimate_id) WHERE estimate_id IS NOT NULL;

-- ---------- Приёмка ----------

ALTER TABLE bookings
  -- Мастер закончил, деньги ждут клиента до этого времени. NULL: ждать нечего
  -- или деньги держит проблема.
  ADD COLUMN accept_by timestamptz,
  ADD COLUMN work_accepted_at timestamptz,
  -- client: принял сам. auto: промолчал. service: решили вручную.
  ADD COLUMN work_accepted_by text CHECK (work_accepted_by IN ('client', 'auto', 'service')),
  ADD COLUMN closed_reason text CHECK (closed_reason IN ('estimateDeclined', 'estimateExpired')),
  ADD CHECK ((work_accepted_at IS NULL) = (work_accepted_by IS NULL));
CREATE INDEX bookings_accepting ON bookings (accept_by)
  WHERE accept_by IS NOT NULL AND work_accepted_at IS NULL;

-- Счёт после работы тоже может быть с материалами: с них комиссии нет.
ALTER TABLE work_offers ADD COLUMN materials int NOT NULL DEFAULT 0
  CHECK (materials >= 0 AND materials <= price);

-- ---------- Платежи ----------

ALTER TABLE payments
  -- NULL: проезд или работа без сметы.
  ADD COLUMN estimate_id bigint REFERENCES estimates,
  -- Сколько из amount это материалы.
  ADD COLUMN materials int NOT NULL DEFAULT 0 CHECK (materials >= 0 AND materials <= amount),
  -- Ставка, по которой взяли комиссию: при возврате нужна она, а не нынешняя.
  ADD COLUMN fee_bps int NOT NULL DEFAULT 0 CHECK (fee_bps >= 0),
  -- Сколько вернули, когда вернули не всё.
  ADD COLUMN back_labor int NOT NULL DEFAULT 0,
  ADD COLUMN back_materials int NOT NULL DEFAULT 0,
  ADD CHECK (back_labor BETWEEN 0 AND amount - materials),
  ADD CHECK (back_materials BETWEEN 0 AND materials),
  ADD CHECK (back_labor + back_materials < amount),
  ADD CHECK (back_labor + back_materials = 0 OR status = 'released'),
  ADD CHECK (estimate_id IS NULL OR kind = 'work');
UPDATE payments SET fee_bps = round(fee * 10000.0 / amount)::int;
ALTER TABLE payments
  ALTER COLUMN fee_bps DROP DEFAULT,
  -- Комиссия с того, что осталось мастеру за работу.
  ADD COLUMN kept_fee int NOT NULL GENERATED ALWAYS AS (CASE WHEN back_labor = 0 THEN fee
    ELSE round((amount - materials - back_labor)::numeric * fee_bps / 10000)::int END) STORED;

-- Списать за одно и то же второй раз нельзя: проезд, работа без сметы
-- и каждая смета или дополнение.
DROP INDEX payments_once;
CREATE UNIQUE INDEX payments_once ON payments (booking_id, kind)
  WHERE status <> 'failed' AND estimate_id IS NULL;
CREATE UNIQUE INDEX payments_once_estimate ON payments (estimate_id) WHERE status <> 'failed';

CREATE OR REPLACE FUNCTION check_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.booking_id, NEW.key, NEW.provider, NEW.amount, NEW.kind, NEW.fee,
      NEW.estimate_id, NEW.materials, NEW.fee_bps)
      IS DISTINCT FROM (OLD.booking_id, OLD.key, OLD.provider, OLD.amount, OLD.kind, OLD.fee,
      OLD.estimate_id, OLD.materials, OLD.fee_bps) THEN
    RAISE EXCEPTION 'Сумму, комиссию и запись у платежа % менять нельзя', OLD.id;
  END IF;
  IF (NEW.back_labor, NEW.back_materials) IS DISTINCT FROM (OLD.back_labor, OLD.back_materials)
      AND (OLD.status, NEW.status) IS DISTINCT FROM ('disputed', 'released') THEN
    RAISE EXCEPTION 'Вернуть часть платежа % можно только при решении проблемы', OLD.id;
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

-- Возврат части платежа. Весь платёж возвращается без этой таблицы, своим
-- состоянием refunding.
CREATE TABLE refunds (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  payment_id bigint NOT NULL UNIQUE REFERENCES payments,
  -- Провайдер по нему узнаёт повтор и второй раз не возвращает.
  key        uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  amount     int  NOT NULL CHECK (amount > 0),
  status     text NOT NULL DEFAULT 'refunding' CHECK (status IN ('refunding', 'refunded')),
  tried_at   timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  settled_at timestamptz
);
CREATE INDEX refunds_waiting ON refunds (id) WHERE status = 'refunding';

-- ---------- Проблема с работой ----------

--   Что ждёт решения:    SELECT * FROM open_work_problems;
--   Вернуть часть:       SELECT resolve_work_problem(123, 100000, 0);
--                        сколько вернуть за работу и сколько за материалы
--   Деньги мастеру:      SELECT resolve_work_problem(123, 'master');
--   Вернуть всё клиенту: SELECT resolve_work_problem(123, 'client');
ALTER TABLE work_problems
  -- system: мастер не закончил, а время по смете давно вышло.
  ADD COLUMN opened_by text NOT NULL DEFAULT 'client' CHECK (opened_by IN ('client', 'system')),
  DROP CONSTRAINT work_problems_winner_check,
  -- both: вернули часть.
  ADD CONSTRAINT work_problems_winner_check CHECK (winner IN ('master', 'client', 'both'));

DROP VIEW open_work_problems;
CREATE VIEW open_work_problems AS
SELECT w.booking_id, m.full_name AS master, c.name AS client, b.starts_at, b.status,
       p.amount, p.labor, p.materials, w.opened_by, w.created_at, w.reason, b.task, b.address
FROM work_problems w
JOIN bookings b ON b.id = w.booking_id
JOIN masters m ON m.id = b.master_id
JOIN users c ON c.id = b.client_id
CROSS JOIN LATERAL (
  SELECT sum(amount)::bigint AS amount, sum(amount - payments.materials)::bigint AS labor,
    sum(payments.materials)::bigint AS materials
  FROM payments WHERE booking_id = b.id AND kind = 'work' AND status = 'disputed') p
WHERE w.winner IS NULL
ORDER BY w.created_at;

-- Возвращает сначала с последнего платежа: дополнения раньше самой сметы.
-- Деньги клиенту отправляет сервер, он сам найдёт refunding.
CREATE FUNCTION resolve_work_problem(booking bigint, labor_back int, materials_back int)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  labor bigint;
  materials bigint;
  labor_left int := labor_back;
  materials_left int := materials_back;
  l int;
  m int;
  p payments;
BEGIN
  -- Замки в том же порядке, что у сервера: мастер, запись, платежи.
  PERFORM 1 FROM masters WHERE id = (SELECT master_id FROM bookings WHERE id = booking)
    FOR NO KEY UPDATE;
  PERFORM 1 FROM bookings WHERE id = booking FOR UPDATE;
  PERFORM 1 FROM work_problems WHERE booking_id = booking AND winner IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Открытой проблемы с работой по записи % нет', booking;
  END IF;
  SELECT coalesce(sum(x.amount - x.materials), 0), coalesce(sum(x.materials), 0)
    INTO labor, materials
  FROM payments x WHERE x.booking_id = booking AND x.kind = 'work' AND x.status = 'disputed';
  IF labor_back IS NULL OR materials_back IS NULL
      OR labor_back NOT BETWEEN 0 AND labor OR materials_back NOT BETWEEN 0 AND materials THEN
    RAISE EXCEPTION 'Вернуть можно за работу от 0 до %, за материалы от 0 до %', labor, materials;
  END IF;

  UPDATE work_problems SET resolved_at = now(), winner = CASE
    WHEN labor_back + materials_back = 0 THEN 'master'
    WHEN labor_back + materials_back = labor + materials THEN 'client' ELSE 'both' END
  WHERE booking_id = booking;
  FOR p IN SELECT * FROM payments x WHERE x.booking_id = booking AND x.kind = 'work'
      AND x.status = 'disputed' ORDER BY x.id DESC LOOP
    l := least(labor_left, p.amount - p.materials);
    m := least(materials_left, p.materials);
    labor_left := labor_left - l;
    materials_left := materials_left - m;
    IF l + m = p.amount THEN
      UPDATE payments SET status = 'refunding', tried_at = NULL WHERE id = p.id;
      INSERT INTO booking_events (booking_id, kind, actor)
      VALUES (booking, 'work_refunding', 'system');
    ELSE
      UPDATE payments SET status = 'released', settled_at = now(), tried_at = NULL,
        back_labor = l, back_materials = m WHERE id = p.id;
      IF l + m > 0 THEN
        INSERT INTO refunds (payment_id, amount) VALUES (p.id, l + m);
      END IF;
      INSERT INTO booking_events (booking_id, kind, actor)
      VALUES (booking, CASE WHEN l + m > 0 THEN 'work_part_refunding' ELSE 'work_released' END,
        'system');
    END IF;
  END LOOP;

  UPDATE estimates SET status = 'cancelled'
  WHERE booking_id = booking AND status IN ('offered', 'change');
  -- Решать больше нечего: работа закончена, время мастера свободно.
  UPDATE bookings SET status = 'done', finished_at = coalesce(finished_at, now()),
    accept_by = NULL, work_accepted_at = now(), work_accepted_by = 'service'
  WHERE id = booking AND status IN ('working', 'done');
END $$;

CREATE OR REPLACE FUNCTION resolve_work_problem(booking bigint, right_side text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  labor int := 0;
  materials int := 0;
BEGIN
  IF right_side IS NULL OR right_side NOT IN ('master', 'client') THEN
    RAISE EXCEPTION 'Кто прав: master или client';
  END IF;
  IF right_side = 'client' THEN
    SELECT coalesce(sum(x.amount - x.materials), 0), coalesce(sum(x.materials), 0)
      INTO labor, materials
    FROM payments x WHERE x.booking_id = booking AND x.kind = 'work' AND x.status = 'disputed';
  END IF;
  PERFORM resolve_work_problem(booking, labor, materials);
END $$;

-- ---------- Вес отзыва ----------

-- Сколько за работу досталось мастеру к этому моменту: без материалов,
-- проезда и возвращённого, комиссия не вычтена. NULL: не платили.
CREATE FUNCTION paid_labor(booking bigint, moment timestamptz) RETURNS bigint
LANGUAGE sql STABLE AS $$
  SELECT sum(amount - materials - back_labor)::bigint FROM payments
  WHERE booking_id = booking AND kind = 'work' AND status IN ('paid', 'released')
    AND paid_at <= moment
$$;

-- Как в 008, но платежей за работу может быть несколько.
CREATE OR REPLACE VIEW rating_votes AS
SELECT v.master_id, v.booking_id, 'review'::text AS kind, v.stars,
       rr.weight * v.multiplier AS weight, v.at, rr.enabled AS counted, rr.about,
       v.multiplier
FROM (
  SELECT b.master_id, r.booking_id, r.stars::numeric AS stars, r.created_at AS at,
    CASE WHEN p.labor IS NULL THEN 1 ELSE round(
      least(setting('review_max_percent') / 100.0,
        greatest(setting('review_min_percent') / 100.0,
          sqrt(p.labor::numeric / setting('review_base'))))
      * power(setting('review_repeat_percent') / 100.0, count(*) OVER (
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
       rr.enabled AND rr.stars IS NOT NULL
         AND NOT (e.kind = 'no_show' AND EXISTS (
           SELECT 1 FROM disputes d WHERE d.booking_id = e.booking_id
             AND d.winner IS DISTINCT FROM 'client')),
       rr.about, 1
FROM rating_events e
JOIN rating_rules rr USING (kind);
