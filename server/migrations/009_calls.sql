-- Звонки голосом. Сам разговор идёт между приложениями, здесь только кто
-- кому звонил и чем кончилось.
INSERT INTO settings VALUES
  ('call_ring_seconds',    45, 'Сколько секунд звонит, потом «не ответил»'),
  ('call_connect_seconds', 20, 'Сколько секунд соединяемся после ответа'),
  ('call_lost_seconds',    10, 'Сколько секунд ждём, если пропала связь'),
  ('calls_per_minute',     6,  'Сколько раз можно позвонить за минуту'),
  ('calls_unanswered_max', 5,  'Сколько раз за час можно звонить одному человеку, если он не отвечает');

CREATE TABLE calls (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_id    bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  master_id    bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  caller_id    bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  -- active: ещё идёт. done: поговорили. missed: не ответили. declined:
  -- отклонили. cancelled: звонящий передумал. busy: говорит с другим.
  -- offline: приложение закрыто. failed: ответили, но не соединились.
  status       text NOT NULL DEFAULT 'active' CHECK (status IN ('active',
    'done', 'missed', 'declined', 'cancelled', 'busy', 'offline', 'failed')),
  created_at   timestamptz NOT NULL DEFAULT now(),
  -- Разговор начался: звук пошёл у обоих.
  connected_at timestamptz,
  ended_at     timestamptz,
  CHECK (client_id <> master_id),
  CHECK (caller_id IN (client_id, master_id)),
  CHECK ((status = 'active') = (ended_at IS NULL)),
  CHECK (status NOT IN ('done') OR connected_at IS NOT NULL)
);
CREATE INDEX calls_caller ON calls (caller_id, created_at);
CREATE INDEX calls_active ON calls (id) WHERE status = 'active';

-- Звонок это ещё одна строка переписки. Появляется, когда он закончился.
ALTER TABLE messages
  ADD COLUMN call_id bigint UNIQUE REFERENCES calls ON DELETE CASCADE,
  -- Не считать непрочитанным: второй и так знает об этом звонке.
  ADD COLUMN silent boolean NOT NULL DEFAULT false,
  DROP CONSTRAINT messages_check,
  ADD CONSTRAINT messages_content CHECK (num_nonnulls(nullif(text, ''), photo, call_id) = 1);
