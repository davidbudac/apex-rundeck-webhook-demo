#!/usr/bin/env bash
# Generate Rundeck's login file, static API token file and the SSH key pair for the target node
# into rundeck/generated/ (git-ignored). Run on the Docker host before `docker compose up`.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a

out=rundeck/generated
mkdir -p "$out"

# Rundeck reads these as uid 1000 inside its container.
printf 'admin:%s,user,admin\n' "$RUNDECK_ADMIN_PWD" > "$out/realm.properties"
printf 'admin: %s, admin\n' "$RUNDECK_API_TOKEN" > "$out/tokens.properties"
chmod 644 "$out/realm.properties" "$out/tokens.properties"

if [[ ! -f "$out/target_key" ]]; then
  ssh-keygen -q -t rsa -b 4096 -m PEM -N '' -C rundeck@apex-demo -f "$out/target_key"
fi
chmod 644 "$out/target_key.pub"
echo "Rendered $out/"
