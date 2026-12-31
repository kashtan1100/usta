-- Места клиента и точка записи.

-- Подъезд, этаж, квартира, как пройти: одним текстом, как напишет человек.
ALTER TABLE places
  ADD COLUMN details text NOT NULL DEFAULT '',
  -- Последнее выбранное место показываем первым и подставляем в заявку.
  ADD COLUMN used_at timestamptz NOT NULL DEFAULT now(),
  -- Карта могла не загрузиться: тогда места хватает и со словами.
  ALTER COLUMN lat DROP NOT NULL,
  ALTER COLUMN lng DROP NOT NULL,
  ADD CONSTRAINT places_point CHECK ((lat IS NULL) = (lng IS NULL));

ALTER TABLE masters
  ADD CONSTRAINT masters_point CHECK (
    (lat IS NULL) = (lng IS NULL)
    AND lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180);
ALTER TABLE bookings
  ADD CONSTRAINT bookings_point CHECK (
    (lat IS NULL) = (lng IS NULL)
    AND lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180);

-- Чужим людям точку отдаём только так: до 0,01 градуса, это около километра.
-- Сетка одна для всех, поэтому повторными запросами точнее не узнать.
CREATE FUNCTION rough_point(lat double precision, lng double precision)
RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN lat IS NOT NULL AND lng IS NOT NULL THEN jsonb_build_object(
    'lat', round(lat::numeric, 2), 'lng', round(lng::numeric, 2)) END
$$;
