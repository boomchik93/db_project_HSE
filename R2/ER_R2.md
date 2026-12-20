# ER-диаграмма R2

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : "оформляет"
    ORDERS ||--o{ ORDER_ITEMS : "содержит"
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
        text status "placed или cancelled; NOT NULL"
    }
    ORDER_ITEMS {
        bigint order_id PK, FK
        bigint product_id PK, FK
        integer quantity "> 0"
        numeric unit_price ">= 0"
    }
```

Схема R2 сохраняет таблицы и связи R1. Миграция `R2/002_order_status.sql` добавляет к заказу обязательный статус: `placed` — оформлен, `cancelled` — отменён. Все прежние заказы получают `placed`, потому что в R1 операция отмены ещё не существовала. Новые заказы также получают `placed` по умолчанию. Ограничение запрещает другие значения.

Миграция не меняет покупателей, товары, остатки, заказы или их позиции, кроме добавления статуса. Возврат остатков и смена статуса при отмене относятся к SQL-операции Андрея; сама миграция отмену не выполняет.

Связь заказа с позициями допускает ноль строк на уровне схемы; операция оформления заказа требует непустой список товаров. Цены в позициях сохраняются отдельно от текущих цен товаров.
