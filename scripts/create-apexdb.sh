#!/usr/bin/env bash
# Create and start the apexdb container (Oracle Database Free + APEX + ORDS), following
# Matt Mulvaney's single-container method: docker create -> docker cp the installer -> docker start.
# Safe to re-run: does nothing if apexdb already exists.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a

IMAGE=container-registry.oracle.com/database/free:latest
NET=apexrd

docker network inspect "$NET" >/dev/null 2>&1 || docker network create "$NET"

if docker container inspect apexdb >/dev/null 2>&1; then
  echo "apexdb already exists ($(docker inspect -f '{{.State.Status}}' apexdb)); not touching it."
  exit 0
fi

# No volume, as in the blog: the database lives in the container. Stop/start is safe; docker rm loses it.
docker create -it --name apexdb --hostname apexdb --network "$NET" \
  --restart unless-stopped \
  -p "${BIND_IP}:8521:1521" \
  -p "${BIND_IP}:8023:8080" \
  -e ORACLE_PWD="$ORACLE_PWD" \
  "$IMAGE"

# Passwords for the installer, read and then deleted by unattended_apex_install.sh.
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
printf 'ORACLE_PWD=%s\nAPEX_ADMIN_PWD=%s\n' "$ORACLE_PWD" "$APEX_ADMIN_PWD" > "$tmp/apex_install.env"
chmod 644 "$tmp/apex_install.env"   # docker cp makes it root-owned; the oracle user must be able to read it
docker cp "$tmp/apex_install.env" apexdb:/home/oracle/.apex_install.env

docker cp db/unattended_apex_install.sh apexdb:/home/oracle/unattended_apex_install.sh
docker cp db/00_start_apex_ords_installer.sh apexdb:/opt/oracle/scripts/startup/00_start_apex_ords_installer.sh

docker start apexdb
echo "apexdb started. First start installs APEX + ORDS (about 20-30 min). Follow it with:"
echo "  docker exec apexdb tail -f /home/oracle/unattended_apex_install.log"
echo "Done when the log ends with: ### APEX INSTALLED ###"
