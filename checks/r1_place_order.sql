-- После R1/003_demo_data.sql. Запускать в отдельной демонстрационной базе.
BEGIN;

DO $$
DECLARE
    new_order_id bigint;
    orders_before bigint;
    items_before bigint;
    total numeric;
    stocks integer[];
BEGIN
    SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
    FROM products WHERE id IN (-202, -201);
    IF stocks IS DISTINCT FROM ARRAY[10, 4]
       OR (SELECT count(*) FROM customers WHERE id IN (-101, -102)) <> 2
       OR (SELECT price FROM products WHERE id = -202) IS DISTINCT FROM 125.50
       OR (SELECT price FROM products WHERE id = -201) IS DISTINCT FROM 49.90 THEN
        RAISE EXCEPTION 'Проверьте исходные данные из R1/003_demo_data.sql';
    END IF;

    SELECT count(*) INTO orders_before FROM orders;
    SELECT count(*) INTO items_before FROM order_items;

    -- Порядок товаров отличается от порядка блокировки в place_order.
    new_order_id := place_order(-101, ARRAY[-201, -202]::bigint[], ARRAY[3, 2]);
    IF (SELECT count(*) FROM orders) <> orders_before + 1
       OR NOT EXISTS (SELECT FROM orders WHERE id = new_order_id AND customer_id = -101) THEN
        RAISE EXCEPTION 'Ожидался один новый заказ покупателя -101, получен ID %', new_order_id;
    END IF;

    SELECT sum(quantity * unit_price) INTO total
    FROM order_items WHERE order_id = new_order_id;
    IF (SELECT count(*) FROM order_items) <> items_before + 2
       OR (SELECT count(*) FROM order_items WHERE order_id = new_order_id) <> 2
       OR NOT EXISTS (SELECT FROM order_items WHERE order_id = new_order_id
                      AND product_id = -202 AND quantity = 2 AND unit_price = 125.50)
       OR NOT EXISTS (SELECT FROM order_items WHERE order_id = new_order_id
                      AND product_id = -201 AND quantity = 3 AND unit_price = 49.90)
       OR total IS DISTINCT FROM 400.70 THEN
        RAISE EXCEPTION 'Неверный состав или сумма заказа % (сумма %)', new_order_id, total;
    END IF;

    SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
    FROM products WHERE id IN (-202, -201);
    IF stocks IS DISTINCT FROM ARRAY[8, 1] THEN
        RAISE EXCEPTION 'Ожидались остатки {8,1}, получены %', stocks;
    END IF;
    RAISE NOTICE 'Заказ %: 2 позиции, сумма %, остатки %', new_order_id, total, stocks;

    -- Первого товара хватает, второго осталось только 1. Проверяем причину отказа.
    BEGIN
        PERFORM place_order(-102, ARRAY[-202, -201]::bigint[], ARRAY[1, 2]);
        RAISE EXCEPTION 'Заказ при нехватке товара был принят' USING ERRCODE = 'P0002';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        IF SQLERRM <> 'Недостаточно товара -201' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'Ожидаемый отказ: %', SQLERRM;
    END;

    SELECT array_agg(stock_quantity ORDER BY id) INTO stocks
    FROM products WHERE id IN (-202, -201);
    IF (SELECT count(*) FROM orders) <> orders_before + 1
       OR (SELECT count(*) FROM order_items) <> items_before + 2
       OR stocks IS DISTINCT FROM ARRAY[8, 1] THEN
        RAISE EXCEPTION 'После отказа изменились заказы, позиции или остатки';
    END IF;
    RAISE NOTICE 'После отказа число заказов и позиций прежнее, остатки %', stocks;

    -- Смена цены в каталоге не должна менять уже оформленный заказ.
    UPDATE products SET price = 150.00 WHERE id = -202;
    SELECT sum(quantity * unit_price) INTO total
    FROM order_items WHERE order_id = new_order_id;
    IF (SELECT unit_price FROM order_items
        WHERE order_id = new_order_id AND product_id = -202) IS DISTINCT FROM 125.50
       OR total IS DISTINCT FROM 400.70 THEN
        RAISE EXCEPTION 'Изменение цены в каталоге повлияло на заказ %', new_order_id;
    END IF;
    RAISE NOTICE 'После переоценки блокнота сумма заказа %', total;
END;
$$;

ROLLBACK;
