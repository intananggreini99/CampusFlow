#!/bin/sh
# ==============================================================================
# CampusFlow -- keep the PostgreSQL superuser in sync with .env
#
# Started in the background by the "postgres" service command, next to the server.
# The official postgres image applies POSTGRES_USER / POSTGRES_PASSWORD only when the
# data volume is created for the first time. This helper creates or updates that
# superuser on every start, so a changed .env (e.g. admin / admin123) also works on
# an existing volume. It connects through the local Unix socket, which the official
# image trusts ("local all all trust" in pg_hba.conf), so no old password is needed.
#
# Always exits 0 and always writes the marker file: the container health check waits
# for the marker, and a failure is reported clearly by postgres-init afterwards.
# ==============================================================================
set -u

MARKER="${CF_SUPERUSER_MARKER:-/tmp/campusflow-superuser.ready}"
SOCKET_DIR="${CF_PG_SOCKET_DIR:-/var/run/postgresql}"
PORT="${PGPORT:-5432}"
TARGET_USER="${POSTGRES_USER:-postgres}"
TARGET_PASS="${POSTGRES_PASSWORD:-}"
# Roles tried for the socket connection: the target itself, then earlier defaults.
CANDIDATES="${TARGET_USER} postgres ${CF_PREVIOUS_SUPERUSERS:-}"

log() { echo "[ensure-superuser] $*"; }
finish() { echo "$1" > "${MARKER}"; exit 0; }

if [ -z "${TARGET_PASS}" ]; then
    log "POSTGRES_PASSWORD is empty - nothing to synchronise."
    finish skipped
fi

# Wait for the final server. During the very first initialisation the image runs a
# temporary server that listens on the socket only, so a TCP probe skips that phase.
attempt=0
until pg_isready -q -h 127.0.0.1 -p "${PORT}"; do
    attempt=$((attempt + 1))
    if [ "${attempt}" -ge 300 ]; then
        log "ERROR: server not accepting TCP connections after 600s."
        finish timeout
    fi
    sleep 2
done

for role in ${CANDIDATES}; do
    if psql -v ON_ERROR_STOP=1 -qX -h "${SOCKET_DIR}" -p "${PORT}" -U "${role}" -d template1 \
        -v u="${TARGET_USER}" -v p="${TARGET_PASS}" >/tmp/ensure-superuser.out 2>&1 <<'SQL'
SELECT format('CREATE ROLE %I WITH SUPERUSER LOGIN PASSWORD %L', :'u', :'p')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'u') \gexec
SELECT format('ALTER ROLE %I WITH SUPERUSER LOGIN PASSWORD %L', :'u', :'p') \gexec
SQL
    then
        log "Superuser '${TARGET_USER}' is in sync with .env (connected as '${role}')."
        finish ok
    fi
done

log "ERROR: could not update superuser '${TARGET_USER}' through the local socket:"
sed 's/^/[ensure-superuser]   /' /tmp/ensure-superuser.out 2>/dev/null
log "       If the volume was created with another superuser name, add it to"
log "       CF_PREVIOUS_SUPERUSERS, or reset the platform (RESET-CAMPUSFLOW.bat)."
finish failed
