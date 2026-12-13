# CampusFlow — Startup & Initialization Guide

**Project:** CampusFlow — End-to-End Distributed Data Processing Platform  
**Document ID:** OPS-001  
**Version:** 1.1.0 (Consolidated stack, reliability revision)  
**Last Updated:** 2026-12-03

> **Perubahan penting dibanding versi 1.0.0:** platform tidak lagi dinyalakan per-layer.
> Container `warehouse-proxy`, instalasi manual `confluent-kafka`/`dbt` dengan `docker exec`,
> dan `docker exec -d spark-master python3 spark_runner.py` **tidak diperlukan lagi**.
> Menjalankan `warehouse-proxy` justru akan bentrok dengan port 5432 milik PostgreSQL platform.

---

## 1. Prerequisites & Host Readiness

- Windows 10/11 64-bit dengan WSL2, Docker Desktop terbaru (Engine running).
- Alokasi WSL2 ≥ 8 GB RAM (`%USERPROFILE%\.wslconfig` → `[wsl2] memory=8GB`), CPU ≥ 4 core.
- Disk kosong ≥ 20 GB.

```powershell
Get-PSDrive C | Select-Object Used, Free, @{Name="FreeGB";Expression={[math]::round($_.Free/1GB,2)}}
wsl --status
docker version
```

---

## 2. Startup (satu langkah)

```powershell
cd "<folder project Pertemuan 14>"
.\START-CAMPUSFLOW.bat
```

Urutan start yang diatur otomatis oleh `depends_on` di `docker-compose.yml`:

| Urutan | Container | Peran |
| :---: | :--- | :--- |
| 1 | `campusflow-postgres` | PostgreSQL 16; menyinkronkan superuser `admin` dari `.env`, healthy setelah `pg_isready` + sinkronisasi selesai |
| 2 | `postgres-init` | Membuat `airflow_db`, `gitea_db`, `warehouse_db` + user, DDL warehouse, sinkron password (idempoten) |
| 3 | `airflow-init` | `airflow db check` (retry) + `airflow db migrate`; cek dependensi DAG (confluent-kafka, dbt) hanya sebagai peringatan |
| 4 | `airflow-api-server`, `airflow-scheduler`, `airflow-dag-processor`, `airflow-triggerer` | Orkestrasi |
| 1 | `minio` → `minio-init` | Object storage + bucket `campusflow` dan prefix standar |
| 1 | `kafka` → `kafka-init` | Broker KRaft + topic `campusflow.canteen.transactions` (+ 100 event contoh bila kosong) |
| 1 | `spark-master` → `spark-worker` | Cluster Spark + Spark Job Runner (port 5050) yang diawasi supervisor |
| 1 | `mock-rest-api`, `webhook-receiver` | Sumber data REST & penerima alert |
| 3 | `gitea` → `gitea-init`, `act_runner` | Git server, admin/org/repo otomatis, runner terdaftar otomatis |

Spark Job Runner juga melakukan *warm-up* (mengunduh paket Delta/hadoop-aws/JDBC sekali ke volume `campusflow_spark_ivy`). Statusnya terlihat di http://localhost:5050.

---

## 3. Post-Startup Health Verification

`START-CAMPUSFLOW.bat` otomatis menjalankan:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\VERIFY-HEALTH.ps1 -TimeoutSeconds 900
```
yang memeriksa semua container, kelima job inisialisasi (`Exited (0)`), port 5432/9092, dan Web UI berikut dari host:

| Web UI | URL |
| :--- | :--- |
| Airflow | http://localhost:8080 (`admin` / `admin123`) |
| Gitea | http://localhost:3000 (`administrator` / `admin123`) |
| MinIO Console | http://localhost:9001 (`admin` / `admin123`) |
| Spark Master / Worker | http://localhost:8081 / http://localhost:8082 |
| Spark Job Runner | http://localhost:5050 |
| Mock REST API (Swagger) | http://localhost:8000/docs |
| Webhook Receiver | http://localhost:5001 |

Verifikasi DAG secara manual:
```powershell
docker exec airflow-scheduler airflow dags list-import-errors   # ekspektasi: No data found
docker exec airflow-scheduler airflow dags list
```

Platform berada dalam status **READY FOR WORKLOAD EXECUTION** setelah `STATUS: READY`.
