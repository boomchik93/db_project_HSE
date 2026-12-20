-- PostgreSQL. Запуск после R1, R2 и R3; контракт функций — contributions/matvey.md.
-- ON_ERROR_STOP=1 в psql обязателен: psql -v ON_ERROR_STOP=1 -f checks/r3_reservations.sql
-- Все изменения теста откатываются. ID отрицательные и должны быть свободны.
BEGIN;
INSERT INTO customers (id) VALUES (-900001);
INSERT INTO products (id, price, stock_quantity) VALUES (-900001, 100.00, 5);

DO $$
DECLARE
    r bigint;
    order_id bigint;
    actual integer;
    rejected boolean;
    deadline timestamptz := CURRENT_TIMESTAMP + interval '1 day';
BEGIN
    IF available_quantity(-900001) IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION 'Начальный доступный остаток должен быть 5';
    END IF;
    r := reserve_product(-900001, 3, deadline);
    IF available_quantity(-900001) IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'После резерва 3 должно быть доступно 2';
    END IF;
    rejected := false;
    BEGIN
        PERFORM reserve_product(-900001, 3, deadline);
    EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected := true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Резерв сверх доступного количества должен отклоняться'; END IF;
    IF available_quantity(-900001) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'Неудачный резерв изменил остаток'; END IF;

    -- Обычный заказ тоже не должен забирать зарезервированный товар.
    rejected := false;
    BEGIN
        PERFORM place_order(-900001, ARRAY[-900001]::bigint[], ARRAY[3]);
    EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected := true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Заказ не должен использовать чужой резерв'; END IF;
    IF EXISTS (SELECT 1 FROM orders WHERE customer_id = -900001) THEN RAISE EXCEPTION 'Неудачный заказ оставил запись'; END IF;
    IF available_quantity(-900001) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'Неудачный заказ изменил остаток'; END IF;

    PERFORM release_reservation(r);
    IF available_quantity(-900001) IS DISTINCT FROM 5 THEN RAISE EXCEPTION 'После освобождения должно быть доступно 5'; END IF;
    r := reserve_product(-900001, 4, deadline);
    actual := expire_reservations(deadline);
    IF (actual IS NULL OR actual < 1) OR available_quantity(-900001) IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION 'Истёкший резерв должен освободиться ровно один раз';
    END IF;
    actual := expire_reservations(deadline);
    IF actual IS DISTINCT FROM 0 OR available_quantity(-900001) IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION 'Повторная обработка срока изменила остаток';
    END IF;

    order_id := place_order(-900001, ARRAY[-900001]::bigint[], ARRAY[2]);
    IF available_quantity(-900001) IS DISTINCT FROM 3 THEN RAISE EXCEPTION 'После заказа должно быть доступно 3'; END IF;
    PERFORM cancel_order(order_id);
    IF available_quantity(-900001) IS DISTINCT FROM 5 THEN RAISE EXCEPTION 'Отмена должна вернуть остаток'; END IF;
    BEGIN
        PERFORM cancel_order(order_id);
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;
    IF available_quantity(-900001) IS DISTINCT FROM 5 THEN RAISE EXCEPTION 'Повторная отмена изменила остаток'; END IF;
    IF (SELECT status FROM orders WHERE id = order_id) IS DISTINCT FROM 'cancelled' THEN
        RAISE EXCEPTION 'Статус отменённого заказа должен быть cancelled';
    END IF;
    RAISE NOTICE 'Проверки R3 выполнены';
END;
$$;
ROLLBACK;
