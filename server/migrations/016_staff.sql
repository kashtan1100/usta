-- Сотрудники сервиса, журнал их действий и блокировка людей.

-- ---------- Сотрудники ----------

-- Отдельно от users.role: сотрудник может и заказывать, и работать мастером.
-- Сняли с роли: строка остаётся с removed_at.
-- Первого назначает команда: dart run bin/staff.dart add 901234567 admin Азиз
CREATE TABLE staff (
  user_id    bigint PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  role       text NOT NULL CHECK (role IN ('moderator', 'admin')),
  -- Имя, которое видят люди в ответах поддержки. Не из профиля.
  name       text NOT NULL CHECK (name <> ''),
  created_at timestamptz NOT NULL,
  removed_at timestamptz
);

-- Кто работает сейчас. Другого способа узнать роль быть не должно.
CREATE VIEW active_staff AS
SELECT user_id AS id, role, name FROM staff WHERE removed_at IS NULL;

-- ---------- Журнал ----------

-- Кто, когда, что и почему изменил. Только дописывается, за этим следит база.
-- Ссылок на другие таблицы нет нарочно: удалят человека или запись, а журнал
-- останется. Телефонов, адресов и текста переписки здесь быть не должно.
CREATE TABLE staff_log (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- NULL: команда на компьютере, а не сотрудник.
  staff_id   bigint,
  -- Роль и имя в тот момент: потом они могли смениться.
  role       text,
  name       text,
  -- Что сделал: team.set, team.remove, user.block.
  action     text NOT NULL,
  target     text NOT NULL CHECK (target IN ('user', 'master', 'work', 'booking',
    'review', 'payment', 'ratingEvent', 'staff')),
  target_id  bigint NOT NULL,
  -- В чьей ещё карточке показать.
  booking_id bigint,
  user_id    bigint,
  before     jsonb,
  after      jsonb,
  reason     text NOT NULL DEFAULT '',
  at         timestamptz NOT NULL,
  CHECK ((staff_id IS NULL) = (role IS NULL) AND (staff_id IS NULL) = (name IS NULL))
);
CREATE INDEX staff_log_staff ON staff_log (staff_id, id);
CREATE INDEX staff_log_target ON staff_log (target, target_id, id);
CREATE INDEX staff_log_booking ON staff_log (booking_id, id) WHERE booking_id IS NOT NULL;
CREATE INDEX staff_log_user ON staff_log (user_id, id) WHERE user_id IS NOT NULL;

CREATE FUNCTION keep_staff_log() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Журнал сотрудников менять и стирать нельзя';
END $$;
CREATE TRIGGER staff_log_only_added BEFORE UPDATE OR DELETE ON staff_log
  FOR EACH ROW EXECUTE FUNCTION keep_staff_log();
CREATE TRIGGER staff_log_not_truncated BEFORE TRUNCATE ON staff_log
  FOR EACH STATEMENT EXECUTE FUNCTION keep_staff_log();

-- ---------- Блокировка ----------

-- Срок вышел или блокировку сняли: строка остаётся в истории.
CREATE TABLE user_blocks (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  starts_at   timestamptz NOT NULL,
  -- NULL: бессрочно.
  ends_at     timestamptz,
  -- reason видит сам человек, note только сотрудники.
  reason      text NOT NULL CHECK (reason <> ''),
  note        text NOT NULL DEFAULT '',
  staff_id    bigint REFERENCES users ON DELETE SET NULL,
  lifted_at   timestamptz,
  lifted_by   bigint REFERENCES users ON DELETE SET NULL,
  lift_reason text NOT NULL DEFAULT '',
  CHECK (ends_at > starts_at),
  -- Две сразу не бывает, даже если блокируют одновременно.
  CONSTRAINT user_blocks_one EXCLUDE USING gist
    (user_id WITH =, tstzrange(starts_at, ends_at) WITH &&) WHERE (lifted_at IS NULL)
);
CREATE INDEX user_blocks_user ON user_blocks (user_id, id);

-- Действующая блокировка: {"until": null, "reason": "…"}. NULL: её нет.
CREATE FUNCTION current_block(person bigint, moment timestamptz) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('until', ends_at, 'reason', reason) FROM user_blocks
  WHERE user_id = person AND lifted_at IS NULL AND starts_at <= moment
    AND (ends_at IS NULL OR ends_at > moment)
$$;
