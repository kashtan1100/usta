-- Клиент отмечает сразу несколько дней: четыре окна в день, и в 10 не влезало
-- даже три дня. Поменяли вручную: не трогаем.
UPDATE settings SET value = 60 WHERE key = 'spare_times_max' AND value = 10;
