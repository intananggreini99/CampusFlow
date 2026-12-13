#!/usr/bin/env python3
"""
CampusFlow — Layer 2: Processing & Storage
Phase 2.5: PySpark Job — Load Silver Delta Table to PostgreSQL Warehouse Staging
Reads canonical Delta Silver table and performs idempotent upsert into staging.stg_canteen_transactions.

Connection settings default to the WAREHOUSE_DB_* environment variables (provided by
docker-compose from .env), so changing the warehouse password in .env no longer breaks
this job. The password is intentionally NOT taken from the command line by the runner.
"""

import argparse
import hashlib
import os
import re
import sys
import uuid


def parse_args():
    parser = argparse.ArgumentParser(
        description="CampusFlow — Load Silver Delta Table to PostgreSQL Warehouse Staging"
    )
    parser.add_argument(
        "--silver-path",
        type=str,
        default="s3a://campusflow/delta/silver_canteen_transactions",
        help="Path to the Silver Delta Lake table",
    )
    parser.add_argument(
        "--target-table",
        type=str,
        default="staging.stg_canteen_transactions",
        help="Target PostgreSQL table name in format schema.table",
    )
    parser.add_argument(
        "--db-host",
        type=str,
        default=os.getenv("WAREHOUSE_DB_HOST", os.getenv("POSTGRES_HOST", "postgres")),
        help="PostgreSQL host (Docker internal or reachable network name)",
    )
    parser.add_argument(
        "--db-port",
        type=str,
        default=os.getenv("WAREHOUSE_DB_PORT", os.getenv("POSTGRES_PORT", "5432")),
        help="PostgreSQL port",
    )
    parser.add_argument(
        "--db-name",
        type=str,
        default=os.getenv("WAREHOUSE_DB_NAME", "warehouse_db"),
        help="PostgreSQL database name",
    )
    parser.add_argument(
        "--db-user",
        type=str,
        default=os.getenv("WAREHOUSE_DB_USER", "warehouse_user"),
        help="PostgreSQL user name",
    )
    parser.add_argument(
        "--db-password",
        type=str,
        default=os.getenv("WAREHOUSE_DB_PASSWORD", "warehouse_secret123"),
        help="PostgreSQL user password (default: env WAREHOUSE_DB_PASSWORD)",
    )
    parser.add_argument(
        "--temp-suffix",
        type=str,
        default="",
        help="Optional batch suffix for a unique PostgreSQL temp staging table",
    )
    parser.add_argument(
        "--reset-staging",
        action="store_true",
        help="Truncate the target staging table before the upsert (refused on the production warehouse_db)",
    )
    return parser.parse_args()


PROTECTED_DATABASES = {"warehouse_db", os.getenv("WAREHOUSE_DB_NAME", "warehouse_db")}
SAFE_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)?$")


def build_temp_table_name(temp_suffix: str) -> str:
    """staging.stg_tmp_<suffix>: unique per batch, lower case, always < 63 characters."""
    raw = temp_suffix or uuid.uuid4().hex
    readable = re.sub(r"[^a-z0-9_]", "_", raw.lower())[:24].strip("_") or "batch"
    digest = hashlib.sha1(raw.encode("utf-8")).hexdigest()[:10]
    return f"staging.stg_tmp_{readable}_{digest}"


def get_spark(app_name="CampusFlow-LoadSilverToWarehouse"):
    from pyspark.sql import SparkSession
    return (
        SparkSession.builder.appName(app_name)
        .config("spark.sql.extensions", "io.delta.sql.DeltaSparkSessionExtension")
        .config(
            "spark.sql.catalog.spark_catalog",
            "org.apache.spark.sql.delta.catalog.DeltaCatalog",
        )
        .getOrCreate()
    )


EXPECTED_COLS = [
    "transaction_id", "timestamp", "student_id", "student_name", "campus_major",
    "canteen_stall_id", "canteen_stall_name", "item_name", "item_category",
    "quantity", "unit_price", "total_amount", "payment_method", "payment_status",
    "source_channel", "_ingested_at", "_source_channel", "_raw_source_file",
    "_batch_id", "_pipeline_batch_id", "transaction_date",
]


# Spark SQL types used when a column is absent, so the JDBC temp table keeps the
# same column types as staging.stg_canteen_transactions.
MISSING_COLUMN_TYPES = {
    "timestamp": "timestamp",
    "_ingested_at": "timestamp",
    "transaction_date": "date",
    "quantity": "int",
    "unit_price": "decimal(12,2)",
    "total_amount": "decimal(12,2)",
}


def build_upsert_sql(target_table: str, temp_table: str) -> str:
    cols = ",\n        ".join(EXPECTED_COLS)
    updates = ",\n        ".join(f"{c} = EXCLUDED.{c}" for c in EXPECTED_COLS if c != "transaction_id")
    return f"""
    INSERT INTO {target_table} (
        {cols}
    )
    SELECT
        {cols}
    FROM {temp_table}
    ON CONFLICT (transaction_id) DO UPDATE SET
        {updates};
    """


def load_silver_to_staging(args):
    from pyspark.sql.functions import col, lit
    from delta.tables import DeltaTable

    print("=" * 75)
    print(" CampusFlow — PySpark Job: Load Silver to PostgreSQL Warehouse Staging")
    print("=" * 75)
    print(f" Silver Source Path : {args.silver_path}")
    print(f" Target Table       : {args.target_table}")
    print(f" Target Warehouse   : {args.db_host}:{args.db_port}/{args.db_name} (user={args.db_user})")
    print("=" * 75)

    # Safety guards first (before any Spark work).
    if not SAFE_IDENTIFIER.match(args.target_table):
        print(f"ERROR: unsafe --target-table value {args.target_table!r}")
        return 2
    if args.reset_staging and args.db_name in PROTECTED_DATABASES:
        print(f"ERROR: safety guard - refusing --reset-staging on production database '{args.db_name}'")
        return 2

    spark = get_spark()

    # 1. Verify and read Silver Delta table
    if not DeltaTable.isDeltaTable(spark, args.silver_path):
        print(f"ERROR: Target Silver path {args.silver_path} is not a valid Delta table!")
        return 1

    silver_df = spark.read.format("delta").load(args.silver_path)
    source_row_count = silver_df.count()
    print(f"\n[1/4] Successfully read Delta Silver table. Source rows: {source_row_count}")

    if source_row_count == 0:
        print("WARNING: Silver table is empty. Nothing to load.")
        return 0

    # 2. Schema alignment and column selection (missing columns become typed NULLs)
    select_exprs = []
    for c in EXPECTED_COLS:
        if c in silver_df.columns:
            select_exprs.append(col(c))
        else:
            print(f"Notice: Column {c} missing from Silver table, will default to NULL")
            select_exprs.append(lit(None).cast(MISSING_COLUMN_TYPES.get(c, "string")).alias(c))

    clean_df = silver_df.select(*select_exprs)

    # 3. Write via JDBC to staging temporary table
    jdbc_url = f"jdbc:postgresql://{args.db_host}:{args.db_port}/{args.db_name}"
    temp_table = build_temp_table_name(args.temp_suffix)

    print(f"\n[2/4] Writing {source_row_count} records to temporary staging table '{temp_table}' via JDBC...")
    (
        clean_df.write.format("jdbc")
        .option("url", jdbc_url)
        .option("dbtable", temp_table)
        .option("user", args.db_user)
        .option("password", args.db_password)
        .option("driver", "org.postgresql.Driver")
        .mode("overwrite")
        .save()
    )

    print(f"[3/4] Successfully staged data into '{temp_table}'. Executing idempotent UPSERT into '{args.target_table}'...")

    # 4. Perform atomic UPSERT using the PostgreSQL driver inside the JVM.
    # Register the driver explicitly: it was loaded by Spark's --packages class loader,
    # which java.sql.DriverManager does not always see when called through py4j.
    jvm = spark._jvm
    try:
        jvm.org.apache.spark.sql.execution.datasources.jdbc.DriverRegistry.register("org.postgresql.Driver")
    except Exception as exc:  # the JDBC write above normally registered it already
        print(f"Notice: explicit JDBC driver registration skipped ({exc})")
    props = jvm.java.util.Properties()
    props.setProperty("user", args.db_user)
    props.setProperty("password", args.db_password)
    conn = jvm.java.sql.DriverManager.getConnection(jdbc_url, props)
    try:
        conn.setAutoCommit(False)
        stmt = conn.createStatement()
        try:
            if args.reset_staging:
                # Same transaction as the upsert: a failure rolls the truncate back too.
                stmt.execute(f"TRUNCATE TABLE {args.target_table}")
                print(f"Truncated isolated experiment staging table {args.target_table} in {args.db_name}.")
            rs_before = stmt.executeQuery(f"SELECT COUNT(*) FROM {args.target_table}")
            rs_before.next()
            target_count_before = rs_before.getInt(1)

            stmt.execute(build_upsert_sql(args.target_table, temp_table))
            # Clean up temporary staging table in the same transaction
            stmt.execute(f"DROP TABLE IF EXISTS {temp_table}")

            rs_after = stmt.executeQuery(f"SELECT COUNT(*) FROM {args.target_table}")
            rs_after.next()
            target_count_after = rs_after.getInt(1)
            conn.commit()
        except Exception:
            conn.rollback()
            try:
                conn.setAutoCommit(True)
                stmt.execute(f"DROP TABLE IF EXISTS {temp_table}")
            except Exception as drop_exc:
                print(f"Notice: could not drop temp table {temp_table}: {drop_exc}")
            raise
        finally:
            stmt.close()
    finally:
        conn.close()

    print("\n[4/4] Idempotent UPSERT Completed Successfully!")
    print("=" * 75)
    print(" EXECUTION METRICS SUMMARY:")
    print(f"   Source Silver Rows Read : {source_row_count}")
    print(f"   Rows Staged             : {source_row_count}")
    print(f"   Target Rows Before Load : {target_count_before}")
    print(f"   Target Rows After Load  : {target_count_after}")
    print(f"   Net New Rows Inserted   : {target_count_after - target_count_before}")
    print("   Execution Status        : SUCCESS (0)")
    print("=" * 75)
    return 0


if __name__ == "__main__":
    sys.exit(load_silver_to_staging(parse_args()))
