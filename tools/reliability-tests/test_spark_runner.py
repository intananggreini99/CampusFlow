#!/usr/bin/env python3
"""Behavioural tests for spark_runner.py using a fake spark-submit binary."""
import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

RUNNER = sys.argv[1]
JOBS_DIR = str(Path(RUNNER).parent)


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def http(method, url, body=None, timeout=60):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def start_runner(tmp, extra_env):
    spark_home = Path(tmp) / "spark"
    (spark_home / "bin").mkdir(parents=True)
    fake = spark_home / "bin" / "spark-submit"
    log = Path(tmp) / "calls.log"
    # Fake spark-submit: logs args, sleeps FAKE_SLEEP, fails when FAKE_FAIL_STEP is in args.
    fake.write_text(
        "#!/bin/sh\n"
        f"echo \"$@\" >> {log}\n"
        "for a in \"$@\"; do case \"$a\" in *runner_warmup.py) sleep ${FAKE_WARMUP_SLEEP:-1}; echo warm; exit 0;; esac; done\n"
        "sleep ${FAKE_SLEEP:-1}\n"
        "if [ -n \"$FAKE_FAIL_STEP\" ]; then for a in \"$@\"; do case \"$a\" in *$FAKE_FAIL_STEP*) echo boom-$FAKE_FAIL_STEP; exit 3;; esac; done; fi\n"
        "echo ok\n"
    )
    fake.chmod(0o755)
    port = free_port()
    env = dict(os.environ, SPARK_HOME=str(spark_home), SPARK_RUNNER_PORT=str(port), SPARK_JOBS_DIR=JOBS_DIR,
               SPARK_RUNNER_HOST="127.0.0.1", **extra_env)
    proc = subprocess.Popen([sys.executable, "-u", RUNNER], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    base = f"http://127.0.0.1:{port}"
    for _ in range(50):
        try:
            if http("GET", base + "/health", timeout=2)[0] == 200:
                break
        except Exception:
            time.sleep(0.1)
    return proc, base, log


def stop(proc):
    proc.terminate()
    try:
        out, _ = proc.communicate(timeout=10)
    except subprocess.TimeoutExpired:
        proc.kill()
        out, _ = proc.communicate()
    return out


results = []


def check(name, cond, info=""):
    results.append((name, bool(cond)))
    print(("PASS " if cond else "FAIL ") + name + (f"  [{info}]" if info and not cond else ""))


with tempfile.TemporaryDirectory() as tmp:
    proc, base, log = start_runner(tmp, {"FAKE_SLEEP": "2", "FAKE_WARMUP_SLEEP": "2"})
    st, body = http("GET", base + "/status")
    check("status endpoint answers during warm-up", st == 200 and json.loads(body)["warmup"]["status"] in ("running", "pending", "ok"), body)
    # Submit while warm-up holds the lock -> waits, then succeeds
    t0 = time.monotonic()
    holder = {}

    def submit(key, payload):
        holder[key] = http("POST", base + "/submit", payload, timeout=120)

    th = threading.Thread(target=submit, args=("a", {"batch_id": "B1", "input_path": "s3a://campusflow/x.json"}))
    th.start()
    time.sleep(0.5)
    # /health must stay responsive while the pipeline runs
    lat = []
    for _ in range(5):
        s = time.monotonic()
        code, hb = http("GET", base + "/health", timeout=3)
        lat.append(time.monotonic() - s)
        time.sleep(0.4)
    check("/health responsive while job runs (<0.5s)", max(lat) < 0.5, f"latencies={lat}")
    check("/health reports busy flag", json.loads(hb).get("busy") is True, hb)
    code, page = http("GET", base + "/")
    check("HTML status page renders", code == 200 and "Spark Job Runner" in page and "<table>" in page, page[:200])
    th.join()
    st, body = holder["a"]
    data = json.loads(body)
    check("pipeline success -> HTTP 200 + 3 steps", st == 200 and data["status"] == "SUCCESS" and len(data["steps"]) == 3, body)
    check("waited for warm-up lock (>= 6s total)", time.monotonic() - t0 >= 6)
    calls = log.read_text().splitlines()
    check("warm-up resolved warehouse packages in local mode", "local[1]" in calls[0] and "postgresql" in calls[0], calls[0])
    check("driver host conf passed for cluster jobs", "spark.driver.host=spark-master" in calls[1], calls[1])
    check("warehouse step has JDBC package + db args, no password",
          "org.postgresql:postgresql" in calls[3] and "--db-user" in calls[3] and "password" not in calls[3].lower(), calls[3])
    # Concurrent submits are serialised
    t0 = time.monotonic()
    th1 = threading.Thread(target=submit, args=("b", {"batch_id": "B2", "input_path": "p"}))
    th2 = threading.Thread(target=submit, args=("c", {"batch_id": "B3", "input_path": "p"}))
    th1.start(); th2.start(); th1.join(); th2.join()
    check("two concurrent submits both succeed (serialised)", holder["b"][0] == 200 and holder["c"][0] == 200)
    check("serialised duration >= 2 x 3 steps x 2s", time.monotonic() - t0 >= 11.5, time.monotonic() - t0)
    # Bad requests
    check("missing fields -> 400", http("POST", base + "/submit", {"batch_id": "x"})[0] == 400)
    req = urllib.request.Request(base + "/submit", data=b"{not json", method="POST")
    try:
        urllib.request.urlopen(req, timeout=5)
        bad = 200
    except urllib.error.HTTPError as e:
        bad = e.code
    check("invalid JSON -> 400", bad == 400)
    check("unknown path -> 404", http("GET", base + "/nope")[0] == 404)
    # Experiment options (UAS): reset on production refused, unsafe values refused, namespaced paths passed on
    st, body = http("POST", base + "/submit", {"batch_id": "E1", "input_path": "p", "reset_staging": True})
    check("reset_staging on production warehouse_db -> 400", st == 400 and "Refusing" in body, body)
    st, body = http("POST", base + "/submit", {"batch_id": "E1", "input_path": "p", "db_name": "x; DROP"})
    check("unsafe db_name -> 400", st == 400, body)
    n_before = len(log.read_text().splitlines())
    st, body = http("POST", base + "/submit", {
        "batch_id": "GRP-01-E0-R1", "input_path": "s3a://campusflow/ns/raw/validated/x.json",
        "bronze_path": "s3a://campusflow/ns/delta/bronze_canteen_transactions",
        "silver_path": "s3a://campusflow/ns/delta/silver_canteen_transactions",
        "db_name": "warehouse_exp_db", "reset_staging": True}, timeout=120)
    new_calls = log.read_text().splitlines()[n_before:]
    check("experiment run -> 200 with exp db in response", st == 200 and json.loads(body)["db_name"] == "warehouse_exp_db", body)
    check("bronze/silver/loader get namespaced paths + exp db + reset + temp suffix",
          "--output-path s3a://campusflow/ns/delta/bronze" in new_calls[0]
          and "--bronze-path s3a://campusflow/ns/delta/bronze" in new_calls[1]
          and "--silver-path s3a://campusflow/ns/delta/silver" in new_calls[2]
          and "--db-name warehouse_exp_db" in new_calls[2] and "--reset-staging" in new_calls[2]
          and "--temp-suffix GRP-01-E0-R1" in new_calls[2], new_calls)
    st, body = http("GET", base + "/status")
    s = json.loads(body)
    check("status counts 4 runs, warm-up ok", s["runs_total"] == 4 and s["warmup"]["status"] == "ok", body)
    out = stop(proc)
    check("graceful shutdown on SIGTERM", "Spark Job Runner stopped." in out, out[-300:])

with tempfile.TemporaryDirectory() as tmp:
    proc, base, log = start_runner(tmp, {"FAKE_SLEEP": "0", "FAKE_FAIL_STEP": "transform_to_silver", "SPARK_RUNNER_WARMUP": "false"})
    st, body = http("POST", base + "/submit", {"batch_id": "B9", "input_path": "p"})
    data = json.loads(body)
    check("failing step -> HTTP 500 with failed_step", st == 500 and data["failed_step"] == "transform_to_silver" and len(data["steps"]) == 2, body)
    check("error tail contains job output", "boom-transform_to_silver" in data["error"], data.get("error"))
    stop(proc)

with tempfile.TemporaryDirectory() as tmp:
    proc, base, log = start_runner(tmp, {"FAKE_SLEEP": "30", "SPARK_STEP_TIMEOUT_SECONDS": "2", "SPARK_RUNNER_WARMUP": "false"})
    t0 = time.monotonic()
    st, body = http("POST", base + "/submit", {"batch_id": "BT", "input_path": "p"})
    data = json.loads(body)
    check("hung step is killed by timeout (~2s) -> 500", st == 500 and time.monotonic() - t0 < 10 and "TIMEOUT" in data["error"], body[:300])
    stop(proc)

with tempfile.TemporaryDirectory() as tmp:
    proc, base, log = start_runner(tmp, {"FAKE_SLEEP": "4", "SPARK_RUNNER_LOCK_WAIT_SECONDS": "1", "SPARK_RUNNER_WARMUP": "false"})
    holder2 = {}
    t1 = threading.Thread(target=lambda: holder2.setdefault("x", http("POST", base + "/submit", {"batch_id": "L1", "input_path": "p"})))
    t1.start(); time.sleep(0.5)
    st, body = http("POST", base + "/submit", {"batch_id": "L2", "input_path": "p"})
    check("second submit gets 409 BUSY after lock wait", st == 409 and json.loads(body)["status"] == "BUSY", body)
    t1.join()
    check("first submit still succeeds", holder2["x"][0] == 200)
    stop(proc)

failed = [n for n, ok in results if not ok]
print(f"\n{len(results) - len(failed)}/{len(results)} checks passed")
sys.exit(1 if failed else 0)
