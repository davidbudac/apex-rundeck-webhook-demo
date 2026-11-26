#!/usr/bin/env bash
# Wait until the first-start installer inside apexdb has installed APEX + ORDS, and ORDS answers.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a

LOG=/home/oracle/unattended_apex_install.log
start=$(date +%s)
elapsed() { echo $(( ($(date +%s) - start) / 60 )); }

if ! docker exec apexdb grep -q '### APEX INSTALLED ###' "$LOG" 2>/dev/null; then
  echo "Installing APEX + ORDS inside apexdb. Follow along with: docker exec apexdb tail -f $LOG"
fi
until docker exec apexdb grep -q '### APEX INSTALLED ###' "$LOG" 2>/dev/null; do
  [ "$(docker inspect -f '{{.State.Running}}' apexdb)" = true ] || { echo "apexdb is not running"; exit 1; }
  if docker exec apexdb grep -q 'DOWNLOAD FAILED' "$LOG" 2>/dev/null; then
    echo "The APEX download failed; see $LOG inside apexdb"; exit 1
  fi
  (( $(elapsed) < 60 )) || { echo "Timed out after 60 minutes"; exit 1; }
  echo "  still installing ($(elapsed) min)"
  sleep 30
done
docker exec apexdb sed -n '/^DB  /,/^JAVA /p' "$LOG"

for i in $(seq 1 60); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' "http://${BIND_IP}:8023/ords/apex")" != 000 ] && { echo "ORDS is up"; exit 0; }
  sleep 5
done
echo "ORDS is not answering on http://${BIND_IP}:8023/ords/apex"; exit 1
