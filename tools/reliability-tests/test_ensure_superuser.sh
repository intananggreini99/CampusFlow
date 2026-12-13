#!/bin/bash
# Sandbox test for platform-init/postgres/ensure-superuser.sh against a real PostgreSQL 16.
# Simulates an OLD data volume (superuser "postgres" with an unknown password, local trust,
# host scram) and checks that admin / admin123 becomes usable without a reset.
set -u
SCRIPT="$1"
BIN=/usr/lib/postgresql/16/bin
T=/tmp/cf-pgtest; PORT=55433
rm -rf "$T"; mkdir -p "$T/sock"; chown -R postgres:postgres "$T"
pass=0; fail=0
ok()  { echo "PASS  $*"; pass=$((pass+1)); }
bad() { echo "FAIL  $*"; fail=$((fail+1)); }
as_pg() { setpriv --reuid=postgres --regid=postgres --clear-groups "$@"; }
run_sync() { # env passed through
  env PGPORT=$PORT CF_PG_SOCKET_DIR="$T/sock" CF_SUPERUSER_MARKER="$T/marker" "$@" sh "$SCRIPT"
}
login() { PGPASSWORD="$2" psql -qtAX -h 127.0.0.1 -p $PORT -U "$1" -d postgres -c "select rolsuper from pg_roles where rolname = current_user" 2>/dev/null; }

echo "old-secret" > "$T/pw"; chown postgres "$T/pw"
as_pg $BIN/initdb -D "$T/data" -U postgres --pwfile="$T/pw" --auth-local=trust --auth-host=scram-sha-256 --no-locale -E UTF8 >/dev/null
echo "host all all all scram-sha-256" >> "$T/data/pg_hba.conf"

# 1. helper started BEFORE the server: must wait for TCP, then sync.
rm -f "$T/marker"
run_sync POSTGRES_USER=admin POSTGRES_PASSWORD=admin123 > "$T/sync1.log" 2>&1 &
SYNC_PID=$!
sleep 3
[ -f "$T/marker" ] && bad "marker written before server start" || ok "helper waits for the server"
as_pg $BIN/pg_ctl -D "$T/data" -l "$T/server.log" -w -o "-p $PORT -k $T/sock -c listen_addresses=127.0.0.1" start >/dev/null
wait $SYNC_PID
[ "$(cat "$T/marker" 2>/dev/null)" = "ok" ] && ok "old volume: marker ok" || { bad "old volume: marker=$(cat "$T/marker" 2>/dev/null)"; cat "$T/sync1.log"; }
[ "$(login admin admin123)" = "t" ] && ok "admin / admin123 login (superuser) on old volume" || bad "admin login failed"
[ -z "$(login postgres admin123)" ] && ok "old superuser untouched" || bad "postgres password unexpectedly changed"

# 2. idempotent re-run
run_sync POSTGRES_USER=admin POSTGRES_PASSWORD=admin123 > "$T/sync2.log" 2>&1
[ "$(cat "$T/marker")" = "ok" ] && [ "$(login admin admin123)" = "t" ] && ok "re-run idempotent" || bad "re-run"

# 3. password change in .env takes effect on the existing volume
run_sync POSTGRES_USER=admin "POSTGRES_PASSWORD=N3w'pa\"ss" > "$T/sync3.log" 2>&1
[ "$(login admin "N3w'pa\"ss")" = "t" ] && ok "changed password (with quotes) applied" || { bad "changed password"; cat "$T/sync3.log"; }
[ -z "$(login admin admin123)" ] && ok "old password rejected" || bad "old password still accepted"

# 4. target user exists already (fresh volume created with admin): connects as itself
run_sync POSTGRES_USER=admin POSTGRES_PASSWORD=admin123 > "$T/sync4.log" 2>&1
grep -q "connected as 'admin'" "$T/sync4.log" && ok "connects as existing target role" || { bad "target role path"; cat "$T/sync4.log"; }

# 5. failure path: always exits 0 and writes marker=failed
env PGPORT=$PORT CF_PG_SOCKET_DIR="$T/nosock" CF_SUPERUSER_MARKER="$T/marker" POSTGRES_USER=admin POSTGRES_PASSWORD=x sh "$SCRIPT" > "$T/sync5.log" 2>&1
rc=$?
[ $rc -eq 0 ] && [ "$(cat "$T/marker")" = "failed" ] && ok "failure path: exit 0 + marker failed" || bad "failure path rc=$rc marker=$(cat "$T/marker")"

# 6. empty password: skipped
env PGPORT=$PORT CF_PG_SOCKET_DIR="$T/sock" CF_SUPERUSER_MARKER="$T/marker" POSTGRES_USER=admin POSTGRES_PASSWORD= sh "$SCRIPT" >/dev/null 2>&1
[ "$(cat "$T/marker")" = "skipped" ] && ok "empty password skipped" || bad "empty password"

# 7. CRLF copy (as checked out by Git on Windows) still works after tr -d '\r'
sed 's/$/\r/' "$SCRIPT" | tr -d '\r' > "$T/crlf.sh"
env PGPORT=$PORT CF_PG_SOCKET_DIR="$T/sock" CF_SUPERUSER_MARKER="$T/marker" POSTGRES_USER=admin POSTGRES_PASSWORD=admin123 sh "$T/crlf.sh" >/dev/null 2>&1
[ "$(cat "$T/marker")" = "ok" ] && [ "$(login admin admin123)" = "t" ] && ok "CRLF-converted script works" || bad "CRLF"

as_pg $BIN/pg_ctl -D "$T/data" -m fast stop >/dev/null
echo "==== ensure-superuser: $pass passed, $fail failed"
[ $fail -eq 0 ]
