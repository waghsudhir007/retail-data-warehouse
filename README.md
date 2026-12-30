# Retail Data Warehouse (Star Schema + SCD Type 2)

A small batch data warehouse built with Python and SQLite. It takes raw
retail order data (CSV) and loads it into a **star schema** — one fact
table in the centre, dimension tables around it — with **SCD Type 2**
history for customers who change city. Analytics queries then answer
questions like "revenue by month", "revenue by category" and "revenue by
city, as it was at order time vs as it is now".

> **Sample data honesty:** all data here is sample data created for
> learning — 300 sample orders, 60 sample customers ("Customer 1" …
> "Customer 60") and 8 sample products. It is not real company data.

## Problem

Raw order files are hard to analyse directly:

- The same customer and product details repeat on every order row.
- When a customer moves to a new city, updating their record overwrites
  history — last year's orders suddenly look like they came from the new
  city.
- Reporting questions ("revenue by month / category / city") need clean,
  consistent tables to join against.

A data warehouse solves this by separating **facts** (the measurable
events) from **dimensions** (the context), and by keeping history when
dimension attributes change.

## Architecture

```
data/transactions.csv ──────┐
                            ├──> build_warehouse.py ──> output/retail_warehouse.db
data/customer_changes.csv ──┘            │                (SQLite star schema)
                                         │
sql/01_create_tables.sql ────────────────┤
sql/02_analytics_queries.sql ────────────┴──> results/analytics_results.json
                                              results/analytics_results.md

sql/sqlserver/         (same design in SQL Server T-SQL for SSMS practice,
                        not executed here; see "Database options" below)
sql/snowflake_ddl.sql  (same design for Snowflake — ready-to-run,
                        not executed on Snowflake; see below)
```

Star schema:

```
                ┌─────────────┐
                │  dim_date   │
                └──────┬──────┘
                       │ date_key
┌──────────────┐  ┌────┴────────┐  ┌───────────────┐
│ dim_customer ├──┤  fact_sales ├──┤  dim_product  │
└──────────────┘  └─────────────┘  └───────────────┘
   customer_key                      product_key
```

| Table | Rows (verified) | What it holds |
| --- | --- | --- |
| `fact_sales` | 300 | One row per order: `order_id`, `date_key`, `customer_key`, `product_key`, `quantity`, `unit_price`, `total_amount` |
| `dim_date` | 362 | One row per day, 2026-01-01 to 2026-12-28 |
| `dim_customer` | 62 | 60 customers, plus 2 extra history rows (SCD Type 2) |
| `dim_product` | 8 | One row per product, with its category |

## Key concepts, in simple words

- **Fact vs dimension:** the fact table holds numbers we measure
  (quantity, amount) and keys pointing to dimensions. Dimension tables
  hold descriptive context (date parts, customer city, product category)
  that we filter and group by.
- **Natural key vs surrogate key:** `customer_id` is the natural key —
  it identifies the real customer and stays the same forever.
  `customer_key` is a surrogate key created by the warehouse — each
  *version* of a customer gets its own `customer_key`, which is what
  makes history possible.
- **SCD Type 2 (Slowly Changing Dimension):** when a customer's city
  changes, we do not overwrite the old row. We close it
  (`effective_to` = day before the move, `is_current = 0`) and insert a
  new row (`effective_from` = move date, `is_current = 1`). Each order in
  `fact_sales` points to the customer version that was valid **on the
  order date**, so historical reporting stays correct.

Example from this data — Customer 16 moved from Nagpur to Pune on
2026-07-01:

| customer_key | customer_id | city | effective_from | effective_to | is_current |
| --- | --- | --- | --- | --- | --- |
| 16 | 16 | Nagpur | 2026-01-01 | 2026-06-30 | 0 |
| 17 | 16 | Pune | 2026-07-01 | 9999-12-31 | 1 |

Customer 16 placed 5 orders before the move (counted under Nagpur in the
historical view) and 6 orders after it (counted under Pune). Customer 43
similarly moved Nashik → Nagpur on 2026-09-01. This is why
"revenue by city (historical)" and "revenue by city (current)" give
different numbers for Pune, Nagpur and Nashik — both are in the results.

## How to run

Requires Python 3 (standard library only — nothing to install).

```bash
python3 build_warehouse.py
```

Step by step, the script:

1. Reads `data/transactions.csv` (300 sample orders) and
   `data/customer_changes.csv` (customer versions with effective dates).
2. Deletes any old database and recreates the tables from
   `sql/01_create_tables.sql` — so re-running is safe and idempotent.
3. Builds `dim_date` (one row per day in the order date range),
   `dim_customer` with SCD Type 2 history, and `dim_product`.
4. Loads `fact_sales`, linking each order to the customer version valid
   on its order date.
5. Runs every query in `sql/02_analytics_queries.sql` and saves the
   output to `results/analytics_results.json` and
   `results/analytics_results.md`.
6. Prints a summary of row counts and total revenue.

Run the tests:

```bash
python3 -m unittest -v
```

## Verified results

From a fresh run of `python3 build_warehouse.py` (all 8 unit tests pass):

- **fact_sales:** 300 orders, total revenue **₹9,800,244**
- **dim_date:** 362 rows (2026-01-01 to 2026-12-28)
- **dim_customer:** 62 rows for 60 customers (2 customers changed city)
- **dim_product:** 8 products
- **Top category:** Electronics — ₹7,196,500 (97 orders)
- **Top month:** December 2026 — ₹1,087,348 (26 orders)
- **Top city (historical):** Mumbai — ₹2,640,996 (61 orders)
- **Top product:** Laptop — ₹4,840,000 (26 orders, 88 units)
- **Most repeat orders:** Customer 43 — 13 orders, ₹633,600
- Revenue by month, category, historical city and current city each
  reconcile to the same total: ₹9,800,244 (checked by tests).

Full query output: [`results/analytics_results.md`](results/analytics_results.md)

## Database options

- **SQLite (default, tested):** `sql/01_create_tables.sql` and
  `sql/02_analytics_queries.sql` are what `build_warehouse.py` actually
  runs. This is the executed, verified version — all results and unit
  tests above come from it, with zero install needed.
- **SQL Server (T-SQL, for SSMS practice):** `sql/sqlserver/` contains
  the same star schema and analytics queries written in T-SQL
  (`INT IDENTITY` surrogate keys, `NVARCHAR`, `DECIMAL(12,2)`,
  `DATE`/`DATETIME2`, `DROP TABLE IF EXISTS`, `TOP 5` instead of
  `LIMIT`, `FORMAT`/`YEAR`/`MONTH` for dates), for practising in SQL
  Server Management Studio (SSMS) on my own laptop. These files were
  **not executed in the build environment** — they are practice versions
  of the tested SQLite design.
- **Snowflake (DDL, ready-to-run):** `sql/snowflake_ddl.sql` contains
  the same star schema written in Snowflake SQL. It is **ready-to-run,
  not executed on Snowflake** — I am currently learning Snowflake, so
  this file shows the equivalent design without claiming it was run on
  a Snowflake account.

## Project structure

```
├── build_warehouse.py            # one-command build (stdlib only)
├── data/
│   ├── transactions.csv          # 300 sample orders
│   └── customer_changes.csv      # customer versions / city changes
├── sql/
│   ├── 01_create_tables.sql      # star schema DDL (SQLite, tested)
│   ├── 02_analytics_queries.sql  # analytics queries (SQLite, tested)
│   ├── sqlserver/
│   │   ├── 01_create_tables.sql      # T-SQL DDL for SSMS (not executed here)
│   │   └── 02_analytics_queries.sql  # T-SQL analytics (not executed here)
│   └── snowflake_ddl.sql         # Snowflake equivalent (not executed)
├── results/
│   ├── analytics_results.json
│   └── analytics_results.md
├── tests/
│   └── test_warehouse.py         # 8 unit tests
├── interview-notes.md
└── README.md
```

## Skills demonstrated

- Data warehouse modelling: star schema, fact and dimension tables
- SCD Type 2 history with effective dates and `is_current` flag
- Surrogate keys vs natural keys
- SQL DDL and analytics queries (joins, `GROUP BY`, aggregation)
- Python ETL with the standard library (`csv`, `sqlite3`, `json`)
- Idempotent batch rebuilds and unit testing with `unittest`
- SQL Server T-SQL versions for SSMS practice (written, not executed in
  the build environment) and Snowflake DDL (written, ready-to-run, not
  executed — currently learning)

## Author

**Sudhir Wagh**
GitHub: https://github.com/waghsudhir007
Portfolio: https://waghsudhir007.github.io/
