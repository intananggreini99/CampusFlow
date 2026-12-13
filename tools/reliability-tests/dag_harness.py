#!/usr/bin/env python3
"""Run the CampusFlow DAG task callables end-to-end with in-process test doubles.

Stubs: airflow (DAG/operators), boto3/botocore (in-memory S3), confluent_kafka
(Consumer reading the kafka seed JSONL). requests.get/post and the dbt binary are
faked. Everything else (validator, contract, callbacks, webhook models) is the
project's real code.
"""
import json
import os
import sys
import tempfile
import types
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve()
L1 = ROOT / "1. Data Source & Ingestion"
L3 = ROOT / "3. Orchestration & Monitoring"
RESULTS = []


def check(name, cond, info=""):
    RESULTS.append(bool(cond))
    print(("PASS " if cond else "FAIL ") + name + (f"  [{info}]" if (info and not cond) else ""))


# ----------------------------------------------------------------------------- stubs
def make_module(name, **attrs):
    mod = types.ModuleType(name)
    mod.__dict__.update(attrs)
    sys.modules[name] = mod
    return mod


class _Op:
    def __init__(self, task_id, python_callable=None, retries=0, retry_delay=None, execution_timeout=None, **kw):
        self.task_id, self.python_callable = task_id, python_callable
        self.retries, self.retry_delay, self.execution_timeout = retries, retry_delay, execution_timeout
        self.downstream = []
        _DAG.current.tasks.append(self)

    def __rshift__(self, other):
        for o in other if isinstance(other, list) else [other]:
            self.downstream.append(o)
        return other

    def __rrshift__(self, other):
        for o in other if isinstance(other, list) else [other]:
            o.downstream.append(self)
        return self


class _DAG:
    current = None

    def __init__(self, dag_id, default_args=None, **kw):
        self.dag_id, self.default_args, self.kwargs, self.tasks = dag_id, default_args or {}, kw, []

    def __enter__(self):
        _DAG.current = self
        return self

    def __exit__(self, *a):
        _DAG.current = None


make_module("airflow", DAG=_DAG)
make_module("airflow.providers")
make_module("airflow.providers.standard")
make_module("airflow.providers.standard.operators")
make_module("airflow.providers.standard.operators.empty", EmptyOperator=_Op)
make_module("airflow.providers.standard.operators.python", PythonOperator=_Op, BranchPythonOperator=_Op)


class ClientError(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.response = {"Error": {"Code": code}}


class FakeS3:
    buckets = {}
    calls = []

    def head_bucket(self, Bucket):
        FakeS3.calls.append(("head_bucket", Bucket))
        if Bucket not in FakeS3.buckets:
            raise ClientError("404")

    def create_bucket(self, Bucket, **kw):
        FakeS3.calls.append(("create_bucket", Bucket))
        FakeS3.buckets.setdefault(Bucket, {})

    def put_object(self, Bucket, Key, Body, ContentType=None):
        if Bucket not in FakeS3.buckets:
            raise ClientError("NoSuchBucket")
        FakeS3.buckets[Bucket][Key] = Body

    def get_object(self, Bucket, Key):
        import io
        return {"Body": io.BytesIO(FakeS3.buckets[Bucket][Key])}

    def list_objects_v2(self, Bucket, Prefix):
        keys = sorted(k for k in FakeS3.buckets.get(Bucket, {}) if k.startswith(Prefix))
        return {"Contents": [{"Key": k} for k in keys]} if keys else {}


make_module("boto3", client=lambda *a, **k: FakeS3())
make_module("botocore")
make_module("botocore.config", Config=lambda **kw: kw)
make_module("botocore.exceptions", ClientError=ClientError)


class KafkaError:
    _PARTITION_EOF = -191
    UNKNOWN_TOPIC_OR_PART = 3


class _Meta:
    def __init__(self, topics):
        self.brokers = {1: "kafka:29092"}
        self.topics = {t: object() for t in topics}


class Consumer:
    instances = []
    events_file = None
    topic_exists = True

    def __init__(self, conf):
        self.conf, self.closed, self.committed = conf, False, False
        lines = Path(Consumer.events_file).read_text().splitlines() if Consumer.topic_exists else []
        self._q = [l.encode() for l in lines if l.strip()]
        Consumer.instances.append(self)

    def list_topics(self, timeout=None):
        return _Meta(["campusflow.canteen.transactions"] if Consumer.topic_exists else [])

    def subscribe(self, topics):
        self.topics = topics

    def poll(self, timeout=None):
        if not self._q:
            return None
        v = self._q.pop(0)
        return types.SimpleNamespace(error=lambda: None, value=lambda: v)

    def commit(self, asynchronous=True):
        self.committed = True

    def close(self):
        self.closed = True


make_module("confluent_kafka", Consumer=Consumer, KafkaError=KafkaError)

# ----------------------------------------------------------------------------- project imports
sys.path.insert(0, str(L3))
sys.path.insert(0, str(L1))
tmp = Path(tempfile.mkdtemp())
# Dataset A (UAS, SHA-256 locked) is not shipped -> the DAG must fall back to the default CSV.
os.environ["CSV_SEED_PATH"] = str(L1 / "data/batch/canteen_transactions_seed.csv")
os.environ["CSV_FALLBACK_PATH"] = str(L1 / "data/batch/canteen_transactions_default.csv")
os.environ["WAREHOUSE_DB_NAME"] = "warehouse_db"
os.environ["WAREHOUSE_EXP_DB_NAME"] = "warehouse_exp_db"
os.environ["DBT_TARGET_PATH"] = str(tmp / "dbt/target")
os.environ["DBT_LOG_PATH"] = str(tmp / "dbt/logs")
os.environ["AIRFLOW_UI_BASE_URL"] = "http://localhost:8080"
Consumer.events_file = str(L1 / "kafka/seed/kafka_seed_events.jsonl")

import requests  # noqa: E402

from api.app.generator import generate_transactions  # noqa: E402

dag_mod = __import__("dags.campusflow_canteen_e2e_dag", fromlist=["dag"])
from webhook.app.models import AlertPayload  # noqa: E402
from plugins.callbacks import alerts  # noqa: E402

dag = dag_mod.dag
task_map = {t.task_id: t for t in dag.tasks}
check("DAG has 13 tasks", len(task_map) == 13, sorted(task_map))
check("max_active_runs=1", dag.kwargs.get("max_active_runs") == 1)
check("contract timeouts unchanged (spark/dbt 600s, ingest 180s)",
      task_map["run_spark_transformations"].execution_timeout == timedelta(minutes=10)
      and task_map["execute_dbt_models"].execution_timeout == timedelta(minutes=10)
      and task_map["extract_batch_sources"].execution_timeout == timedelta(minutes=3))


class Resp:
    def __init__(self, code, payload):
        self.status_code, self._p = code, payload
        self.text = json.dumps(payload)

    def json(self):
        return self._p


MODE = {"api": "ok"}
POSTS = []


def fake_get(url, timeout=None, **kw):
    if MODE["api"] == "ok":
        data = [t.model_dump(mode="json") for t in generate_transactions(50, "2026-11-21")]
        return Resp(200, {"status": "success", "total_records": 50, "data": data})
    # invalid_schema-like payload: 3 good + many corrupt records
    good = [t.model_dump(mode="json") for t in generate_transactions(3, "2026-11-21")]
    bad = [{"transaction_id": "INVALID_TXN_ID", "timestamp": "NOT_ISO_DATE", "quantity": -5}] * 60
    return Resp(200, {"status": "success", "data": good + bad})


def fake_post(url, json=None, timeout=None, headers=None, **kw):
    POSTS.append((url, json, timeout))
    if url.endswith("/submit"):
        # pretend the runner wrote Delta commits (namespaced paths for experiment runs)
        for k in ("bronze_path", "silver_path"):
            prefix = json[k].split("s3a://campusflow/", 1)[1]
            FakeS3.buckets["campusflow"][f"{prefix}/_delta_log/00000000000000000000.json"] = b"{}"
        return Resp(200, {"status": "SUCCESS", "steps": [{"step": "ingest_to_bronze", "returncode": 0}]})
    if url.endswith("/alert"):
        try:
            AlertPayload(**json)
            return Resp(201, {"status": "received"})
        except Exception as exc:
            return Resp(422, {"detail": str(exc)})
    return Resp(404, {})


requests.get = fake_get
requests.post = fake_post
dag_mod.requests.get = fake_get
dag_mod.requests.post = fake_post

# fake dbt binary
bindir = tmp / "bin"
bindir.mkdir()
DBT_CALLS = tmp / "dbt_calls.log"
(bindir / "dbt").write_text(
    "#!/bin/sh\n"
    f"echo \"$* | db=$WAREHOUSE_DB_NAME\" >> '{DBT_CALLS}'\n"
    "mkdir -p \"$DBT_TARGET_PATH\"\n"
    "printf '{\"results\": [{\"status\": \"success\", \"unique_id\": \"m1\"}, {\"status\": \"pass\", \"unique_id\": \"t1\"}]}' "
    "> \"$DBT_TARGET_PATH/run_results.json\"\n"
    "echo \"fake dbt $1 ok\"\nexit 0\n"
)
(bindir / "dbt").chmod(0o755)
os.environ["PATH"] = f"{bindir}:{os.environ['PATH']}"


class TI:
    def __init__(self):
        self.x = {}

    def xcom_pull(self, task_ids):
        return self.x.get(task_ids)


def run(order, ti, run_id, conf=None):
    ctx = {"ti": ti, "task_instance": ti, "dag": dag, "logical_date": datetime(2026, 11, 21, tzinfo=timezone.utc),
           "dag_run": types.SimpleNamespace(run_id=run_id, conf=conf or {})}
    for tid in order:
        t = task_map[tid]
        if t.python_callable is None:
            continue
        ti.x[tid] = t.python_callable(**ctx)
    return ctx


# ----------------------------------------------------------------------------- Scenario A: happy path
ti = TI()
run(["init_pipeline_run", "extract_batch_sources", "consume_streaming_events", "validate_data_contract"], ti,
    "manual__2026-12-03T08:00:00+00:00")
v = ti.x["validate_data_contract"]
check("bucket auto-created when missing (self-healing)", ("create_bucket", "campusflow") in FakeS3.calls)
check("default CSV used when Dataset A is absent", ti.x["extract_batch_sources"]["csv_records_count"] == 50,
      ti.x["extract_batch_sources"])
check("REST 50 + CSV 50 + Kafka 100 records ingested",
      (v["rest_records_count"], v["csv_records_count"], v["stream_records_count"]) == (50, 50, 100), v)
check("all records valid, status VALID", v["status"] == "VALID" and v["quarantined_records"] == 0, v)
check("Kafka consumer closed and offsets committed", Consumer.instances[-1].closed and Consumer.instances[-1].committed)
branch = task_map["branch_validation_decision"].python_callable(ti=ti)
check("branch -> stage_and_write_raw_data", branch == "stage_and_write_raw_data")
run(["stage_and_write_raw_data", "run_spark_transformations", "execute_dbt_models", "run_data_quality_checks",
     "publish_pipeline_metrics"], ti, "manual__x")
spark_post = [p for p in POSTS if p[0].endswith("/submit")][-1]
check("spark runner called with s3a input path", spark_post[1]["input_path"].startswith("s3a://campusflow/raw/validated/"))
check("spark HTTP timeout below task timeout", isinstance(spark_post[2], tuple) and spark_post[2][1] < 600, spark_post[2])
m = ti.x["publish_pipeline_metrics"]
check("metrics: SUCCESS end-to-end", m["pipeline_result"] == "SUCCESS" and m["dbt_models_status"] == "SUCCESS"
      and m["data_quality_status"] == "PASSED" and m["latest_bronze_commit"].endswith(".json"), m)
check("dbt target dir created outside the dags folder", (tmp / "dbt/target").is_dir())
check("default run uses production warehouse_db (dbt + spark)",
      spark_post[1]["db_name"] == "warehouse_db" and spark_post[1]["reset_staging"] is False
      and all(l.endswith("db=warehouse_db") for l in DBT_CALLS.read_text().splitlines()), DBT_CALLS.read_text())
check("dbt summary read from DBT_TARGET_PATH", m["dbt_test_summary"]["total"] == 2, m.get("dbt_test_summary"))

# ----------------------------------------------------------------------------- Scenario B: invalid data
MODE["api"] = "invalid"
ti2 = TI()
run(["init_pipeline_run", "extract_batch_sources", "consume_streaming_events", "validate_data_contract"], ti2, "manual__bad")
v2 = ti2.x["validate_data_contract"]
check("corrupt batch -> INVALID (error rate > 10%)", v2["status"] == "INVALID" and v2["error_rate_percent"] > 10, v2)
check("quarantine object written", any(k.startswith("quarantine/") for k in FakeS3.buckets["campusflow"]))
check("branch -> reject_invalid_data", task_map["branch_validation_decision"].python_callable(ti=ti2) == "reject_invalid_data")
run(["reject_invalid_data", "send_validation_webhook_alert"], ti2, "manual__bad")
alert_post = [p for p in POSTS if p[0].endswith("/alert")][-1]
check("validation alert accepted by webhook contract (201, not 422)", AlertPayload(**alert_post[1]) is not None)

# ----------------------------------------------------------------------------- Scenario C: Kafka topic missing
MODE["api"] = "ok"
Consumer.topic_exists = False
ti3 = TI()
run(["init_pipeline_run", "extract_batch_sources", "consume_streaming_events"], ti3, "manual__nokafka")
check("missing Kafka topic -> 0 stream records, no crash", ti3.x["consume_streaming_events"]["record_count"] == 0)
check("consumer closed even with empty topic", Consumer.instances[-1].closed)
Consumer.topic_exists = True

# ----------------------------------------------------------------------------- Scenario D: dbt missing
os.environ["PATH"] = os.environ["PATH"].replace(f"{bindir}:", "")
try:
    task_map["execute_dbt_models"].python_callable(ti=TI())
    ok = False
    msg = ""
except RuntimeError as exc:
    ok = "Dockerfile.airflow" in str(exc)
    msg = str(exc)
check("missing dbt -> actionable error message", ok, msg)

os.environ["PATH"] = f"{bindir}:{os.environ['PATH']}"

# ----------------------------------------------------------------------------- Scenario F: UAS experiment run
import csv as _csv  # noqa: E402
import io as _io  # noqa: E402

MODE["api"] = "ok"
exp_rows = [t.model_dump(mode="json") for t in generate_transactions(20, "2026-11-22")]
buf = _io.StringIO()
w = _csv.DictWriter(buf, fieldnames=list(exp_rows[0]))
w.writeheader()
w.writerows(exp_rows)
FakeS3.buckets["campusflow"]["experiments/GRP-01/E0/input.csv"] = buf.getvalue().encode()
DBT_CALLS.write_text("")
conf = {"batch_id": "GRP-01-E0-R1", "output_namespace": "experiments/GRP-01/E0/r1", "experiment_id": "GRP-01-E0",
        "input_path": "experiments/GRP-01/E0/input.csv", "csv_limit": -1, "rest_limit": 0, "kafka_max_records": 0}
ti5 = TI()
run(["init_pipeline_run", "extract_batch_sources", "consume_streaming_events", "validate_data_contract"], ti5,
    "manual__exp", conf)
i5, v5 = ti5.x["init_pipeline_run"], ti5.x["validate_data_contract"]
check("experiment: isolated db warehouse_exp_db + reset", i5["db_name"] == "warehouse_exp_db" and i5["reset_experiment_db"], i5)
check("experiment: only input_path records (REST/Kafka disabled)",
      (v5["rest_records_count"], v5["csv_records_count"], v5["stream_records_count"]) == (0, 20, 0), v5)
check("experiment: raw keys inside namespace", v5["valid_key"].startswith("experiments/GRP-01/E0/r1/raw/validated/"), v5)
run(["stage_and_write_raw_data", "run_spark_transformations", "execute_dbt_models", "run_data_quality_checks",
     "publish_pipeline_metrics"], ti5, "manual__exp", conf)
sp5 = [p for p in POSTS if p[0].endswith("/submit")][-1][1]
check("experiment: spark payload namespaced + exp db + reset_staging",
      sp5["bronze_path"] == "s3a://campusflow/experiments/GRP-01/E0/r1/delta/bronze_canteen_transactions"
      and sp5["db_name"] == "warehouse_exp_db" and sp5["reset_staging"] is True, sp5)
calls = DBT_CALLS.read_text().splitlines()
check("experiment: dbt run --full-refresh and test on warehouse_exp_db",
      len(calls) == 2 and "--full-refresh" in calls[0] and all(c.endswith("db=warehouse_exp_db") for c in calls), calls)
check("experiment: metrics + dbt evidence written to namespace",
      "experiments/GRP-01/E0/r1/metrics/GRP-01-E0-R1_metrics.json" in FakeS3.buckets["campusflow"]
      and "experiments/GRP-01/E0/r1/metrics/GRP-01-E0-R1_dbt_test.json" in FakeS3.buckets["campusflow"])
try:
    run(["init_pipeline_run"], TI(), "manual__guard", {"output_namespace": "x", "db_name": "warehouse_db"})
    guarded = False
except ValueError:
    guarded = True
check("experiment guard: namespace on production warehouse_db refused", guarded)
i6 = run(["init_pipeline_run"], TI(), "manual__prod", {"db_name": "warehouse_db", "reset_experiment_db": True})["ti"]
check("production db never reset", i6.x["init_pipeline_run"]["reset_experiment_db"] is False)

# ----------------------------------------------------------------------------- Scenario E: failure callback payloads
for log_url in ("/dags/campusflow_canteen_e2e_dag/runs/x/tasks/extract?try_number=1", None, "http://localhost:8080/x"):
    ti_obj = types.SimpleNamespace(dag_id="campusflow_canteen_e2e_dag", task_id="extract_batch_sources",
                                   logical_date=None, log_url=log_url)
    payload = alerts.build_alert_payload({"ti": ti_obj, "exception": RuntimeError("boom"),
                                          "logical_date": datetime(2026, 11, 21, tzinfo=timezone.utc)})
    try:
        AlertPayload(**payload)
        accepted = True
    except Exception as exc:
        accepted = False
        payload["err"] = str(exc)
    check(f"failure-callback payload valid for log_url={log_url!r}", accepted, payload)


class Boom:
    dag_id = "d"
    task_id = "t"

    @property
    def log_url(self):
        raise RuntimeError("base_url not configured")


payload = alerts.build_alert_payload({"ti": Boom(), "exception": None})
check("failure-callback survives log_url property error", AlertPayload(**payload) is not None)

print(f"\n{sum(RESULTS)}/{len(RESULTS)} checks passed")
sys.exit(0 if all(RESULTS) else 1)
