#!/bin/bash
# Sandbox test for the warehouse_db baseline step of platform-init/postgres/init-campusflow-db.sh
# against a real PostgreSQL 16 (run as root from the project root):
#   bash tools/reliability-tests/test_warehouse_baseline.sh
# When busybox is installed the script runs under "busybox sh" with busybox awk/sed/tr,
# like the postgres:16-alpine image used by the postgres-init container.
set -u
ROOT="$(pwd)"
SCRIPT="$ROOT/platform-init/postgres/init-campusflow-db.sh"
DDL="$ROOT/2. Processing & Storage/warehouse/init_warehouse_ddl.sql"
BASELINE="$ROOT/init-warehouse-baseline.sql"
INITDB_SQL="$ROOT/init-databases.sql"
BIN=/usr/lib/postgresql/16/bin
T=/tmp/cf-baseline-test; PORT=55434
pass=0; fail=0
ok()  { echo "PASS  $*"; pass=$((pass+1)); }
bad() { echo "FAIL  $*"; fail=$((fail+1)); }
as_pg() { setpriv --reuid=postgres --regid=postgres --clear-groups "$@"; }

rm -rf "$T"; mkdir -p "$T/sock" "$T/shim"; chown -R postgres:postgres "$T"
SHELL_CMD=sh
if command -v busybox >/dev/null 2>&1; then
    SHELL_CMD="busybox sh"
    for a in awk sed tr cat; do ln -s "$(command -v busybox)" "$T/shim/$a"; done
fi
echo "shell under test: $SHELL_CMD"

echo "admin123" > "$T/pw"; chown postgres "$T/pw"
as_pg $BIN/initdb -D "$T/data" -U admin --pwfile="$T/pw" --auth-local=trust --auth-host=scram-sha-256 --no-locale -E UTF8 >/dev/null
echo "host all all all scram-sha-256" >> "$T/data/pg_hba.conf"
as_pg $BIN/pg_ctl -D "$T/data" -l "$T/server.log" -w -o "-p $PORT -k $T/sock -c listen_addresses=127.0.0.1" start >/dev/null

# Fresh volume: the official image runs init-databases.sql once.
psql -qX -h "$T/sock" -p $PORT -U admin -d postgres -v ON_ERROR_STOP=1 -f "$INITDB_SQL" >/dev/null || bad "init-databases.sql"

run_init() { # extra env assignments as arguments
    env PATH="$T/shim:$PATH" POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=$PORT POSTGRES_USER=admin POSTGRES_PASSWORD=admin123 \
        POSTGRES_DB=postgres AIRFLOW_DB_PASSWORD=rQ5vN8mX2wK9tL4yP7zB1cV6nH3sF0jT GITEA_DB_PASSWORD=gitea_secret123 \
        WAREHOUSE_DB_PASSWORD=warehouse_secret123 WAREHOUSE_DDL_FILE="$DDL" WAREHOUSE_BASELINE_FILE="$BASELINE" "$@" \
        $SHELL_CMD "$SCRIPT"
}
q() { PGPASSWORD=warehouse_secret123 psql -qtAX -h 127.0.0.1 -p $PORT -U warehouse_user -d "${2:-warehouse_db}" -c "$1"; }
fact() { q "SELECT count(*) FROM gold.fct_canteen_transactions" "${1:-warehouse_db}"; }
signature() { # content fingerprint of all baseline tables (order independent)
    q "SELECT md5(string_agg(t, '|' ORDER BY t)) FROM (
        SELECT 'D'||d.date_key||d.full_date||d.day_of_week||d.day_name||d.month||d.month_name||d.year||d.is_weekend t FROM gold.dim_date d UNION ALL
        SELECT 'S'||s.stall_key||s.canteen_stall_id||s.canteen_stall_name FROM gold.dim_canteen_stalls s UNION ALL
        SELECT 'P'||p.payment_method_key||p.payment_method_code||p.payment_method_name FROM gold.dim_payment_methods p UNION ALL
        SELECT 'U'||u.student_key||u.student_id||u.student_name||u.campus_major FROM gold.dim_students u UNION ALL
        SELECT 'F'||f::text FROM gold.fct_canteen_transactions f UNION ALL
        SELECT 'A'||a::text FROM gold.agg_daily_stall_revenue a UNION ALL
        SELECT 'G'||g.transaction_id||g.timestamp||g.total_amount||coalesce(g._batch_id,'-') FROM staging.stg_canteen_transactions g) x" "${1:-warehouse_db}"
}

# 1. fresh volume -> 238 rows, exit 0
run_init > "$T/run1.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(fact)" = "238" ] && ok "fresh volume: baseline loaded (238 fact rows)" || { bad "fresh volume rc=$rc fact=$(fact)"; cat "$T/run1.log"; }
[ "$(q "SELECT count(*) FROM staging.stg_canteen_transactions")" = "238" ] && ok "staging holds 238 rows" || bad "staging rows"
[ "$(fact warehouse_exp_db)" = "0" ] && ok "warehouse_exp_db untouched (0 rows)" || bad "warehouse_exp_db touched"
SIG1="$(signature)"

# 2. reference: lecturer's dump loaded as-is (upstream initdb way) -> same content
psql -qX -h "$T/sock" -p $PORT -U admin -d postgres -c "CREATE DATABASE ref_db OWNER warehouse_user" >/dev/null
sed -e 's/\\connect warehouse_db/\\connect ref_db/' -e '/^\\connect warehouse_exp_db/,$d' "$BASELINE" \
    | sed -e "/CREATE DATABASE warehouse_db/,+1d" -e "/ON DATABASE warehouse_db/d" \
    | psql -qX -h "$T/sock" -p $PORT -U admin -d postgres -v ON_ERROR_STOP=1 >/dev/null 2>"$T/ref.err" \
    && ok "lecturer dump loads on its own (reference db)" || { bad "reference load"; cat "$T/ref.err"; }
[ "$SIG1" = "$(signature ref_db)" ] && ok "content identical to the lecturer dump" || bad "content differs from dump"

# 3. re-run is idempotent
run_init > "$T/run2.log" 2>&1
grep -q "already holds 238 fact rows" "$T/run2.log" && [ "$(signature)" = "$SIG1" ] && ok "re-run: nothing changed" || { bad "re-run"; cat "$T/run2.log"; }

# 4. volume with other data (e.g. a manual DAG run) is never touched in auto mode
q "INSERT INTO staging.stg_canteen_transactions SELECT 'TXN-DEMO-1', timestamp, student_id, student_name, campus_major, canteen_stall_id, canteen_stall_name, item_name, item_category, quantity, unit_price, total_amount, payment_method, payment_status, source_channel, _ingested_at, _source_channel, _raw_source_file, _batch_id, _pipeline_batch_id, transaction_date FROM staging.stg_canteen_transactions LIMIT 1" >/dev/null
SIG_DIRTY="$(signature)"
run_init > "$T/run3.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(signature)" = "$SIG_DIRTY" ] && grep -q "already contains data" "$T/run3.log" \
    && ok "auto never overwrites existing data (prints how to restore)" || { bad "auto with data rc=$rc"; cat "$T/run3.log"; }

# 5. force WITHOUT confirmation (value left in .env) -> treated as auto
run_init WAREHOUSE_BASELINE_MODE=force > "$T/run4.log" 2>&1
[ "$(signature)" = "$SIG_DIRTY" ] && grep -q "using auto" "$T/run4.log" && ok "force without confirmation is ignored" || { bad "unconfirmed force"; cat "$T/run4.log"; }

# 6. confirmed force -> exact baseline again, sequences ahead of the keys
run_init WAREHOUSE_BASELINE_MODE=force WAREHOUSE_BASELINE_CONFIRM=RESTORE > "$T/run5.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(signature)" = "$SIG1" ] && ok "RESTORE: baseline restored exactly" || { bad "restore rc=$rc"; cat "$T/run5.log"; }
[ "$(q "SELECT nextval(pg_get_serial_sequence('gold.fct_canteen_transactions','transaction_key')) > (SELECT max(transaction_key) FROM gold.fct_canteen_transactions)")" = "t" ] \
    && ok "sequence ahead of loaded keys" || bad "sequence"

# 7. off -> skipped
run_init WAREHOUSE_BASELINE_MODE=off > "$T/run6.log" 2>&1
grep -q "skipped" "$T/run6.log" && ok "mode off skips" || bad "mode off"

# 8. broken baseline file (cut in the middle of a COPY block) -> rollback, exit 0
head -n 600 "$BASELINE" > "$T/broken.sql"
q "TRUNCATE gold.agg_daily_stall_revenue, gold.fct_canteen_transactions, gold.dim_students, gold.dim_canteen_stalls, gold.dim_payment_methods, gold.dim_date, staging.stg_canteen_transactions" >/dev/null
run_init WAREHOUSE_BASELINE_FILE="$T/broken.sql" > "$T/run7.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(fact)" = "0" ] && ok "broken file: nothing loaded, platform not blocked (exit 0)" || { bad "broken file rc=$rc fact=$(fact)"; cat "$T/run7.log"; }

# 9. bad data row -> whole transaction rolled back
sed 's/^20261121\t1\t59\t87/20261121\t1\tNOT_A_NUMBER\t87/' "$BASELINE" > "$T/baddata.sql"
run_init WAREHOUSE_BASELINE_FILE="$T/baddata.sql" > "$T/run8.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(fact)" = "0" ] && grep -q "rolled back" "$T/run8.log" && ok "bad row: all-or-nothing rollback" || { bad "bad row rc=$rc fact=$(fact)"; cat "$T/run8.log"; }

# 10. missing file -> warning, exit 0
run_init WAREHOUSE_BASELINE_FILE="$T/does-not-exist.sql" > "$T/run9.log" 2>&1; rc=$?
[ $rc -eq 0 ] && grep -q "not found" "$T/run9.log" && ok "missing file: warning only" || { bad "missing file rc=$rc"; cat "$T/run9.log"; }

# 11. CRLF copy of the baseline (Windows checkout) still loads
sed 's/$/\r/' "$BASELINE" > "$T/crlf.sql"
run_init WAREHOUSE_BASELINE_FILE="$T/crlf.sql" > "$T/run10.log" 2>&1
[ "$(signature)" = "$SIG1" ] && ok "CRLF baseline file loads identically" || { bad "CRLF"; cat "$T/run10.log"; }

# 12. volume created by the upstream zip (dump loaded by initdb) -> DDL/ownership step still passes
q "DROP SCHEMA gold CASCADE; DROP SCHEMA staging CASCADE" >/dev/null 2>&1 || \
    psql -qX -h "$T/sock" -p $PORT -U admin -d warehouse_db -c "DROP SCHEMA gold CASCADE; DROP SCHEMA staging CASCADE" >/dev/null
psql -qX -h "$T/sock" -p $PORT -U admin -d postgres -v ON_ERROR_STOP=1 -f "$BASELINE" >/dev/null 2>"$T/up.err" || { bad "upstream dump on empty schemas"; cat "$T/up.err"; }
run_init > "$T/run11.log" 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(signature)" = "$SIG1" ] && ok "upstream-style volume: postgres-init passes, data kept" || { bad "upstream volume rc=$rc"; cat "$T/run11.log"; }

as_pg $BIN/pg_ctl -D "$T/data" -m fast stop >/dev/null
echo "----"
echo "passed: $pass  failed: $fail"
[ $fail -eq 0 ]
