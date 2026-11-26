#!/usr/bin/env bash
# Sign in to the APEX app, click "Run in Rundeck" and follow the request until it is DONE.
#   ./test.sh [action] [env] [message]
#   action: deploy (default) | restart-service | run-backup | simulate-failure   env: dev | test (default) | prod
set -euo pipefail
cd "$(dirname "$0")"
exec python3 scripts/ui-smoke-test.py "$@"
