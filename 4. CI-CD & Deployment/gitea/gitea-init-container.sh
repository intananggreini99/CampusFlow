#!/bin/sh
# ==============================================================================
# CampusFlow -- Gitea bootstrap (runs as one-shot "gitea-init" container)
#
# Container-native, idempotent replacement for the manual bash steps in
# init_gitea.sh (which required Git Bash on Windows and `docker exec`):
#   1. wait for Gitea, 2. create/repair the admin account from .env,
#   3. create organisation + repository, 4. enable Actions on the repository.
# Runs inside the gitea/gitea image as the "git" user and shares the gitea
# data volume, so the `gitea` CLI reads the same app.ini as the server.
# ==============================================================================
set -eu

GITEA_URL="${GITEA_URL:-http://gitea:3000}"
ADMIN_USER="${GITEA_ADMIN_USER:-administrator}"
ADMIN_PASS="${GITEA_ADMIN_PASSWORD:?GITEA_ADMIN_PASSWORD must be set}"
ADMIN_EMAIL="${GITEA_ADMIN_EMAIL:-${ADMIN_USER}@campusflow.local}"
ORG="${GITEA_ORG:-campusflow}"
REPO="${GITEA_REPO_NAME:-campusflow-pipeline}"
BRANCH="${GITEA_DEFAULT_BRANCH:-main}"
APP_INI="${GITEA_APP_INI:-/data/gitea/conf/app.ini}"

log() { echo "[gitea-init] $*"; }

http_code() {
    # usage: http_code METHOD PATH [JSON]
    if [ -n "${3:-}" ]; then
        curl -s -o /tmp/gitea-init-body -w '%{http_code}' -X "$1" -u "${ADMIN_USER}:${ADMIN_PASS}" \
            -H 'Content-Type: application/json' -H 'Accept: application/json' -d "$3" "${GITEA_URL}$2" || true
    else
        curl -s -o /tmp/gitea-init-body -w '%{http_code}' -X "$1" -u "${ADMIN_USER}:${ADMIN_PASS}" \
            -H 'Accept: application/json' "${GITEA_URL}$2" || true
    fi
}

# ------------------------------------------------------------------------------
# 1. Wait for Gitea (API + generated app.ini)
# ------------------------------------------------------------------------------
log "Waiting for Gitea at ${GITEA_URL} ..."
attempt=0
until curl -fsS "${GITEA_URL}/api/healthz" >/dev/null 2>&1 && [ -f "${APP_INI}" ]; do
    attempt=$((attempt + 1))
    if [ "${attempt}" -ge 100 ]; then
        log "ERROR: Gitea did not become ready within 300s."
        exit 1
    fi
    sleep 3
done
log "Gitea is ready."

# ------------------------------------------------------------------------------
# 2. Admin account (create, or reset the password if it drifted from .env)
# ------------------------------------------------------------------------------
create_admin() {
    # usage: create_admin EMAIL   (CLI output is kept in /tmp/gitea-init-cli)
    gitea --config "${APP_INI}" admin user create \
        --username "${ADMIN_USER}" --password "${ADMIN_PASS}" --email "$1" \
        --admin --must-change-password=false >/tmp/gitea-init-cli 2>&1
}

code=$(http_code GET /api/v1/user)
if [ "${code}" = "200" ]; then
    log "Admin '${ADMIN_USER}' already exists and can log in."
else
    log "Admin '${ADMIN_USER}' cannot log in yet (HTTP ${code}) - provisioning via gitea CLI ..."
    if create_admin "${ADMIN_EMAIL}"; then
        log "Admin user created."
    elif grep -qi "reserved" /tmp/gitea-init-cli; then
        log "ERROR: Gitea does not allow the user name '${ADMIN_USER}' (reserved name, e.g. 'admin')."
        log "       Set another GITEA_ADMIN_USER in .env, e.g. 'administrator'."
        sed 's/^/[gitea-init]   /' /tmp/gitea-init-cli
        exit 1
    elif grep -qi "already in use" /tmp/gitea-init-cli; then
        # The e-mail belongs to another (older) account, e.g. after renaming the admin in .env.
        alt_email="${ADMIN_USER}.$(date +%s)@campusflow.local"
        log "E-mail ${ADMIN_EMAIL} is already used by another account - creating the admin with ${alt_email} ..."
        if create_admin "${alt_email}"; then
            log "Admin user created."
        else
            sed 's/^/[gitea-init]   /' /tmp/gitea-init-cli
        fi
    else
        log "Create failed (user probably exists) - resetting password ..."
        gitea --config "${APP_INI}" admin user change-password \
            --username "${ADMIN_USER}" --password "${ADMIN_PASS}" --must-change-password=false \
            || gitea --config "${APP_INI}" admin user change-password \
                --username "${ADMIN_USER}" --password "${ADMIN_PASS}" \
            || sed 's/^/[gitea-init]   /' /tmp/gitea-init-cli
    fi
    code=$(http_code GET /api/v1/user)
    if [ "${code}" != "200" ]; then
        log "ERROR: admin '${ADMIN_USER}' still cannot authenticate (HTTP ${code})."
        exit 1
    fi
    log "Admin '${ADMIN_USER}' verified."
fi

# ------------------------------------------------------------------------------
# 3. Organisation
# ------------------------------------------------------------------------------
code=$(http_code GET "/api/v1/orgs/${ORG}")
if [ "${code}" = "200" ]; then
    log "Organisation '${ORG}' exists."
elif [ "${code}" = "404" ]; then
    code=$(http_code POST /api/v1/orgs \
        "{\"username\":\"${ORG}\",\"full_name\":\"CampusFlow Platform\",\"visibility\":\"public\"}")
    case "${code}" in
        200|201) log "Organisation '${ORG}' created." ;;
        *) log "ERROR: creating organisation failed (HTTP ${code}): $(cat /tmp/gitea-init-body)"; exit 1 ;;
    esac
else
    log "ERROR: unexpected HTTP ${code} while checking organisation '${ORG}'."
    exit 1
fi

# ------------------------------------------------------------------------------
# 4. Repository (+ Actions unit)
# ------------------------------------------------------------------------------
code=$(http_code GET "/api/v1/repos/${ORG}/${REPO}")
if [ "${code}" = "200" ]; then
    log "Repository '${ORG}/${REPO}' exists."
elif [ "${code}" = "404" ]; then
    code=$(http_code POST "/api/v1/orgs/${ORG}/repos" \
        "{\"name\":\"${REPO}\",\"description\":\"CampusFlow CI/CD Pipeline and DAG Source of Truth\",\"private\":false,\"auto_init\":true,\"default_branch\":\"${BRANCH}\",\"readme\":\"Default\"}")
    case "${code}" in
        200|201) log "Repository '${ORG}/${REPO}' created." ;;
        *) log "ERROR: creating repository failed (HTTP ${code}): $(cat /tmp/gitea-init-body)"; exit 1 ;;
    esac
else
    log "ERROR: unexpected HTTP ${code} while checking repository '${ORG}/${REPO}'."
    exit 1
fi

code=$(http_code PATCH "/api/v1/repos/${ORG}/${REPO}" \
    '{"has_actions":true,"has_issues":true,"has_pull_requests":true}')
if [ "${code}" = "200" ]; then
    log "Repository units updated (Actions enabled)."
else
    log "WARNING: could not update repository units (HTTP ${code}) - continuing."
fi

log "Gitea bootstrap completed: ${GITEA_URL}/${ORG}/${REPO}"
