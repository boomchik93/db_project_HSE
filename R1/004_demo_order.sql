-- Выполнить один раз ПОСЛЕ checks/r1_place_order.sql для перехода к R2.
-- Этот заказ остаётся в базе, а остатки уменьшаются до 8 блокнотов и 1 ручки.
SELECT place_order(-101, ARRAY[-201, -202]::bigint[], ARRAY[3, 2]) AS order_id;
