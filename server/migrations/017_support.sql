-- Чат с поддержкой: обращения людей, сообщения и история у сотрудников.
INSERT INTO settings VALUES
  ('support_messages_per_minute', 20, 'Сколько сообщений в поддержку можно отправить за минуту'),
  ('support_tickets_per_day',     10, 'Сколько обращений в поддержку можно создать за сутки'),
  ('support_open_max',             5, 'Сколько обращений может быть открыто сразу');

CREATE TABLE support_tickets (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  -- Номер от приложения: повтор после обрыва связи не создаёт второе.
  key         text NOT NULL,
  -- Кем человек был, когда писал.
  side        text NOT NULL CHECK (side IN ('client', 'master')),
  topic       text NOT NULL CHECK (topic IN ('booking', 'payment', 'noShow',
    'work', 'account', 'app', 'other')),
  booking_id  bigint REFERENCES bookings ON DELETE SET NULL,
  -- Чей ход: поддержки или человека.
  state       text NOT NULL DEFAULT 'support' CHECK (state IN ('support', 'user', 'closed')),
  -- Кто взял. Потерял роль: обращение снова считается новым.
  assignee_id bigint REFERENCES users ON DELETE SET NULL,
  closed_by   text CHECK (closed_by IN ('user', 'staff')),
  closed_at   timestamptz,
  -- До какого сообщения прочитали человек и тот, кто взял.
  user_read   bigint NOT NULL DEFAULT 0,
  staff_read  bigint NOT NULL DEFAULT 0,
  -- Последнее сообщение, которое видит человек. Заметки сюда не попадают.
  last_id     bigint NOT NULL DEFAULT 0,
  -- Первое сообщение без ответа: по нему стоит очередь.
  waiting_id  bigint,
  created_at  timestamptz NOT NULL,
  UNIQUE (user_id, key),
  CHECK ((state = 'closed') = (closed_at IS NOT NULL)),
  CHECK ((closed_at IS NULL) = (closed_by IS NULL)),
  CHECK (state = 'support' OR waiting_id IS NULL)
);
CREATE INDEX support_tickets_user ON support_tickets (user_id, last_id DESC);
CREATE INDEX support_tickets_open ON support_tickets (assignee_id, last_id) WHERE state <> 'closed';
CREATE INDEX support_tickets_closed ON support_tickets (last_id) WHERE state = 'closed';

-- Номера в одном обращении идут по порядку: пока сообщение записывается,
-- сервер держит строку из support_tickets.
CREATE TABLE support_messages (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id  bigint NOT NULL REFERENCES support_tickets ON DELETE CASCADE,
  sender     text NOT NULL CHECK (sender IN ('user', 'staff')),
  author_id  bigint REFERENCES users ON DELETE SET NULL,
  key        text NOT NULL,
  -- Либо текст, либо фото.
  text       text NOT NULL DEFAULT '',
  -- Имя из files. Ссылки нет: удалят сотрудника, а его фото в ответе останется.
  file       text,
  -- Заметка для сотрудников, человеку её не отдаём.
  internal   boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL,
  UNIQUE (ticket_id, author_id, key),
  CHECK ((text <> '') <> (file IS NOT NULL)),
  CHECK (sender = 'staff' OR NOT internal)
);
CREATE INDEX support_messages_ticket ON support_messages (ticket_id, id);
CREATE INDEX support_messages_author ON support_messages (author_id, created_at);
CREATE INDEX support_messages_file ON support_messages (file) WHERE file IS NOT NULL;

-- Кто взял, передал и закрыл. staff_id пустой: сам человек.
CREATE TABLE support_events (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id  bigint NOT NULL REFERENCES support_tickets ON DELETE CASCADE,
  kind       text NOT NULL CHECK (kind IN ('take', 'transfer', 'close', 'reopen')),
  staff_id   bigint REFERENCES users ON DELETE SET NULL,
  to_id      bigint REFERENCES users ON DELETE SET NULL,
  created_at timestamptz NOT NULL
);
CREATE INDEX support_events_ticket ON support_events (ticket_id, id);

-- Фото для поддержки: чеки и документы, без входа их не открыть.
ALTER TABLE files DROP CONSTRAINT files_kind_check;
ALTER TABLE files ADD CONSTRAINT files_kind_check
  CHECK (kind IN ('avatar', 'photo', 'support'));
