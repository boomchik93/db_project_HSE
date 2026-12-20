-- В том же сеансе psql сразу после миграции R3, до других изменений данных.
DO $$
DECLARE old_data jsonb; new_data jsonb; entity_name text;
BEGIN
    FOR entity_name, new_data IN
        SELECT 'customers', coalesce(jsonb_agg(jsonb_build_array(c.id, c.full_name, c.email, c.created_at) ORDER BY c.id), '[]'::jsonb) FROM customers c
        UNION ALL SELECT 'products', coalesce(jsonb_agg(jsonb_build_array(id, name, price, stock_quantity, created_at) ORDER BY id), '[]'::jsonb) FROM products
        UNION ALL SELECT 'orders', coalesce(jsonb_agg(jsonb_build_array(id, customer_id, created_at, status) ORDER BY id), '[]'::jsonb) FROM orders
        UNION ALL SELECT 'order_items', coalesce(jsonb_agg(jsonb_build_array(order_id, product_id, quantity, unit_price) ORDER BY order_id, product_id), '[]'::jsonb) FROM order_items
    LOOP
        SELECT records INTO old_data FROM r3_snapshot WHERE entity = entity_name;
        IF old_data IS DISTINCT FROM new_data THEN
            RAISE EXCEPTION 'Данные % изменились после миграции R3', entity_name;
        END IF;
    END LOOP;
    RAISE NOTICE 'Данные R2 сохранены после миграции R3';
END;
$$;
