# CampusFlow — Comprehensive Troubleshooting Guide

**Project:** CampusFlow — End-to-End Distributed Data Processing Platform  
**Document ID:** OPS-003  
**Version:** 1.1.0 (Consolidated stack, reliability revision)  
**Last Updated:** 2026-12-03

---

## 1. Quick Diagnostic Runbook (PowerShell)

```powershell
# 1. Status semua container (termasuk job *-init yang sudah selesai)
docker compose -p dpw-p14-campusflow ps -a

# 2. Verifikasi menyeluruh + log otomatis untuk yang gagal
.\VERIFY-HEALTH.bat

# 3. Log satu container
docker logs --tail 100 <nama-container>

# 4. DAG import errors
docker exec airflow-scheduler airflow dags list-import-errors

# 5. Disk C:
Get-PSDrive C | Select-Object Used, Free
```

---

## 2. Troubleshooting Matrix

| Gejala | Kemungkinan penyebab | Diagnosa | Pemulihan |
|---|---|---|---|
| `Bind for 0.0.0.0:5432 failed: port is already allocated` (atau port lain) | Aplikasi lokal memakai port (PostgreSQL lokal, web server, container lama `warehouse-proxy`) | `.\VERIFY-HEALTH.ps1 -PortCheckOnly` | Hentikan aplikasi tersebut (`services.msc`, `docker rm -f warehouse-proxy`), jalankan ulang launcher |
| http://localhost:8080 *refused to connect* | `airflow-init` gagal sehingga `airflow-api-server` tidak pernah dibuat (sebelum revisi 2026-12-04: `chmod` file password di folder Windows ditolak), atau API server masih start | `docker compose -p dpw-p14-campusflow ps -a`, `docker logs airflow-init`, `docker logs airflow-api-server` | Pakai versi terbaru project; tunggu `airflow-api-server` *healthy* (bisa 1-2 menit); bila `airflow-init` *Exited (1)* baca lognya |
| Login Airflow ditolak | Password berbeda dari `.env` | `docker logs airflow-api-server` (baris `UI login`) | Login `AIRFLOW_ADMIN_USERNAME` / `AIRFLOW_ADMIN_PASSWORD` (default `admin` / `admin123`); setelah mengubah `.env` jalankan `docker compose -p dpw-p14-campusflow up -d` (container dibuat ulang dengan nilai baru) |
| `postgres-init` Exited (1): *cannot log in to PostgreSQL* | Sinkronisasi superuser di container postgres gagal | `docker logs campusflow-postgres` (baris `[ensure-superuser]`), `docker logs postgres-init` | Superuser `POSTGRES_USER`/`POSTGRES_PASSWORD` disinkronkan setiap start lewat socket lokal; bila volume dibuat dengan superuser lain, isi `CF_PREVIOUS_SUPERUSERS` atau `RESET-CAMPUSFLOW.bat` |
| `VERIFY-HEALTH`: `[INFO] Baseline warehouse_db ... bukan 238` atau `gold.fct_canteen_transactions` bukan 238 baris | DAG di-trigger manual tanpa `output_namespace` (menulis ke `warehouse_db`), atau volume sudah berisi data sebelum baseline ada (`postgres-init` tidak menimpa data secara otomatis) | `docker exec campusflow-postgres psql -U warehouse_user -d warehouse_db -t -A -c "SELECT COUNT(*) FROM gold.fct_canteen_transactions;"`, `docker logs postgres-init` (baris `Warehouse baseline`) | `RESTORE-WAREHOUSE-BASELINE.bat` (ketik `RESTORE`): isi tabel warehouse di `warehouse_db` diganti baseline 238 baris dalam satu transaksi; volume dan `warehouse_exp_db` tidak disentuh. Jangan `down -v` |
| Airflow/Gitea tidak start, status *Created* | Menunggu `postgres-init`/`airflow-init` yang gagal | `docker logs postgres-init`, `docker logs airflow-init` | Perbaiki penyebab di log, jalankan ulang launcher |
| `airflow-init` menulis *WARNING: DAG libraries missing* / *dbt not found* | Image Airflow tidak dibangun dari `Dockerfile.airflow` (UI tetap jalan, task DAG gagal) | `docker image ls campusflow-airflow` | `docker compose -p dpw-p14-campusflow build --no-cache airflow-init` lalu start ulang |
| Build image Airflow gagal (`pip`/`uv`) | Koneksi internet/proxy saat build | output `docker compose build` | Ulangi saat koneksi stabil; set proxy di Docker Desktop bila perlu |
| Container `Exited (137)` / restart berulang | OOM: memori WSL2 kurang | `docker inspect <c> --format '{{.State.OOMKilled}}'` | Naikkan `memory` di `.wslconfig` (≥ 8 GB), `wsl --shutdown` |
| `minio` *unhealthy* tetapi console bisa dibuka | Healthcheck image MinIO berbeda versi | `docker inspect minio --format '{{json .State.Health}}'` | Tidak memblokir layanan lain; cek `docker logs minio` dan `docker logs minio-init` |
| `minio-init` Exited (1) | MinIO belum siap ≥ 200 detik / kredensial salah | `docker logs minio-init` | Cek `MINIO_ROOT_USER/PASSWORD`, `docker compose -p dpw-p14-campusflow up -d minio-init`. DAG juga membuat bucket otomatis bila hilang |
| Image MinIO gagal ditarik | MinIO menghentikan image komunitas (Okt 2025) | `docker pull cgr.dev/chainguard/minio:latest` | Set `MINIO_IMAGE` di `.env` ke mirror lain yang berisi `minio` server |
| Task `consume_streaming_events` 0 record | Topic kosong/baru dibuat | `docker logs kafka-init` | Normal; kirim event: `python "1. Data Source & Ingestion/kafka/producer.py" --count 50` (butuh Python + confluent-kafka di host) |
| Task `run_spark_transformations` gagal pada run pertama (timeout) | Paket Spark (~300 MB) masih diunduh | http://localhost:5050 → *Package warm-up* | Tunggu status `ok`, lalu *Clear* task di Airflow |
| `run_spark_transformations` HTTP 500 | Error job Spark (lihat `failed_step` dan `error`) | log task Airflow, `docker logs spark-master` | Perbaiki penyebab; Spark UI http://localhost:8081 → aplikasi terakhir |
| `run_spark_transformations` HTTP 409 BUSY | Pipeline lain masih berjalan | http://localhost:5050 | Tunggu; DAG dibatasi `max_active_runs=1` |
| Task dbt gagal koneksi | Kredensial warehouse tidak sinkron | `docker exec airflow-scheduler env | findstr WAREHOUSE` | Samakan `WAREHOUSE_DB_*` di `.env`, start ulang (postgres-init menyinkronkan password) |
| Webhook tidak menerima alert (HTTP 422) | Payload tidak sesuai kontrak 8 field | http://localhost:5001/docs | Kirim field `alert_id, timestamp, severity, dag_id, task_id, execution_date, error_message, log_url` |
| `act_runner` restart terus / tidak terdaftar | Token tidak sama / volume runner berisi registrasi lama | `docker logs act_runner` | Samakan `GITEA_RUNNER_REGISTRATION_TOKEN` (≥ 32 karakter); `docker compose -p dpw-p14-campusflow rm -sf act_runner` + `docker volume rm campusflow_act_runner_data` lalu start ulang |
| Login Gitea gagal | Password admin di `.env` berubah, atau memakai nama `admin` (dilarang Gitea) | `docker logs gitea-init` | Login `administrator` / `admin123`; `gitea-init` membuat/me-reset admin sesuai `.env` setiap start: jalankan ulang launcher |
| `network ... was found but has incorrect label` | Network lama dari file compose per-layer | `docker network ls` | `docker network rm source-network stream-network storage-network compute-network database-network airflow-network gitops-network` (saat platform mati) |
| Disk penuh di WSL2 | Image/build cache lama | `docker system df` | `docker builder prune -f`, `docker image prune -f` |

---

## 3. Catatan

- Container `postgres-init`, `minio-init`, `kafka-init`, `airflow-init`, `gitea-init` **memang berhenti** setelah selesai (`Exited (0)`).
- Semua job inisialisasi idempoten: aman dijalankan ulang setiap start dan juga memperbaiki volume lama.
- File per-layer `docker-compose.layer*.yml` hanya referensi; jangan dijalankan bersamaan dengan stack root.
