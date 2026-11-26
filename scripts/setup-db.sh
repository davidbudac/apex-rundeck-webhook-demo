#!/usr/bin/env bash
# Create the DEMO schema, APEX workspace, tables, PL/SQL, ORDS callback and config inside apexdb.
# Run on the Docker host after APEX is installed and scripts/setup-rundeck.sh has run. Idempotent.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; . rundeck/generated/webhook.env; set +a

docker exec apexdb grep -q '### APEX INSTALLED ###' /home/oracle/unattended_apex_install.log \
  || { echo "APEX is not installed yet (see /home/oracle/unattended_apex_install.log in apexdb)"; exit 1; }

docker exec -u root apexdb rm -rf /tmp/sql
docker cp sql apexdb:/tmp/sql

echo "== As SYS: schema, network ACL, APEX workspace"
docker exec -i apexdb sqlplus -s -L / as sysdba <<EOF
@/tmp/sql/01_schema_workspace.sql "$DEMO_SCHEMA_PWD" "$DEMO_APEX_PWD"
EOF

echo "== As DEMO: tables, package, ORDS callback, config"
for step in "02_demo_objects.sql" "03_ords_callback.sql" \
            "04_config.sql \"$RUNDECK_WEBHOOK_URL\" \"$CALLBACK_SECRET\" \"http://$BIND_IP:4440\""; do
  docker exec -i apexdb sqlplus -s -L /nolog <<EOF
connect demo/"$DEMO_SCHEMA_PWD"@//localhost:1521/FREEPDB1
@/tmp/sql/$step
EOF
done
docker exec -u root apexdb rm -rf /tmp/sql
echo "Database setup done."
