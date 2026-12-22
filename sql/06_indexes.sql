-- 06_indexes.sql – індекси під конкретні запити.
-- PostgreSQL сам індексує первинні ключі й UNIQUE, але НЕ індексує зовнішні ключі.
-- Заміри до і після – у docs/indeksy.md.

-- order_paid(): кожен платіж і зміна статусу шукають платежі одного замовлення.
CREATE INDEX IF NOT EXISTS ix_payment_order ON payment (customer_order_id);

-- Замовлення за період.
CREATE INDEX IF NOT EXISTS ix_customer_order_ordered_at ON customer_order (ordered_at);

-- Історія покупця; тригер check_review.
CREATE INDEX IF NOT EXISTS ix_customer_order_customer ON customer_order (customer_id);

-- Продажі одного товару (З-6). Первинний ключ order_item починається із замовлення, тому тут не допоможе.
CREATE INDEX IF NOT EXISTS ix_order_item_product ON order_item (product_id);

-- Історія руху одного товару за часом.
CREATE INDEX IF NOT EXISTS ix_stock_movement_product ON stock_movement (product_id, moved_at);

-- Середня оцінка товару в catalog. UNIQUE (customer_id, product_id) починається з покупця.
CREATE INDEX IF NOT EXISTS ix_review_product ON review (product_id);

ANALYZE;
