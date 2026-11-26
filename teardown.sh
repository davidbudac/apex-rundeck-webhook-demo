#!/usr/bin/env bash
# Remove everything the demo created: containers, volumes, the network and generated keys.
# The downloaded images are kept (see the message at the end).
set -euo pipefail
cd "$(dirname "$0")"
[ -f .env ] || cp .env.example .env
docker compose down -v --remove-orphans || true
docker rm -f apexdb 2>/dev/null || true
docker network rm apexrd 2>/dev/null || true
rm -rf rundeck/generated
echo "Removed. To free the disk space of the images too:"
echo "  docker image rm container-registry.oracle.com/database/free:latest rundeck/rundeck:6.3.0 apex-rundeck-webhook-demo/target:local"
