-- 08_queries.sql – відповіді на питання-звіти З-1…З-7.

-- З-1. Виторг за місяць і зміна проти попереднього: CTE + lag().
WITH monthly AS (
  SELECT date_trunc('month', sold_on)::date AS month, sum(revenue) AS revenue
  FROM sales
  GROUP BY 1
)
SELECT to_char(month, 'YYYY-MM')                                          AS month,
       revenue,
       revenue - lag(revenue) OVER (ORDER BY month)                       AS diff,
       round(100 * (revenue / lag(revenue) OVER (ORDER BY month) - 1), 1) AS diff_pct
FROM monthly
ORDER BY month;

-- З-2. Три товари з найбільшим виторгом у кожній категорії: row_number() окремо для кожної категорії.
SELECT category, place, name, revenue
FROM (
  SELECT c.name AS category, p.name, sum(s.revenue) AS revenue,
         row_number() OVER (PARTITION BY c.category_id ORDER BY sum(s.revenue) DESC, p.product_id) AS place
  FROM sales s
  JOIN product p  USING (product_id)
  JOIN category c USING (category_id)
  GROUP BY c.category_id, c.name, p.product_id, p.name
) ranked
WHERE place <= 3
ORDER BY category, place;

-- З-3. Десять покупців, які витратили найбільше, і їхня частка у виторгу: rank() і sum() OVER ().
SELECT rank() OVER (ORDER BY sum(s.revenue) DESC)                      AS place,
       c.full_name,
       count(DISTINCT s.customer_order_id)                             AS orders,
       sum(s.revenue)                                                  AS spent,
       round(100 * sum(s.revenue) / sum(sum(s.revenue)) OVER (), 2)    AS share_pct
FROM sales s
JOIN customer c USING (customer_id)
GROUP BY c.customer_id, c.full_name
ORDER BY place, c.full_name
LIMIT 10;

-- З-4. Як виторг наростав день за днем у листопаді: накопичувальна сума.
SELECT sold_on, sum(revenue)                                AS daily,
       sum(sum(revenue)) OVER (ORDER BY sold_on)            AS running_total
FROM sales
WHERE sold_on >= '2026-11-01' AND sold_on < '2026-12-01'
GROUP BY sold_on
ORDER BY sold_on;

-- З-5. Товари, що закінчуються: представлення low_stock.
SELECT category, name, stock_qty, min_stock_qty
FROM low_stock
ORDER BY stock_qty, name;

-- З-6. Товари, яких не замовляли останні 90 днів (скасовані не рахуємо): NOT EXISTS.
SELECT p.sku, p.name, p.stock_qty, p.stock_qty * p.price AS frozen_money
FROM product p
WHERE NOT EXISTS (
  SELECT 1
  FROM order_item i
  JOIN customer_order o USING (customer_order_id)
  WHERE i.product_id = p.product_id
    AND o.status <> 'cancelled'
    AND o.ordered_at >= now() - interval '90 days'
)
ORDER BY frozen_money DESC;

-- З-7. Що з наявного підходить до процесора Ryzen 5 7600.
SELECT f.category, f.name, f.price, f.stock_qty
FROM product p
CROSS JOIN LATERAL compatible_products(p.product_id) f
WHERE p.sku = 'CPU-003';
