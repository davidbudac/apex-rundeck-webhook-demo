#!/usr/bin/env bash
# Configure Rundeck through its API: project, SSH key, job and the webhook APEX calls.
# Idempotent. Prints the webhook URL to store in APEX (as seen from inside the Docker network).
# Run on the Docker host after `docker compose up -d`.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a

RD="http://${BIND_IP}:4440"
PROJECT=apex-demo
JOB_ID=7c3e2a51-4b8d-4f0e-9a6c-2d1f5e8b9a01
HOOK=apex-trigger
H=(-H "X-Rundeck-Auth-Token: ${RUNDECK_API_TOKEN}" -H "Accept: application/json")

echo "Waiting for Rundeck at $RD ..."
for i in $(seq 1 60); do
  V=$(curl -fs "${H[@]}" "$RD/api/14/system/info" 2>/dev/null \
      | python3 -c 'import sys,json; print(json.load(sys.stdin)["system"]["rundeck"]["apiversion"])' 2>/dev/null) && break
  sleep 5
done
[[ -n "${V:-}" ]] || { echo "Rundeck API not reachable"; exit 1; }
API="$RD/api/$V"
echo "Rundeck API version $V"

# Rundeck only knows a user after their first web login; the webhook runs as admin, so log in once.
jar=$(mktemp); trap 'rm -f "$jar"' EXIT
curl -fsS -o /dev/null -c "$jar" -b "$jar" "$RD/user/login"
curl -fsS -o /dev/null -c "$jar" -b "$jar" -X POST "$RD/j_security_check" \
  --data-urlencode "j_username=admin" --data-urlencode "j_password=${RUNDECK_ADMIN_PWD}"
curl -fsS -o /dev/null -c "$jar" -b "$jar" "$RD/menu/home"

# 1. Project
if curl -fs -o /dev/null "${H[@]}" "$API/project/$PROJECT"; then
  echo "Project $PROJECT exists"
else
  curl -fsS "${H[@]}" -H 'Content-Type: application/json' -X POST "$API/projects" --data @- >/dev/null <<JSON
{ "name": "$PROJECT",
  "description": "Jobs triggered from Oracle APEX",
  "config": {
    "resources.source.1.type": "file",
    "resources.source.1.config.file": "/home/rundeck/resources/apex-demo.yaml",
    "resources.source.1.config.format": "resourceyaml",
    "resources.source.1.config.requireFileExists": "true",
    "resources.source.1.config.writeable": "false",
    "service.NodeExecutor.default.provider": "sshj-ssh",
    "service.FileCopier.default.provider": "sshj-scp"
  } }
JSON
  echo "Created project $PROJECT"
fi

# 2. SSH private key for the target node (PUT replaces, POST creates)
KEY_URL="$API/storage/keys/project/$PROJECT/target.key"
METHOD=POST; curl -fs -o /dev/null "${H[@]}" "$KEY_URL" && METHOD=PUT
curl -fsS "${H[@]}" -H 'Content-Type: application/octet-stream' -X "$METHOD" \
  --data-binary @rundeck/generated/target_key "$KEY_URL" >/dev/null
echo "Stored SSH key (keys/project/$PROJECT/target.key)"

# 3. Job
curl -fsS "${H[@]}" -H 'Content-Type: application/yaml' -X POST \
  "$API/project/$PROJECT/jobs/import?fileformat=yaml&dupeOption=update&uuidOption=preserve" \
  --data-binary @rundeck/apex-request-job.yaml \
  | python3 -c 'import sys,json; r=json.load(sys.stdin); print("Job import: succeeded=%d failed=%d" % (len(r["succeeded"]), len(r["failed"]))); [print(" ", f) for f in r["failed"]]'

# 4. Webhook (Run Job handler): payload fields -> job options
hook_token() {
  curl -fsS "${H[@]}" "$API/project/$PROJECT/webhooks" \
    | python3 -c "import sys,json; print(next((w['authToken'] for w in json.load(sys.stdin) if w['name']=='$HOOK'), ''))"
}
TOKEN=$(hook_token)
if [[ -z "$TOKEN" ]]; then
  curl -fsS "${H[@]}" -H 'Content-Type: application/json' -X POST "$API/project/$PROJECT/webhook" --data @- >/dev/null <<'JSON'
{ "name": "apex-trigger",
  "project": "apex-demo",
  "user": "admin",
  "roles": "admin",
  "enabled": true,
  "eventPlugin": "webhook-run-job",
  "config": {
    "jobId": "7c3e2a51-4b8d-4f0e-9a6c-2d1f5e8b9a01",
    "argString": "-request_id ${data.request_id} -action ${data.action} -env ${data.env} -message \"${data.message}\" -requested_by ${data.requested_by}",
    "nodeFilter": "",
    "asUser": ""
  } }
JSON
  TOKEN=$(hook_token)
  echo "Created webhook $HOOK"
else
  echo "Webhook $HOOK exists"
fi

umask 077
printf 'RUNDECK_API_VERSION=%s\nRUNDECK_WEBHOOK_URL=%s\n' "$V" "http://rundeck:4440/api/$V/webhook/$TOKEN" \
  > rundeck/generated/webhook.env
echo "Webhook URL (secret) saved to rundeck/generated/webhook.env"
