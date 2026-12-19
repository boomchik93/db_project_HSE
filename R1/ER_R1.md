# ER-диаграмма R1

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : "оформляет"
    ORDERS ||--|{ ORDER_ITEMS : "содержит"
    PRODUCTS ||--o{ ORDER_ITEMS : "входит в"

    CUSTOMERS {
        bigint id PK
        text full_name
        text email UK "может быть NULL"
        timestamptz created_at
    }

    PRODUCTS {
        bigint id PK
        text name
        numeric price ">= 0"
        integer stock_quantity ">= 0"
        timestamptz created_at
    }

    ORDERS {
        bigint id PK
        bigint customer_id FK
        timestamptz created_at
    }

    ORDER_ITEMS {
        bigint order_id PK, FK
        bigint product_id PK, FK
        integer quantity "> 0"
        numeric unit_price ">= 0"
    }
```

`order_items` — связующая таблица между заказами и товарами. Составной первичный ключ `(order_id, product_id)` не позволяет дублировать товар в одном заказе. `unit_price` хранит цену на момент оформления, поэтому изменение `products.price` не меняет историю заказа.

## Правила целостности

- Заказ всегда ссылается на существующего покупателя.
- Позиция всегда ссылается на существующие заказ и товар.
- Цена и остаток неотрицательны, количество в позиции положительно.
- Удаление заказа удаляет его позиции; удаление покупателя или товара, если на них есть ссылки, запрещено.
