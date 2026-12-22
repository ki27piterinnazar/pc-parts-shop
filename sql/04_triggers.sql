-- 04_triggers.sql – правила, яким потрібні інші рядки чи старі значення.
-- SECURITY DEFINER – там, де тригер читає чи змінює таблиці, до яких роль користувача не має доступу.

-- 1. БП-10: запис у журналі складу змінює залишок товару.
--    Від'ємний залишок відхилить CHECK у таблиці product (БП-2).
CREATE OR REPLACE FUNCTION apply_stock_movement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.movement_type IN ('sale', 'return') AND NEW.quantity <>
     (SELECT quantity FROM order_item WHERE customer_order_id = NEW.customer_order_id AND product_id = NEW.product_id) THEN
    RAISE EXCEPTION 'Кількість у журналі не збігається із замовленням %', NEW.customer_order_id;
  END IF;
  IF NEW.movement_type = 'return' AND
     (SELECT status FROM customer_order WHERE customer_order_id = NEW.customer_order_id) <> 'cancelled' THEN
    RAISE EXCEPTION 'Повернення можливе лише за скасованим замовленням (БП-7)';
  END IF;
  UPDATE product
  SET stock_qty = stock_qty + CASE WHEN NEW.movement_type IN ('receipt', 'return') THEN NEW.quantity ELSE -NEW.quantity END
  WHERE product_id = NEW.product_id;
  RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER trg_apply_stock_movement
  AFTER INSERT ON stock_movement
  FOR EACH ROW EXECUTE FUNCTION apply_stock_movement();

-- 2. БП-10: залишок не можна змінити в обхід журналу.
--    Глибина 1 – прямий запит користувача, 2 – зміна зсередини тригера 1.
CREATE OR REPLACE FUNCTION guard_stock_qty() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF pg_trigger_depth() < 2 THEN
    RAISE EXCEPTION 'Залишок змінюється лише через журнал stock_movement (БП-10)';
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_guard_stock_update
  BEFORE UPDATE OF stock_qty ON product
  FOR EACH ROW WHEN (OLD.stock_qty IS DISTINCT FROM NEW.stock_qty)
  EXECUTE FUNCTION guard_stock_qty();
CREATE OR REPLACE TRIGGER trg_guard_stock_insert
  BEFORE INSERT ON product
  FOR EACH ROW WHEN (NEW.stock_qty <> 0)
  EXECUTE FUNCTION guard_stock_qty();

-- 3. Журнал, позиції й платежі – історія: їх не виправляють і не видаляють (БП-5, БП-9, БП-10).
CREATE OR REPLACE FUNCTION forbid_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Записи таблиці % не можна змінювати чи видаляти', TG_TABLE_NAME;
END;
$$;
CREATE OR REPLACE TRIGGER trg_stock_movement_history
  BEFORE UPDATE OR DELETE ON stock_movement FOR EACH ROW EXECUTE FUNCTION forbid_change();
CREATE OR REPLACE TRIGGER trg_order_item_history
  BEFORE UPDATE OR DELETE ON order_item FOR EACH ROW EXECUTE FUNCTION forbid_change();
CREATE OR REPLACE TRIGGER trg_payment_history
  BEFORE UPDATE OR DELETE ON payment FOR EACH ROW EXECUTE FUNCTION forbid_change();

-- 4. БП-6, БП-12, БП-13: дозволені переходи статусу й перевірка оплати.
CREATE OR REPLACE FUNCTION check_order_status() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_total numeric;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'new' THEN
      RAISE EXCEPTION 'Нове замовлення має статус new, а не % (БП-6)', NEW.status;
    END IF;
    RETURN NEW;
  END IF;

  IF (OLD.status, NEW.status) NOT IN (('new', 'shipped'), ('shipped', 'delivered'), ('new', 'cancelled'), ('shipped', 'cancelled')) THEN
    RAISE EXCEPTION 'Перехід статусу % → % заборонено (БП-6)', OLD.status, NEW.status;
  END IF;

  IF NEW.status = 'delivered' OR (NEW.status = 'shipped' AND NEW.payment_method = 'prepaid') THEN
    v_total := order_total(NEW.customer_order_id);
    IF v_total = 0 OR order_paid(NEW.customer_order_id) < v_total THEN
      RAISE EXCEPTION 'Замовлення % не оплачене повністю, статус % неможливий (БП-12, БП-13)', NEW.customer_order_id, NEW.status;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_check_order_insert
  BEFORE INSERT ON customer_order
  FOR EACH ROW EXECUTE FUNCTION check_order_status();
CREATE OR REPLACE TRIGGER trg_check_order_status
  BEFORE UPDATE OF status ON customer_order
  FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION check_order_status();

-- 5. БП-7: скасоване замовлення повертає товари на склад (залишок збільшить тригер 1).
CREATE OR REPLACE FUNCTION return_cancelled_items() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  INSERT INTO stock_movement (product_id, movement_type, quantity, customer_order_id)
  SELECT product_id, 'return', quantity, customer_order_id
  FROM order_item WHERE customer_order_id = NEW.customer_order_id
  ORDER BY product_id;
  RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER trg_return_cancelled_items
  AFTER UPDATE OF status ON customer_order
  FOR EACH ROW WHEN (NEW.status = 'cancelled' AND OLD.status <> 'cancelled')
  EXECUTE FUNCTION return_cancelled_items();

-- 6. БП-9, БП-13: платіж не перевищує борг і приймається в належному статусі.
CREATE OR REPLACE FUNCTION check_payment() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_status text;
  v_method text;
  v_due    numeric;
BEGIN
  -- блокуємо замовлення: два одночасні платежі не перевищать суму разом
  SELECT status, payment_method INTO v_status, v_method
  FROM customer_order WHERE customer_order_id = NEW.customer_order_id FOR UPDATE;
  IF v_status = 'cancelled' THEN
    RAISE EXCEPTION 'Замовлення % скасоване, оплату не приймаємо', NEW.customer_order_id;
  END IF;
  IF v_method = 'on_delivery' AND v_status <> 'shipped' THEN
    RAISE EXCEPTION 'Замовлення % оплачують при отриманні, зараз статус % (БП-13)', NEW.customer_order_id, v_status;
  END IF;
  v_due := order_total(NEW.customer_order_id) - order_paid(NEW.customer_order_id);
  IF NEW.amount > v_due THEN
    RAISE EXCEPTION 'Платіж % більший за борг % (БП-9)', NEW.amount, v_due;
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_check_payment
  BEFORE INSERT ON payment
  FOR EACH ROW EXECUTE FUNCTION check_payment();

-- 7. БП-8: відгук лише на отриманий товар.
CREATE OR REPLACE FUNCTION check_review() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM customer_order o JOIN order_item i USING (customer_order_id)
    WHERE o.customer_id = NEW.customer_id AND i.product_id = NEW.product_id AND o.status = 'delivered') THEN
    RAISE EXCEPTION 'Покупець % не отримував товар % (БП-8)', NEW.customer_id, NEW.product_id;
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_check_review
  BEFORE INSERT OR UPDATE OF customer_id, product_id ON review
  FOR EACH ROW EXECUTE FUNCTION check_review();
