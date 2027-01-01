-- «Только мой район»: за пределы зоны мастер не едет и не договаривается.
-- Пояса «чуть дальше» у такой зоны нет: граница одна.
ALTER TABLE masters ADD COLUMN only_zone boolean NOT NULL DEFAULT false,
  ADD CHECK (NOT only_zone OR near_km = 0);
