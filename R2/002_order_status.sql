-- PostgreSQL. Переход с заполненной R1: прежние заказы считаются оформленными.
-- Файл отмены заказа подготавливает Андрей отдельно.
BEGIN;
ALTER TABLE orders ADD COLUMN status text;
UPDATE orders SET status = 'placed';
ALTER TABLE orders ALTER COLUMN status SET DEFAULT 'placed';
ALTER TABLE orders ALTER COLUMN status SET NOT NULL;
ALTER TABLE orders ADD CONSTRAINT orders_status_check CHECK (status IN ('placed', 'cancelled'));
COMMIT;
