-- Запустить один раз в демонстрационной базе R1. Нужны свободные ID.
BEGIN;

INSERT INTO customers (id, full_name, email) VALUES
    (-101, 'Анна Орлова', 'anna@example.com'),
    (-102, 'Иван Соколов', 'ivan@example.com');

INSERT INTO products (id, name, price, stock_quantity) VALUES
    (-202, 'Блокнот', 125.50, 10),
    (-201, 'Ручка',    49.90,  4);

COMMIT;
