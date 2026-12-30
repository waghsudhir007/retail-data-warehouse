-- Analytics queries on the star schema.
-- build_warehouse.py runs each query below (marked with "-- name: ...")
-- and saves the results to results/.

-- name: revenue_by_month
SELECT d.year, d.month, d.month_name,
       COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_date d ON d.date_key = f.date_key
GROUP BY d.year, d.month, d.month_name
ORDER BY d.year, d.month;

-- name: revenue_by_category
SELECT p.category, COUNT(*) AS orders, SUM(f.quantity) AS units_sold,
       SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_product p ON p.product_key = f.product_key
GROUP BY p.category
ORDER BY revenue_inr DESC;

-- name: revenue_by_city_historical
-- Historical view: fact_sales.customer_key already points to the customer
-- version that was valid on the order date, so an order placed before a
-- customer moved is counted in the old city.
SELECT c.city, COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_customer c ON c.customer_key = f.customer_key
GROUP BY c.city
ORDER BY revenue_inr DESC;

-- name: revenue_by_city_current
-- Current view: every order is counted in the customer's latest city,
-- by joining to the is_current = 1 row of the same customer_id.
SELECT cur.city, COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_customer hist ON hist.customer_key = f.customer_key
JOIN dim_customer cur
  ON cur.customer_id = hist.customer_id AND cur.is_current = 1
GROUP BY cur.city
ORDER BY revenue_inr DESC;

-- name: top_products
SELECT p.product_name, p.category, COUNT(*) AS orders,
       SUM(f.quantity) AS units_sold, SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_product p ON p.product_key = f.product_key
GROUP BY p.product_name, p.category
ORDER BY revenue_inr DESC
LIMIT 5;

-- name: repeat_customers
SELECT c.customer_id, c.customer_name, c.city AS current_city,
       COUNT(*) AS orders, SUM(f.total_amount) AS revenue_inr
FROM fact_sales f
JOIN dim_customer hist ON hist.customer_key = f.customer_key
JOIN dim_customer c
  ON c.customer_id = hist.customer_id AND c.is_current = 1
GROUP BY c.customer_id, c.customer_name, c.city
HAVING COUNT(*) > 1
ORDER BY orders DESC, revenue_inr DESC
LIMIT 10;

-- name: customer_history_examples
-- Shows the SCD Type 2 rows for customers who changed city.
SELECT customer_key, customer_id, customer_name, city,
       effective_from, effective_to, is_current
FROM dim_customer
WHERE customer_id IN (
    SELECT customer_id FROM dim_customer
    GROUP BY customer_id HAVING COUNT(*) > 1
)
ORDER BY customer_id, effective_from;
