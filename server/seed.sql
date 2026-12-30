-- Тестовые мастера, те же, что в приложении. Только для разработки.
-- Рейтинг не вписан: он получается из законченных записей с отзывами,
-- как у настоящих мастеров. Войти за мастера: номера 90 000 00 01 … 04.

CREATE TEMP TABLE seed_clients (n int, id bigint) ON COMMIT DROP;
WITH added AS (
  INSERT INTO users (name)
  SELECT (ARRAY['Нигора', 'Тимур', 'Лола', 'Азиз', 'Камола', 'Рустам', 'Дилноза', 'Санжар'])[n]
  FROM generate_series(1, 8) n RETURNING id, name
)
INSERT INTO seed_clients
SELECT array_position(ARRAY['Нигора', 'Тимур', 'Лола', 'Азиз', 'Камола', 'Рустам', 'Дилноза', 'Санжар'], name), id FROM added;

-- Мастер и его прошлые записи. low: сколько оценок «4», остальные «5».
CREATE FUNCTION pg_temp.seed_master(
  name text, phone text, trades text[], words text[], experience text,
  district text, price int, about text, cover text, lat float8, lng float8,
  total int, low int, author int, first_text text, first_stars int
) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE
  master bigint;
  booking bigint;
  day timestamptz;
  stars int;
BEGIN
  INSERT INTO users (role, name) VALUES ('master', name) RETURNING id INTO master;
  INSERT INTO identities VALUES ('phone', phone, master, phone);
  INSERT INTO masters (id, full_name, trades, search_words, experience, districts,
                       price_from, about, cover, lat, lng)
  VALUES (master, name, trades, words, experience, district, price, about, cover, lat, lng);

  FOR i IN 1..total LOOP
    day := (date_trunc('day', now() AT TIME ZONE 'Asia/Tashkent')
            - make_interval(days => i * 2) + interval '9 hours') AT TIME ZONE 'Asia/Tashkent';
    stars := CASE WHEN i = 1 THEN first_stars
                  WHEN i <= low + 1 THEN 4 ELSE 5 END;
    INSERT INTO bookings (client_id, master_id, task, address, starts_at, ends_at,
      status, respond_by, arrival_code, arrived_at, finished_at, created_at)
    SELECT id, master, 'Тестовая запись', 'Ташкент', day, day + interval '3 hours',
      'done', day - interval '1 day', '0000', day + interval '1 hour',
      day + interval '6 hours', day - interval '2 days'
    FROM seed_clients WHERE n = CASE WHEN i = 1 THEN author ELSE i % 8 + 1 END
    RETURNING id INTO booking;
    INSERT INTO reviews (booking_id, stars, text, created_at)
    VALUES (booking, stars, CASE WHEN i = 1 THEN first_text ELSE '' END, day + interval '7 hours');
    INSERT INTO rating_events (master_id, booking_id, kind, at)
    VALUES (master, booking, 'on_time', day + interval '1 hour');
  END LOOP;
  RETURN master;
END $$;

WITH m AS (
  SELECT pg_temp.seed_master('Алишер', '900000001', ARRAY['plumber'], '{}', 'over9',
    'Чиланзар', 150000, 'Ванные под ключ, отопление, замена труб. Приезжаю на замер в день звонка.', 'bathroom_cover',
    41.2756, 69.2034, 126, 30, 1, 'Сделал ванную за девять дней, как договорились. Убрал за собой.', 5) AS id
)
INSERT INTO works (master_id, title, category, image, before, term_hours, price, place, done, created_at)
SELECT m.id, w.title, w.category, w.image, w.before, w.term, w.price, w.place, w.done, now() - make_interval(days => w.n)
FROM m, (VALUES
  (1, 'Ванная под ключ', 'Ванные', 'bathroom', 'before', 216, 18000000, 'Квартира на Чиланзаре, 4 м²',
   ARRAY['Снял старую плитку, выровнял стены', 'Заменил трубы и сделал гидроизоляцию', 'Положил плитку 20×20, бирюза', 'Поставил ванну, душ и смеситель']),
  (2, 'Мойка и смеситель', 'Кухни', 'faucet', NULL, 3, 350000, 'Кухня на Чиланзаре',
   ARRAY['Снял старую мойку', 'Врезал новую в столешницу', 'Поставил смеситель и сифон']),
  (3, 'Душ без поддона', 'Ванные', 'shower', 'before', 120, 9000000, 'Дом в Сергели, 3 м²',
   ARRAY['Сделал уклон пола и трап', 'Положил гидроизоляцию и плитку', 'Поставил стекло и душевую стойку']),
  (4, 'Котёл и разводка', 'Трубы', 'boiler', NULL, 48, 4200000, 'Частный дом, 90 м²',
   ARRAY['Повесил котёл', 'Развёл медные трубы', 'Подключил радиаторы и проверил давление']),
  (5, 'Раковина и тумба', 'Ванные', 'sink', NULL, 24, 1100000, 'Квартира на Чиланзаре',
   ARRAY['Повесил тумбу с раковиной', 'Подключил воду и слив', 'Повесил зеркало'])
) AS w (n, title, category, image, before, term, price, place, done);

WITH m AS (
  SELECT pg_temp.seed_master('Бахтиёр', '900000002', ARRAY['electrician'], '{}', 'from4to8',
    'Юнусабад', 120000, 'Щитки, проводка, свет и розетки.', 'panel',
    41.365, 69.289, 84, 40, 2, 'Поменял щиток за день, всё подписал.', 5) AS id
)
INSERT INTO works (master_id, title, category, image, before, term_hours, price, place, done, created_at)
SELECT m.id, w.title, w.category, w.image, w.before, w.term, w.price, w.place, w.done, now() - make_interval(days => w.n)
FROM m, (VALUES
  (1, 'Щиток в квартире', 'Щитки', 'panel', 'before', 24, 1200000, 'Квартира на Юнусабаде',
   ARRAY['Снял старый щиток', 'Поставил автоматы и УЗО', 'Подписал каждую линию']),
  (2, 'Светильники на кухне', 'Свет', 'lamps', NULL, 4, 400000, 'Кухня на Юнусабаде, 12 м²',
   ARRAY['Проложил кабель', 'Повесил три светильника', 'Поставил выключатель с диммером']),
  (3, 'Блок розеток', 'Розетки', 'sockets', NULL, 2, 120000, 'Квартира на Мирабаде',
   ARRAY['Сделал отверстия под подрозетники', 'Подключил блок на четыре розетки'])
) AS w (n, title, category, image, before, term, price, place, done);

WITH m AS (
  SELECT pg_temp.seed_master('Дильшод', '900000003', ARRAY['tiling'], ARRAY['Плиточник'], 'over9',
    'Сергели', 200000, 'Плитка в ванных и душевых, ровные швы.', 'shower',
    41.223, 69.219, 61, 7, 3, 'Швы ровные, сдал вовремя.', 5) AS id
)
INSERT INTO works (master_id, title, category, image, before, term_hours, price, place, done, created_at)
SELECT m.id, w.title, w.category, w.image, w.before, w.term, w.price, w.place, w.done, now() - make_interval(days => w.n)
FROM m, (VALUES
  (1, 'Белая плитка в душевой', 'Душевые', 'shower', 'before', 96, 5500000, 'Квартира в Сергели, 3 м²',
   ARRAY['Выровнял стены', 'Сделал гидроизоляцию', 'Положил белую плитку и затёр швы']),
  (2, 'Бирюзовая ванная', 'Ванные', 'bathroom', 'before', 168, 8000000, 'Квартира на Мирабаде, 5 м²',
   ARRAY['Снял старую плитку', 'Выровнял стены и пол', 'Положил бирюзовую плитку']),
  (3, 'Стена у раковины', 'Ванные', 'sink', NULL, 24, 900000, 'Квартира в Сергели',
   ARRAY['Подготовил стену', 'Положил плитку над раковиной', 'Затёр швы'])
) AS w (n, title, category, image, before, term, price, place, done);

WITH m AS (
  SELECT pg_temp.seed_master('Жасур', '900000004', ARRAY['plumber'], '{}', 'from1to3',
    'Яккасарай', 100000, 'Смесители, раковины, мелкий ремонт.', 'faucet',
    41.287, 69.253, 22, 18, 4, 'Приехал быстро, кран не течёт.', 4) AS id
)
INSERT INTO works (master_id, title, category, image, before, term_hours, price, place, done, created_at)
SELECT m.id, w.title, w.category, w.image, w.before, w.term, w.price, w.place, w.done, now() - make_interval(days => w.n)
FROM m, (VALUES
  (1, 'Смеситель на кухне', 'Кухни', 'faucet', NULL, 2, 150000, 'Кухня на Яккасарае',
   ARRAY['Снял старый смеситель', 'Поставил новый и заменил шланги']),
  (2, 'Раковина с тумбой', 'Ванные', 'sink', NULL, 5, 450000, 'Квартира на Яккасарае',
   ARRAY['Собрал и повесил тумбу', 'Поставил раковину и смеситель', 'Подключил слив']),
  (3, 'Замена труб', 'Трубы', 'boiler', 'before', 48, 2500000, 'Квартира на Чиланзаре',
   ARRAY['Срезал старые трубы', 'Поставил новые медные', 'Проверил под давлением'])
) AS w (n, title, category, image, before, term, price, place, done);
