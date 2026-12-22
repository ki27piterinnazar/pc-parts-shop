-- demo_isolation.sql – теоретичне питання: ACID і рівні ізоляції. У розгортання не входить.
-- Потрібні дві вкладки SQL-редактора. Запустіть блок «вкладка 1» і ВПРОДОВЖ 10 СЕКУНД – блок «вкладка 2».
-- Кожен блок виконується цілком, одним натисканням Run.
-- Якщо редактор пише «current transaction is aborted», виконайте ROLLBACK;

-- [0 | підготовка, один раз]
-- Схема demo – «магазин без захисту»: програма сама читає залишок, рахує і записує нове значення.
-- У справжніх таблицях так зробити не можна: завадять тригери й place_order.
DROP SCHEMA IF EXISTS demo CASCADE;
CREATE SCHEMA demo;
CREATE TABLE demo.stock   (product text PRIMARY KEY, qty int NOT NULL);
CREATE TABLE demo.sale    (buyer text NOT NULL);
CREATE TABLE demo.payment (payer text NOT NULL, amount int NOT NULL);

CREATE PROCEDURE demo.reset() LANGUAGE sql AS $$
  DELETE FROM demo.stock; DELETE FROM demo.sale; DELETE FROM demo.payment;
  INSERT INTO demo.stock VALUES ('RTX 5070', 1);          -- остання відеокарта
$$;

CREATE PROCEDURE demo.naive_sell(p_buyer text) LANGUAGE plpgsql AS $$
DECLARE v_qty int;
BEGIN
  SELECT qty INTO v_qty FROM demo.stock WHERE product = 'RTX 5070';   -- прочитали
  IF v_qty < 1 THEN RAISE EXCEPTION 'Товару немає'; END IF;
  PERFORM pg_sleep(10);                                               -- програма «думає»
  UPDATE demo.stock SET qty = v_qty - 1 WHERE product = 'RTX 5070';   -- записали пораховане раніше
  INSERT INTO demo.sale VALUES (p_buyer);
END;
$$;

CREATE PROCEDURE demo.naive_pay(p_payer text) LANGUAGE plpgsql AS $$   -- замовлення коштує 100
BEGIN
  IF (SELECT coalesce(sum(amount), 0) FROM demo.payment) + 100 > 100 THEN RAISE EXCEPTION 'Уже оплачено'; END IF;
  PERFORM pg_sleep(10);
  INSERT INTO demo.payment VALUES (p_payer, 100);
END;
$$;
CALL demo.reset();

-- ============ 1. Атомарність: усе або нічого (одна вкладка) ============

-- [1.1 | вкладка 1] Запам'ятайте кількість замовлень і залишок
SELECT (SELECT count(*) FROM customer_order) AS orders, (SELECT stock_qty FROM product WHERE product_id = 1) AS stock;

-- [1.2 | вкладка 1] Перший товар є, другого стільки немає → помилка
CALL place_order(1, 'prepaid', 'м. Вінниця', ARRAY[1, 25], ARRAY[1, 1000]);

-- [1.3 | вкладка 1] Нічого не змінилося: немає ні замовлення, ні списання першого товару
SELECT (SELECT count(*) FROM customer_order) AS orders, (SELECT stock_qty FROM product WHERE product_id = 1) AS stock;

-- ============ 2. Неповторюване читання ============

-- [2.1 | вкладка 1] READ COMMITTED: ціна зміниться посеред транзакції
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT price AS first_read FROM product WHERE sku = 'GPU-003';
SELECT pg_sleep(10);
SELECT price AS second_read FROM product WHERE sku = 'GPU-003';
COMMIT;

-- [2.2 | вкладка 2] Менеджер змінює ціну: 29900 → 30900, наступного разу – назад
UPDATE product SET price = 60800 - price WHERE sku = 'GPU-003' RETURNING price;

-- [2.3 | вкладка 1] REPEATABLE READ: обидва читання однакові. Знову запустіть 2.2 у вкладці 2
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT price AS first_read FROM product WHERE sku = 'GPU-003';
SELECT pg_sleep(10);
SELECT price AS second_read FROM product WHERE sku = 'GPU-003';
COMMIT;

-- ============ 3. Втрачене оновлення: остання відеокарта (ГОЛОВНИЙ СЦЕНАРІЙ) ============

-- [3.0 | вкладка 1] Очистити
CALL demo.reset();

-- [3.1 | вкладка 1] READ COMMITTED
BEGIN ISOLATION LEVEL READ COMMITTED;
CALL demo.naive_sell('Олена');
COMMIT;

-- [3.2 | вкладка 2]
BEGIN ISOLATION LEVEL READ COMMITTED;
CALL demo.naive_sell('Ігор');
COMMIT;

-- [3.3 | вкладка 1] Була 1 відеокарта, продано 2
SELECT (SELECT qty FROM demo.stock) AS stock_left, count(*) AS sold, string_agg(buyer, ', ') AS buyers FROM demo.sale;

-- [3.4 | вкладка 1] Очистити
CALL demo.reset();

-- [3.5 | вкладка 1] REPEATABLE READ
BEGIN ISOLATION LEVEL REPEATABLE READ;
CALL demo.naive_sell('Олена');
COMMIT;

-- [3.6 | вкладка 2] Очікувано: ERROR 40001 could not serialize access due to concurrent update
BEGIN ISOLATION LEVEL REPEATABLE READ;
CALL demo.naive_sell('Ігор');
COMMIT;

-- [3.7 | вкладка 1] Продано 1
SELECT (SELECT qty FROM demo.stock) AS stock_left, count(*) AS sold, string_agg(buyer, ', ') AS buyers FROM demo.sale;

-- ============ 4. Аномалія серіалізації: подвійна оплата ============

-- [4.0 | вкладка 1] Очистити
CALL demo.reset();

-- [4.1 | вкладка 1] REPEATABLE READ: різні рядки, тому конфлікту запису немає
BEGIN ISOLATION LEVEL REPEATABLE READ;
CALL demo.naive_pay('Олена');
COMMIT;

-- [4.2 | вкладка 2]
BEGIN ISOLATION LEVEL REPEATABLE READ;
CALL demo.naive_pay('чоловік Олени');
COMMIT;

-- [4.3 | вкладка 1] За замовлення на 100 сплачено 200
SELECT sum(amount) AS paid, 100 AS total FROM demo.payment;

-- [4.4 | вкладка 1] Очистити
CALL demo.reset();

-- [4.5 | вкладка 1] SERIALIZABLE
BEGIN ISOLATION LEVEL SERIALIZABLE;
CALL demo.naive_pay('Олена');
COMMIT;

-- [4.6 | вкладка 2] Очікувано: ERROR 40001 … read/write dependencies among transactions
BEGIN ISOLATION LEVEL SERIALIZABLE;
CALL demo.naive_pay('чоловік Олени');
COMMIT;

-- [4.7 | вкладка 1] Сплачено 100
SELECT sum(amount) AS paid, 100 AS total FROM demo.payment;

-- ============ 5. Як захищено справжній магазин: SELECT … FOR UPDATE ============

-- [5.1 | вкладка 1] Олена забирає весь залишок RTX 4070 SUPER і ще 10 секунд не підтверджує
BEGIN;
CALL place_order(1, 'prepaid', 'демо ізоляції', ARRAY[24], ARRAY[2]);
SELECT pg_sleep(10);
COMMIT;

-- [5.2 | вкладка 2] Ігор чекає на блокуванні, потім: «Недостатньо товару … потрібно 2, є 0»
CALL place_order(2, 'prepaid', 'демо ізоляції', ARRAY[24], ARRAY[2]);

-- [5.3 | вкладка 1] Прибираємо за собою: скасування повертає товар на склад
UPDATE customer_order SET status = 'cancelled' WHERE delivery_address = 'демо ізоляції' AND status = 'new';
SELECT stock_qty FROM product WHERE product_id = 24;
