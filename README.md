# Oracle APEX → Rundeck webhook demo

Click a button in an Oracle APEX app and a Rundeck job runs in another container. The job reports
back, and the request in APEX goes SUBMITTED → TRIGGERED → RUNNING → DONE (or FAILED).

Everything runs in Docker: one container with Oracle Database Free, APEX and ORDS; one with
Rundeck; and a small `target` container where the job does its work.

## Set it up

You need Docker with Compose v2, about 6 GB of free RAM, 15 GB of free disk and internet access.
The host also needs `curl`, `python3` and `ssh-keygen`.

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

## Remove it

```bash
./teardown.sh
```

More detail, including what each setup script does and how the database container is built, is in
[docs/details.md](docs/details.md).
