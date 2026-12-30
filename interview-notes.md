# Interview Notes — Retail Data Warehouse

## Explain the project in simple English

1. I built a small data warehouse for retail orders using Python and SQLite.
2. The raw data is 300 sample orders in a CSV file, with 60 sample customers and 8 products.
3. I modelled it as a star schema: one fact table, `fact_sales`, and three dimension tables for date, customer and product.
4. For customers I used SCD Type 2, so when a customer changes city, the old row is kept as history and a new row is added.
5. Every order points to the customer version that was valid on the order date, so historical city reporting is correct.
6. One command, `python3 build_warehouse.py`, rebuilds everything and saves analytics results like revenue by month, category and city.
7. Total revenue in the sample data is ₹9,800,244, and 8 unit tests verify the counts, the history rows and that all totals reconcile.

## Likely questions and answers

**Q: What is a star schema?**
A: It is a warehouse design with one central fact table connected to
dimension tables. It looks like a star. Queries are simple because you
join the fact table to each dimension directly.

**Q: What is the difference between a fact table and a dimension table?**
A: The fact table stores measurable events — here, orders with quantity
and amount — plus keys. Dimension tables store descriptive context like
city, category and month, which we use for filtering and grouping.

**Q: What is SCD Type 2?**
A: Slowly Changing Dimension Type 2 keeps full history. When an
attribute changes, we close the old row with an `effective_to` date and
`is_current = 0`, and insert a new row with `is_current = 1`. Type 1, by
contrast, simply overwrites the old value and loses history.

**Q: Why do you need a surrogate key if you already have customer_id?**
A: `customer_id` identifies the customer, but one customer can have
several history rows. The surrogate key `customer_key` identifies one
specific version, so a fact row can point to exactly the version that was
valid at order time.

**Q: How does an order get linked to the correct customer version?**
A: During load, I compare the order date with each version's
`effective_from` and `effective_to` for that customer and pick the
matching version's `customer_key`. A test verifies every fact row falls
inside its customer version's date range.

**Q: Historical city vs current city reporting — what is the difference?**
A: Historical joins the fact to the version stored on the fact row, so an
order counts in the city where the customer lived then. Current joins
again to the `is_current = 1` row, so all orders count in the customer's
latest city. In my data, Pune revenue is ₹1,816,190 historical but
₹2,157,050 current, because Customer 16 moved there mid-year.

**Q: What does idempotent mean here?**
A: Running the build again gives the same result. The script deletes the
old database and rebuilds from the CSV files, so re-runs never create
duplicates. There is a test for this.

**Q: How did you verify the warehouse is correct?**
A: Unit tests check: 300 fact rows, total revenue ₹9,800,244, history
rows for the 2 customers who moved, no orphan foreign keys, and revenue
by month/category/city all reconciling to the same total.

**Q: Is this real company data?**
A: No, it is sample data I created for learning — 300 sample orders. The
design and code are the real work; the same build would load real CSV
extracts.

**Q: You have a Snowflake file — did you run it on Snowflake?**
A: No. I am currently learning Snowflake. The file is the equivalent DDL
written for Snowflake, ready to run but not executed. The verified,
executed version is SQLite.

I am also practising SQL Server (SSMS) on my own laptop, so T-SQL versions of the schema and analytics queries are included in `sql/sqlserver/` for that practice — they were not executed in the build environment, where SQLite is the tested default.
