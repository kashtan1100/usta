-- Зоны выезда, договор об оплате проезда и платежи.

INSERT INTO settings VALUES
  ('zones_max',           5, 'Сколько кругов может быть в зоне мастера'),
  ('zone_min_km',         1, 'Самый маленький радиус круга, км'),
  ('zone_max_km',       100, 'Самый большой радиус круга, км'),
  ('zone_near_max_km',   50, 'Самый широкий пояс «чуть дальше», км'),
  ('travel_base',     20000, 'Подсказка цены проезда: сумма, с которой начинаем, сум'),
  ('travel_per_km',    4000, 'Подсказка цены проезда: за каждый километр дальше пояса, сум'),
  ('travel_step',      5000, 'Подсказка цены проезда: округляем вверх до такой суммы'),
  ('travel_min',      10000, 'Меньше этой суммы за проезд предложить нельзя, сум'),
  ('travel_max',     500000, 'Больше этой суммы за проезд предложить нельзя, сум'),
  ('travel_offers_max',   6, 'Сколько раз обе стороны вместе могут назвать цену в одной заявке');

-- ---------- Зона мастера ----------

-- Нет ни одного круга: мастер зону не выбирал, всё работает как раньше.
-- Центр хранится уже округлённым до 0,01 градуса, как rough_point: точного
-- места здесь нет вообще, поэтому и узнать его по расстояниям нельзя.
CREATE TABLE master_zones (
  id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  master_id bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  lat       double precision NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng       double precision NOT NULL CHECK (lng BETWEEN -180 AND 180),
  radius_km double precision NOT NULL CHECK (radius_km > 0)
);
CREATE INDEX master_zones_master ON master_zones (master_id);

-- Пояс «чуть дальше», один на все круги.
ALTER TABLE masters
  ADD COLUMN near_km double precision NOT NULL DEFAULT 0 CHECK (near_km >= 0);

-- ---------- Договор в заявке ----------

-- expired: договаривались о проезде, и кто-то промолчал. На рейтинг не влияет.
ALTER TABLE bookings DROP CONSTRAINT bookings_status_check;
ALTER TABLE bookings ADD CONSTRAINT bookings_status_check CHECK (status IN
  ('pending', 'accepted', 'declined', 'cancelled', 'working', 'done', 'no_show',
   'closed', 'expired'));

ALTER TABLE bookings
  -- Как было в момент заявки, потом не меняется. NULL: зоны у мастера не было.
  ADD COLUMN travel_level text
    CHECK (travel_level IN ('inside', 'near', 'outside', 'unknown')),
  -- До центра ближайшего круга и сколько из этого дальше пояса, целые км.
  ADD COLUMN travel_km int CHECK (travel_km >= 0),
  ADD COLUMN travel_beyond_km int CHECK (travel_beyond_km >= 0),
  -- Чей ответ ждём, пока заявка pending. respond_by это срок этого ответа.
  ADD COLUMN turn text NOT NULL DEFAULT 'master' CHECK (turn IN ('client', 'master')),
  -- О чём договорились, 0 без доплаты. Больше нуля и pending: ждём оплату.
  ADD COLUMN travel_price int CHECK (travel_price >= 0),
  -- За пределами зоны заявка сама не закрепляется никогда.
  ADD CONSTRAINT bookings_far_not_auto CHECK (
    NOT auto_accepted OR travel_level IS NULL OR travel_level IN ('inside', 'near'));

-- Предложенные цены, только дописываются. Последняя сейчас и обсуждается.
CREATE TABLE travel_offers (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  side       text NOT NULL CHECK (side IN ('client', 'master')),
  price      int  NOT NULL CHECK (price > 0),
  at         timestamptz NOT NULL
);
CREATE INDEX travel_offers_booking ON travel_offers (booking_id, id);

-- ---------- Платежи ----------

-- Строка это одна попытка списания. Данных карт здесь нет и быть не должно.
--   charging:  отправили провайдеру, ответа ещё нет
--   failed:    не прошло, можно пробовать снова (это будет новая строка)
--   paid:      списано, ждёт, чем кончится запись
--   disputed:  открыт спор о неявке, ждёт решения
--   released:  плата мастера
--   refunding: возвращаем клиенту, провайдер ещё не подтвердил
--   refunded:  вернули
CREATE TABLE payments (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id   bigint NOT NULL REFERENCES bookings,
  -- Провайдер по нему узнаёт повтор и второй раз не списывает.
  key          uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  provider     text NOT NULL,
  amount       int  NOT NULL CHECK (amount > 0),
  status       text NOT NULL DEFAULT 'charging' CHECK (status IN
    ('charging', 'failed', 'paid', 'disputed', 'released', 'refunding', 'refunded')),
  -- Когда последний раз обращались к провайдеру. NULL: ещё не обращались.
  tried_at     timestamptz,
  created_at   timestamptz NOT NULL,
  paid_at      timestamptz,
  -- Плата стала платой мастера или вернулась клиенту.
  settled_at   timestamptz
);
-- За одну запись нельзя списать дважды, что бы ни случилось в коде.
CREATE UNIQUE INDEX payments_once ON payments (booking_id) WHERE status <> 'failed';
CREATE INDEX payments_booking ON payments (booking_id, id);
CREATE INDEX payments_waiting ON payments (status)
  WHERE status IN ('charging', 'paid', 'refunding');

-- Каждый шаг бывает один раз и только в эту сторону.
CREATE FUNCTION check_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.booking_id, NEW.key, NEW.provider, NEW.amount)
      IS DISTINCT FROM (OLD.booking_id, OLD.key, OLD.provider, OLD.amount) THEN
    RAISE EXCEPTION 'Сумму и запись у платежа % менять нельзя', OLD.id;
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
CREATE TRIGGER payments_steps BEFORE UPDATE ON payments
  FOR EACH ROW EXECUTE FUNCTION check_payment();

-- Как раньше, и ещё решает судьбу платы за проезд. Деньги возвращает сервер:
-- он сам найдёт платёж в refunding.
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
  WITH decided AS (
    UPDATE payments
    SET status = CASE right_side WHEN 'master' THEN 'released' ELSE 'refunding' END,
        settled_at = CASE right_side WHEN 'master' THEN now() END,
        tried_at = NULL
    WHERE booking_id = booking AND status = 'disputed'
    RETURNING booking_id, status
  )
  INSERT INTO booking_events (booking_id, kind, actor)
  SELECT booking_id, 'travel_' || status, 'system' FROM decided;
END $$;
