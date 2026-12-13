#!/usr/bin/env python3
"""
CampusFlow — Spark Job Submission Daemon
Lightweight HTTP service running inside the spark-master container.
Allows Airflow (and other platform orchestrators) to trigger real PySpark
Delta Lake transformations without requiring a Docker socket inside Airflow.

Endpoints:
- GET  /         -> Small HTML status page (open http://localhost:5050 in a browser)
- GET  /health   -> Health check (HTTP 200, always answers, also while a job runs)
- GET  /status   -> JSON status (busy flag, warm-up state, last run summary)
- POST /submit   -> Runs ingest_to_bronze, transform_to_silver, and load_silver_to_warehouse
                   Body: {"batch_id": ..., "input_path": ...} plus optional experiment fields
                   bronze_path, silver_path, target_table, db_host, db_name, reset_staging
                   (reset_staging is refused for the production warehouse database).

Reliability notes (changes vs. the original single-threaded daemon):
- Uses ThreadingHTTPServer, so /health keeps answering while Spark jobs run
  (the old HTTPServer blocked every request until a pipeline finished, which made
  the container healthcheck fail during each DAG run).
- Pipelines are serialised with a lock: Bronze/Silver Delta commits and the
  warehouse temp table are not safe for concurrent writers.
- Every spark-submit step has a hard timeout and its process group is killed on expiry.
- An optional background warm-up resolves the Maven packages (Delta, hadoop-aws,
  PostgreSQL JDBC) once into the persistent Ivy cache, so the first DAG run does not
  spend its time budget downloading ~300 MB of jars.
- Secrets are never placed on the spark-submit command line (MinIO credentials are
  read by Spark from AWS_* environment variables, the warehouse password by the job
  itself from WAREHOUSE_DB_PASSWORD).
"""

import html
import json
import logging
import os
import signal
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] [%(levelname)s] [SparkRunner] %(message)s",
    handlers=[logging.StreamHandler(sys.stdout)],
)
logger = logging.getLogger("SparkRunner")

HOST = os.getenv("SPARK_RUNNER_HOST", "0.0.0.0")
PORT = int(os.getenv("SPARK_RUNNER_PORT", "5050"))
SPARK_HOME = os.getenv("SPARK_HOME", "/opt/spark")
SPARK_SUBMIT = os.path.join(SPARK_HOME, "bin", "spark-submit")
JOBS_DIR = os.getenv("SPARK_JOBS_DIR", "/opt/spark/jobs")
SPARK_MASTER_URL = os.getenv("SPARK_MASTER_URL", "spark://spark-master:7077")
SPARK_DRIVER_HOST = os.getenv("SPARK_DRIVER_HOST", "spark-master")
POSTGRES_HOST = os.getenv("WAREHOUSE_DB_HOST", os.getenv("POSTGRES_HOST", "postgres"))
POSTGRES_PORT = os.getenv("WAREHOUSE_DB_PORT", os.getenv("POSTGRES_PORT", "5432"))
WAREHOUSE_DB_NAME = os.getenv("WAREHOUSE_DB_NAME", "warehouse_db")
WAREHOUSE_DB_USER = os.getenv("WAREHOUSE_DB_USER", "warehouse_user")

BASE_PACKAGES = os.getenv(
    "SPARK_BASE_PACKAGES",
    "io.delta:delta-spark_2.12:3.1.0,org.apache.hadoop:hadoop-aws:3.3.4",
)
JDBC_PACKAGE = os.getenv("SPARK_JDBC_PACKAGE", "org.postgresql:postgresql:42.6.0")
WAREHOUSE_PACKAGES = f"{BASE_PACKAGES},{JDBC_PACKAGE}"

STEP_TIMEOUT_SECONDS = int(os.getenv("SPARK_STEP_TIMEOUT_SECONDS", "900"))
LOCK_WAIT_SECONDS = int(os.getenv("SPARK_RUNNER_LOCK_WAIT_SECONDS", "900"))
WARMUP_ENABLED = os.getenv("SPARK_RUNNER_WARMUP", "true").strip().lower() in ("1", "true", "yes", "on")
WARMUP_TIMEOUT_SECONDS = int(os.getenv("SPARK_RUNNER_WARMUP_TIMEOUT_SECONDS", "1800"))
OUTPUT_TAIL_LINES = 25
DEFAULT_BRONZE_PATH = os.getenv("SPARK_BRONZE_PATH", "s3a://campusflow/delta/bronze_canteen_transactions")
DEFAULT_SILVER_PATH = os.getenv("SPARK_SILVER_PATH", "s3a://campusflow/delta/silver_canteen_transactions")
DEFAULT_TARGET_TABLE = "staging.stg_canteen_transactions"
PROTECTED_DATABASES = {"warehouse_db", WAREHOUSE_DB_NAME}

_job_lock = threading.Lock()
_state_lock = threading.Lock()
_state = {
    "started_at": datetime.now(timezone.utc).isoformat(),
    "busy": False,
    "current_activity": None,
    "warmup": {"status": "disabled" if not WARMUP_ENABLED else "pending"},
    "last_run": None,
    "runs_total": 0,
    "runs_failed": 0,
}


def _update_state(**kwargs) -> None:
    with _state_lock:
        _state.update(kwargs)


def _snapshot_state() -> dict:
    with _state_lock:
        return json.loads(json.dumps(_state))


def _tail(text: str, lines: int = OUTPUT_TAIL_LINES) -> str:
    return "\n".join(text.strip().splitlines()[-lines:]) if text else ""


def run_spark_command(cmd_args: list, timeout: int = STEP_TIMEOUT_SECONDS) -> tuple:
    """Execute a spark-submit command, capture output and enforce a timeout."""
    logger.info("Executing: %s", " ".join(cmd_args))
    started = time.monotonic()
    proc = subprocess.Popen(
        cmd_args,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        start_new_session=True,  # own process group -> we can kill the whole JVM tree
    )
    try:
        output, _ = proc.communicate(timeout=timeout)
        returncode = proc.returncode
    except subprocess.TimeoutExpired:
        logger.error("Command exceeded timeout of %ss, killing process group %s", timeout, proc.pid)
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        output, _ = proc.communicate()
        output = (output or "") + f"\n[SparkRunner] TIMEOUT: step killed after {timeout}s"
        returncode = 124
    logger.info("Exit code: %d (%.1fs)", returncode, time.monotonic() - started)
    return returncode, output or ""


def _submit_args(script: str, packages: str, master: str = SPARK_MASTER_URL) -> list:
    args = [SPARK_SUBMIT, "--master", master, "--packages", packages]
    if master.startswith("spark://"):
        # Executors on spark-worker must be able to call back the driver running here.
        args += [
            "--conf", f"spark.driver.host={SPARK_DRIVER_HOST}",
            "--conf", "spark.driver.bindAddress=0.0.0.0",
        ]
    args.append(os.path.join(JOBS_DIR, script))
    return args


def warm_up_package_cache() -> None:
    """Resolve all Maven packages once so later jobs start from the local Ivy cache."""
    if not WARMUP_ENABLED:
        return
    warmup_script = os.path.join(JOBS_DIR, "runner_warmup.py")
    if not os.path.exists(warmup_script):
        _update_state(warmup={"status": "skipped", "reason": f"{warmup_script} not found"})
        return
    with _job_lock:
        _update_state(busy=True, current_activity="warm-up (resolving Spark packages)")
        _update_state(warmup={"status": "running", "started_at": datetime.now(timezone.utc).isoformat()})
        cmd = _submit_args("runner_warmup.py", WAREHOUSE_PACKAGES, master="local[1]")
        rc, out = run_spark_command(cmd, timeout=WARMUP_TIMEOUT_SECONDS)
        status = "ok" if rc == 0 else "failed"
        if rc != 0:
            logger.warning(
                "Package warm-up failed (rc=%s). Jobs will retry the download on demand.\n%s", rc, _tail(out, 30)
            )
        _update_state(
            busy=False,
            current_activity=None,
            warmup={
                "status": status,
                "returncode": rc,
                "finished_at": datetime.now(timezone.utc).isoformat(),
                "output_tail": _tail(out),
            },
        )


def resolve_options(payload: dict) -> dict:
    """Optional per-run settings (used by the UAS experiment runs). Defaults = production paths."""
    opts = {
        "bronze_path": str(payload.get("bronze_path") or DEFAULT_BRONZE_PATH),
        "silver_path": str(payload.get("silver_path") or DEFAULT_SILVER_PATH),
        "target_table": str(payload.get("target_table") or DEFAULT_TARGET_TABLE),
        "db_host": str(payload.get("db_host") or POSTGRES_HOST),
        "db_name": str(payload.get("db_name") or WAREHOUSE_DB_NAME),
        "reset_staging": bool(payload.get("reset_staging", False)),
    }
    # These values end up in SQL identifiers / spark-submit arguments: allow only safe characters.
    allowed = {"target_table": "._", "db_name": "_", "db_host": ".-"}
    for key, extra in allowed.items():
        if not opts[key] or not all(c.isalnum() or c in extra for c in opts[key]):
            raise ValueError(f"Invalid characters in {key}: {opts[key]!r}")
    for key in ("bronze_path", "silver_path"):
        if not opts[key].startswith("s3a://"):
            raise ValueError(f"{key} must start with s3a:// (got {opts[key]!r})")
    return opts


def run_pipeline(batch_id: str, input_path: str, opts: dict = None) -> tuple:
    """Run Bronze -> Silver -> Warehouse. Returns (http_status, response_dict)."""
    opts = opts or resolve_options({})
    steps_executed = []
    warehouse_args = [
        "--silver-path", opts["silver_path"],
        "--target-table", opts["target_table"],
        "--db-host", opts["db_host"],
        "--db-port", str(POSTGRES_PORT),
        "--db-name", opts["db_name"],
        "--db-user", WAREHOUSE_DB_USER,
        "--temp-suffix", batch_id,
    ]
    if opts["reset_staging"]:
        warehouse_args.append("--reset-staging")
    plan = [
        (
            "ingest_to_bronze",
            _submit_args("ingest_to_bronze.py", BASE_PACKAGES)
            + ["--input", input_path, "--batch-id", batch_id, "--output-path", opts["bronze_path"]],
        ),
        (
            "transform_to_silver",
            _submit_args("transform_to_silver.py", BASE_PACKAGES)
            + ["--bronze-path", opts["bronze_path"], "--silver-path", opts["silver_path"]],
        ),
        (
            "load_silver_to_warehouse",
            _submit_args("load_silver_to_warehouse.py", WAREHOUSE_PACKAGES) + warehouse_args,
        ),
    ]
    for step_name, cmd in plan:
        _update_state(current_activity=f"{step_name} (batch {batch_id})")
        rc, out = run_spark_command(cmd)
        steps_executed.append({"step": step_name, "returncode": rc, "output_tail": _tail(out)})
        if rc != 0:
            logger.error("%s failed:\n%s", step_name, out)
            return 500, {
                "status": "FAILED",
                "failed_step": step_name,
                "batch_id": batch_id,
                "error": _tail(out, 80),
                "steps": steps_executed,
            }
    logger.info("All 3 Spark jobs completed successfully for batch_id=%s", batch_id)
    return 200, {
        "status": "SUCCESS",
        "batch_id": batch_id,
        "bronze_path": opts["bronze_path"],
        "silver_path": opts["silver_path"],
        "db_name": opts["db_name"],
        "target_table": opts["target_table"],
        "message": "PySpark Bronze, Silver, and Warehouse loader jobs completed successfully.",
        "steps": steps_executed,
    }


STATUS_PAGE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta http-equiv="refresh" content="10">
<title>CampusFlow Spark Job Runner</title>
<style>
body{{font-family:Segoe UI,Arial,sans-serif;margin:2rem;color:#1f2933;background:#f7f9fb}}
h1{{font-size:1.4rem;margin:0 0 .25rem}} .muted{{color:#52606d}}
table{{border-collapse:collapse;margin-top:1rem;background:#fff}}
td,th{{border:1px solid #d9e2ec;padding:.45rem .7rem;text-align:left;vertical-align:top}}
th{{background:#eef2f7}} code,pre{{font-family:Consolas,monospace;font-size:.85rem}}
pre{{white-space:pre-wrap;max-width:70rem;margin:0}}
.ok{{color:#127a3d;font-weight:600}} .bad{{color:#b42318;font-weight:600}} .busy{{color:#b54708;font-weight:600}}
</style></head><body>
<h1>CampusFlow &mdash; Spark Job Runner</h1>
<div class="muted">Auto-refresh every 10s &middot; JSON: <a href="/status">/status</a> &middot;
<a href="/health">/health</a> &middot; Spark Master UI: <a href="http://localhost:8081">http://localhost:8081</a></div>
<table>
<tr><th>Service</th><td class="ok">running since {started}</td></tr>
<tr><th>Spark master</th><td><code>{master}</code></td></tr>
<tr><th>Current activity</th><td class="{busy_cls}">{activity}</td></tr>
<tr><th>Package warm-up</th><td>{warmup}</td></tr>
<tr><th>Pipelines run / failed</th><td>{runs_total} / {runs_failed}</td></tr>
<tr><th>Last pipeline</th><td>{last_run}</td></tr>
</table>
<p class="muted">Trigger pipelines from Airflow (DAG <code>campusflow_canteen_e2e_dag</code>) or with
<code>POST /submit {{"batch_id": "...", "input_path": "s3a://campusflow/..."}}</code>.</p>
</body></html>"""


def _render_status_page() -> bytes:
    st = _snapshot_state()
    last = st.get("last_run")
    if last:
        cls = "ok" if last.get("status") == "SUCCESS" else "bad"
        steps = "<br>".join(
            f"{html.escape(s['step'])}: rc={s['returncode']}" for s in last.get("steps", [])
        )
        last_html = (
            f"<span class='{cls}'>{html.escape(str(last.get('status')))}</span> &middot; "
            f"batch <code>{html.escape(str(last.get('batch_id')))}</code> &middot; "
            f"{html.escape(str(last.get('finished_at')))} ({last.get('duration_seconds')}s)<br>{steps}"
        )
    else:
        last_html = "<span class='muted'>no pipeline executed yet</span>"
    warm = st.get("warmup", {})
    warm_html = html.escape(str(warm.get("status")))
    if warm.get("output_tail") and warm.get("status") == "failed":
        warm_html += f"<pre>{html.escape(warm['output_tail'])}</pre>"
    page = STATUS_PAGE.format(
        started=html.escape(st["started_at"]),
        master=html.escape(SPARK_MASTER_URL),
        busy_cls="busy" if st.get("busy") else "ok",
        activity=html.escape(st.get("current_activity") or "idle"),
        warmup=warm_html,
        runs_total=st.get("runs_total", 0),
        runs_failed=st.get("runs_failed", 0),
        last_run=last_html,
    )
    return page.encode("utf-8")


class SparkRunnerHandler(BaseHTTPRequestHandler):
    """HTTP Request Handler for Spark Job Execution."""

    server_version = "CampusFlowSparkRunner/2.0"

    def _send_bytes(self, status_code: int, body: bytes, content_type: str):
        self.send_response(status_code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _send_json(self, status_code: int, data: dict):
        self._send_bytes(status_code, json.dumps(data, indent=2).encode("utf-8"), "application/json")

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/health":
            st = _snapshot_state()
            self._send_json(200, {
                "status": "healthy",
                "service": "spark-job-runner",
                "spark_master": SPARK_MASTER_URL,
                "busy": st.get("busy", False),
                "warmup": st.get("warmup", {}).get("status"),
            })
        elif parsed.path == "/status":
            self._send_json(200, _snapshot_state())
        elif parsed.path in ("/", "/index.html"):
            self._send_bytes(200, _render_status_page(), "text/html; charset=utf-8")
        else:
            self._send_json(404, {"error": "Not Found", "path": self.path})

    def do_POST(self):
        parsed = urlparse(self.path)
        if parsed.path != "/submit":
            self._send_json(404, {"error": "Endpoint not found"})
            return

        try:
            content_length = int(self.headers.get("Content-Length", 0) or 0)
        except ValueError:
            content_length = 0
        post_data = self.rfile.read(content_length) if content_length > 0 else b""

        try:
            payload = json.loads(post_data.decode("utf-8")) if post_data else {}
            if not isinstance(payload, dict):
                raise ValueError("JSON body must be an object")
        except Exception as e:
            self._send_json(400, {"error": f"Invalid JSON payload: {e}"})
            return

        batch_id = payload.get("batch_id")
        input_path = payload.get("input_path")

        if not batch_id or not input_path:
            self._send_json(400, {
                "error": "Missing required fields: 'batch_id' and 'input_path' are required",
            })
            return

        try:
            opts = resolve_options(payload)
        except ValueError as exc:
            self._send_json(400, {"error": str(exc)})
            return
        if opts["reset_staging"] and opts["db_name"] in PROTECTED_DATABASES:
            self._send_json(400, {
                "error": f"Refusing reset_staging=true against production database '{opts['db_name']}'",
            })
            return

        logger.info(
            "Received execution request for batch_id=%s, input=%s, bronze=%s, silver=%s, db=%s",
            batch_id, input_path, opts["bronze_path"], opts["silver_path"], opts["db_name"],
        )
        if not _job_lock.acquire(timeout=LOCK_WAIT_SECONDS):
            self._send_json(409, {
                "status": "BUSY",
                "batch_id": batch_id,
                "error": f"Another Spark pipeline is still running (waited {LOCK_WAIT_SECONDS}s).",
                "current_activity": _snapshot_state().get("current_activity"),
            })
            return
        started = time.monotonic()
        try:
            _update_state(busy=True)
            status_code, body = run_pipeline(str(batch_id), str(input_path), opts)
        except Exception as exc:  # never let the daemon thread die silently
            logger.exception("Unexpected runner error")
            status_code, body = 500, {"status": "FAILED", "batch_id": batch_id, "error": str(exc), "steps": []}
        finally:
            duration = round(time.monotonic() - started, 1)
            with _state_lock:
                _state["busy"] = False
                _state["current_activity"] = None
                _state["runs_total"] += 1
                if status_code != 200:
                    _state["runs_failed"] += 1
            _job_lock.release()
        _update_state(last_run={
            "batch_id": batch_id,
            "status": body.get("status"),
            "failed_step": body.get("failed_step"),
            "finished_at": datetime.now(timezone.utc).isoformat(),
            "duration_seconds": duration,
            "steps": [{"step": s["step"], "returncode": s["returncode"]} for s in body.get("steps", [])],
        })
        self._send_json(status_code, body)

    def log_message(self, format, *args):
        # Keep the access log quiet for the very frequent health probes.
        if args and isinstance(args[0], str) and (" /health " in args[0] or args[0].startswith("GET /health")):
            return
        logger.info("%s - - [%s] %s", self.client_address[0], self.log_date_time_string(), format % args)


def main():
    server_address = (HOST, PORT)
    ThreadingHTTPServer.allow_reuse_address = True
    httpd = ThreadingHTTPServer(server_address, SparkRunnerHandler)
    httpd.daemon_threads = True
    logger.info("Starting Spark Job Runner daemon on %s:%d...", HOST, PORT)
    if WARMUP_ENABLED:
        threading.Thread(target=warm_up_package_cache, name="package-warmup", daemon=True).start()

    def _graceful_exit(signum, _frame):
        logger.info("Received signal %s, shutting down.", signum)
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, _graceful_exit)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
        logger.info("Spark Job Runner stopped.")


if __name__ == "__main__":
    main()
