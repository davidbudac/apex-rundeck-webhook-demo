#!/usr/bin/env bash
# Build the whole demo: Oracle Database + APEX + ORDS (apexdb), Rundeck, the target container
# and the APEX app. Safe to re-run: every step skips what already exists.
set -euo pipefail
cd "$(dirname "$0")"

for cmd in docker curl python3 ssh-keygen; do
  command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd"; exit 1; }
done
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 ('docker compose') is required"; exit 1; }

[ -f .env ] || { cp .env.example .env; echo "Created .env from .env.example (demo passwords)"; }
set -a; . ./.env; set +a

step() { printf '\n== %s\n' "$*"; }

step "1/6 Database container: Oracle Database Free + APEX + ORDS (first run ~10 min)"
scripts/create-apexdb.sh
scripts/wait-for-apex.sh

step "2/6 Rundeck config: login, API token, SSH key for the target"
scripts/render-rundeck-config.sh

step "3/6 Rundeck and target containers"
docker compose up -d --build

step "4/6 Rundeck project, job and webhook"
scripts/setup-rundeck.sh

step "5/6 Database: schema, APEX workspace, PL/SQL, ORDS callback endpoint"
scripts/setup-db.sh

step "6/6 APEX app (APEXlang import)"
scripts/import-app.sh

cat <<EOF

Done.
  APEX app   http://${BIND_IP}:8023/ords/r/demo/rundeck-requests/home   user DEMO,  password ${DEMO_APEX_PWD}
  Rundeck    http://${BIND_IP}:4440                                      user admin, password ${RUNDECK_ADMIN_PWD}
  Target     http://${BIND_IP}:8283

Run ./test.sh to click "Run in Rundeck" from the command line.
EOF
