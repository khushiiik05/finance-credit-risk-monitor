"""Load the raw file into SQLite, build the SQL views and export Power BI tables.

Steps:
  1. Read data/raw/default of credit card clients.xls (row 2 holds the column names).
  2. Save it untouched, apart from snake_case column names, as raw_clients
     in data/credit_risk.db.
  3. Run sql/*.sql in file-name order (all cleaning happens in views).
  4. Check the results and export the tables Power BI imports to data/processed/.

Run from the project root after scripts/download_data.py:
    python scripts/build_database.py
"""
import sqlite3
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
RAW_FILE = ROOT / "data" / "raw" / "default of credit card clients.xls"
DB = ROOT / "data" / "credit_risk.db"
SQL_DIR = ROOT / "sql"
OUT = ROOT / "data" / "processed"

EXPORTS = {
    # file name: query
    "dim_customer.csv": """
        SELECT id, sex, education, marriage, age, age_band,
               limit_bal, limit_band, limit_band_order, default_next_month
        FROM stg_clients ORDER BY id""",
    "fact_monthly_status.csv": """
        SELECT id, month_start, pay_status, status_detail, delinquency_bucket,
               bucket_order, is_delinquent, bill_amt, pay_amt, utilization
        FROM v_monthly_status ORDER BY id, month_start""",
    "roll_rates.csv": """
        SELECT * FROM v_roll_rates ORDER BY from_month, from_order, to_order""",
}


def load_raw(con: sqlite3.Connection) -> int:
    df = pd.read_excel(RAW_FILE, header=1, engine="calamine")
    df.columns = [c.lower() for c in df.columns]
    df = df.rename(columns={"default payment next month": "default_next_month"})
    df.to_sql("raw_clients", con, if_exists="replace", index=False)
    return len(df)


def run_sql(con: sqlite3.Connection) -> None:
    for path in sorted(SQL_DIR.glob("*.sql")):
        con.executescript(path.read_text(encoding="utf-8"))
        print(f"  ran {path.name}")


def check(con: sqlite3.Connection) -> None:
    one = lambda q: con.execute(q).fetchone()[0]
    n = one("SELECT COUNT(*) FROM stg_clients")
    assert n == 30000, n
    assert one("SELECT COUNT(DISTINCT id) FROM stg_clients") == n, "duplicate ids"
    assert one("SELECT COUNT(*) FROM v_features") == n
    assert one("SELECT COUNT(*) FROM v_monthly_status") == 6 * n
    # Every from-bucket's roll rates sum to 1 in every month.
    bad = one("""SELECT COUNT(*) FROM (
                   SELECT from_month, from_bucket, SUM(roll_rate) AS s
                   FROM v_roll_rates GROUP BY 1, 2) WHERE ABS(s - 1) > 0.001""")
    assert bad == 0, f"{bad} roll-rate rows do not sum to 1"
    # No missing values in the model features.
    nulls = one("""SELECT COUNT(*) FROM v_features WHERE utilization IS NULL
                   OR pay_ratio IS NULL OR avg_pay_ratio_5m IS NULL
                   OR avg_utilization_6m IS NULL OR latest_status IS NULL""")
    assert nulls == 0, f"{nulls} feature rows have NULLs"
    rate = one("SELECT AVG(default_next_month) FROM stg_clients")
    print(f"  checks passed: {n:,} customers, default rate {rate:.2%}")


def export(con: sqlite3.Connection) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, query in EXPORTS.items():
        df = pd.read_sql(query, con)
        df.to_csv(OUT / name, index=False)
        print(f"  exported {name}: {len(df):,} rows")


def main() -> None:
    con = sqlite3.connect(DB)
    try:
        print(f"Loaded {load_raw(con):,} rows into raw_clients")
        print("Building views")
        run_sql(con)
        check(con)
        print("Exporting Power BI tables to data/processed/")
        export(con)
    finally:
        con.close()


if __name__ == "__main__":
    main()
