# ER-диаграмма R3

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : "оформляет"
    ORDERS ||--o{ ORDER_ITEMS : "содержит"
    PRODUCTS ||--o{ ORDER_ITEMS : "входит в"
    PRODUCTS ||--o{ RESERVATIONS : "резервируется"
    ORDER_ITEMS |o--o| RESERVATIONS : "связана при подтверждении"

    CUSTOMERS {
        bigint id PK
        text full_name
        text email UK "может быть NULL"
        timestamptz created_at
    }
    PRODUCTS {
        bigint id PK
        text name
        numeric price
        integer stock_quantity
        timestamptz created_at
    }
    ORDERS {
        bigint id PK
        bigint customer_id FK
        timestamptz created_at
        text status "placed или cancelled"
    }
    ORDER_ITEMS {
        bigint order_id PK, FK
        bigint product_id PK, FK
        integer quantity
        numeric unit_price
    }
    RESERVATIONS {
        bigint id PK
        bigint product_id FK "товар и часть ссылки на позицию"
        integer quantity "больше нуля"
        timestamptz created_at
        timestamptz expires_at "позже created_at"
        text status "active, confirmed, released, expired"
        bigint order_id FK "только при подтверждении"
    }
```

## Как резерв связан с заказом

Один резерв относится к одному товару. У товара может быть несколько резервов.
По [интерфейсу Матвея](../contributions/matvey.md) при создании резерва
покупатель не передаётся. В этой модели покупатель определяется через заказ
при подтверждении. До этого момента резерв различается по его ID.

Пара `(order_id, product_id)` в `reservations` ссылается на составной ключ
`order_items`. Пока `order_id` равен NULL, наличие товара проверяет отдельный
внешний ключ на `products`. При подтверждении можно связать резерв только
с позицией того же товара. В этой версии одна позиция использует максимум
один резерв, без частичного подтверждения или объединения нескольких резервов.
Соответствие количества в позиции и резерве обеспечивает операция подтверждения.

## Правила для операций Никиты

| Действие | Состояние резерва | Изменение складского остатка |
| --- | --- | --- |
| Создать | `active`, срок в будущем, заказа ещё нет | Нет |
| Подтвердить до истечения срока | `active → confirmed`, заполнить `order_id` | Списать количество один раз при оформлении заказа |
| Освободить | `active → released` | Нет |
| Обработать истечение срока | `active → expired`, если `expires_at <= as_of` | Нет |
| Отменить оформленный заказ | Сохранить `confirmed` и связь с позицией для истории | Вернуть товар один раз через `cancel_order` |

Доступное количество равно `products.stock_quantity` за вычетом суммы
`quantity` по резервам этого товара со статусом `active` и сроком
`expires_at` позже момента проверки. При отсутствии таких резервов вычитается
ноль. Просроченный резерв не уменьшает доступность даже до запуска
`expire_reservations`. Например, при 9 блокнотах и резерве на 3 доступны 6.
После подтверждения на складе остаётся 6 и доступны все 6.

При создании резерва и оформлении заказа нужно блокировать строку товара
до проверки доступности. При подтверждении в одной транзакции проверить
статус и срок резерва, исключить из расчёта только собственный резерв,
создать заказ с позицией и обновить статус резерва вместе с `order_id`.
Обычный заказ учитывает все действующие резервы. Эти правила переходов,
проверку доступности и блокировки реализуют функции R3.
