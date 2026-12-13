#!/usr/bin/env python3
"""
CampusFlow — Spark package cache warm-up (used by spark_runner.py at start-up).

spark-submit resolves every ``--packages`` coordinate into the Ivy cache *before*
this script runs, so the script itself only has to exit successfully. Running it
once at container start means the Airflow DAG never waits for ~300 MB of Delta /
hadoop-aws / JDBC jars to download inside its 10-minute task timeout.
"""

import sys

if __name__ == "__main__":
    print("[runner_warmup] Spark packages resolved into the local Ivy cache.")
    sys.exit(0)
