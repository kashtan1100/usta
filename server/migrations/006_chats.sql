-- Переписки: одна на пару клиент и мастер. Номеров телефонов и адресов здесь
-- нет, их человек сообщает сам.
INSERT INTO settings VALUES
  ('messages_per_minute', 30, 'Сколько сообщений можно отправить за минуту'),
  ('new_chats_per_day',   30, 'Скольким новым людям можно написать за сутки');

CREATE TABLE chats (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_id   bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  master_id   bigint NOT NULL REFERENCES masters ON DELETE CASCADE,
  -- О какой работе спрашивали последней.
  work_id     bigint REFERENCES works ON DELETE SET NULL,
  -- До какого сообщения прочитала каждая сторона.
  client_read bigint NOT NULL DEFAULT 0,
  master_read bigint NOT NULL DEFAULT 0,
  -- Последнее сообщение: по нему упорядочен список.
  last_id     bigint NOT NULL DEFAULT 0,
  created_by  bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (client_id, master_id),
  CHECK (client_id <> master_id)
);
CREATE INDEX chats_client ON chats (client_id, last_id DESC);
CREATE INDEX chats_master ON chats (master_id, last_id DESC);
CREATE INDEX chats_started ON chats (created_by, created_at);

-- Номера в одной переписке появляются по порядку: пока сообщение
-- записывается, сервер держит строку из chats. Поэтому «всё после номера N»
-- ничего не пропускает.
CREATE TABLE messages (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  chat_id    bigint NOT NULL REFERENCES chats ON DELETE CASCADE,
  sender_id  bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  -- Номер от приложения: повтор после обрыва связи не создаёт второе.
  key        text NOT NULL,
  -- Либо текст, либо рисунок.
  text       text NOT NULL DEFAULT '',
  photo      text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (chat_id, sender_id, key),
  CHECK ((text <> '') <> (photo IS NOT NULL))
);
CREATE INDEX messages_chat ON messages (chat_id, id);
CREATE INDEX messages_sender ON messages (sender_id, created_at);
