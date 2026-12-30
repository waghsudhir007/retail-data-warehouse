-- SQL Server (T-SQL) analytics queries on the star schema.
-- For practice in SQL Server Management Studio (SSMS) on my own laptop.
-- STATUS: not executed in the build environment -- the executed, tested
-- versions are the SQLite queries in ../02_analytics_queries.sql.
-- These are the T-SQL equivalents of the same questions: FORMAT/YEAR/MONTH
-- for dates and TOP n instead of LIMIT n.

-- Revenue by month.
SELECT FORMAT(d.full_date, 'yyyy-MM') AS year_month,
       YEAR(d.full_date)              AS [year],
       MONTH(d.full_date)             AS [month],
       DATENAME(MONTH, d.full_date)   AS month_name,
       COUNT(*)                       AS orders,
       SUM(f.total_amount)            AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_date d ON d.date_key = f.date_key
GROUP BY FORMAT(d.full_date, 'yyyy-MM'),
         YEAR(d.full_date), MONTH(d.full_date),
         DATENAME(MONTH, d.full_date)
ORDER BY [year], [month];
GO

-- Revenue by category.
SELECT p.category, COUNT(*) AS orders, SUM(f.quantity) AS units_sold,
       SUM(f.total_amount) AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_product p ON p.product_key = f.product_key
GROUP BY p.category
ORDER BY revenue_inr DESC;
GO

-- Revenue by city, historical view: fact_sales.customer_key already points
-- to the customer version that was valid on the order date, so an order
-- placed before a customer moved is counted in the old city.
SELECT c.city, COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_customer c ON c.customer_key = f.customer_key
GROUP BY c.city
ORDER BY revenue_inr DESC;
GO

-- Revenue by city, current view: every order is counted in the customer's
-- latest city, by joining to the is_current = 1 row of the same customer_id.
SELECT cur.city, COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_customer hist ON hist.customer_key = f.customer_key
JOIN dbo.dim_customer cur
  ON cur.customer_id = hist.customer_id AND cur.is_current = 1
GROUP BY cur.city
ORDER BY revenue_inr DESC;
GO

-- Top 5 products by revenue (TOP 5 is the T-SQL equivalent of LIMIT 5).
SELECT TOP 5 p.product_name, p.category, COUNT(*) AS orders,
       SUM(f.quantity) AS units_sold, SUM(f.total_amount) AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_product p ON p.product_key = f.product_key
GROUP BY p.product_name, p.category
ORDER BY revenue_inr DESC;
GO

-- Repeat customers (more than one order), top 10.
SELECT TOP 10 c.customer_id, c.customer_name, c.city AS current_city,
       COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM dbo.fact_sales f
JOIN dbo.dim_customer hist ON hist.customer_key = f.customer_key
JOIN dbo.dim_customer c
  ON c.customer_id = hist.customer_id AND c.is_current = 1
GROUP BY c.customer_id, c.customer_name, c.city
HAVING COUNT(*) > 1
ORDER BY orders DESC, revenue_inr DESC;
GO

-- SCD Type 2 history rows for customers who changed city.
SELECT customer_key, customer_id, customer_name, city,
       effective_from, effective_to, is_current
FROM dbo.dim_customer
WHERE customer_id IN (
    SELECT customer_id FROM dbo.dim_customer
    GROUP BY customer_id HAVING COUNT(*) > 1
)
ORDER BY customer_id, effective_from;
GO
