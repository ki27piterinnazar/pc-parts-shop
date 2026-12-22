-- 03_functions.sql – функції й процедури магазину.
-- SECURITY DEFINER: код працює з правами власника, тому ролі з 07_roles.sql можуть викликати процедуру,
-- не маючи прямого доступу до таблиць. Сталий search_path не дає підмінити таблиці чужими.

-- Вартість замовлення: у таблиці не зберігається, а рахується з позицій.
CREATE OR REPLACE FUNCTION order_total(p_order_id int) RETURNS numeric
LANGUAGE sql STABLE AS $$
  SELECT coalesce(sum(quantity * unit_price), 0) FROM order_item WHERE customer_order_id = p_order_id;
$$;

-- Скільки за замовлення вже сплачено.
CREATE OR REPLACE FUNCTION order_paid(p_order_id int) RETURNS numeric
LANGUAGE sql STABLE AS $$
  SELECT coalesce(sum(amount), 0) FROM payment WHERE customer_order_id = p_order_id;
$$;

-- З-7, БП-15: товари в наявності, сумісні з обраним.
-- Для кожної спільної характеристики сумісності bool_or шукає хоча б одне однакове значення,
-- а bool_and вимагає, щоб воно знайшлося для всіх таких характеристик.
CREATE OR REPLACE FUNCTION compatible_products(p_product_id int)
RETURNS TABLE (product_id int, category text, name text, price numeric, stock_qty int)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
  WITH matched AS (
    SELECT other.product_id, mine.attribute_id, bool_or(mine.value = other.value) AS ok
    FROM product_attribute mine
    JOIN product_attribute other ON other.attribute_id = mine.attribute_id AND other.product_id <> mine.product_id
    JOIN attribute a ON a.attribute_id = mine.attribute_id AND a.must_match
    WHERE mine.product_id = p_product_id
    GROUP BY other.product_id, mine.attribute_id
  )
  SELECT p.product_id, c.name, p.name, p.price, p.stock_qty
  FROM matched m
  JOIN product p  ON p.product_id = m.product_id
  JOIN category c ON c.category_id = p.category_id
  WHERE p.stock_qty > 0
    AND p.category_id <> (SELECT b.category_id FROM product b WHERE b.product_id = p_product_id)
  GROUP BY p.product_id, c.name, p.name, p.price, p.stock_qty
  HAVING bool_and(m.ok)
  ORDER BY c.name, p.price;
$$;

-- Оформлення замовлення (БП-3, БП-4, БП-5, БП-10). Номер нового замовлення повертається в p_order_id.
-- Якщо хоч одного товару бракує, помилка скасовує все: і замовлення, і зміни залишків.
CREATE OR REPLACE PROCEDURE place_order(
  p_customer_id int, p_payment_method text, p_address text,
  p_product_ids int[], p_quantities int[], INOUT p_order_id int DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_item  record;
  v_name  text;
  v_price numeric;
  v_stock int;
BEGIN
  IF coalesce(cardinality(p_product_ids), 0) = 0
     OR cardinality(p_product_ids) IS DISTINCT FROM cardinality(p_quantities) THEN
    RAISE EXCEPTION 'Списки товарів і кількостей мають бути непорожні й однакової довжини';
  END IF;

  INSERT INTO customer_order (customer_id, payment_method, delivery_address)
  VALUES (p_customer_id, p_payment_method, p_address)
  RETURNING customer_order_id INTO p_order_id;

  -- однакові товари об'єднуємо (БП-4); сталий порядок product_id запобігає взаємним блокуванням
  FOR v_item IN
    SELECT u.product_id, sum(u.quantity)::int AS quantity
    FROM unnest(p_product_ids, p_quantities) AS u (product_id, quantity)
    GROUP BY u.product_id ORDER BY u.product_id
  LOOP
    -- FOR UPDATE: другий покупець цього ж товару чекатиме, доки ми не завершимо
    SELECT name, price, stock_qty INTO v_name, v_price, v_stock
    FROM product WHERE product_id = v_item.product_id FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Товару % не існує', v_item.product_id;
    END IF;
    IF v_stock < v_item.quantity THEN
      RAISE EXCEPTION 'Недостатньо товару «%»: потрібно %, є %', v_name, v_item.quantity, v_stock;
    END IF;

    INSERT INTO order_item (customer_order_id, product_id, quantity, unit_price)
    VALUES (p_order_id, v_item.product_id, v_item.quantity, v_price);
    INSERT INTO stock_movement (product_id, movement_type, quantity, customer_order_id)
    VALUES (v_item.product_id, 'sale', v_item.quantity, p_order_id);   -- залишок зменшить тригер
  END LOOP;
END;
$$;

-- Видача замовлення (БП-13): для оплати при отриманні приймає решту суми, потім ставить delivered.
-- Обидві дії – в одній транзакції.
CREATE OR REPLACE PROCEDURE confirm_delivery(p_order_id int, p_instrument text DEFAULT 'cash')
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_method text;
  v_due    numeric;
BEGIN
  SELECT payment_method INTO v_method FROM customer_order WHERE customer_order_id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Замовлення % не існує', p_order_id;
  END IF;
  v_due := order_total(p_order_id) - order_paid(p_order_id);
  IF v_method = 'on_delivery' AND v_due > 0 THEN
    INSERT INTO payment (customer_order_id, amount, instrument) VALUES (p_order_id, v_due, p_instrument);
  END IF;
  UPDATE customer_order SET status = 'delivered' WHERE customer_order_id = p_order_id;
END;
$$;
