-- 07_roles.sql – ролі й права. Групові ролі не мають входу (NOLOGIN) і описують, що можна робити.
-- Обмеження моделі: база не знає, ХТО саме з покупців підключився, тому перегляд і скасування
-- «своїх» замовлень має перевіряти застосунок. Тут покупець лише дивиться каталог і замовляє.
DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['shop_customer', 'shop_manager', 'shop_storekeeper', 'shop_admin', 'teacher_ro'] LOOP
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I NOLOGIN', r);
    END IF;
    EXECUTE format('GRANT %I TO CURRENT_USER', r);     -- щоб власник міг виконати SET ROLE на демо
  END LOOP;
END $$;

-- Починаємо з нуля. За замовчуванням функції може викликати будь-хто (PUBLIC) – це прибираємо.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM shop_customer, shop_manager, shop_storekeeper, shop_admin, teacher_ro;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO shop_customer, shop_manager, shop_storekeeper, shop_admin, teacher_ro;

-- Покупець: каталог, підбір сумісних деталей, оформлення замовлення. Таблиць не бачить.
GRANT SELECT ON catalog TO shop_customer;
GRANT EXECUTE ON FUNCTION compatible_products(int) TO shop_customer;
GRANT EXECUTE ON PROCEDURE place_order(int, text, text, int[], int[], int) TO shop_customer;

-- Менеджер: бачить усе, веде каталог і ціни, приймає оплату, змінює статус. Залишків не змінює.
GRANT SELECT ON ALL TABLES IN SCHEMA public TO shop_manager;
GRANT INSERT ON product, payment TO shop_manager;
GRANT UPDATE (category_id, manufacturer_id, name, sku, price, min_stock_qty) ON product TO shop_manager;
GRANT INSERT, UPDATE, DELETE ON product_attribute TO shop_manager;
GRANT UPDATE (status) ON customer_order TO shop_manager;
GRANT EXECUTE ON FUNCTION order_total(int), order_paid(int), compatible_products(int) TO shop_manager;
GRANT EXECUTE ON PROCEDURE place_order(int, text, text, int[], int[], int), confirm_delivery(int, text) TO shop_manager;

-- Комірник: склад і відправлення. Контактів покупців і платежів не бачить.
GRANT SELECT ON product, category, manufacturer, supplier, customer_order, order_item, stock_movement, low_stock TO shop_storekeeper;
GRANT INSERT ON stock_movement TO shop_storekeeper;
GRANT UPDATE (status) ON customer_order TO shop_storekeeper;

-- Адміністратор: повний доступ до даних. Тригери й обмеження діють і на нього.
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO shop_admin;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA public TO shop_admin;

-- Викладач: лише читання.
GRANT SELECT ON ALL TABLES IN SCHEMA public TO teacher_ro;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO teacher_ro;
GRANT EXECUTE ON FUNCTION order_total(int), order_paid(int), compatible_products(int) TO teacher_ro;

-- Вхід для викладача вмикається окремо, ВРУЧНУ. Справжній пароль у цей файл не записувати:
-- ALTER ROLE teacher_ro LOGIN PASSWORD '<надійний_пароль>';
