-- Секрет PKCE: по нему Google проверяет, что вход завершает тот же, кто начал.
ALTER TABLE logins ADD COLUMN verifier text;
