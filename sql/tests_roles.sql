-- tests_roles.sql – перевірка прав ролей. У розгортання не входить.
-- Як і tests.sql, навмисно завершується помилкою, що скасовує всі зміни.
-- Успіх: «РОЛІ: 16 пройдено, 0 провалено».
DO $$
DECLARE
  t      text[];
  passed boolean;
  ok     int := 0;
  failed text := '';
BEGIN
  -- {роль, чи має бути дозволено, запит}
  FOREACH t SLICE 1 IN ARRAY ARRAY[
    ['shop_customer',    'yes', 'SELECT count(*) FROM catalog'],
    ['shop_customer',    'yes', 'SELECT count(*) FROM compatible_products(3)'],
    ['shop_customer',    'yes', 'CALL place_order(1, ''prepaid'', ''x'', ARRAY[49], ARRAY[1])'],
    ['shop_customer',    'no',  'SELECT count(*) FROM customer'],
    ['shop_customer',    'no',  'UPDATE product SET price = 1'],
    ['shop_customer',    'no',  'CALL confirm_delivery(1)'],
    ['shop_manager',     'yes', 'UPDATE product SET price = price + 1 WHERE product_id = 1'],
    ['shop_manager',     'yes', 'UPDATE customer_order SET status = ''cancelled'' WHERE customer_order_id = (SELECT max(customer_order_id) FROM customer_order WHERE status = ''new'')'],
    ['shop_manager',     'no',  'INSERT INTO stock_movement (product_id, movement_type, quantity) VALUES (1, ''write_off'', 1)'],
    ['shop_storekeeper', 'yes', 'INSERT INTO stock_movement (product_id, movement_type, quantity, supplier_id) VALUES (1, ''receipt'', 5, 1)'],
    ['shop_storekeeper', 'no',  'SELECT count(*) FROM customer'],
    ['shop_storekeeper', 'no',  'UPDATE product SET price = 1'],
    ['shop_admin',       'yes', 'INSERT INTO category (name) VALUES (''Тестова'')'],
    ['teacher_ro',       'yes', 'SELECT count(*) FROM sales'],
    ['teacher_ro',       'no',  'INSERT INTO category (name) VALUES (''Тестова'')'],
    ['teacher_ro',       'no',  'DELETE FROM review']
  ] LOOP
    BEGIN
      EXECUTE format('SET LOCAL ROLE %I', t[1]);
      EXECUTE t[3];
      passed := t[2] = 'yes';
    EXCEPTION WHEN insufficient_privilege THEN
      passed := t[2] = 'no';
    END;
    RESET ROLE;
    IF passed THEN ok := ok + 1; ELSE failed := failed || ' [' || t[1] || ': ' || t[3] || ']'; END IF;
  END LOOP;
  RAISE EXCEPTION 'РОЛІ: % пройдено, % провалено%', ok, 16 - ok, failed;
END;
$$;
