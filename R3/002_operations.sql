BEGIN;

CREATE OR REPLACE FUNCTION available_quantity(p_product_id bigint)
RETURNS integer LANGUAGE sql VOLATILE AS $$
    SELECT (p.stock_quantity - COALESCE((
        SELECT sum(r.quantity) FROM reservations r
        WHERE r.product_id = p.id AND r.status = 'active'
          AND r.expires_at > clock_timestamp()
    ), 0))::integer
    FROM products p WHERE p.id = p_product_id;
$$;

CREATE OR REPLACE FUNCTION reserve_product(
    p_product_id bigint, p_quantity integer, p_expires_at timestamptz
) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE
    v_id bigint;
    v_now timestamptz;
BEGIN
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE EXCEPTION 'Количество должно быть положительным';
    END IF;
    PERFORM 1 FROM products WHERE id = p_product_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Товар % не найден', p_product_id;
    END IF;
    IF available_quantity(p_product_id) < p_quantity THEN
        RAISE EXCEPTION 'Недостаточно товара %', p_product_id;
    END IF;
    v_now := clock_timestamp();
    IF p_expires_at IS NULL OR NOT isfinite(p_expires_at) OR p_expires_at <= v_now THEN
        RAISE EXCEPTION 'Укажите конечный срок в будущем';
    END IF;
    INSERT INTO reservations (product_id, quantity, created_at, expires_at)
    VALUES (p_product_id, p_quantity, v_now, p_expires_at)
    RETURNING id INTO v_id;
    RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION release_reservation(p_reservation_id bigint)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    UPDATE reservations SET status = 'released'
    WHERE id = p_reservation_id AND status = 'active' AND expires_at > clock_timestamp();
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Нет действующего резерва %', p_reservation_id;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION expire_reservations(p_as_of timestamptz)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
    v_count integer;
BEGIN
    IF p_as_of IS NULL THEN
        RAISE EXCEPTION 'Укажите момент проверки срока';
    END IF;
    UPDATE reservations SET status = 'expired'
    WHERE status = 'active' AND expires_at <= p_as_of;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- Сохраняем интерфейс и проверки R1. Доступность читаем после блокировки товара.
CREATE OR REPLACE FUNCTION place_order(
    p_customer_id bigint,
    p_product_ids bigint[],
    p_quantities integer[]
) RETURNS bigint
LANGUAGE plpgsql AS $$
DECLARE
    v_order_id bigint;
    v_item record;
    v_available integer;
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
        SELECT price INTO v_price
        FROM products WHERE id = v_item.product_id FOR UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Товар % не найден', v_item.product_id USING ERRCODE = 'P0001';
        END IF;
        v_available := available_quantity(v_item.product_id);
        IF v_available < v_item.qty THEN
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

CREATE OR REPLACE FUNCTION confirm_reservation(
    p_reservation_id bigint, p_customer_id bigint
) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE
    v_res reservations%ROWTYPE;
    v_order_id bigint;
    v_price numeric(12, 2);
BEGIN
    SELECT * INTO v_res FROM reservations WHERE id = p_reservation_id FOR UPDATE;
    IF NOT FOUND OR v_res.status <> 'active' THEN
        RAISE EXCEPTION 'Нет активного резерва %', p_reservation_id;
    END IF;
    SELECT price INTO v_price FROM products WHERE id = v_res.product_id FOR UPDATE;
    IF NOT EXISTS (SELECT 1 FROM customers WHERE id = p_customer_id) THEN
        RAISE EXCEPTION 'Покупатель не найден';
    END IF;
    -- Пока резерв действует, он уже вычтен из доступного количества.
    IF available_quantity(v_res.product_id) < 0 THEN
        RAISE EXCEPTION 'Недостаточно товара %', v_res.product_id;
    END IF;
    IF v_res.expires_at <= clock_timestamp() THEN
        RAISE EXCEPTION 'Срок резерва % истёк', p_reservation_id;
    END IF;

    INSERT INTO orders (customer_id) VALUES (p_customer_id) RETURNING id INTO v_order_id;
    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    VALUES (v_order_id, v_res.product_id, v_res.quantity, v_price);
    UPDATE products SET stock_quantity = stock_quantity - v_res.quantity
    WHERE id = v_res.product_id;
    UPDATE reservations SET status = 'confirmed', order_id = v_order_id
    WHERE id = p_reservation_id;
    RETURN v_order_id;
END;
$$;

COMMIT;
