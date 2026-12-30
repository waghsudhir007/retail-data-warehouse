-- SQL Server (T-SQL) version of the retail star schema.
-- For practice in SQL Server Management Studio (SSMS) on my own laptop.
-- STATUS: not executed in the build environment -- the executed, tested
-- version is the SQLite schema in ../01_create_tables.sql.
-- Run this file in SSMS against a practice database, then run
-- 02_analytics_queries.sql after loading data.

-- Drop the fact table first so foreign keys do not block the drops.
DROP TABLE IF EXISTS dbo.fact_sales;
DROP TABLE IF EXISTS dbo.dim_customer;
DROP TABLE IF EXISTS dbo.dim_product;
DROP TABLE IF EXISTS dbo.dim_date;
GO

-- Dimension: one row per calendar day.
-- date_key is a "smart" surrogate key (YYYYMMDD), so it is set from the
-- date itself rather than generated with IDENTITY.
CREATE TABLE dbo.dim_date (
    date_key    INT          NOT NULL,  -- surrogate key, e.g. 20260701
    full_date   DATE         NOT NULL,  -- e.g. '2026-07-01'
    [year]      INT          NOT NULL,
    [month]     INT          NOT NULL,
    month_name  NVARCHAR(20) NOT NULL,
    [day]       INT          NOT NULL,
    [quarter]   INT          NOT NULL,
    CONSTRAINT PK_dim_date PRIMARY KEY (date_key)
);
GO

-- Dimension: customers with SCD Type 2 history.
-- If a customer moves city, we keep the old row and add a new row.
-- customer_key is the surrogate key (one per version, IDENTITY-generated);
-- customer_id is the natural key (same for all versions).
CREATE TABLE dbo.dim_customer (
    customer_key    INT IDENTITY(1,1) NOT NULL,
    customer_id     INT               NOT NULL,
    customer_name   NVARCHAR(100)     NOT NULL,
    city            NVARCHAR(100)     NOT NULL,
    effective_from  DATE              NOT NULL,  -- first day this version is valid
    effective_to    DATE              NOT NULL,  -- last day this version is valid
    is_current      BIT               NOT NULL,  -- 1 = latest version, 0 = old version
    CONSTRAINT PK_dim_customer PRIMARY KEY (customer_key)
);
GO

-- Dimension: one row per product.
CREATE TABLE dbo.dim_product (
    product_key   INT IDENTITY(1,1) NOT NULL,  -- surrogate key
    product_name  NVARCHAR(100)     NOT NULL,
    category      NVARCHAR(100)     NOT NULL,
    CONSTRAINT PK_dim_product PRIMARY KEY (product_key)
);
GO

-- Fact: one row per order, with the numbers we want to measure.
-- Money uses DECIMAL(12,2) in T-SQL instead of SQLite INTEGER rupees.
CREATE TABLE dbo.fact_sales (
    order_id      INT           NOT NULL,
    date_key      INT           NOT NULL,
    customer_key  INT           NOT NULL,
    product_key   INT           NOT NULL,
    quantity      INT           NOT NULL,
    unit_price    DECIMAL(12,2) NOT NULL,  -- INR
    total_amount  DECIMAL(12,2) NOT NULL,  -- INR, quantity * unit_price
    loaded_at     DATETIME2     NOT NULL
        CONSTRAINT DF_fact_sales_loaded_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_sales PRIMARY KEY (order_id),
    CONSTRAINT FK_fact_sales_dim_date
        FOREIGN KEY (date_key) REFERENCES dbo.dim_date (date_key),
    CONSTRAINT FK_fact_sales_dim_customer
        FOREIGN KEY (customer_key) REFERENCES dbo.dim_customer (customer_key),
    CONSTRAINT FK_fact_sales_dim_product
        FOREIGN KEY (product_key) REFERENCES dbo.dim_product (product_key)
);
GO
