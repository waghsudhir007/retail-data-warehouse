-- Star schema for the retail data warehouse (SQLite).
-- One fact table in the centre, dimension tables around it.

-- Dimension: one row per calendar day.
CREATE TABLE dim_date (
    date_key    INTEGER PRIMARY KEY,  -- surrogate key, e.g. 20260701
    full_date   TEXT NOT NULL,        -- e.g. '2026-07-01'
    year        INTEGER NOT NULL,
    month       INTEGER NOT NULL,
    month_name  TEXT NOT NULL,
    day         INTEGER NOT NULL,
    quarter     INTEGER NOT NULL
);

-- Dimension: customers with SCD Type 2 history.
-- If a customer moves city, we keep the old row and add a new row.
CREATE TABLE dim_customer (
    customer_key    INTEGER PRIMARY KEY,  -- surrogate key (one per version)
    customer_id     INTEGER NOT NULL,     -- natural key (same for all versions)
    customer_name   TEXT NOT NULL,
    city            TEXT NOT NULL,
    effective_from  TEXT NOT NULL,        -- first day this version is valid
    effective_to    TEXT NOT NULL,        -- last day this version is valid
    is_current      INTEGER NOT NULL      -- 1 = latest version, 0 = old version
);

-- Dimension: one row per product.
CREATE TABLE dim_product (
    product_key   INTEGER PRIMARY KEY,  -- surrogate key
    product_name  TEXT NOT NULL,
    category      TEXT NOT NULL
);

-- Fact: one row per order, with the numbers we want to measure.
CREATE TABLE fact_sales (
    order_id      INTEGER PRIMARY KEY,
    date_key      INTEGER NOT NULL REFERENCES dim_date(date_key),
    customer_key  INTEGER NOT NULL REFERENCES dim_customer(customer_key),
    product_key   INTEGER NOT NULL REFERENCES dim_product(product_key),
    quantity      INTEGER NOT NULL,
    unit_price    INTEGER NOT NULL,  -- INR
    total_amount  INTEGER NOT NULL   -- INR, quantity * unit_price
);
