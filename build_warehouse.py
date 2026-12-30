"""Build a small retail data warehouse (star schema) in SQLite.

Reads the sample CSV files in data/, builds dimension and fact tables,
runs the analytics queries in sql/02_analytics_queries.sql and saves the
results to results/.

Run from the repository root:
    python3 build_warehouse.py

Standard library only. Safe to re-run: the database is rebuilt from
scratch every time (idempotent).
"""

import csv
import json
import sqlite3
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA_DIR = ROOT / "data"
SQL_DIR = ROOT / "sql"
OUTPUT_DIR = ROOT / "output"
RESULTS_DIR = ROOT / "results"
DB_PATH = OUTPUT_DIR / "retail_warehouse.db"

OPEN_END_DATE = "9999-12-31"  # effective_to for the current version


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def build_dim_date(conn, start, end):
    """One row per calendar day from the first to the last order date."""
    rows = []
    day = start
    while day <= end:
        rows.append((
            int(day.strftime("%Y%m%d")),  # date_key, e.g. 20260701
            day.isoformat(),
            day.year,
            day.month,
            day.strftime("%B"),
            day.day,
            (day.month - 1) // 3 + 1,
        ))
        day += timedelta(days=1)
    conn.executemany("INSERT INTO dim_date VALUES (?, ?, ?, ?, ?, ?, ?)", rows)
    return len(rows)


def build_dim_customer(conn, changes):
    """SCD Type 2: one row per customer version.

    customer_changes.csv has one row per version (initial city plus any
    later city change). For each customer we close the old version the
    day before the new version starts, and mark only the latest version
    is_current = 1.
    Returns a lookup: customer_id -> list of (from, to, customer_key).
    """
    by_customer = {}
    for row in changes:
        by_customer.setdefault(int(row["customer_id"]), []).append(row)

    lookup = {}
    customer_key = 0
    for customer_id in sorted(by_customer):
        versions = sorted(by_customer[customer_id],
                          key=lambda r: r["effective_from"])
        lookup[customer_id] = []
        for i, version in enumerate(versions):
            customer_key += 1
            effective_from = version["effective_from"]
            if i + 1 < len(versions):
                next_from = date.fromisoformat(versions[i + 1]["effective_from"])
                effective_to = (next_from - timedelta(days=1)).isoformat()
                is_current = 0
            else:
                effective_to = OPEN_END_DATE
                is_current = 1
            conn.execute(
                "INSERT INTO dim_customer VALUES (?, ?, ?, ?, ?, ?, ?)",
                (customer_key, customer_id, version["customer_name"],
                 version["city"], effective_from, effective_to, is_current),
            )
            lookup[customer_id].append((effective_from, effective_to, customer_key))
    return lookup, customer_key


def build_dim_product(conn, transactions):
    """One row per distinct product. Returns name -> product_key."""
    products = sorted({(r["product_name"], r["category"]) for r in transactions})
    lookup = {}
    for product_key, (name, category) in enumerate(products, start=1):
        conn.execute("INSERT INTO dim_product VALUES (?, ?, ?)",
                     (product_key, name, category))
        lookup[name] = product_key
    return lookup


def customer_key_for(lookup, customer_id, order_date):
    """Find the SCD version that was valid on the order date."""
    for effective_from, effective_to, customer_key in lookup[customer_id]:
        if effective_from <= order_date <= effective_to:
            return customer_key
    raise ValueError(f"No customer version for {customer_id} on {order_date}")


def build_fact_sales(conn, transactions, customer_lookup, product_lookup):
    rows = []
    for r in transactions:
        order_date = r["order_date"]
        rows.append((
            int(r["order_id"]),
            int(order_date.replace("-", "")),  # date_key YYYYMMDD
            # Link to the customer version valid on the order date,
            # so historical city reporting stays correct after a move.
            customer_key_for(customer_lookup, int(r["customer_id"]), order_date),
            product_lookup[r["product_name"]],
            int(r["quantity"]),
            int(r["unit_price"]),
            int(r["total_amount"]),
        ))
    conn.executemany("INSERT INTO fact_sales VALUES (?, ?, ?, ?, ?, ?, ?)", rows)
    return len(rows)


def run_analytics(conn):
    """Run every query in sql/02_analytics_queries.sql.

    Queries are marked with a '-- name: ...' comment line.
    Returns {query_name: [ {column: value, ...}, ... ]}.
    """
    text = (SQL_DIR / "02_analytics_queries.sql").read_text(encoding="utf-8")
    results = {}
    name, lines = None, []
    for line in text.splitlines() + ["-- name: __end__"]:
        if line.strip().startswith("-- name:"):
            if name is not None:
                sql = "\n".join(lines).strip().rstrip(";")
                cursor = conn.execute(sql)
                columns = [d[0] for d in cursor.description]
                results[name] = [dict(zip(columns, row))
                                 for row in cursor.fetchall()]
            name = line.strip().split(":", 1)[1].strip()
            lines = []
        elif name is not None and not line.strip().startswith("--"):
            lines.append(line)
    return results


def save_results(results, summary):
    RESULTS_DIR.mkdir(exist_ok=True)
    payload = {"summary": summary, "queries": results}
    (RESULTS_DIR / "analytics_results.json").write_text(
        json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    lines = ["# Analytics results", "",
             "Generated by `python3 build_warehouse.py` from the sample data.",
             "", "## Summary", ""]
    for key, value in summary.items():
        lines.append(f"- {key}: {value}")
    for name, rows in results.items():
        lines += ["", f"## {name}", ""]
        if not rows:
            lines.append("(no rows)")
            continue
        columns = list(rows[0])
        lines.append("| " + " | ".join(columns) + " |")
        lines.append("| " + " | ".join("---" for _ in columns) + " |")
        for row in rows:
            lines.append("| " + " | ".join(str(row[c]) for c in columns) + " |")
    (RESULTS_DIR / "analytics_results.md").write_text(
        "\n".join(lines) + "\n", encoding="utf-8")


def build():
    transactions = read_csv(DATA_DIR / "transactions.csv")
    changes = read_csv(DATA_DIR / "customer_changes.csv")

    # Rebuild from scratch every run -> idempotent.
    OUTPUT_DIR.mkdir(exist_ok=True)
    if DB_PATH.exists():
        DB_PATH.unlink()

    conn = sqlite3.connect(DB_PATH)
    try:
        conn.executescript((SQL_DIR / "01_create_tables.sql").read_text(
            encoding="utf-8"))

        order_dates = [date.fromisoformat(r["order_date"]) for r in transactions]
        dim_date_count = build_dim_date(conn, min(order_dates), max(order_dates))
        customer_lookup, dim_customer_count = build_dim_customer(conn, changes)
        product_lookup = build_dim_product(conn, transactions)
        fact_count = build_fact_sales(conn, transactions,
                                      customer_lookup, product_lookup)
        conn.commit()

        revenue = conn.execute(
            "SELECT SUM(total_amount) FROM fact_sales").fetchone()[0]
        results = run_analytics(conn)
    finally:
        conn.close()

    summary = {
        "fact_sales_rows": fact_count,
        "total_revenue_inr": revenue,
        "dim_date_rows": dim_date_count,
        "dim_customer_rows": dim_customer_count,
        "dim_customer_distinct_customers": len(customer_lookup),
        "dim_product_rows": len(product_lookup),
    }
    save_results(results, summary)
    return summary


if __name__ == "__main__":
    summary = build()
    print(f"Warehouse built: {DB_PATH.relative_to(ROOT)}")
    for key, value in summary.items():
        print(f"  {key}: {value}")
    print("Analytics results saved to results/analytics_results.json "
          "and results/analytics_results.md")
