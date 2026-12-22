-- demo.sql – сценарій живого демо, близько 4 хвилин. Виконувати по одному блоку згори вниз.
-- Перед захистом: виконати блок 1, щоб база «прокинулася», підготувати блок [0] з demo_isolation.sql
-- і пройти весь сценарій. Нічого в магазині він не змінює.

-- 1. База жива й наповнена (15 с)
SELECT (SELECT count(*) FROM product)        AS products,
       (SELECT count(*) FROM customer)       AS customers,
       (SELECT count(*) FROM customer_order) AS orders,
       (SELECT count(*) FROM stock_movement) AS movements;

-- 2. Головний звіт З-1: виторг за місяць і зміна проти попереднього (40 с)
WITH monthly AS (
  SELECT date_trunc('month', sold_on)::date AS month, sum(revenue) AS revenue
  FROM sales GROUP BY 1
)
SELECT to_char(month, 'YYYY-MM') AS month, revenue,
       round(100 * (revenue / lag(revenue) OVER (ORDER BY month) - 1), 1) AS diff_pct
FROM monthly ORDER BY month;

-- 3. Тригер відмовляє (БП-12): неоплачену передоплату не можна відправити (30 с)
UPDATE customer_order SET status = 'shipped'
WHERE customer_order_id = (SELECT min(customer_order_id) FROM order_summary
                           WHERE status = 'new' AND payment_method = 'prepaid' AND NOT is_paid);
-- очікувано: ERROR: Замовлення … не оплачене повністю

-- 4. Обмеження відмовляє (БП-2): ціна не може бути нульовою (15 с)
UPDATE product SET price = 0 WHERE product_id = 25;
-- очікувано: ERROR: … violates check constraint "product_price_check"

-- 5а. Права: покупець бачить каталог (15 с). SET LOCAL діє лише до кінця транзакції
BEGIN;
SET LOCAL ROLE shop_customer;
SELECT name, price, in_stock, avg_rating FROM catalog WHERE category = 'Відеокарти' ORDER BY price;
COMMIT;

-- 5б. …але не бачить даних інших покупців (15 с)
BEGIN;
SET LOCAL ROLE shop_customer;
SELECT * FROM customer LIMIT 1;
ROLLBACK;
-- очікувано: ERROR: permission denied for table customer. Якщо далі «transaction is aborted» – виконати ROLLBACK;

-- 6. Теоретичне питання: двоє купують останню відеокарту (≈ 1,5 хв, дві вкладки).
--    demo_isolation.sql, блоки 3.0–3.7: READ COMMITTED продає її двічі, REPEATABLE READ – ні.
