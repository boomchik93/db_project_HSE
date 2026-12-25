BEGIN;
INSERT INTO customers (id) VALUES (-900002);
INSERT INTO products (id, price, stock_quantity) VALUES (-900002, 50, 5);

DO $$
DECLARE
    r bigint;
    other_id bigint;
    o bigint;
    deadline timestamptz := clock_timestamp() + interval '1 hour';
BEGIN
    r := reserve_product(-900002, 3, deadline);
    other_id := reserve_product(-900002, 2, deadline);
    UPDATE products SET price = 60 WHERE id = -900002;
    o := confirm_reservation(r, -900002);
    IF NOT EXISTS (
        SELECT 1 FROM reservations res
        JOIN order_items i USING (order_id, product_id)
        JOIN orders ord ON ord.id = i.order_id
        WHERE res.id = r AND res.status = 'confirmed' AND res.order_id = o
          AND ord.customer_id = -900002 AND ord.status = 'placed'
          AND i.quantity = 3 AND i.unit_price = 60
    ) OR available_quantity(-900002) IS DISTINCT FROM 0
      OR (SELECT stock_quantity FROM products WHERE id = -900002) IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'Ошибка подтверждения или двойное списание';
    END IF;
    BEGIN
        PERFORM confirm_reservation(r, -900002);
        RAISE EXCEPTION 'Повторное подтверждение прошло' USING ERRCODE = 'P0004';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;
    PERFORM cancel_order(o);
    IF available_quantity(-900002) IS DISTINCT FROM 3 OR NOT EXISTS (
        SELECT 1 FROM reservations WHERE id = r AND status = 'confirmed' AND order_id = o
    ) THEN
        RAISE EXCEPTION 'Отмена нарушила историю или доступность';
    END IF;
    PERFORM release_reservation(other_id);

    -- Срок уже прошёл, обработчик ещё не запускали.
    INSERT INTO reservations (product_id, quantity, created_at, expires_at)
    VALUES (-900002, 5, clock_timestamp() - interval '2 hours',
            clock_timestamp() - interval '1 hour') RETURNING id INTO r;
    IF available_quantity(-900002) IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION 'Просроченный резерв блокирует товар';
    END IF;
    BEGIN
        PERFORM confirm_reservation(r, -900002);
        RAISE EXCEPTION 'Просроченный резерв подтверждён' USING ERRCODE = 'P0004';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;
    RAISE NOTICE 'Подтверждение резерва проверено';
END;
$$;
ROLLBACK;
