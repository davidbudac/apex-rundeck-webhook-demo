# Oracle APEX → Rundeck webhook demo

Click a button in an Oracle APEX app and a Rundeck job runs in another container. The job reports
back, and the request in APEX goes SUBMITTED → TRIGGERED → RUNNING → DONE (or FAILED).

Everything runs in Docker: one container with Oracle Database Free, APEX and ORDS; one with
Rundeck; and a small `target` container where the job does its work.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/architecture-dark.png">
  <img alt="Architecture: the browser talks to ORDS in the apexdb container. PL/SQL in the database calls the Rundeck webhook, Rundeck runs the job over SSH on the target container, and the target posts the status back to ORDS." src="docs/diagrams/architecture.png">
</picture>

## Set it up

You need Docker with Compose v2, about 6 GB of free RAM, 15 GB of free disk and internet access.
The host also needs `curl`, `python3` and `ssh-keygen`. It has been tested on an x86_64 Linux
Docker host; macOS and arm64 have not been tested.

```bash
git clone https://github.com/davidbudac/apex-rundeck-webhook-demo.git
cd apex-rundeck-webhook-demo
./setup.sh
```

The first run takes 15–20 minutes: it downloads the 6.7 GB database image and installs APEX and
ORDS inside it. Running `./setup.sh` again is safe.

To open the demo from another machine, copy `.env.example` to `.env` and set `BIND_IP` to this
host's IP before running `./setup.sh`. The default, `127.0.0.1`, works only on this machine.

## Logins

These are demo passwords from `.env.example`.

| What | URL | User | Password |
|---|---|---|---|
| The demo app | http://127.0.0.1:8023/ords/r/demo/rundeck-requests/home | `DEMO` | `Welcome2Apex!` |
| APEX App Builder | http://127.0.0.1:8023/ords/apex | workspace `DEMO`, user `DEMO` | `Welcome2Apex!` |
| APEX instance admin | http://127.0.0.1:8023/ords/apex_admin | `ADMIN` | `Oracle4Apex!` |
| Rundeck | http://127.0.0.1:4440 | `admin` | `RundeckDemo1` |
| Target status page | http://127.0.0.1:8283 | | |
| Database (SQL) | `127.0.0.1:8521/FREEPDB1` | `SYS`, `SYSTEM` / schema `DEMO` | `OracleDemo1` / `DemoSchema1` |

## Test it

In the browser:

1. Open the demo app and sign in as `DEMO`.
2. Pick an action and an environment, type a message if you like, and click **Run in Rundeck**.
3. Watch the Requests report: the status goes TRIGGERED → RUNNING → DONE in about 6 seconds.
   The execution number links to the run in Rundeck.
4. Open the target status page: the job has added your request there.
5. Choose the action **Simulate a failure** to see a request end FAILED.

Or from the terminal, which does the same over HTTP:

```bash
./test.sh                     # expects DONE
./test.sh simulate-failure    # expects FAILED
```

## How the call and the callback work

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/sequence-dark.png">
  <img alt="Sequence: the click inserts a row and PL/SQL posts to the Rundeck webhook, which replies with an execution id. The job runs its steps over SSH on the target, which posts RUNNING and then DONE or FAILED back to APEX while the page polls every 3 seconds." src="docs/diagrams/sequence.png">
</picture>

1. **Run in Rundeck** calls `rd_webhook.submit_request` in the database. It saves the request as
   SUBMITTED and POSTs it as JSON to the Rundeck webhook with `APEX_WEB_SERVICE`. The call leaves
   from inside the database, which has a network ACL for `rundeck:4440`.
2. The webhook's Run Job handler turns the JSON fields into options for the job `apex-request` and
   answers at once with the execution id. APEX stores it and marks the request TRIGGERED.
3. The job runs three steps on `target` over SSH. Step 1 reports RUNNING, step 2 does the work and
   updates the status page, step 3 reports DONE. If step 2 fails, the job's error handler reports
   FAILED instead.
4. Each report is a POST from `target` to the ORDS endpoint `/ords/demo/rd/requests/:id/status`.
   It carries a shared secret in a header. The handler checks the secret and updates the row, and
   the report in the app picks it up within 3 seconds.

## Remove it

```bash
./teardown.sh
```

More detail, including what each setup script does and how the database container is built, is in
[docs/details.md](docs/details.md).
