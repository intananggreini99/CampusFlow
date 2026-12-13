#!/usr/bin/env python3
"""Minimal dbt emulator used to test CampusFlow dbt models against a real PostgreSQL 16.

It renders the project's Jinja SQL (config/ref/source/is_incremental/this),
materializes views and incremental(merge) models the way dbt-postgres does,
and executes the generic tests (unique, not_null, accepted_values, relationships)
declared in schema.yml files.  SQL is executed through the psql CLI.
"""
import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

import jinja2
import yaml


def psql(sql, conn, fetch=False):
    cmd = ["psql", "-X", "-v", "ON_ERROR_STOP=1", "-q", "-h", conn["host"], "-p", str(conn["port"]),
           "-U", conn["user"], "-d", conn["db"]]
    if fetch:
        cmd += ["-tA", "-F", "\t"]
    env = dict(os.environ, PGPASSWORD=conn["password"], PGOPTIONS="-c client_min_messages=warning")
    res = subprocess.run(cmd, input=sql, text=True, capture_output=True, env=env)
    if res.returncode != 0:
        raise RuntimeError(f"SQL failed:\n{sql}\n---\n{res.stderr}")
    if fetch:
        return [line.split("\t") for line in res.stdout.splitlines() if line.strip()]
    return res.stdout


class Model:
    def __init__(self, name, path, default_cfg):
        self.name = name
        self.path = path
        self.raw = path.read_text()
        self.cfg = dict(default_cfg)
        self.refs = set(re.findall(r"ref\(\s*'([^']+)'\s*\)", self.raw))


def relation_exists(conn, schema, name):
    rows = psql(f"select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace "
                f"where n.nspname='{schema}' and c.relname='{name}';", conn, fetch=True)
    return bool(rows)


def columns_of(conn, schema, name):
    rows = psql(f"select column_name from information_schema.columns where table_schema='{schema}' "
                f"and table_name='{name}' order by ordinal_position;", conn, fetch=True)
    return [r[0] for r in rows]


def render(model, models, conn, project_cfg):
    captured = {}

    def config(**kw):
        captured.update(kw)
        return ""

    def schema_for(m):
        return m.cfg.get("schema") or "gold"

    def ref(name):
        m = models[name]
        return f'"{schema_for(m)}"."{name}"'

    def source(src, tbl):
        return f'"{src}"."{tbl}"'

    env = jinja2.Environment(undefined=jinja2.StrictUndefined)
    # first pass: collect config
    env.from_string(model.raw).render(config=config, ref=ref, source=source,
                                      is_incremental=lambda: False, this="X")
    model.cfg.update(captured)
    schema = schema_for(model)
    this = f'"{schema}"."{model.name}"'
    materialized = model.cfg.get("materialized")
    incremental = materialized == "incremental" and relation_exists(conn, schema, model.name)
    sql = env.from_string(model.raw).render(config=lambda **kw: "", ref=ref, source=source,
                                            is_incremental=lambda: incremental, this=this)
    return sql, schema, incremental


def materialize(model, models, conn, project_cfg, log):
    sql, schema, incremental = render(model, models, conn, project_cfg)
    mat = model.cfg.get("materialized")
    target = f'"{schema}"."{model.name}"'
    if mat == "view":
        psql(f"create or replace view {target} as (\n{sql}\n);", conn)
        log(f"  view        {target}")
        return
    if mat != "incremental":
        raise RuntimeError(f"unsupported materialization {mat}")
    if not incremental:
        psql(f"create table {target} as (\n{sql}\n);", conn)
        log(f"  table(full) {target}")
        return
    uk = model.cfg["unique_key"]
    uk = [uk] if isinstance(uk, str) else list(uk)
    excl = set(model.cfg.get("merge_exclude_columns", []))
    dest_cols = columns_of(conn, schema, model.name)
    upd = [c for c in dest_cols if c not in excl]
    on = " and ".join(f"DBT_INTERNAL_SOURCE.{k} = DBT_INTERNAL_DEST.{k}" for k in uk)
    tmp = f"{model.name}__dbt_tmp"
    stmt = (
        f"begin;\n"
        f"create temporary table \"{tmp}\" as (\n{sql}\n);\n"
        f"merge into {target} as DBT_INTERNAL_DEST using \"{tmp}\" as DBT_INTERNAL_SOURCE on ({on})\n"
        f"when matched then update set " + ", ".join(f"{c} = DBT_INTERNAL_SOURCE.{c}" for c in upd) + "\n"
        f"when not matched then insert (" + ", ".join(dest_cols) + ") values ("
        + ", ".join(f"DBT_INTERNAL_SOURCE.{c}" for c in dest_cols) + ");\n"
        f"commit;\n"
    )
    psql(stmt, conn)
    log(f"  merge       {target}")


def toposort(models):
    order, seen = [], set()

    def visit(n):
        if n in seen:
            return
        for r in sorted(models[n].refs):
            visit(r)
        seen.add(n)
        order.append(n)

    for n in sorted(models):
        visit(n)
    return order


def generic_tests(project_dir, models):
    tests = []
    for yml in Path(project_dir, "models").rglob("*.yml"):
        doc = yaml.safe_load(yml.read_text()) or {}
        for src in doc.get("sources", []) or []:
            for t in src.get("tables", []):
                rel = f'"{src.get("schema", src["name"])}"."{t["name"]}"'
                for col in t.get("columns", []):
                    for test in col.get("tests", []) or []:
                        tests.append((rel, col["name"], test))
        for m in doc.get("models", []) or []:
            mdl = models[m["name"]]
            rel = f'"{mdl.cfg.get("schema") or "gold"}"."{m["name"]}"'
            for col in m.get("columns", []):
                for test in col.get("tests", []) or []:
                    tests.append((rel, col["name"], test))
    return tests


def test_sql(rel, col, test, models):
    if test == "unique":
        return f"select count(*) from (select {col} from {rel} where {col} is not null group by {col} having count(*) > 1) x"
    if test == "not_null":
        return f"select count(*) from {rel} where {col} is null"
    if isinstance(test, dict) and "accepted_values" in test:
        vals = ", ".join(f"'{v}'" for v in test["accepted_values"]["values"])
        return f"select count(*) from {rel} where {col} is not null and {col}::text not in ({vals})"
    if isinstance(test, dict) and "relationships" in test:
        to = re.search(r"ref\('([^']+)'\)", test["relationships"]["to"]).group(1)
        to_rel = f'"{models[to].cfg.get("schema") or "gold"}"."{to}"'
        field = test["relationships"]["field"]
        return (f"select count(*) from {rel} c left join {to_rel} p on c.{col} = p.{field} "
                f"where c.{col} is not null and p.{field} is null")
    raise RuntimeError(f"unknown test {test}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--project-dir", required=True)
    ap.add_argument("--action", choices=["run", "test", "build"], default="build")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", default="55432")
    ap.add_argument("--user", default="warehouse_user")
    ap.add_argument("--password", default="warehouse_secret123")
    ap.add_argument("--db", default="warehouse_db")
    a = ap.parse_args()
    conn = dict(host=a.host, port=a.port, user=a.user, password=a.password, db=a.db)
    proj = yaml.safe_load(Path(a.project_dir, "dbt_project.yml").read_text())
    folder_cfg = proj["models"][proj["name"]]
    models = {}
    for f in sorted(Path(a.project_dir, "models").rglob("*.sql")):
        sub = f.parent.name
        cfg = {k.lstrip("+"): v for k, v in (folder_cfg.get(sub) or {}).items()}
        models[f.stem] = Model(f.stem, f, cfg)
    log = print
    if a.action in ("run", "build"):
        print("dbt-lite run:")
        for name in toposort(models):
            materialize(models[name], models, conn, proj, log)
    if a.action in ("test", "build"):
        # make sure configs are loaded
        for name in models:
            render(models[name], models, conn, proj)
        tests = generic_tests(a.project_dir, models)
        failed = 0
        for rel, col, test in tests:
            n = int(psql(test_sql(rel, col, test, models) + ";", conn, fetch=True)[0][0])
            if n:
                failed += 1
                print(f"  FAIL {rel}.{col} {test} -> {n} failing rows")
        print(f"dbt-lite test: {len(tests)} tests, {failed} failed")
        if failed:
            sys.exit(1)


if __name__ == "__main__":
    main()
