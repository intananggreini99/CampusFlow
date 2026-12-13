# Reliability Test Harnesses (dipakai saat debugging revisi 2026-12-03)

Alat bantu pengujian yang dijalankan di Linux/WSL (bukan bagian dari runtime platform).
Hasil lengkap ada di `PERBAIKAN-DAN-PENGUJIAN.md` bagian 4. Jalankan dari folder root project.

| Skrip | Menguji | Contoh |
| :--- | :--- | :--- |
| `test_spark_runner.py` | Spark Job Runner (health saat job berjalan, lock, timeout, 409, warm-up) dengan `spark-submit` palsu | `python3 tools/reliability-tests/test_spark_runner.py "2. Processing & Storage/spark/jobs/spark_runner.py"` |
| `dag_harness.py` | Seluruh callable DAG end-to-end dengan stub Airflow/boto3/Kafka (jalur valid, invalid, topic hilang, dbt hilang, payload alert, run eksperimen UAS dengan `dag_run.conf`) | `python3 tools/reliability-tests/dag_harness.py .` (butuh `pydantic`, `requests`) |
| `dbt_lite.py` | Model dbt + 57 test generik langsung di PostgreSQL (meniru view & incremental merge dbt) | `python3 tools/reliability-tests/dbt_lite.py --project-dir "3. Orchestration & Monitoring/dags/dbt_campusflow" --host localhost --port 5432` (butuh `jinja2`, `pyyaml`, `psql`) |
| `simulate_warehouse_load.py` | Jalur data ke `staging.stg_canteen_transactions` memakai generator, validator, nama tabel temp, dan SQL UPSERT loader yang asli. `--db warehouse_exp_db --reset-staging` meniru run eksperimen UAS (reset ditolak untuk `warehouse_db`). | `python3 tools/reliability-tests/simulate_warehouse_load.py --project-root . --port 5432` |
| `ps_lint.py` | Lint statis PowerShell 5.1 (kurung/kutip, sintaks PS7, ASCII) | `python3 tools/reliability-tests/ps_lint.py VERIFY-HEALTH.ps1` |
| `test_warehouse_baseline.sh` | Pemuatan baseline `warehouse_db` (238 baris) oleh `postgres-init`: volume baru, isi identik dengan dump dosen, idempoten, data lain tidak ditimpa, `force` tanpa konfirmasi diabaikan, restore, file rusak/hilang (rollback, tidak memblokir start), CRLF, volume gaya rilis dosen. Memakai `busybox sh` bila tersedia (seperti image Alpine) | `bash tools/reliability-tests/test_warehouse_baseline.sh` (PostgreSQL 16 lokal, sebagai root) |
| `test_ensure_superuser.sh` | Sinkronisasi superuser PostgreSQL dari `.env` pada volume lama (butuh PostgreSQL 16 lokal, dijalankan sebagai root) | `bash tools/reliability-tests/test_ensure_superuser.sh platform-init/postgres/ensure-superuser.sh` |

Catatan: `dbt_lite.py` dan `simulate_warehouse_load.py` menulis ke `warehouse_db`; jalankan pada
lingkungan latihan, bukan pada data yang ingin dipertahankan.
