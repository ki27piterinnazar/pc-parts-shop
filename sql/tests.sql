-- tests.sql – перевірка бізнес-правил. У розгортання не входить.
-- Наприкінці навмисно викликає помилку: вона скасовує всі зміни, а в її тексті – результат.
-- Успіх: «ТЕСТИ: 25 пройдено, 0 провалено».
DO $$
DECLARE
  t      text[];
  ok     int := 0;
  failed text := '';
  a int; b int;           -- номери замовлень
  p int; s int; cust int; -- товар, його залишок, новий покупець
BEGIN
  INSERT INTO customer (full_name, email, phone) VALUES ('Тест Тестенко', 'rules-test@example.com', '+380000000099')
  RETURNING customer_id INTO cust;
  SELECT product_id, stock_qty INTO p, s FROM product WHERE stock_qty >= 3 ORDER BY product_id LIMIT 1;

  -- звичайний шлях: передоплата (a) і оплата при отриманні (b)
  CALL place_order(cust, 'prepaid', 'м. Вінниця', ARRAY[p, p], ARRAY[1, 1], a);
  CALL place_order(cust, 'on_delivery', 'м. Вінниця', ARRAY[p], ARRAY[1], b);
  IF (SELECT stock_qty FROM product WHERE product_id = p) = s - 3 THEN ok := ok + 1; ELSE failed := failed || ' [залишок після продажу]'; END IF;
  IF (SELECT quantity FROM order_item WHERE customer_order_id = a) = 2 THEN ok := ok + 1; ELSE failed := failed || ' [БП-4 об''єднання]'; END IF;

  -- кожен запит має завершитися помилкою: {назва, запит}
  FOREACH t SLICE 1 IN ARRAY ARRAY[
    ['БП-2 ціна 0',               format('UPDATE product SET price = 0 WHERE product_id = %s', p)],
    ['БП-3 забагато',             format('CALL place_order(%s, ''prepaid'', ''x'', ARRAY[%s], ARRAY[100000])', cust, p)],
    ['БП-4 кількість 0',          format('CALL place_order(%s, ''prepaid'', ''x'', ARRAY[%s], ARRAY[0])', cust, p)],
    ['БП-5 зміна ціни позиції',   format('UPDATE order_item SET unit_price = 1 WHERE customer_order_id = %s', a)],
    ['БП-6 new → delivered',      format('UPDATE customer_order SET status = ''delivered'' WHERE customer_order_id = %s', b)],
    ['БП-6 одразу shipped',       format('INSERT INTO customer_order (customer_id, payment_method, status, delivery_address) VALUES (%s, ''prepaid'', ''shipped'', ''x'')', cust)],
    ['БП-7 повернення без скасування', format('INSERT INTO stock_movement (product_id, movement_type, quantity, customer_order_id) VALUES (%s, ''return'', 1, %s)', p, b)],
    ['БП-8 товар не отримано',    format('INSERT INTO review (customer_id, product_id, rating) VALUES (%s, %s, 5)', cust, p)],
    ['БП-9 переплата',            format('INSERT INTO payment (customer_order_id, amount, instrument) VALUES (%s, order_total(%s) + 1, ''card'')', a, a)],
    ['БП-10 залишок напряму',     format('UPDATE product SET stock_qty = 999 WHERE product_id = %s', p)],
    ['БП-10 зміна журналу',       format('DELETE FROM stock_movement WHERE customer_order_id = %s', a)],
    ['БП-10 списати забагато',    format('INSERT INTO stock_movement (product_id, movement_type, quantity) VALUES (%s, ''write_off'', 100000)', p)],
    ['БП-11 невідомий спосіб',    format('CALL place_order(%s, ''credit'', ''x'', ARRAY[%s], ARRAY[1])', cust, p)],
    ['БП-12 без оплати',          format('UPDATE customer_order SET status = ''shipped'' WHERE customer_order_id = %s', a)],
    ['БП-13 платіж до відправки', format('INSERT INTO payment (customer_order_id, amount, instrument) VALUES (%s, 1, ''cash'')', b)],
    ['БП-14 повтор значення',     'INSERT INTO product_attribute SELECT * FROM product_attribute LIMIT 1']
  ] LOOP
    BEGIN
      EXECUTE t[2];
      failed := failed || ' [' || t[1] || ']';
    EXCEPTION WHEN raise_exception OR integrity_constraint_violation THEN
      ok := ok + 1;
    END;
  END LOOP;

  -- оплачена передоплата відправляється; замовлення b доставляється без платежу лише через confirm_delivery
  INSERT INTO payment (customer_order_id, amount, instrument) VALUES (a, order_total(a), 'card');
  UPDATE customer_order SET status = 'shipped' WHERE customer_order_id IN (a, b);
  BEGIN
    UPDATE customer_order SET status = 'delivered' WHERE customer_order_id = b;
    failed := failed || ' [БП-13 доставлено без оплати]';
  EXCEPTION WHEN raise_exception THEN ok := ok + 1;
  END;
  CALL confirm_delivery(b);
  IF (SELECT status FROM customer_order WHERE customer_order_id = b) = 'delivered' AND order_paid(b) = order_total(b)
    THEN ok := ok + 1; ELSE failed := failed || ' [БП-13 видача]'; END IF;
  INSERT INTO review (customer_id, product_id, rating) VALUES (cust, p, 5);
  ok := ok + 1;

  -- БП-7: скасування повертає товар; доставлене не скасувати
  UPDATE customer_order SET status = 'cancelled' WHERE customer_order_id = a;
  IF (SELECT stock_qty FROM product WHERE product_id = p) = s - 1 THEN ok := ok + 1; ELSE failed := failed || ' [БП-7]'; END IF;
  BEGIN
    UPDATE customer_order SET status = 'cancelled' WHERE customer_order_id = b;
    failed := failed || ' [БП-6 скасовано доставлене]';
  EXCEPTION WHEN raise_exception THEN ok := ok + 1;
  END;

  -- БП-15: до Ryzen 5 7600 (AM5, DDR5) підходить плата B650, але не B550 (AM4) і не пам'ять DDR4
  IF (SELECT count(*) FILTER (WHERE f.product_id = (SELECT product_id FROM product WHERE sku = 'MB-003')) = 1
         AND count(*) FILTER (WHERE f.product_id IN (SELECT product_id FROM product WHERE sku IN ('MB-001', 'RAM-001'))) = 0
      FROM compatible_products((SELECT product_id FROM product WHERE sku = 'CPU-003')) f)
    THEN ok := ok + 1; ELSE failed := failed || ' [БП-15]'; END IF;
  -- залишок кожного товару дорівнює сумі журналу
  IF NOT EXISTS (SELECT 1 FROM product pr WHERE stock_qty <> (
       SELECT coalesce(sum(CASE WHEN movement_type IN ('receipt', 'return') THEN quantity ELSE -quantity END), 0)
       FROM stock_movement m WHERE m.product_id = pr.product_id))
    THEN ok := ok + 1; ELSE failed := failed || ' [залишок і журнал]'; END IF;

  RAISE EXCEPTION 'ТЕСТИ: % пройдено, % провалено%', ok, (length(failed) - length(replace(failed, '[', ''))), failed;
END;
$$;
