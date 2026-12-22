# Індекси: заміри до і після

Заміряно 22.12.2026 у Neon (PostgreSQL 18) командою `EXPLAIN (ANALYZE, BUFFERS)`. Кожен запит виконано двічі, наведено другий результат, коли дані вже в пам'яті. У таблиці `payment` 5520 рядків, у `customer_order` – 6000.

| Запит | | Тип сканування | Прочитано сторінок | Час |
|---|---|---|---|---|
| 1. Платежі одного замовлення | до | `Seq Scan`, відкинуто 5519 рядків | 41 | 0,196 мс |
| | після | `Index Scan using ix_payment_order` | 3 | 0,017 мс |
| 2. Замовлення за тиждень | до | `Seq Scan`, відкинуто 5833 рядки | 85 | 0,302 мс |
| | після | `Index Only Scan using ix_customer_order_ordered_at` | 4 | 0,038 мс |

## Запити

```sql
-- 1. Так працює функція order_paid(), яку викликають тригери оплати й статусу
EXPLAIN (ANALYZE, BUFFERS)
SELECT sum(amount) FROM payment WHERE customer_order_id = 3000;

-- 2.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM customer_order
WHERE ordered_at >= '2026-11-01' AND ordered_at < '2026-11-08';
```

## Пояснення

- **До:** щоб знайти один платіж, база читала всю таблицю. PostgreSQL не індексує зовнішні ключі сам, тому `payment.customer_order_id` індексу не мав.
- **Після:** база спускається B-деревом одразу до потрібного рядка: 3 сторінки замість 41.
- **`Index Only Scan` у запиті 2:** усе потрібне є в самому індексі, тому таблицю база не читала (`Heap Fetches: 0`).
- Різниця в абсолютному часі мала, бо таблиці невеликі. Надійніший показник – кількість сторінок: без індексу вона росте разом із таблицею, з індексом майже не змінюється.
- **Ціна:** кожен індекс займає місце й сповільнює `INSERT`, тому індекси створено лише під конкретні запити.

## Як повторити

```sql
BEGIN;
DROP INDEX ix_payment_order;   -- видалення скасує ROLLBACK
EXPLAIN (ANALYZE, BUFFERS) SELECT sum(amount) FROM payment WHERE customer_order_id = 3000;
ROLLBACK;
EXPLAIN (ANALYZE, BUFFERS) SELECT sum(amount) FROM payment WHERE customer_order_id = 3000;
```
