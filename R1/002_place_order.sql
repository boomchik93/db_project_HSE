-- PostgreSQL. Контракт таблиц см. contributions/matvey.md.
-- Функция вызывается внутри транзакции вызывающего; при ошибке все её изменения откатываются.
CREATE OR REPLACE FUNCTION place_order(
    p_customer_id bigint,
    p_product_ids bigint[],
    p_quantities integer[]
) RETURNS bigint
LANGUAGE plpgsql AS $$
DECLARE
    v_order_id bigint;
    v_item record;
    v_stock integer;
    v_price numeric(12, 2);
BEGIN
    IF p_customer_id IS NULL OR NOT EXISTS (SELECT 1 FROM customers WHERE id = p_customer_id) THEN
        RAISE EXCEPTION 'Покупатель не найден' USING ERRCODE = 'P0001';
    END IF;
    IF p_product_ids IS NULL OR p_quantities IS NULL
       OR cardinality(p_product_ids) = 0
       OR cardinality(p_product_ids) <> cardinality(p_quantities)
       OR array_ndims(p_product_ids) <> 1 OR array_ndims(p_quantities) <> 1 THEN
        RAISE EXCEPTION 'Передайте непустые одномерные массивы одинаковой длины' USING ERRCODE = 'P0001';
    END IF;
    IF EXISTS (SELECT 1 FROM unnest(p_product_ids, p_quantities) AS x(product_id, qty)
               WHERE product_id IS NULL OR qty IS NULL OR qty <= 0)
       OR (SELECT count(*) <> count(DISTINCT id) FROM unnest(p_product_ids) AS x(id)) THEN
        RAISE EXCEPTION 'Товары должны быть уникальными, количества — положительными' USING ERRCODE = 'P0001';
    END IF;

    -- Одинаковый порядок блокировок снижает вероятность взаимной блокировки заказов.
    FOR v_item IN SELECT * FROM unnest(p_product_ids, p_quantities) AS x(product_id, qty)
                  ORDER BY product_id LOOP
        SELECT stock_quantity, price INTO v_stock, v_price
        FROM products WHERE id = v_item.product_id FOR UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Товар % не найден', v_item.product_id USING ERRCODE = 'P0001';
        END IF;
        IF v_stock IS NULL OR v_price IS NULL OR v_stock < v_item.qty THEN
            RAISE EXCEPTION 'Недостаточно товара %', v_item.product_id USING ERRCODE = 'P0001';
        END IF;
    END LOOP;

    INSERT INTO orders (customer_id) VALUES (p_customer_id) RETURNING id INTO v_order_id;
    FOR v_item IN SELECT * FROM unnest(p_product_ids, p_quantities) AS x(product_id, qty)
                  ORDER BY product_id LOOP
        SELECT price INTO v_price FROM products WHERE id = v_item.product_id;
        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (v_order_id, v_item.product_id, v_item.qty, v_price);
        UPDATE products SET stock_quantity = stock_quantity - v_item.qty WHERE id = v_item.product_id;
    END LOOP;
    RETURN v_order_id;
END;
$$;
