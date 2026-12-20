-- Сразу после R2/002_order_status.sql, до первой отмены.
-- EXCEPT ALL в обе стороны обнаруживает потери, добавления и замены строк.
DO $$
BEGIN
    IF EXISTS ((TABLE pg_temp.r2_customers EXCEPT ALL TABLE customers)
               UNION ALL (TABLE customers EXCEPT ALL TABLE pg_temp.r2_customers)) THEN
        RAISE EXCEPTION 'Изменились покупатели';
    END IF;
    IF EXISTS ((TABLE pg_temp.r2_products EXCEPT ALL TABLE products)
               UNION ALL (TABLE products EXCEPT ALL TABLE pg_temp.r2_products)) THEN
        RAISE EXCEPTION 'Изменились товары, цены или остатки';
    END IF;
    IF EXISTS ((TABLE pg_temp.r2_orders EXCEPT ALL SELECT id, customer_id, created_at FROM orders)
               UNION ALL (SELECT id, customer_id, created_at FROM orders EXCEPT ALL TABLE pg_temp.r2_orders)) THEN
        RAISE EXCEPTION 'Изменились заказы или их связь с покупателями';
    END IF;
    IF EXISTS ((TABLE pg_temp.r2_items EXCEPT ALL TABLE order_items)
               UNION ALL (TABLE order_items EXCEPT ALL TABLE pg_temp.r2_items)) THEN
        RAISE EXCEPTION 'Изменились позиции, связи, количества или цены покупки';
    END IF;
    IF EXISTS (SELECT FROM orders WHERE status IS DISTINCT FROM 'placed') THEN
        RAISE EXCEPTION 'Старый заказ не получил статус placed';
    END IF;
    RAISE NOTICE 'Данные и связи R1 сохранены. Заказов placed: %', (SELECT count(*) FROM orders);
END;
$$;
