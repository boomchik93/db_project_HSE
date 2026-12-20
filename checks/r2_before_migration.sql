-- После R1/004_demo_order.sql. Все шаги R2 выполняются в одном соединении.
BEGIN ISOLATION LEVEL REPEATABLE READ;
CREATE TEMP TABLE r2_customers AS TABLE customers;
CREATE TEMP TABLE r2_products AS TABLE products;
CREATE TEMP TABLE r2_orders AS TABLE orders;
CREATE TEMP TABLE r2_items AS TABLE order_items;

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM r2_orders WHERE customer_id = -101) OR
       NOT EXISTS (SELECT FROM r2_customers WHERE id = -102) THEN
        RAISE EXCEPTION 'Нет демоданных или заказа R1. Проверьте R1/003 и R1/004';
    END IF;
    RAISE NOTICE 'Снимок R1: покупателей %, товаров %, заказов %, позиций %',
        (SELECT count(*) FROM r2_customers), (SELECT count(*) FROM r2_products),
        (SELECT count(*) FROM r2_orders), (SELECT count(*) FROM r2_items);
END;
$$;
COMMIT;
