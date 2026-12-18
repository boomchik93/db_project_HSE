-- В одном сеансе psql до запуска миграции R3. Снимок хранится до отключения.
CREATE TEMP TABLE r3_snapshot (entity text PRIMARY KEY, records jsonb NOT NULL);
INSERT INTO r3_snapshot VALUES
('customers', (SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.id), '[]'::jsonb) FROM customers c)),
('products', (SELECT coalesce(jsonb_agg(jsonb_build_array(id, price, stock_quantity) ORDER BY id), '[]'::jsonb) FROM products)),
('orders', (SELECT coalesce(jsonb_agg(jsonb_build_array(id, customer_id, status) ORDER BY id), '[]'::jsonb) FROM orders)),
('order_items', (SELECT coalesce(jsonb_agg(jsonb_build_array(order_id, product_id, quantity, unit_price) ORDER BY order_id, product_id), '[]'::jsonb) FROM order_items));
