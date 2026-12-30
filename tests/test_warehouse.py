"""Tests for the retail data warehouse build.

Run from the repository root:
    python3 -m unittest -v
"""

import json
import sqlite3
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

import build_warehouse  # noqa: E402


def query(sql):
    conn = sqlite3.connect(build_warehouse.DB_PATH)
    try:
        return conn.execute(sql).fetchall()
    finally:
        conn.close()


class TestWarehouse(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.summary = build_warehouse.build()

    def test_fact_count_is_300(self):
        self.assertEqual(query("SELECT COUNT(*) FROM fact_sales")[0][0], 300)

    def test_total_revenue(self):
        self.assertEqual(
            query("SELECT SUM(total_amount) FROM fact_sales")[0][0], 9800244)

    def test_scd2_history_rows_exist(self):
        # Customers 16 and 43 changed city, so each has an old row
        # (is_current = 0, closed with effective_to) and a current row.
        for customer_id, old_city, new_city in [
                (16, "Nagpur", "Pune"), (43, "Nashik", "Nagpur")]:
            rows = query(
                "SELECT city, effective_from, effective_to, is_current "
                f"FROM dim_customer WHERE customer_id = {customer_id} "
                "ORDER BY effective_from")
            self.assertEqual(len(rows), 2)
            self.assertEqual(rows[0][0], old_city)
            self.assertEqual(rows[0][3], 0)
            self.assertLess(rows[0][2], rows[1][1])  # old closed before new
            self.assertEqual(rows[1][0], new_city)
            self.assertEqual(rows[1][3], 1)
            self.assertEqual(rows[1][2], "9999-12-31")

    def test_one_current_row_per_customer(self):
        rows = query(
            "SELECT customer_id, COUNT(*) FROM dim_customer "
            "WHERE is_current = 1 GROUP BY customer_id HAVING COUNT(*) != 1")
        self.assertEqual(rows, [])
        self.assertEqual(
            query("SELECT COUNT(DISTINCT customer_id) FROM dim_customer")[0][0],
            60)

    def test_fact_links_to_version_valid_on_order_date(self):
        # Every fact row must join to the customer version whose
        # effective range contains the order date.
        bad = query(
            "SELECT COUNT(*) FROM fact_sales f "
            "JOIN dim_customer c ON c.customer_key = f.customer_key "
            "JOIN dim_date d ON d.date_key = f.date_key "
            "WHERE d.full_date < c.effective_from "
            "   OR d.full_date > c.effective_to")[0][0]
        self.assertEqual(bad, 0)
        # Customer 16 moved Nagpur -> Pune on 2026-07-01: orders before
        # that date must point at the Nagpur row, later orders at Pune.
        cities = query(
            "SELECT c.city, COUNT(*) FROM fact_sales f "
            "JOIN dim_customer c ON c.customer_key = f.customer_key "
            "WHERE c.customer_id = 16 GROUP BY c.city ORDER BY c.city")
        self.assertEqual(dict(cities), {"Nagpur": 5, "Pune": 6})

    def test_no_orphan_foreign_keys(self):
        for sql in [
            "SELECT COUNT(*) FROM fact_sales f LEFT JOIN dim_date d "
            "ON d.date_key = f.date_key WHERE d.date_key IS NULL",
            "SELECT COUNT(*) FROM fact_sales f LEFT JOIN dim_customer c "
            "ON c.customer_key = f.customer_key WHERE c.customer_key IS NULL",
            "SELECT COUNT(*) FROM fact_sales f LEFT JOIN dim_product p "
            "ON p.product_key = f.product_key WHERE p.product_key IS NULL",
        ]:
            self.assertEqual(query(sql)[0][0], 0)

    def test_analytics_totals_reconcile(self):
        results = json.loads(
            (ROOT / "results" / "analytics_results.json").read_text(
                encoding="utf-8"))
        for name in ["revenue_by_month", "revenue_by_category",
                     "revenue_by_city_historical", "revenue_by_city_current"]:
            total = sum(r["revenue_inr"] for r in results["queries"][name])
            self.assertEqual(total, 9800244, name)
        self.assertEqual(results["summary"]["total_revenue_inr"], 9800244)

    def test_rerun_is_idempotent(self):
        before = (query("SELECT COUNT(*) FROM fact_sales")[0][0],
                  query("SELECT COUNT(*) FROM dim_customer")[0][0],
                  query("SELECT SUM(total_amount) FROM fact_sales")[0][0])
        build_warehouse.build()  # second run
        after = (query("SELECT COUNT(*) FROM fact_sales")[0][0],
                 query("SELECT COUNT(*) FROM dim_customer")[0][0],
                 query("SELECT SUM(total_amount) FROM fact_sales")[0][0])
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
