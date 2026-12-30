-- База Usta. Все времена хранятся с часовым поясом, день считается по Ташкенту.
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- ---------- Люди и вход ----------

CREATE TABLE users (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Что человек видит сейчас. Менять можно когда угодно, данные обеих ролей
  -- остаются: один человек может и заказывать, и работать.
  role       text NOT NULL DEFAULT 'client' CHECK (role IN ('client', 'master')),
  name       text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Способы входа. У одного человека их может быть несколько.
CREATE TABLE identities (
  provider text   NOT NULL CHECK (provider IN ('phone', 'telegram', 'google')),
  subject  text   NOT NULL,           -- номер, id в Telegram или в Google
  user_id  bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  display  text   NOT NULL DEFAULT '', -- что показать: номер, @имя, почта
  PRIMARY KEY (provider, subject),
  UNIQUE (user_id, provider)
);

-- Попытка входа. Любой способ заканчивается кодом, который вводят в приложении.
CREATE TABLE logins (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider   text NOT NULL,
  -- По этой строке Telegram и Google находят попытку. В приложение не вводится.
  state      text UNIQUE,
  subject    text,
  display    text NOT NULL DEFAULT '',
  name       text NOT NULL DEFAULT '',
  code_hash  text,
  attempts   int  NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  used_at    timestamptz
);
CREATE INDEX logins_subject ON logins (provider, subject, created_at);

-- Храним только отпечаток ключа: по копии базы войти нельзя.
CREATE TABLE sessions (
  token_hash text PRIMARY KEY,
  user_id    bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  seen_at    timestamptz NOT NULL DEFAULT now()
);

-- Места клиента: «Дом», «Дача».
CREATE TABLE places (
  id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  title   text   NOT NULL DEFAULT '',
  address text   NOT NULL,
  lat     double precision NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng     double precision NOT NULL CHECK (lng BETWEEN -180 AND 180),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX places_user ON places (user_id);

-- ---------- Мастера ----------

CREATE TABLE masters (
  id           bigint PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  full_name    text NOT NULL,
  trades       text[] NOT NULL DEFAULT '{}',
  other_trade  boolean NOT NULL DEFAULT false,
  experience   text NOT NULL,
  districts    text NOT NULL,
  price_from   int  NOT NULL CHECK (price_from > 0),
  about        text NOT NULL DEFAULT '',
  search_words text[] NOT NULL DEFAULT '{}',
  cover        text NOT NULL DEFAULT '', -- пусто: берём фото последней работы
  lat          double precision,
  lng          double precision,
  created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE works (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  master_id   bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  title       text NOT NULL,
  category    text NOT NULL,
  image       text NOT NULL,
  before      text,
  more_photos text[] NOT NULL DEFAULT '{}',
  term_hours  int  NOT NULL CHECK (term_hours > 0),
  price       int  NOT NULL CHECK (price > 0),
  place       text,
  done        text[] NOT NULL DEFAULT '{}',
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX works_master ON works (master_id);

CREATE TABLE favorites (
  user_id    bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  master_id  bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, master_id)
);

-- Рабочие окна: день недели (1 = понедельник) и час начала.
-- Нет ни одной строки: мастер работает каждый день во все окна.
CREATE TABLE master_hours (
  master_id bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  weekday   int NOT NULL CHECK (weekday BETWEEN 1 AND 7),
  hour      int NOT NULL CHECK (hour IN (9, 12, 15, 18)),
  PRIMARY KEY (master_id, weekday, hour)
);

CREATE TABLE days_off (
  master_id bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  day       date NOT NULL,
  PRIMARY KEY (master_id, day)
);

-- ---------- Записи ----------

-- Настройки, которые можно менять без новой версии приложения.
CREATE TABLE settings (
  key   text PRIMARY KEY,
  value int  NOT NULL,
  about text NOT NULL
);
INSERT INTO settings VALUES
  ('respond_minutes',  60, 'Сколько минут у мастера на ответ. Потом заявка принимается сама'),
  ('respond_from',      8, 'С какого часа идёт время на ответ (ночью часы стоят)'),
  ('respond_to',       21, 'До какого часа идёт время на ответ'),
  ('late_minutes',     15, 'На сколько минут можно задержаться после конца окна'),
  ('no_show_minutes',  30, 'Через сколько минут после окна клиент может сказать «не пришёл»'),
  ('days_ahead',       60, 'На сколько дней вперёд открыта запись');

CREATE TABLE bookings (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_id     bigint NOT NULL REFERENCES users,
  master_id     bigint NOT NULL REFERENCES masters,
  work_id       bigint REFERENCES works ON DELETE SET NULL,
  task          text NOT NULL,
  photos        text[] NOT NULL DEFAULT '{}',
  address       text NOT NULL,
  lat           double precision,
  lng           double precision,
  starts_at     timestamptz NOT NULL,
  ends_at       timestamptz NOT NULL,
  status        text NOT NULL DEFAULT 'pending' CHECK (status IN
    ('pending', 'accepted', 'declined', 'cancelled', 'working', 'done', 'no_show')),
  respond_by    timestamptz NOT NULL,
  -- Мастер не ответил вовремя, и заявка закрепилась за ним сама.
  auto_accepted boolean NOT NULL DEFAULT false,
  -- Код знает только клиент. Мастер вводит его на месте: так приход доказан.
  arrival_code  text NOT NULL,
  code_attempts int  NOT NULL DEFAULT 0,
  arrived_at    timestamptz,
  finished_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  CHECK (client_id <> master_id),
  CHECK (ends_at > starts_at),
  -- Двух записей к одному мастеру на одно время быть не может.
  CONSTRAINT bookings_no_overlap EXCLUDE USING gist
    (master_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
    WHERE (status IN ('pending', 'accepted', 'working'))
);
CREATE INDEX bookings_client ON bookings (client_id, starts_at);
CREATE INDEX bookings_master ON bookings (master_id, starts_at);
CREATE INDEX bookings_waiting ON bookings (respond_by) WHERE status = 'pending';

-- Журнал: кто и что сделал с записью. Только дописывается.
CREATE TABLE booking_events (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  kind       text NOT NULL,
  actor      text NOT NULL CHECK (actor IN ('client', 'master', 'system')),
  at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX booking_events_booking ON booking_events (booking_id, id);

-- ---------- Отзывы и рейтинг ----------

-- Один отзыв на одну законченную работу, оставляет только её заказчик.
CREATE TABLE reviews (
  booking_id bigint PRIMARY KEY REFERENCES bookings ON DELETE CASCADE,
  stars      int  NOT NULL CHECK (stars BETWEEN 1 AND 5),
  text       text NOT NULL DEFAULT '',
  tags       text[] NOT NULL DEFAULT '{}',
  photos     text[] NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE FUNCTION check_review() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (SELECT status FROM bookings WHERE id = NEW.booking_id) <> 'done' THEN
    RAISE EXCEPTION 'Отзыв можно оставить только о законченной работе';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER reviews_only_done BEFORE INSERT ON reviews
  FOR EACH ROW EXECUTE FUNCTION check_review();

-- Рейтинг это среднее взвешенное. Каждое событие «голосует» оценкой stars
-- с силой weight. Отзыв голосует своими звёздами, у него stars пустое.
--   Сделать правило строже:  UPDATE rating_rules SET weight = 5 WHERE kind = 'no_show';
--   Выключить:               UPDATE rating_rules SET enabled = false WHERE kind = 'late';
--   Новое правило: строка здесь и запись в rating_events с тем же kind.
CREATE TABLE rating_rules (
  kind    text PRIMARY KEY,
  stars   numeric CHECK (stars BETWEEN 1 AND 5),
  weight  numeric NOT NULL CHECK (weight >= 0),
  enabled boolean NOT NULL DEFAULT true,
  about   text NOT NULL
);
INSERT INTO rating_rules VALUES
  ('review',    NULL, 1,    true, 'Оценка клиента после работы'),
  ('on_time',   5,    0.2,  true, 'Пришёл в назначенное время'),
  ('late',      2,    0.7,  true, 'Опоздал'),
  ('no_show',   1,    3,    true, 'Не пришёл'),
  ('no_answer', 3,    0.3,  true, 'Не ответил на заявку вовремя');

CREATE TABLE rating_events (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  master_id  bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  booking_id bigint NOT NULL REFERENCES bookings ON DELETE CASCADE,
  kind       text NOT NULL REFERENCES rating_rules,
  at         timestamptz NOT NULL DEFAULT now(),
  UNIQUE (booking_id, kind)
);
CREATE INDEX rating_events_master ON rating_events (master_id);

-- Рейтинг всегда считается заново, руками его не поправить.
CREATE VIEW master_ratings AS
WITH votes AS (
  SELECT b.master_id, r.stars::numeric AS stars, rr.weight, 'review' AS kind
  FROM reviews r
  JOIN bookings b ON b.id = r.booking_id
  JOIN rating_rules rr ON rr.kind = 'review' AND rr.enabled
  UNION ALL
  SELECT e.master_id, rr.stars, rr.weight, e.kind
  FROM rating_events e
  JOIN rating_rules rr USING (kind)
  WHERE rr.enabled AND rr.stars IS NOT NULL
)
SELECT master_id,
       round(sum(stars * weight) / nullif(sum(weight), 0), 2)::float8 AS rating,
       count(*) FILTER (WHERE kind = 'review')::int    AS reviews,
       count(*) FILTER (WHERE kind = 'on_time')::int   AS on_time,
       count(*) FILTER (WHERE kind = 'late')::int      AS late,
       count(*) FILTER (WHERE kind = 'no_show')::int   AS no_show,
       count(*) FILTER (WHERE kind = 'no_answer')::int AS no_answer
FROM votes GROUP BY master_id;
