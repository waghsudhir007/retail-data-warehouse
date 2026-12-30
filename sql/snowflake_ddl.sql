-- Snowflake version of the same star schema DDL.
-- STATUS: ready-to-run, not executed on Snowflake.
-- I am currently learning Snowflake; this file shows how the same design
-- would be created there. It has NOT been run on a Snowflake account.

CREATE TABLE dim_date (
    date_key    NUMBER PRIMARY KEY,
    full_date   DATE NOT NULL,
    year        NUMBER NOT NULL,
    month       NUMBER NOT NULL,
    month_name  VARCHAR NOT NULL,
    day         NUMBER NOT NULL,
    quarter     NUMBER NOT NULL
);

CREATE TABLE dim_customer (
    customer_key    NUMBER PRIMARY KEY,
    customer_id     NUMBER NOT NULL,
    customer_name   VARCHAR NOT NULL,
    city            VARCHAR NOT NULL,
    effective_from  DATE NOT NULL,
    effective_to    DATE NOT NULL,
    is_current      BOOLEAN NOT NULL
);

CREATE TABLE dim_product (
    product_key   NUMBER PRIMARY KEY,
    product_name  VARCHAR NOT NULL,
    category      VARCHAR NOT NULL
);

CREATE TABLE fact_sales (
    order_id      NUMBER PRIMARY KEY,
    date_key      NUMBER NOT NULL REFERENCES dim_date(date_key),
    customer_key  NUMBER NOT NULL REFERENCES dim_customer(customer_key),
    product_key   NUMBER NOT NULL REFERENCES dim_product(product_key),
    quantity      NUMBER NOT NULL,
    unit_price    NUMBER NOT NULL,
    total_amount  NUMBER NOT NULL
);
