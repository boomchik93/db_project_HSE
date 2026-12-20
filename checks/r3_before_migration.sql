-- В одном сеансе psql до запуска миграции R3. Снимок хранится до отключения.
CREATE TEMP TABLE r3_snapshot (entity text PRIMARY KEY, records jsonb NOT NULL);
INSERT INTO r3_snapshot VALUES
('customers', (SELECT coalesce(jsonb_agg(jsonb_build_array(c.id, c.full_name, c.email, c.created_at) ORDER BY c.id), '[]'::jsonb) FROM customers c)),
('products', (SELECT coalesce(jsonb_agg(jsonb_build_array(id, name, price, stock_quantity, created_at) ORDER BY id), '[]'::jsonb) FROM products)),
('orders', (SELECT coalesce(jsonb_agg(jsonb_build_array(id, customer_id, created_at, status) ORDER BY id), '[]'::jsonb) FROM orders)),
('order_items', (SELECT coalesce(jsonb_agg(jsonb_build_array(order_id, product_id, quantity, unit_price) ORDER BY order_id, product_id), '[]'::jsonb) FROM order_items));
