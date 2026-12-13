#!/usr/bin/env python3
"""Simulate CampusFlow's data path into the PostgreSQL warehouse staging table.

Uses the project's own generator (Layer 1), the Airflow-side contract validator
(Layer 3 plugin) and the *exact* UPSERT SQL text from
spark/jobs/load_silver_to_warehouse.py, so the warehouse/dbt part of the
pipeline can be exercised without Spark/MinIO.
"""
import argparse
import csv
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path


def psql(sql, conn):
    cmd = ["psql", "-X", "-v", "ON_ERROR_STOP=1", "-q", "-h", conn["host"], "-p", conn["port"],
           "-U", conn["user"], "-d", conn["db"]]
    env = dict(os.environ, PGPASSWORD=conn["password"], PGOPTIONS="-c client_min_messages=warning")
    res = subprocess.run(cmd, input=sql, text=True, capture_output=True, env=env)
    if res.returncode != 0:
        raise SystemExit(f"SQL failed:\n{res.stderr}")
    return res.stdout


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--project-root", required=True)
    ap.add_argument("--rest", type=int, default=50)
    ap.add_argument("--kafka", type=int, default=50)
    ap.add_argument("--csv", type=int, default=50)
    ap.add_argument("--date", default="2026-11-21")
    ap.add_argument("--port", default="55432")
    ap.add_argument("--db", default="warehouse_db", help="warehouse_db or the experiment db warehouse_exp_db")
    ap.add_argument("--reset-staging", action="store_true", help="TRUNCATE staging first (experiment runs only)")
    a = ap.parse_args()
    root = Path(a.project_root)
    sys.path.insert(0, str(root / "1. Data Source & Ingestion"))
    sys.path.insert(0, str(root / "3. Orchestration & Monitoring"))
    from api.app.generator import generate_transactions  # noqa: E402
    from api.app.models import SourceChannelEnum  # noqa: E402
    from scripts.generate_csv import generate_csv_file  # noqa: E402
    from plugins.validation.validator import BatchValidator  # noqa: E402

    rest = [t.model_dump(mode="json") for t in generate_transactions(a.rest, a.date, SourceChannelEnum.REST_API)]
    kafka = [t.model_dump(mode="json") for t in generate_transactions(a.kafka, a.date, SourceChannelEnum.KAFKA_STREAM)]
    with tempfile.TemporaryDirectory() as td:
        p = Path(td) / "seed.csv"
        generate_csv_file(a.csv, a.date, str(p))
        csv_rows = []
        with open(p, encoding="utf-8") as f:
            for row in csv.DictReader(f):
                row["quantity"] = int(row["quantity"])
                row["unit_price"] = float(row["unit_price"])
                row["total_amount"] = float(row["total_amount"])
                csv_rows.append(row)
    records = rest + csv_rows + kafka
    valid, quarantined, report = BatchValidator().validate_records(records)
    print(f"validated: total={len(records)} valid={len(valid)} quarantined={len(quarantined)}")
    assert not quarantined, quarantined[:2]

    # Silver semantics: drop FAILED, dedupe on transaction_id (latest timestamp wins)
    silver = {}
    for r in valid:
        if r["payment_status"] == "FAILED":
            continue
        cur = silver.get(r["transaction_id"])
        if cur is None or r["timestamp"] >= cur["timestamp"]:
            silver[r["transaction_id"]] = r
    print(f"silver rows: {len(silver)}")

    conn = dict(host="127.0.0.1", port=a.port, user="warehouse_user", password="warehouse_secret123", db=a.db)
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "loader", root / "2. Processing & Storage/spark/jobs/load_silver_to_warehouse.py")
    loader = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loader)
    tmp_table = (loader.build_temp_table_name(f"sim-{a.date}-{a.db}") if hasattr(loader, "build_temp_table_name")
                 else "staging.stg_canteen_transactions_tmp")
    if hasattr(loader, "build_upsert_sql"):
        upsert = loader.build_upsert_sql("staging.stg_canteen_transactions", tmp_table)
    else:  # original version: SQL embedded as an f-string
        src = Path(spec.origin).read_text()
        m = re.search(r'upsert_sql = f"""(.*?)"""', src, re.S)
        upsert = m.group(1).replace("{args.target_table}", "staging.stg_canteen_transactions") \
                           .replace("{temp_table}", tmp_table)
    if a.reset_staging and a.db in getattr(loader, "PROTECTED_DATABASES", {"warehouse_db"}):
        raise SystemExit("refusing --reset-staging on the production warehouse database")
    batch = f"BATCH-SIM-{datetime.now(timezone.utc).strftime('%H%M%S%f')}"
    # Table as Spark JDBC (PostgresDialect) would create it with mode("overwrite")
    ddl = f"""DROP TABLE IF EXISTS {tmp_table};
CREATE TABLE {tmp_table} (
 transaction_id TEXT, "timestamp" TIMESTAMP, student_id TEXT, student_name TEXT, campus_major TEXT,
 canteen_stall_id TEXT, canteen_stall_name TEXT, item_name TEXT, item_category TEXT, quantity INTEGER,
 unit_price NUMERIC(12,2), total_amount NUMERIC(12,2), payment_method TEXT, payment_status TEXT,
 source_channel TEXT, _ingested_at TIMESTAMP, _source_channel TEXT, _raw_source_file TEXT,
 _batch_id TEXT, _pipeline_batch_id TEXT, transaction_date DATE);
"""
    def q(v):
        return "NULL" if v is None else "'" + str(v).replace("'", "''") + "'"
    rows = []
    for r in silver.values():
        ts = r["timestamp"].replace("T", " ").replace("Z", "")
        rows.append("(" + ", ".join([
            q(r["transaction_id"]), q(ts), q(r["student_id"]), q(r["student_name"]), q(r["campus_major"]),
            q(r["canteen_stall_id"]), q(r["canteen_stall_name"]), q(r["item_name"]), q(r["item_category"]),
            str(int(r["quantity"])), str(r["unit_price"]), str(r["total_amount"]), q(r["payment_method"]),
            q(r["payment_status"]), q(r["source_channel"]), "now()", q(r["source_channel"]), q("valid.json"),
            q(batch), q(batch), q(ts[:10])]) + ")")
    ins = f"INSERT INTO {tmp_table} VALUES\n" + ",\n".join(rows) + ";\n"

    before = psql("select count(*) from staging.stg_canteen_transactions;", conn)
    truncate = "TRUNCATE TABLE staging.stg_canteen_transactions;\n" if a.reset_staging else ""
    # one transaction, like the JVM loader (autocommit off): truncate + upsert + drop temp
    psql("BEGIN;\n" + ddl + ins + truncate + upsert + f"\nDROP TABLE IF EXISTS {tmp_table};\nCOMMIT;\n", conn)
    print(f"temp table used: {tmp_table}")
    after = psql("select count(*) from staging.stg_canteen_transactions;", conn)
    print(f"staging rows before={before.split()[-3] if before.split() else '?'} after: {after.strip().splitlines()[-2].strip()}")


if __name__ == "__main__":
    main()
