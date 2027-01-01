-- Фото, которые загружают люди. Сами файлы лежат в папке FILES_DIR,
-- здесь чьи они и нужны ли ещё.
CREATE TABLE files (
  -- Случайное имя, 128 бит: по нему файл и открывают, угадать его нельзя.
  name         text PRIMARY KEY CHECK (name ~ '^[0-9a-f]{32}$'),
  owner_id     bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  -- avatar: квадрат. Другие виды добавлять здесь и в lib/files.dart.
  kind         text NOT NULL CHECK (kind IN ('avatar', 'photo')),
  created_at   timestamptz NOT NULL DEFAULT now(),
  -- Когда удалить. null: файл где-то показывают.
  delete_after timestamptz,
  -- Файла уже нет. Строка ещё сутки нужна, чтобы считать загрузки.
  deleted_at   timestamptz
);
CREATE INDEX files_owner ON files (owner_id, created_at);
CREATE INDEX files_delete ON files (delete_after) WHERE deleted_at IS NULL;

-- Имя файла или готовая картинка «preset/<имя>». null: буква имени.
ALTER TABLE users ADD COLUMN avatar text
  CHECK (avatar ~ '^([0-9a-f]{32}|preset/[a-z]{1,20})$');

INSERT INTO settings VALUES
  ('uploads_per_hour', 30, 'Сколько фото человек может загрузить за час');
