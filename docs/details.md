# Details

Background for the [README](../README.md): how each piece is built, where the code is, and what
was learned while building it.

## Versions

`setup.sh` installs the latest Oracle Database Free image, the latest APEX and the latest ORDS and
SQLcl from Oracle's yum repo. On 2026-11-26 that was Oracle AI Database 23.26.4, APEX 26.2.0,
ORDS 26.3.1, SQLcl 26.3.1 and Java 21. Rundeck is pinned to 6.3.0.
The end of the installer log lists what was installed:
`docker exec apexdb tail -20 /home/oracle/unattended_apex_install.log`.

Tested on an x86_64 Linux Docker host. The Oracle image and yum repos also exist for arm64, and
the installer picks the repo for the CPU it runs on, but arm64 has not been tested.

## What `setup.sh` runs

Each script can be run on its own, and each is safe to re-run.

```bash
scripts/create-apexdb.sh          # apexdb container; its first start installs APEX + ORDS
scripts/wait-for-apex.sh          # waits for "### APEX INSTALLED ###" in the installer log
scripts/render-rundeck-config.sh  # Rundeck login, API token and the SSH key pair -> rundeck/generated/
docker compose up -d --build      # rundeck + target
scripts/setup-rundeck.sh          # project, SSH key, job, webhook; saves the webhook URL
scripts/setup-db.sh               # DEMO schema + workspace, network ACL, tables, PL/SQL, ORDS callback
scripts/import-app.sh             # imports the APEXlang app (scripts/import-app.sh validate only checks it)
```

## The database container

It follows Matt Mulvaney's single-container method
([post](https://mattmulvaney.hashnode.dev/single-step-oracle-23c-db-apex-docker-container)):
`docker create` from `container-registry.oracle.com/database/free:latest`, `docker cp` the Pretius
unattended installer in, `docker start`. On first start the installer downloads `apex-latest.zip`,
installs APEX into `FREEPDB1`, installs ORDS from Oracle's yum repo and starts it on port 8080.

`db/unattended_apex_install.sh` is a copy of the Pretius installer with small changes, listed at the
top of the file:

1. Passwords from `.env` instead of hardcoded ones.
2. A wait for `FREEPDB1` to open.
3. SQLcl installed next to ORDS, for APEXlang.
4. The Oracle Linux 9 repo and Java 21. The current image is OL9; the original targeted OL8, and its
   ORDS start script pointed at `/usr/local/bin/ords`, which the OL9 package doesn't create.
5. A version summary at the end of the log.

There is no volume, as in the blog: the database lives inside the container. `docker stop`,
`docker start` and `docker restart` are safe, and ORDS starts again by itself. `docker rm apexdb`
deletes everything. That is why `apexdb` is created by a script and not listed in `compose.yaml`:
`docker compose down` can't delete it.

## The APEX app is APEXlang source

`apex/rundeck-requests/` is the whole app (id 100, workspace `DEMO`) as APEXlang files. It was
started with `apex generate` from SQLcl 26.3.1. The page is `pages/p00001-home.apx`; the two lists of
values are in `shared-components/lovs/`. To change the app, edit the files, then run
`scripts/import-app.sh validate` and `scripts/import-app.sh` (it replaces app 100).

SQLcl runs inside `apexdb`. Its APEXlang compiler needs Java 17 or newer, so the script sets
`JAVA_HOME` to the container's Java 21. The database home's Java 11 fails with
`UnsupportedClassVersionError`.

## Where things live

| Path | What |
|---|---|
| `db/` | Installer for APEX + ORDS inside `apexdb` |
| `sql/` | Schema, workspace, network ACL, `RD_WEBHOOK` package, ORDS callback, config |
| `rundeck/` | Job definition (`apex-request-job.yaml`) and node list (`resources.yaml`) |
| `target/` | Image for the target container: SSH, nginx, `record-request`, `report-status` |
| `apex/` | The APEX app as APEXlang source |
| `scripts/` | The setup steps and the UI smoke test behind `./test.sh` |
| `docs/diagrams/` | The README diagrams: HTML/SVG sources and the PNGs exported from them |

The pieces of the integration:

- `sql/02_demo_objects.sql`: `rd_webhook.submit_request` inserts the row, commits (so Rundeck's
  callbacks can see it), and POSTs JSON to the webhook with `APEX_WEB_SERVICE`. Rundeck answers right
  away with the execution id, which is stored on the row.
- `sql/01_schema_workspace.sql`: the network ACL that lets `DEMO` and the APEX schema connect to
  `rundeck:4440`. The HTTP call runs inside the database, not in the browser or in ORDS.
- `scripts/setup-rundeck.sh`: the webhook uses the Run Job handler; `argString` maps the JSON fields
  onto job options with `${data.<field>}`.
- `rundeck/apex-request-job.yaml`: three steps on `target`: report RUNNING, do the work (with an
  error handler that reports FAILED), report DONE.
- `target/report-status`: the script the job steps call; it POSTs the status to APEX.
- `sql/03_ords_callback.sql`: `POST /ords/demo/rd/requests/:id/status`, checked against a shared
  secret in the `X-Callback-Secret` header.

## Security notes

The passwords in `.env.example` are public demo values. Change them in `.env` before `./setup.sh`
if the ports are reachable by anyone else.

- The web UIs are published only on `BIND_IP` (default `127.0.0.1`). Port 8521 (SQL*Net) is optional.
- The webhook URL contains Rundeck's secret webhook token. It is stored in
  `rundeck/generated/webhook.env` and in the `APP_CONFIG` table, never in the repo.
- The callback endpoint checks the `X-Callback-Secret` header against `APP_CONFIG.CALLBACK_SECRET`.
- Job inputs are validated three times: the APEX page validation, table check constraints, and the
  Rundeck job's option regexes, which keep quotes, `<`, `>` and `&` out of the shell steps.

## Gotchas found while building it

- Rundeck only knows a user after their first web login. Creating a webhook that runs as `admin`
  fails with `Webhook user 'admin' not found` until then, so `setup-rundeck.sh` logs in once with curl.
- Classic report sorting: APEX stores each user's sort choice per region. If the report ever shows
  oldest first for a user, clear it with `apex_util.remove_sort_preferences`.
- In APEXlang the name after `region` is the static ID, but the region's DOM id stays generated
  (`R1234…`). For `apex.region("requests")` in JavaScript, set `advanced { htmlDomId: requests }`.
- Scripted APEX page submits must send `X-Requested-With: XMLHttpRequest`, otherwise APEX just
  re-renders the page (see `scripts/ui-smoke-test.py`).

## Removing it

`./teardown.sh` runs:

```bash
docker compose down -v --remove-orphans   # rundeck + target and their volumes
docker rm -f apexdb                       # the database, APEX and ORDS
docker network rm apexrd
rm -rf rundeck/generated                  # generated login, token and SSH key
```

It keeps the images. To free that space too:

```bash
docker image rm container-registry.oracle.com/database/free:latest rundeck/rundeck:6.3.0 apex-rundeck-webhook-demo/target:local
```
