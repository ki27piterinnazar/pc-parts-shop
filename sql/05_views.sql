-- 05_views.sql – представлення.
DROP VIEW IF EXISTS sales, order_summary, low_stock, catalog;

-- Замовлення з вартістю та оплатою. Вартість у таблицях не зберігається, її рахуємо тут.
CREATE VIEW order_summary AS
SELECT o.customer_order_id, o.customer_id, o.payment_method, o.status, o.ordered_at,
       coalesce(i.total, 0)                             AS total,
       coalesce(p.paid, 0)                              AS paid,
       coalesce(p.paid >= i.total, false)               AS is_paid,
       p.last_paid_at
FROM customer_order o
LEFT JOIN (SELECT customer_order_id, sum(quantity * unit_price) AS total
           FROM order_item GROUP BY customer_order_id) i USING (customer_order_id)
LEFT JOIN (SELECT customer_order_id, sum(amount) AS paid, max(paid_at) AS last_paid_at
           FROM payment GROUP BY customer_order_id) p USING (customer_order_id);

-- Виторг (основа З-1…З-4): позиції повністю оплачених і не скасованих замовлень,
-- дата продажу – день останнього платежу за київським часом.
CREATE VIEW sales AS
SELECT s.customer_order_id, s.customer_id, i.product_id, i.quantity,
       i.quantity * i.unit_price                               AS revenue,
       (s.last_paid_at AT TIME ZONE 'Europe/Kyiv')::date       AS sold_on
FROM order_summary s
JOIN order_item i USING (customer_order_id)
WHERE s.is_paid AND s.status <> 'cancelled';

-- З-5: товари, які час замовляти в постачальника.
CREATE VIEW low_stock AS
SELECT p.product_id, c.name AS category, p.name, p.stock_qty, p.min_stock_qty
FROM product p
JOIN category c USING (category_id)
WHERE p.stock_qty <= p.min_stock_qty;

-- Каталог для покупця: видно, чи є товар, але не точний залишок.
CREATE VIEW catalog AS
SELECT p.product_id, c.name AS category, m.name AS manufacturer, p.name, p.price,
       p.stock_qty > 0                                         AS in_stock,
       (SELECT round(avg(r.rating), 1) FROM review r WHERE r.product_id = p.product_id) AS avg_rating
FROM product p
JOIN category c     USING (category_id)
JOIN manufacturer m USING (manufacturer_id);
