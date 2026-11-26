#!/usr/bin/env bash
# Validate and import the APEXlang app in apex/rundeck-requests into workspace DEMO (app id 100).
# Run on the Docker host. SQLcl runs inside apexdb on Java 21 (the DB home's Java 11 is too old).
#   scripts/import-app.sh            validate + import
#   scripts/import-app.sh validate   validate only
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a
MODE=${1:-import}

docker exec -u root apexdb rm -rf /tmp/apexapp
docker cp apex apexdb:/tmp/apexapp
docker exec -u root apexdb chown -R oracle:oinstall /tmp/apexapp
JAVA21=$(docker exec apexdb bash -c 'ls -d /usr/lib/jvm/java-21-openjdk-* | head -1')

if [[ "$MODE" == validate ]]; then
  cmd="apex validate -input /tmp/apexapp/rundeck-requests"
else
  cmd="apex import -input /tmp/apexapp/rundeck-requests"
fi

docker exec -i -e JAVA_HOME="$JAVA21" -w /tmp/apexapp apexdb sql -S -L /nolog <<EOF
connect demo/"$DEMO_SCHEMA_PWD"@//localhost:1521/FREEPDB1
$cmd
exit
EOF
