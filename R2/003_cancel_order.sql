-- PostgreSQL. Выполнить после R2/002_order_status.sql.
CREATE OR REPLACE FUNCTION cancel_order(p_order_id bigint)
RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_status text;
    v_item record;
BEGIN
    -- Параллельная отмена того же заказа дождётся завершения первой.
    SELECT status INTO v_status
    FROM orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Заказ % не найден', p_order_id USING ERRCODE = 'P0001';
    END IF;
    IF v_status = 'cancelled' THEN
        RAISE EXCEPTION 'Заказ % уже отменён', p_order_id USING ERRCODE = 'P0001';
    END IF;

    -- Возвращаем товары в том же порядке, в котором place_order их блокирует.
    FOR v_item IN
        SELECT product_id, quantity
        FROM order_items
        WHERE order_id = p_order_id
        ORDER BY product_id
    LOOP
        UPDATE products
        SET stock_quantity = stock_quantity + v_item.quantity
        WHERE id = v_item.product_id;
    END LOOP;

    UPDATE orders SET status = 'cancelled' WHERE id = p_order_id;
END;
$$;
