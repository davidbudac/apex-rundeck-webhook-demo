#!/usr/bin/env python3
"""Click "Run in Rundeck" in the APEX app the way a browser would, then poll the request's status.

Usage (on the Docker host, from the repo root; ./test.sh wraps it):
    python3 scripts/ui-smoke-test.py [action] [env] [message]

Signs in as DEMO, submits page 1 with the RUN button, reads the new request id from the
success message, and polls DEMO_REQUESTS through sqlplus until the request is DONE/FAILED/ERROR.
"""
import html
import http.cookiejar
import json
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def env_file(path):
    vals = {}
    for line in open(path):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            vals[k] = v
    return vals


cfg = env_file(".env")
BASE = f"http://{cfg['BIND_IP']}:8023/ords/"
action, env, message = (sys.argv[1:4] + ["deploy", "test", "Clicked Run in Rundeck from the smoke test"][len(sys.argv) - 1:])[:3]

jar = http.cookiejar.CookieJar()
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))


def get(url):
    try:
        with opener.open(url) as r:
            return r.geturl(), r.read().decode()
    except urllib.error.HTTPError as e:
        sys.exit(f"GET {url} -> HTTP {e.code}")


def hidden(page, name):
    m = re.search(r'<input[^>]*(?:name|id)="%s"[^>]*value="([^"]*)"' % re.escape(name), page)
    if not m:
        m = re.search(r'<input[^>]*value="([^"]*)"[^>]*(?:name|id)="%s"' % re.escape(name), page)
    return html.unescape(m.group(1)) if m else ""


def submit(page_url, page, request, items):
    action_url = html.unescape(re.search(r'<form[^>]*action="([^"]+)"', page).group(1))
    page_items = []
    for name, value in items.items():
        item = {"n": name, "v": value}
        ck = re.search(r'data-for="%s"[^>]*value="([^"]+)"' % re.escape(name), page)
        if ck:
            item["ck"] = html.unescape(ck.group(1))
        page_items.append(item)
    p_json = {
        "pageItems": {
            "itemsToSubmit": page_items,
            "protected": hidden(page, "pPageItemsProtected"),
            "rowVersion": "",
            "formRegionChecksums": [],
        },
        "salt": hidden(page, "pSalt"),
    }
    form = {
        "p_flow_id": hidden(page, "p_flow_id"),
        "p_flow_step_id": hidden(page, "p_flow_step_id"),
        "p_instance": hidden(page, "p_instance"),
        "p_debug": "",
        "p_request": request,
        "p_reload_on_submit": hidden(page, "p_reload_on_submit") or "S",
        "p_page_submission_id": hidden(page, "p_page_submission_id"),
        "p_json": json.dumps(p_json),
    }
    data = urllib.parse.urlencode(form).encode()
    # The page posts to a relative 'wwv_flow.accept?...'; ORDS serves it at /ords/wwv_flow.accept.
    post_url = BASE + action_url
    try:
        origin = "{0.scheme}://{0.netloc}".format(urllib.parse.urlsplit(BASE))
        # APEX answers with JSON (redirect or errors) only for XHR submits, like its own JavaScript sends.
        headers = {"Origin": origin, "Referer": page_url, "X-Requested-With": "XMLHttpRequest",
                   "User-Agent": "apex-rundeck-smoke-test"}
        with opener.open(urllib.request.Request(post_url, data=data, headers=headers)) as r:
            body = r.read().decode()
    except urllib.error.HTTPError as e:
        sys.exit(f"POST {post_url} -> HTTP {e.code}: {e.read().decode()[:300]}")
    # APEX answers a submit with JSON {"redirectURL": ...} or with the re-rendered page.
    try:
        redirect = json.loads(body).get("redirectURL")
        if redirect:
            return get(urllib.parse.urljoin(page_url, redirect))
    except ValueError:
        pass
    return page_url, body


# 1. Sign in
url, page = get(BASE + "r/demo/rundeck-requests/home")
url, page = submit(url, page, "LOGIN", {"P9999_USERNAME": "DEMO", "P9999_PASSWORD": cfg["DEMO_APEX_PWD"], "P9999_REMEMBER": "N"})
if 'id="P1_ACTION"' not in page:
    sys.exit("Sign-in failed; landed on " + url)
print("Signed in, on page:", url.split("?")[0])

# 2. Click "Run in Rundeck"
url, page = submit(url, page, "RUN", {"P1_ACTION": action, "P1_ENV": env, "P1_MESSAGE": message, "P1_REQUEST_ID": ""})
m = re.search(r"Request (\d+) sent to Rundeck", page)
if not m:
    errs = re.findall(r'class="a-Notification-item[^"]*">(.*?)<', page)
    sys.exit("Submit did not report success. Errors: %s" % errs)
req_id = m.group(1)
print(f"APEX says: Request {req_id} sent to Rundeck")
link = re.search(r'<a href="([^"]*/execution/show/\d+)"', html.unescape(page))
print("Report links the Rundeck execution:", link.group(1) if link else "NO LINK FOUND")


# 3. Watch the status change (the report region shows the same columns)
def status():
    sql = f"""set heading off feedback off pagesize 0
select status || '|' || rundeck_execution_id || '|' || detail from demo_requests where id = {int(req_id)};
exit"""
    out = subprocess.run(
        ["docker", "exec", "-i", "apexdb", "sqlplus", "-s", "-L",
         f"demo/\"{cfg['DEMO_SCHEMA_PWD']}\"@//localhost:1521/FREEPDB1"],
        input=sql, capture_output=True, text=True).stdout.strip()
    return out


last = None
for _ in range(60):
    s = status()
    if s != last:
        print(time.strftime("%H:%M:%S"), s)
        last = s
    if s.split("|")[0] in ("DONE", "FAILED", "ERROR"):
        break
    time.sleep(1)

expected = "FAILED" if action == "simulate-failure" else "DONE"
final = (last or "").split("|")[0]
if final == expected:
    print(f"PASS: request {req_id} ended {final}, as expected")
else:
    sys.exit(f"FAIL: request {req_id} ended {final or 'with no status'}, expected {expected}")
