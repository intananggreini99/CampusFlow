#!/bin/sh
# ==============================================================================
# CampusFlow -- Idempotent PostgreSQL bootstrap (runs as one-shot "postgres-init")
#
# What it does (safe to run on EVERY start, also on an existing data volume):
#   1. Waits until PostgreSQL accepts authenticated connections.
#   2. Creates (or re-syncs the password of) the 3 service roles and their
#      databases: airflow_db, gitea_db, warehouse_db.
#   3. Applies the warehouse DDL (staging + gold schemas) and hands ownership of
#      every warehouse object to the warehouse user, so Spark and dbt can write.
#   4. Prepares the isolated UAS experiment database (WAREHOUSE_EXP_DB_NAME,
#      default warehouse_exp_db) the same way. This step is NON-fatal: if it fails
#      the production platform still starts and only the experiments are affected.
#   5. Loads the official warehouse_db baseline (238 rows, init-warehouse-baseline.sql)
#      when the warehouse tables are still empty (WAREHOUSE_BASELINE_MODE=auto), or
#      replaces their content on request (=force, RESTORE-WAREHOUSE-BASELINE.bat).
#      One transaction; NON-fatal: on any error nothing changes and the platform starts.
#
# The original stack never created these databases, so airflow-init, Gitea and
# the Spark warehouse loader failed on a fresh machine.
# ==============================================================================
set -eu

log() { echo "[postgres-init] $*"; }

export PGHOST="${POSTGRES_HOST:-postgres}"
export PGPORT="${POSTGRES_PORT:-5432}"
export PGUSER="${POSTGRES_USER:-postgres}"
export PGPASSWORD="${POSTGRES_PASSWORD:?POSTGRES_PASSWORD must be set}"
export PGDATABASE="${POSTGRES_DB:-postgres}"
export PGCONNECT_TIMEOUT=5
# Hide NOTICE chatter such as "schema already exists, skipping".
export PGOPTIONS="-c client_min_messages=warning"

AIRFLOW_DB_NAME="${AIRFLOW_DB_NAME:-airflow_db}"
AIRFLOW_DB_USER="${AIRFLOW_DB_USER:-airflow_user}"
AIRFLOW_DB_PASSWORD="${AIRFLOW_DB_PASSWORD:?AIRFLOW_DB_PASSWORD must be set}"
GITEA_DB_NAME="${GITEA_DB_NAME:-gitea_db}"
GITEA_DB_USER="${GITEA_DB_USER:-gitea_user}"
GITEA_DB_PASSWORD="${GITEA_DB_PASSWORD:?GITEA_DB_PASSWORD must be set}"
WAREHOUSE_DB_NAME="${WAREHOUSE_DB_NAME:-warehouse_db}"
WAREHOUSE_DB_USER="${WAREHOUSE_DB_USER:-warehouse_user}"
WAREHOUSE_DB_PASSWORD="${WAREHOUSE_DB_PASSWORD:?WAREHOUSE_DB_PASSWORD must be set}"
WAREHOUSE_DDL_FILE="${WAREHOUSE_DDL_FILE:-/opt/campusflow/sql/init_warehouse_ddl.sql}"
# Empty value = do not create an experiment database.
WAREHOUSE_EXP_DB_NAME="${WAREHOUSE_EXP_DB_NAME-warehouse_exp_db}"

# ------------------------------------------------------------------------------
# 1. Wait for an authenticated connection (pg_isready alone does not test auth)
# ------------------------------------------------------------------------------
log "Waiting for PostgreSQL at ${PGHOST}:${PGPORT} (user=${PGUSER}) ..."
attempt=0
until psql -qtAX -c "SELECT 1" >/dev/null 2>&1; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 90 ]; then
        log "ERROR: cannot log in to PostgreSQL as '${PGUSER}' after 180s."
        log "       The postgres container synchronises POSTGRES_USER / POSTGRES_PASSWORD at start;"
        log "       see its log: docker logs campusflow-postgres (lines with [ensure-superuser])."
        psql -qtAX -c "SELECT 1" || true
        exit 1
    fi
    sleep 2
done
log "PostgreSQL is ready."

# ------------------------------------------------------------------------------
# 2. Roles + databases (idempotent; \gexec runs each generated statement)
# ------------------------------------------------------------------------------
ensure_role_and_db() {
    db="$1"
    usr="$2"
    pwd="$3"
    log "Ensuring role '${usr}' and database '${db}' ..."
    psql -v ON_ERROR_STOP=1 -qX -v db="$db" -v usr="$usr" -v pwd="$pwd" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'usr', :'pwd')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'usr') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'usr', :'pwd') \gexec
SELECT format('CREATE DATABASE %I OWNER %I', :'db', :'usr')
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'db') \gexec
SELECT format('ALTER DATABASE %I OWNER TO %I', :'db', :'usr') \gexec
SELECT format('GRANT ALL PRIVILEGES ON DATABASE %I TO %I', :'db', :'usr') \gexec
SQL
}

ensure_role_and_db "$AIRFLOW_DB_NAME" "$AIRFLOW_DB_USER" "$AIRFLOW_DB_PASSWORD"
ensure_role_and_db "$GITEA_DB_NAME" "$GITEA_DB_USER" "$GITEA_DB_PASSWORD"
ensure_role_and_db "$WAREHOUSE_DB_NAME" "$WAREHOUSE_DB_USER" "$WAREHOUSE_DB_PASSWORD"

# ------------------------------------------------------------------------------
# 3. Warehouse DDL (staging + gold) and ownership hand-over
# ------------------------------------------------------------------------------
prepare_warehouse() {
    wh_db="$1"
    if [ -f "$WAREHOUSE_DDL_FILE" ]; then
        log "Applying warehouse DDL to '${wh_db}' ..."
        # The DDL grants to the literal role name 'warehouse_user'; adapt it to the
        # configured role so a custom WAREHOUSE_DB_USER keeps working.
        sed "s/warehouse_user/${WAREHOUSE_DB_USER}/g" "$WAREHOUSE_DDL_FILE" \
            | psql -v ON_ERROR_STOP=1 -qX -d "$wh_db" || return 1
    else
        log "WARNING: DDL file ${WAREHOUSE_DDL_FILE} not found - only schemas will be created."
    fi

    log "Transferring ownership of warehouse schemas/objects in '${wh_db}' to '${WAREHOUSE_DB_USER}' ..."
    psql -v ON_ERROR_STOP=1 -qX -d "$wh_db" -v whuser="$WAREHOUSE_DB_USER" <<'SQL' || return 1
SELECT set_config('campusflow.wh_user', :'whuser', false) AS wh_user_set \gset
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS gold;
DO $$
DECLARE
    wh  text := current_setting('campusflow.wh_user');
    r   record;
BEGIN
    EXECUTE format('ALTER SCHEMA staging OWNER TO %I', wh);
    EXECUTE format('ALTER SCHEMA gold OWNER TO %I', wh);
    FOR r IN
        SELECT n.nspname, c.relname, c.relkind
          FROM pg_class c
          JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname IN ('staging', 'gold')
           AND c.relkind IN ('r', 'p', 'v', 'm')
    LOOP
        EXECUTE format(
            'ALTER %s %I.%I OWNER TO %I',
            CASE r.relkind WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'TABLE' END,
            r.nspname, r.relname, wh
        );
    END LOOP;
END
$$;
SQL
}

prepare_warehouse "$WAREHOUSE_DB_NAME"

# ------------------------------------------------------------------------------
# 3b. Isolated experiment warehouse (UAS-DATA-QUALITY / experiments/run_fullstack.py)
#     Same owner and password as warehouse_db, so the experiment tools can use the
#     WAREHOUSE_DB_USER / WAREHOUSE_DB_PASSWORD values from .env. Never fatal.
# ------------------------------------------------------------------------------
ensure_exp_db() {
    psql -v ON_ERROR_STOP=1 -qX -v db="$WAREHOUSE_EXP_DB_NAME" -v usr="$WAREHOUSE_DB_USER" <<'SQL' || return 1
SELECT format('CREATE DATABASE %I OWNER %I', :'db', :'usr')
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'db') \gexec
SELECT format('ALTER DATABASE %I OWNER TO %I', :'db', :'usr') \gexec
SELECT format('GRANT ALL PRIVILEGES ON DATABASE %I TO %I', :'db', :'usr') \gexec
SQL
}

EXP_DB_OK=skip
if [ -n "$WAREHOUSE_EXP_DB_NAME" ] && [ "$WAREHOUSE_EXP_DB_NAME" != "$WAREHOUSE_DB_NAME" ]; then
    log "Ensuring experiment database '${WAREHOUSE_EXP_DB_NAME}' (owner ${WAREHOUSE_DB_USER}) ..."
    if ensure_exp_db && prepare_warehouse "$WAREHOUSE_EXP_DB_NAME"; then
        EXP_DB_OK=yes
        log "Experiment database '${WAREHOUSE_EXP_DB_NAME}' is ready."
    else
        EXP_DB_OK=no
        log "WARNING: could not prepare experiment database '${WAREHOUSE_EXP_DB_NAME}'."
        log "         The CampusFlow platform is NOT affected; only UAS Full-Stack experiments need it."
    fi
fi

# ------------------------------------------------------------------------------
# 3c. Official warehouse_db baseline (init-warehouse-baseline.sql, 238 fact rows)
#     The file is the lecturer's pg_dump. Only its COPY data blocks are used here:
#     the tables themselves come from the DDL in step 3, so the result is the same
#     on a fresh volume and on a volume created before the baseline existed.
#       auto  (default) load only when EVERY baseline table in warehouse_db is empty
#       force           empty those tables, then load (RESTORE-WAREHOUSE-BASELINE.bat)
#       off             skip
#     Runs in ONE transaction (all or nothing) and is never fatal.
#     warehouse_exp_db is never touched here.
# ------------------------------------------------------------------------------
WAREHOUSE_BASELINE_FILE="${WAREHOUSE_BASELINE_FILE:-/opt/campusflow/sql/init-warehouse-baseline.sql}"
WAREHOUSE_BASELINE_MODE="$(echo "${WAREHOUSE_BASELINE_MODE:-auto}" | tr 'A-Z' 'a-z')"
# "force" empties warehouse_db tables, so it is honoured only with an explicit one-off
# confirmation (passed by RESTORE-WAREHOUSE-BASELINE.bat via "docker compose run -e"),
# never from a value left behind in .env that would wipe the warehouse on every start.
if [ "$WAREHOUSE_BASELINE_MODE" = "force" ] && [ "${WAREHOUSE_BASELINE_CONFIRM:-}" != "RESTORE" ]; then
    log "WARNING: WAREHOUSE_BASELINE_MODE=force without WAREHOUSE_BASELINE_CONFIRM=RESTORE - using auto."
    WAREHOUSE_BASELINE_MODE=auto
fi
# Load order respects the foreign keys of the DDL (dimensions -> fact -> aggregate).
BASELINE_TABLES="gold.dim_date gold.dim_canteen_stalls gold.dim_payment_methods gold.dim_students gold.fct_canteen_transactions gold.agg_daily_stall_revenue staging.stg_canteen_transactions"
BASELINE_EXPECTED_FACT_ROWS=238

baseline_counts() {
    # Prints "<total rows in all baseline tables> <fact rows>".
    total_sql=""
    for t in $BASELINE_TABLES; do
        total_sql="${total_sql}${total_sql:+ + }(SELECT count(*) FROM ${t})"
    done
    psql -v ON_ERROR_STOP=1 -qtAX -F ' ' -d "$WAREHOUSE_DB_NAME" \
        -c "SELECT ${total_sql}, (SELECT count(*) FROM gold.fct_canteen_transactions)"
}

baseline_file_rows() {
    # Number of data rows the baseline file holds for BASELINE_TABLES.
    tr -d '\r' < "$WAREHOUSE_BASELINE_FILE" | awk -v tables=" $BASELINE_TABLES " '
        $1 == "COPY" && index(tables, " " $2 " ") && $NF == "stdin;" { inb = 1; next }
        inb && $0 == "\\." { inb = 0; next }
        inb { n++ }
        END { print n + 0 }
    '
}

build_baseline_script() {
    out="$1"
    clean="/tmp/campusflow-baseline.clean.sql"
    tr -d '\r' < "$WAREHOUSE_BASELINE_FILE" > "$clean" || return 1
    {
        echo "BEGIN;"
        echo "SET LOCAL client_encoding = 'UTF8';"
        if [ "$WAREHOUSE_BASELINE_MODE" = "force" ]; then
            echo "TRUNCATE TABLE gold.agg_daily_stall_revenue, gold.fct_canteen_transactions, gold.dim_students, gold.dim_canteen_stalls, gold.dim_payment_methods, gold.dim_date, staging.stg_canteen_transactions;"
        fi
        for t in $BASELINE_TABLES; do
            awk -v t="$t" '
                $1 == "COPY" && $2 == t && $NF == "stdin;" { inb = 1; found = 1 }
                inb { print }
                inb && $0 == "\\." { inb = 0 }
                END { if (!found || inb) exit 3 }
            ' "$clean" || { log "WARNING: no complete COPY block for ${t} in ${WAREHOUSE_BASELINE_FILE}."; return 1; }
        done
        # Keep SERIAL sequences ahead of the loaded keys (dbt computes its own keys, but a
        # manual INSERT must never collide with the baseline rows).
        for pair in gold.dim_canteen_stalls:stall_key gold.dim_payment_methods:payment_method_key \
                    gold.dim_students:student_key gold.fct_canteen_transactions:transaction_key; do
            tbl="${pair%%:*}"
            col="${pair#*:}"
            echo "SELECT setval(s::regclass, GREATEST(m, 1), m > 0) FROM (SELECT pg_get_serial_sequence('${tbl}', '${col}') AS s, COALESCE(max(${col}), 0) AS m FROM ${tbl}) x WHERE s IS NOT NULL;"
        done
        echo "COMMIT;"
    } > "$out"
}

load_warehouse_baseline() {
    case "$WAREHOUSE_BASELINE_MODE" in
        off|skip|false|0)
            log "Warehouse baseline: skipped (WAREHOUSE_BASELINE_MODE=${WAREHOUSE_BASELINE_MODE})."
            return 0 ;;
        auto|force) ;;
        *)
            log "WARNING: unknown WAREHOUSE_BASELINE_MODE='${WAREHOUSE_BASELINE_MODE}' (use auto, force or off) - baseline skipped."
            return 0 ;;
    esac
    if [ ! -f "$WAREHOUSE_BASELINE_FILE" ]; then
        log "WARNING: baseline file ${WAREHOUSE_BASELINE_FILE} not found - warehouse_db baseline not loaded."
        return 1
    fi
    counts="$(baseline_counts)" || { log "WARNING: cannot count the warehouse tables in '${WAREHOUSE_DB_NAME}'."; return 1; }
    total="${counts%% *}"
    fact="${counts##* }"
    if [ "$WAREHOUSE_BASELINE_MODE" = "auto" ] && [ "$total" != "0" ]; then
        if [ "$fact" = "$BASELINE_EXPECTED_FACT_ROWS" ] && [ "$total" = "$(baseline_file_rows)" ]; then
            log "Warehouse baseline: '${WAREHOUSE_DB_NAME}' already holds ${fact} fact rows - nothing to do."
        else
            log "Warehouse baseline: '${WAREHOUSE_DB_NAME}' already contains data (${fact} fact rows, ${total} rows in total);"
            log "         not touched automatically. To reset it to the official ${BASELINE_EXPECTED_FACT_ROWS}-row baseline run"
            log "         RESTORE-WAREHOUSE-BASELINE.bat (it asks for confirmation first)."
        fi
        return 0
    fi
    script="/tmp/campusflow-baseline.load.sql"
    build_baseline_script "$script" || return 1
    log "Warehouse baseline: loading the official baseline into '${WAREHOUSE_DB_NAME}' (mode=${WAREHOUSE_BASELINE_MODE}, before: ${fact} fact rows) ..."
    if ! psql -v ON_ERROR_STOP=1 -qX -d "$WAREHOUSE_DB_NAME" -f "$script" >/tmp/campusflow-baseline.out 2>&1; then
        sed 's/^/[postgres-init]   /' /tmp/campusflow-baseline.out
        log "WARNING: loading the baseline failed - the transaction was rolled back, nothing changed."
        return 1
    fi
    counts="$(baseline_counts)" || return 1
    log "Warehouse baseline: '${WAREHOUSE_DB_NAME}' now holds ${counts##* } fact rows (${counts%% *} rows in the baseline tables)."
}

if ! load_warehouse_baseline; then
    log "WARNING: the warehouse_db baseline step did not complete. The platform is NOT affected;"
    log "         only the UAS check 'warehouse_db = ${BASELINE_EXPECTED_FACT_ROWS} rows' needs it."
fi

# ------------------------------------------------------------------------------
# 4. Smoke test: every service user can log in to its own database
# ------------------------------------------------------------------------------
check_login() {
    db="$1"
    usr="$2"
    pwd="$3"
    if PGUSER="$usr" PGPASSWORD="$pwd" PGDATABASE="$db" psql -qtAX -c "SELECT current_user" >/dev/null 2>&1; then
        log "OK   login ${usr}@${db}"
    else
        log "FAIL login ${usr}@${db}"
        return 1
    fi
}

check_login "$AIRFLOW_DB_NAME" "$AIRFLOW_DB_USER" "$AIRFLOW_DB_PASSWORD"
check_login "$GITEA_DB_NAME" "$GITEA_DB_USER" "$GITEA_DB_PASSWORD"
check_login "$WAREHOUSE_DB_NAME" "$WAREHOUSE_DB_USER" "$WAREHOUSE_DB_PASSWORD"
if [ "$EXP_DB_OK" = "yes" ]; then
    check_login "$WAREHOUSE_EXP_DB_NAME" "$WAREHOUSE_DB_USER" "$WAREHOUSE_DB_PASSWORD" \
        || log "WARNING: experiment database login failed (platform not affected)."
fi

log "PostgreSQL bootstrap completed successfully."
