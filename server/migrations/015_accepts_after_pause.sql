-- Как в 008, но «принимает N из 10» тоже начинается заново после паузы.
-- Иначе вернувшийся мастер до 30 дней показывал бы клиентам «0 из 10».
-- accepts_of_10: NULL на паузе и пока после паузы заявок меньше accept_rate_min.
CREATE OR REPLACE FUNCTION master_reliability(moment timestamptz, only_master bigint DEFAULT NULL)
RETURNS TABLE (master_id bigint, points bigint, total bigint, level text,
  paused_until timestamptz, accepts_of_10 int)
LANGUAGE sql STABLE AS $$
  SELECT m.id, coalesce(a.points, 0), coalesce(a.total, 0),
    CASE WHEN p.ends_at IS NOT NULL THEN 'paused'
      ELSE reliability_level(coalesce(a.points, 0), coalesce(a.total, 0)) END,
    p.ends_at,
    CASE WHEN p.ends_at IS NULL AND a.total > 0 AND a.total >= setting('accept_rate_min')
      THEN (a.taken * 10 / a.total)::int END
  FROM masters m
  LEFT JOIN (
    SELECT r.master_id,
      sum(r.points) FILTER (WHERE r.counted) AS points,
      count(*) FILTER (WHERE r.counted) AS total,
      count(*) FILTER (WHERE r.counted AND r.kind IN ('answered', 'no_show')) AS taken
    FROM reliability_answers(moment, only_master) r GROUP BY r.master_id
  ) a ON a.master_id = m.id
  LEFT JOIN LATERAL (SELECT max(x.ends_at) AS ends_at FROM master_pauses x
    WHERE x.master_id = m.id AND x.ends_at > moment) p ON true
  WHERE only_master IS NULL OR m.id = only_master
$$;
