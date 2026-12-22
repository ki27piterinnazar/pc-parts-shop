-- 01_schema.sql – таблиці інтернет-магазину комп'ютерних комплектуючих.
-- Обмеження тут забезпечують БП-1, БП-2, БП-4, БП-11, БП-14 і частину БП-7, БП-8, БП-10.
-- Правила, яким потрібні інші рядки (БП-3, БП-6, БП-9, БП-12, БП-13), – у 04_triggers.sql.
-- УВАГА: повторний запуск видаляє всі таблиці разом із даними.

DROP TABLE IF EXISTS review, stock_movement, payment, order_item, customer_order,
  customer, supplier, product_attribute, attribute, product, manufacturer, category CASCADE;

-- ---------- Каталог ----------

CREATE TABLE category (
  category_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name         varchar(100) NOT NULL UNIQUE
);

CREATE TABLE manufacturer (
  manufacturer_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name             varchar(100) NOT NULL UNIQUE,
  country          varchar(60)  NOT NULL
);

CREATE TABLE product (
  product_id       int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  category_id      int NOT NULL REFERENCES category (category_id) ON DELETE RESTRICT,             -- БП-1
  manufacturer_id  int NOT NULL REFERENCES manufacturer (manufacturer_id) ON DELETE RESTRICT,     -- БП-1
  name             varchar(200)  NOT NULL,
  sku              varchar(40)   NOT NULL UNIQUE,                          -- артикул
  price            numeric(10,2) NOT NULL CHECK (price > 0),               -- БП-2
  stock_qty        int NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),          -- БП-2, БП-3
  min_stock_qty    int NOT NULL DEFAULT 0 CHECK (min_stock_qty >= 0)       -- поріг для З-5
);

CREATE TABLE attribute (
  attribute_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name          varchar(100) NOT NULL UNIQUE,
  unit          varchar(20),                                               -- NULL, якщо одиниці немає (сокет)
  must_match    boolean NOT NULL DEFAULT false                             -- БП-15: впливає на сумісність
);

CREATE TABLE product_attribute (
  product_id    int NOT NULL REFERENCES product (product_id) ON DELETE CASCADE,
  attribute_id  int NOT NULL REFERENCES attribute (attribute_id) ON DELETE RESTRICT,
  value         varchar(100) NOT NULL CHECK (btrim(value) <> ''),
  PRIMARY KEY (product_id, attribute_id, value)                            -- БП-14
);

-- ---------- Контрагенти ----------

CREATE TABLE supplier (
  supplier_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name         varchar(150) NOT NULL UNIQUE,
  email        varchar(254) NOT NULL UNIQUE,
  phone        varchar(20)  NOT NULL
);

CREATE TABLE customer (
  customer_id    int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  full_name      varchar(150) NOT NULL,
  email          varchar(254) NOT NULL UNIQUE CHECK (email = lower(email)), -- щоб A@x.ua і a@x.ua не були різними
  phone          varchar(20)  NOT NULL,
  registered_on  date NOT NULL DEFAULT current_date
);

-- ---------- Замовлення й оплата ----------

CREATE TABLE customer_order (
  customer_order_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id        int NOT NULL REFERENCES customer (customer_id) ON DELETE RESTRICT,
  payment_method     varchar(20) NOT NULL
                     CHECK (payment_method IN ('prepaid', 'on_delivery')),               -- БП-11
  status             varchar(20) NOT NULL DEFAULT 'new'
                     CHECK (status IN ('new', 'shipped', 'delivered', 'cancelled')),     -- переходи (БП-6) – тригер
  delivery_address   varchar(300) NOT NULL,
  ordered_at         timestamptz  NOT NULL DEFAULT now()
);

CREATE TABLE order_item (
  customer_order_id  int NOT NULL REFERENCES customer_order (customer_order_id) ON DELETE CASCADE,
  product_id         int NOT NULL REFERENCES product (product_id) ON DELETE RESTRICT,
  quantity           int NOT NULL CHECK (quantity > 0),                    -- БП-4
  unit_price         numeric(10,2) NOT NULL CHECK (unit_price > 0),        -- БП-5: ціна на момент покупки
  PRIMARY KEY (customer_order_id, product_id)                              -- БП-4
);

CREATE TABLE payment (
  payment_id         int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_order_id  int NOT NULL REFERENCES customer_order (customer_order_id) ON DELETE RESTRICT,
  amount             numeric(12,2) NOT NULL CHECK (amount > 0),
  instrument         varchar(10) NOT NULL CHECK (instrument IN ('cash', 'card')),
  paid_at            timestamptz NOT NULL DEFAULT now()
);

-- ---------- Склад ----------

-- Кількість завжди додатна, напрям задає movement_type.
CREATE TABLE stock_movement (
  stock_movement_id  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  product_id         int NOT NULL REFERENCES product (product_id) ON DELETE RESTRICT,
  movement_type      varchar(20) NOT NULL
                     CHECK (movement_type IN ('receipt', 'sale', 'return', 'write_off')),   -- БП-10
  quantity           int NOT NULL CHECK (quantity > 0),
  supplier_id        int REFERENCES supplier (supplier_id) ON DELETE RESTRICT,
  customer_order_id  int,
  moved_at           timestamptz NOT NULL DEFAULT now(),
  -- продаж і повернення можливі лише для товару, який справді є в цьому замовленні
  FOREIGN KEY (customer_order_id, product_id)
    REFERENCES order_item (customer_order_id, product_id) ON DELETE RESTRICT,
  -- одну позицію не можна продати чи повернути двічі (БП-7); рядків з NULL це не стосується
  UNIQUE (customer_order_id, product_id, movement_type),
  -- надходження має постачальника, продаж і повернення – замовлення, списання – нічого
  CHECK (
    CASE movement_type
      WHEN 'receipt'   THEN supplier_id IS NOT NULL AND customer_order_id IS NULL
      WHEN 'write_off' THEN supplier_id IS NULL     AND customer_order_id IS NULL
      ELSE                  supplier_id IS NULL     AND customer_order_id IS NOT NULL
    END
  )
);

-- ---------- Відгуки ----------

CREATE TABLE review (
  review_id    int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id  int NOT NULL REFERENCES customer (customer_id) ON DELETE CASCADE,
  product_id   int NOT NULL REFERENCES product (product_id) ON DELETE CASCADE,
  rating       smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),           -- БП-8
  body         text,
  created_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE (customer_id, product_id)                                         -- БП-8
);
