-- После сверки миграции и R2/003_cancel_order.sql. Оставляем данные R2 для R3.
BEGIN;
DO $$
DECLARE
    old_id bigint;
    new_id bigint;
    stocks integer[];
    total numeric;
BEGIN
    -- ID зависит от предыдущих вызовов place_order, в том числе отменённых транзакций.
    SELECT o.id INTO STRICT old_id
    FROM pg_temp.r2_orders o
    JOIN pg_temp.r2_items i ON i.order_id = o.id
    WHERE o.customer_id = -101
    GROUP BY o.id
    HAVING count(*) = 2
       AND count(*) FILTER (WHERE product_id = -202 AND quantity = 2 AND unit_price = 125.50) = 1
       AND count(*) FILTER (WHERE product_id = -201 AND quantity = 3 AND unit_price = 49.90) = 1;

    SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
    FROM products WHERE id IN (-202, -201);
    IF stocks IS DISTINCT FROM ARRAY[8,1] THEN
        RAISE EXCEPTION 'Ожидались остатки {8,1} после R1, получены %', stocks;
    END IF;

    FOR attempt IN 1..2 LOOP
        IF attempt = 1 THEN
            PERFORM cancel_order(old_id);
        ELSE
            BEGIN
                PERFORM cancel_order(old_id);
                RAISE EXCEPTION 'Повторная отмена принята' USING ERRCODE = 'P0002';
            EXCEPTION WHEN SQLSTATE 'P0001' THEN
                IF SQLERRM <> format('Заказ %s уже отменён', old_id) THEN
                    RAISE;
                END IF;
                RAISE NOTICE 'Ожидаемый отказ: %', SQLERRM;
            END;
        END IF;

        SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
        FROM products WHERE id IN (-202, -201);
        IF stocks IS DISTINCT FROM ARRAY[10,4]
           OR (SELECT status FROM orders WHERE id = old_id) IS DISTINCT FROM 'cancelled'
           OR EXISTS ((TABLE pg_temp.r2_items EXCEPT ALL TABLE order_items)
                      UNION ALL (TABLE order_items EXCEPT ALL TABLE pg_temp.r2_items)) THEN
            RAISE EXCEPTION 'Попытка %: неверны статус, позиции или остатки %', attempt, stocks;
        END IF;
        RAISE NOTICE 'Попытка %: заказ % cancelled, остатки %, позиции сохранены', attempt, old_id, stocks;
    END LOOP;

    -- Две ручки доступны только после возврата. Новый заказ оформляет второй покупатель.
    new_id := place_order(-102, ARRAY[-202,-201]::bigint[], ARRAY[1,2]);
    SELECT sum(quantity * unit_price) INTO total FROM order_items WHERE order_id = new_id;
    SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
    FROM products WHERE id IN (-202, -201);
    IF (SELECT count(*) FROM orders) <> (SELECT count(*) + 1 FROM pg_temp.r2_orders)
       OR NOT EXISTS (SELECT FROM orders WHERE id = new_id AND customer_id = -102 AND status = 'placed')
       OR (SELECT status FROM orders WHERE id = old_id) IS DISTINCT FROM 'cancelled'
       OR (SELECT count(*) FROM order_items WHERE order_id = new_id) <> 2
       OR NOT EXISTS (SELECT FROM order_items WHERE order_id = new_id AND product_id = -202
                      AND quantity = 1 AND unit_price = 125.50)
       OR NOT EXISTS (SELECT FROM order_items WHERE order_id = new_id AND product_id = -201
                      AND quantity = 2 AND unit_price = 49.90)
       OR total IS DISTINCT FROM 225.30 OR stocks IS DISTINCT FROM ARRAY[9,2] THEN
        RAISE EXCEPTION 'Ошибка оформления заказа %: сумма %, остатки %', new_id, total, stocks;
    END IF;
    RAISE NOTICE 'Новый заказ % placed, сумма %, остатки %', new_id, total, stocks;
END;
$$;
COMMIT;
