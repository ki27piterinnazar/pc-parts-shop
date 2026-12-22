-- 02_seed.sql – тестові дані: 50 товарів, 900 покупців, 6000 замовлень за 2026 рік.
-- Назви товарів справжні; ціни умовні, покупці й постачальники вигадані.
-- УВАГА: спершу очищає всі таблиці. setseed() робить випадкові дані однаковими при кожному запуску.
BEGIN;
SET LOCAL timezone TO 'Europe/Kyiv';
SELECT setseed(0.42);

-- Дані вже узгоджені з правилами, тому на час завантаження тригери з 04_triggers.sql вимкнено.
ALTER TABLE product        DISABLE TRIGGER USER;
ALTER TABLE customer_order DISABLE TRIGGER USER;
ALTER TABLE order_item     DISABLE TRIGGER USER;
ALTER TABLE payment        DISABLE TRIGGER USER;
ALTER TABLE stock_movement DISABLE TRIGGER USER;
ALTER TABLE review         DISABLE TRIGGER USER;

TRUNCATE review, stock_movement, payment, order_item, customer_order, customer, supplier,
         product_attribute, attribute, product, manufacturer, category RESTART IDENTITY;

INSERT INTO category (name) VALUES
  ('Процесори'), ('Материнські плати'), ('Оперативна пам''ять'), ('Відеокарти'), ('SSD-накопичувачі'),
  ('Жорсткі диски'), ('Блоки живлення'), ('Корпуси'), ('Кулери для процесорів');

INSERT INTO manufacturer (name, country) VALUES
  ('AMD', 'США'), ('Intel', 'США'), ('ASUS', 'Тайвань'), ('MSI', 'Тайвань'), ('Gigabyte', 'Тайвань'),
  ('Kingston', 'США'), ('Corsair', 'США'), ('Crucial', 'США'), ('Samsung', 'Південна Корея'),
  ('Western Digital', 'США'), ('Seagate', 'США'), ('be quiet!', 'Німеччина'), ('DeepCool', 'Китай'),
  ('Fractal Design', 'Швеція'), ('Noctua', 'Австрія');

INSERT INTO attribute (name, unit, must_match) VALUES
  ('Сокет', NULL, true), ('Тип пам''яті', NULL, true), ('Обсяг', 'ГБ', false),
  ('Енергоспоживання', 'Вт', false), ('Потужність блока', 'Вт', false);

-- Один рядок – один товар; характеристики з кількома значеннями записано через кому.
CREATE TEMP TABLE src (id int GENERATED ALWAYS AS IDENTITY, category text, manufacturer text, name text, sku text,
                       price numeric, socket text, ram text, gb text, watt text, psu text) ON COMMIT DROP;
INSERT INTO src (category, manufacturer, name, sku, price, socket, ram, gb, watt, psu) VALUES
  ('Процесори', 'AMD', 'Ryzen 5 5600', 'CPU-001', 4600, 'AM4', 'DDR4', NULL, '65', NULL),
  ('Процесори', 'AMD', 'Ryzen 7 5700X', 'CPU-002', 6900, 'AM4', 'DDR4', NULL, '65', NULL),
  ('Процесори', 'AMD', 'Ryzen 5 7600', 'CPU-003', 8700, 'AM5', 'DDR5', NULL, '65', NULL),
  ('Процесори', 'AMD', 'Ryzen 7 7800X3D', 'CPU-004', 17900, 'AM5', 'DDR5', NULL, '120', NULL),
  ('Процесори', 'AMD', 'Ryzen 7 9700X', 'CPU-005', 14900, 'AM5', 'DDR5', NULL, '65', NULL),
  ('Процесори', 'Intel', 'Core i5-12400F', 'CPU-006', 5400, 'LGA1700', 'DDR4,DDR5', NULL, '65', NULL),
  ('Процесори', 'Intel', 'Core i5-13600K', 'CPU-007', 11800, 'LGA1700', 'DDR4,DDR5', NULL, '125', NULL),
  ('Процесори', 'Intel', 'Core i7-14700K', 'CPU-008', 17200, 'LGA1700', 'DDR4,DDR5', NULL, '125', NULL),
  ('Процесори', 'Intel', 'Core Ultra 5 245K', 'CPU-009', 13600, 'LGA1851', 'DDR5', NULL, '125', NULL),
  ('Материнські плати', 'ASUS', 'TUF Gaming B550-Plus', 'MB-001', 5600, 'AM4', 'DDR4', NULL, NULL, NULL),
  ('Материнські плати', 'MSI', 'MAG B550 Tomahawk', 'MB-002', 6100, 'AM4', 'DDR4', NULL, NULL, NULL),
  ('Материнські плати', 'Gigabyte', 'B650 Aorus Elite AX', 'MB-003', 8300, 'AM5', 'DDR5', NULL, NULL, NULL),
  ('Материнські плати', 'ASUS', 'TUF Gaming B650-Plus', 'MB-004', 7900, 'AM5', 'DDR5', NULL, NULL, NULL),
  ('Материнські плати', 'MSI', 'PRO B760-P DDR4', 'MB-005', 5200, 'LGA1700', 'DDR4', NULL, NULL, NULL),
  ('Материнські плати', 'Gigabyte', 'B760 DS3H', 'MB-006', 5500, 'LGA1700', 'DDR5', NULL, NULL, NULL),
  ('Материнські плати', 'MSI', 'MAG Z890 Tomahawk WiFi', 'MB-007', 14200, 'LGA1851', 'DDR5', NULL, NULL, NULL),
  ('Оперативна пам''ять', 'Kingston', 'FURY Beast DDR4-3200 16 ГБ', 'RAM-001', 1700, NULL, 'DDR4', '16', NULL, NULL),
  ('Оперативна пам''ять', 'Kingston', 'FURY Beast DDR5-6000 32 ГБ', 'RAM-002', 5200, NULL, 'DDR5', '32', NULL, NULL),
  ('Оперативна пам''ять', 'Corsair', 'Vengeance LPX DDR4-3600 32 ГБ', 'RAM-003', 3300, NULL, 'DDR4', '32', NULL, NULL),
  ('Оперативна пам''ять', 'Corsair', 'Vengeance DDR5-6000 32 ГБ', 'RAM-004', 5400, NULL, 'DDR5', '32', NULL, NULL),
  ('Оперативна пам''ять', 'Crucial', 'Pro DDR5-5600 32 ГБ', 'RAM-005', 4700, NULL, 'DDR5', '32', NULL, NULL),
  ('Оперативна пам''ять', 'Crucial', 'DDR4-3200 8 ГБ', 'RAM-006', 900, NULL, 'DDR4', '8', NULL, NULL),
  ('Відеокарти', 'ASUS', 'Dual GeForce RTX 4060', 'GPU-001', 13900, NULL, NULL, '8', '115', NULL),
  ('Відеокарти', 'MSI', 'GeForce RTX 4070 SUPER Ventus 2X', 'GPU-002', 28500, NULL, NULL, '12', '220', NULL),
  ('Відеокарти', 'Gigabyte', 'GeForce RTX 5070 Windforce', 'GPU-003', 29900, NULL, NULL, '12', '220', NULL),
  ('Відеокарти', 'ASUS', 'TUF Radeon RX 7800 XT', 'GPU-004', 25600, NULL, NULL, '16', '263', NULL),
  ('Відеокарти', 'Gigabyte', 'Radeon RX 7600 Gaming OC', 'GPU-005', 12400, NULL, NULL, '8', '165', NULL),
  ('Відеокарти', 'MSI', 'GeForce RTX 5060 Ti Ventus 2X', 'GPU-006', 22300, NULL, NULL, '16', '180', NULL),
  ('SSD-накопичувачі', 'Samsung', '990 PRO 1 ТБ', 'SSD-001', 4900, NULL, NULL, '1000', NULL, NULL),
  ('SSD-накопичувачі', 'Samsung', '990 PRO 2 ТБ', 'SSD-002', 8200, NULL, NULL, '2000', NULL, NULL),
  ('SSD-накопичувачі', 'Samsung', '870 EVO 1 ТБ', 'SSD-003', 4300, NULL, NULL, '1000', NULL, NULL),
  ('SSD-накопичувачі', 'Western Digital', 'Black SN850X 1 ТБ', 'SSD-004', 4500, NULL, NULL, '1000', NULL, NULL),
  ('SSD-накопичувачі', 'Western Digital', 'Blue SN580 1 ТБ', 'SSD-005', 3100, NULL, NULL, '1000', NULL, NULL),
  ('SSD-накопичувачі', 'Kingston', 'NV2 1 ТБ', 'SSD-006', 2700, NULL, NULL, '1000', NULL, NULL),
  ('SSD-накопичувачі', 'Crucial', 'P3 Plus 1 ТБ', 'SSD-007', 2900, NULL, NULL, '1000', NULL, NULL),
  ('Жорсткі диски', 'Seagate', 'BarraCuda 2 ТБ', 'HDD-001', 2800, NULL, NULL, '2000', NULL, NULL),
  ('Жорсткі диски', 'Western Digital', 'Red Plus 4 ТБ', 'HDD-002', 5100, NULL, NULL, '4000', NULL, NULL),
  ('Жорсткі диски', 'Seagate', 'IronWolf 4 ТБ', 'HDD-003', 4900, NULL, NULL, '4000', NULL, NULL),
  ('Блоки живлення', 'be quiet!', 'Pure Power 12 M 750 Вт', 'PSU-001', 5300, NULL, NULL, NULL, NULL, '750'),
  ('Блоки живлення', 'Corsair', 'RM850x 850 Вт', 'PSU-002', 6400, NULL, NULL, NULL, NULL, '850'),
  ('Блоки живлення', 'DeepCool', 'PK650D 650 Вт', 'PSU-003', 2400, NULL, NULL, NULL, NULL, '650'),
  ('Блоки живлення', 'MSI', 'MAG A750GL 750 Вт', 'PSU-004', 4400, NULL, NULL, NULL, NULL, '750'),
  ('Корпуси', 'Fractal Design', 'North', 'CASE-001', 6200, NULL, NULL, NULL, NULL, NULL),
  ('Корпуси', 'DeepCool', 'CC560', 'CASE-002', 2300, NULL, NULL, NULL, NULL, NULL),
  ('Корпуси', 'be quiet!', 'Pure Base 500DX', 'CASE-003', 4800, NULL, NULL, NULL, NULL, NULL),
  ('Корпуси', 'Corsair', '4000D Airflow', 'CASE-004', 4100, NULL, NULL, NULL, NULL, NULL),
  ('Кулери для процесорів', 'Noctua', 'NH-D15', 'COOL-001', 4700, 'AM4,AM5,LGA1700', NULL, NULL, NULL, NULL),
  ('Кулери для процесорів', 'Noctua', 'NH-U12S redux', 'COOL-002', 2500, 'AM4,AM5,LGA1700', NULL, NULL, NULL, NULL),
  ('Кулери для процесорів', 'DeepCool', 'AK400', 'COOL-003', 1300, 'AM4,AM5,LGA1700', NULL, NULL, NULL, NULL),
  ('Кулери для процесорів', 'be quiet!', 'Dark Rock 4', 'COOL-004', 3200, 'AM4,AM5,LGA1700', NULL, NULL, NULL, NULL);

INSERT INTO product (category_id, manufacturer_id, name, sku, price, min_stock_qty)
SELECT c.category_id, m.manufacturer_id, s.name, s.sku, s.price, 5
FROM src s
JOIN category c     ON c.name = s.category
JOIN manufacturer m ON m.name = s.manufacturer
ORDER BY s.id;

INSERT INTO product_attribute (product_id, attribute_id, value)
SELECT p.product_id, a.attribute_id, v.value
FROM src s
JOIN product p USING (sku)
CROSS JOIN LATERAL (VALUES ('Сокет', s.socket), ('Тип пам''яті', s.ram), ('Обсяг', s.gb),
                           ('Енергоспоживання', s.watt), ('Потужність блока', s.psu)) AS x (attr, vals)
CROSS JOIN LATERAL string_to_table(x.vals, ',') AS v (value)      -- NULL не дає жодного рядка
JOIN attribute a ON a.name = x.attr;

INSERT INTO supplier (name, email, phone) VALUES
  ('ТОВ «КомпПостач»', 'sales@komppostach.example', '+380000000001'),
  ('ТОВ «Чип Логістик»', 'office@chiplog.example', '+380000000002'),
  ('ФОП Гончар І. П.', 'honchar@example.com', '+380000000003'),
  ('ТОВ «Дата Імпорт»', 'info@dataimport.example', '+380000000004'),
  ('ТОВ «Залізо Плюс»', 'zalizo@example.com', '+380000000005');

-- 900 покупців: 24 імені × 40 прізвищ, комбінації не повторюються
INSERT INTO customer (full_name, email, phone, registered_on)
SELECT (ARRAY['Олена','Ігор','Марія','Андрій','Наталія','Тарас','Ірина','Богдан','Софія','Максим','Юлія','Дмитро',
              'Анна','Роман','Оксана','Віталій','Дарина','Павло','Катерина','Остап','Соломія','Артем','Вікторія','Юрій'])[1 + g % 24]
       || ' ' ||
       (ARRAY['Мельник','Шевченко','Коваленко','Бондаренко','Бойко','Ткаченко','Кравченко','Коваль','Олійник','Шевчук',
              'Поліщук','Бондар','Ткачук','Мороз','Марченко','Лисенко','Руденко','Савченко','Петренко','Клименко',
              'Кравчук','Савчук','Кузьменко','Гаврилюк','Левченко','Карпенко','Панченко','Василенко','Романюк','Гнатюк',
              'Сидоренко','Павленко','Мазур','Кушнір','Литвин','Гончар','Стельмах','Дячук','Захарчук','Демчук'])[1 + g / 24],
       'customer' || g || '@example.com',
       '+38000' || lpad((1000000 + g * 7)::text, 7, '0'),
       date '2025-06-01' + floor(random() * 200)::int
FROM generate_series(0, 899) AS g;

-- 6000 замовлень від 02.01 до 20.12.2026; найсвіжіші ще не доставлено
INSERT INTO customer_order (customer_id, payment_method, status, delivery_address, ordered_at)
SELECT 1 + floor(r1 * 900)::int,
       CASE WHEN r2 < 0.55 THEN 'prepaid' ELSE 'on_delivery' END,
       CASE WHEN at < timestamptz '2026-12-14 00:00' THEN CASE WHEN r3 < 0.92 THEN 'delivered' ELSE 'cancelled' END
            WHEN r3 < 0.40 THEN 'new'
            WHEN r3 < 0.95 THEN 'shipped'
            ELSE 'cancelled' END,
       'м. ' || (ARRAY['Вінниця','Київ','Львів','Одеса','Дніпро','Хмельницький','Житомир','Полтава'])[1 + floor(r4 * 8)::int]
             || ', відділення № ' || (1 + floor(r5 * 60)::int),
       at
FROM (SELECT random() AS r1, random() AS r2, random() AS r3, random() AS r4, random() AS r5,
             (date '2026-01-02' + floor(353 * power(random(), 0.8))::int)::timestamptz
               + interval '9 hours' + random() * interval '12 hours' AS at
      FROM generate_series(1, 6000)) AS o
ORDER BY at;

-- 1–3 різні товари в замовленні. HDD-003, CASE-003 і COOL-002 з вересня не продаються (для З-6)
INSERT INTO order_item (customer_order_id, product_id, quantity, unit_price)
SELECT DISTINCT ON (k.customer_order_id, p.product_id)
       k.customer_order_id, p.product_id,
       CASE WHEN p.sku LIKE 'RAM%' AND k.r < 0.4 THEN 2 WHEN k.r < 0.05 THEN 2 ELSE 1 END,
       round(p.price * (1.06 - 0.06 * extract(doy FROM k.ordered_at) / 365))   -- на початку року ціни були вищі
FROM (SELECT o.customer_order_id, o.ordered_at, random() AS r,
             1 + floor(50 * power(random(), 1.2))::int AS pid
      FROM customer_order o, generate_series(1, 1 + o.customer_order_id % 3)) AS k
JOIN product p ON p.product_id = CASE WHEN k.pid IN (38, 45, 48) AND k.ordered_at >= '2026-09-01' THEN 1 ELSE k.pid END
ORDER BY k.customer_order_id, p.product_id, k.r;

-- Платежі. Передоплата – одразу після оформлення (частина нових ще не оплачена), кожна 25-та – двома частинами;
-- при отриманні – через 2–4 дні, лише за доставлені.
INSERT INTO payment (customer_order_id, amount, instrument, paid_at)
SELECT o.customer_order_id,
       CASE WHEN n.parts = 1 THEN t.total WHEN part = 1 THEN round(t.total / 2) ELSE t.total - round(t.total / 2) END,
       CASE WHEN o.payment_method = 'on_delivery' AND o.customer_order_id % 5 < 3 THEN 'cash' ELSE 'card' END,
       CASE WHEN o.payment_method = 'prepaid' THEN o.ordered_at + part * interval '20 minutes'
            ELSE o.ordered_at + (2 + o.customer_order_id % 3) * interval '1 day' END
FROM customer_order o
JOIN (SELECT customer_order_id, sum(quantity * unit_price) AS total FROM order_item GROUP BY 1) t USING (customer_order_id)
CROSS JOIN LATERAL (SELECT CASE WHEN o.payment_method = 'prepaid' AND o.customer_order_id % 25 = 0 THEN 2 ELSE 1 END AS parts) n
CROSS JOIN LATERAL generate_series(1, n.parts) AS part
WHERE (o.payment_method = 'prepaid' AND (o.status IN ('shipped', 'delivered') OR (o.status = 'new' AND o.customer_order_id % 2 = 0)))
   OR (o.payment_method = 'on_delivery' AND o.status = 'delivered')
ORDER BY 1, part;

-- Журнал складу: продажі й повернення…
INSERT INTO stock_movement (product_id, movement_type, quantity, customer_order_id, moved_at)
SELECT i.product_id, 'sale', i.quantity, o.customer_order_id, o.ordered_at
FROM order_item i JOIN customer_order o USING (customer_order_id)
UNION ALL
SELECT i.product_id, 'return', i.quantity, o.customer_order_id, o.ordered_at + interval '1 day'
FROM order_item i JOIN customer_order o USING (customer_order_id)
WHERE o.status = 'cancelled';

-- …початковий запас і щомісячні поставки: стільки, скільки продадуть за місяць, мінус повернене минулого місяця
INSERT INTO stock_movement (product_id, movement_type, quantity, supplier_id, moved_at)
SELECT product_id, 'receipt', 2 + floor(random() * 10)::int, 1 + product_id % 5, timestamptz '2025-12-28 10:00'
FROM product
UNION ALL
SELECT product_id, 'receipt', qty, 1 + product_id % 5, month + interval '7 hours'
FROM (SELECT s.product_id, s.month, s.sold - coalesce(r.returned, 0) AS qty
      FROM (SELECT product_id, date_trunc('month', moved_at) AS month, sum(quantity)::int AS sold
            FROM stock_movement WHERE movement_type = 'sale' GROUP BY 1, 2) s
      LEFT JOIN (SELECT product_id, date_trunc('month', moved_at) + interval '1 month' AS month, sum(quantity)::int AS returned
                 FROM stock_movement WHERE movement_type = 'return' GROUP BY 1, 2) r USING (product_id, month)) q
WHERE qty > 0;

-- …і списання браку
INSERT INTO stock_movement (product_id, movement_type, quantity, moved_at)
SELECT product_id, 'write_off', 1, timestamptz '2026-12-18 17:00' FROM product WHERE product_id % 4 = 0;

-- Залишок = надходження + повернення – продажі – списання
UPDATE product p SET stock_qty = m.qty
FROM (SELECT product_id, sum(CASE WHEN movement_type IN ('receipt', 'return') THEN quantity ELSE -quantity END) AS qty
      FROM stock_movement GROUP BY product_id) m
WHERE m.product_id = p.product_id;

-- Відгуки: приблизно на кожну п'яту отриману покупку
INSERT INTO review (customer_id, product_id, rating, body, created_at)
SELECT customer_id, product_id, rating,
       (ARRAY['Не запрацювало, оформлюю повернення','Очікував кращого за ці гроші','Нормально, але є дрібні недоліки',
              'Добра якість, працює стабільно','Чудово, рекомендую'])[rating],
       ordered_at + interval '6 days'
FROM (SELECT DISTINCT ON (o.customer_id, i.product_id) o.customer_id, i.product_id, o.ordered_at, random() AS pick,
             (ARRAY[1,2,3,4,4,4,5,5,5,5])[1 + floor(random() * 10)::int] AS rating
      FROM customer_order o JOIN order_item i USING (customer_order_id)
      WHERE o.status = 'delivered'
      ORDER BY o.customer_id, i.product_id, o.ordered_at) d
WHERE pick < 0.2;

ALTER TABLE product        ENABLE TRIGGER USER;
ALTER TABLE customer_order ENABLE TRIGGER USER;
ALTER TABLE order_item     ENABLE TRIGGER USER;
ALTER TABLE payment        ENABLE TRIGGER USER;
ALTER TABLE stock_movement ENABLE TRIGGER USER;
ALTER TABLE review         ENABLE TRIGGER USER;
COMMIT;
ANALYZE;
