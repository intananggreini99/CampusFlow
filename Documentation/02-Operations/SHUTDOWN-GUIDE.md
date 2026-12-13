# CampusFlow — Graceful Shutdown Guide

**Project:** CampusFlow — End-to-End Distributed Data Processing Platform  
**Document ID:** OPS-002  
**Version:** 1.1.0 (Consolidated stack, reliability revision)  
**Last Updated:** 2026-12-03

---

## 1. Prinsip Keamanan Data

> [!WARNING]
> `docker compose down -v` (dan `RESET-CAMPUSFLOW.bat`) **menghapus permanen** seluruh data PostgreSQL,
> MinIO (Delta Lake), Kafka, Gitea, registrasi act_runner, log Airflow, dan cache paket Spark.

Untuk penghentian sehari-hari selalu gunakan `STOP-CAMPUSFLOW.bat` atau `docker compose down` **tanpa** `-v`.

Volume persisten:
`campusflow_postgres_data`, `campusflow_minio_data`, `campusflow_kafka_data`, `campusflow_gitea_data`,
`campusflow_act_runner_data`, `campusflow_airflow_logs`, `campusflow_spark_ivy`.

---

## 2. Sebelum Mematikan (opsional)

Pastikan tidak ada pipeline yang sedang berjalan:
- Airflow UI (http://localhost:8080) → DAG `campusflow_canteen_e2e_dag` → tidak ada run berstatus *running*.
- Spark Job Runner: `curl.exe -s http://localhost:5050/status` → `"busy": false`.

---

## 3. Shutdown

```powershell
.\STOP-CAMPUSFLOW.bat        # dengan konfirmasi
.\STOP-CAMPUSFLOW.bat -y     # tanpa konfirmasi
```
Setara dengan:
```powershell
docker compose -p dpw-p14-campusflow down --remove-orphans --timeout 60
```
`--timeout 60` memberi Kafka dan PostgreSQL waktu untuk berhenti dengan bersih.

---

## 4. Verifikasi

```powershell
docker ps --filter "label=com.docker.compose.project=dpw-p14-campusflow"   # ekspektasi: kosong
docker volume ls | Select-String -Pattern "campusflow_"                     # volume tetap ada
```

---

## 5. Reset Total (pemulihan)

Gunakan hanya bila platform tidak bisa dipulihkan (mis. `POSTGRES_PASSWORD` di `.env` diubah setelah volume dibuat):
```powershell
.\RESET-CAMPUSFLOW.bat       # mengetik RESET sebagai konfirmasi
.\START-CAMPUSFLOW.bat
```
