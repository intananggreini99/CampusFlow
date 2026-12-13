# CampusFlow — Student Launcher & Quick Start Guide

**Project:** CampusFlow — End-to-End Distributed Data Processing Platform  
**Target Environment:** Windows 11 / WSL2 / Docker Desktop  
**Target Project:** `dpw-p14-campusflow`  
**Version:** 1.1.0 (Consolidated + reliability revision)

---

## 1. Overview

Seluruh platform berjalan dari **satu project Docker Compose** (`docker-compose.yml`) dan dikendalikan dengan script satu klik:

| Script | Fungsi |
| :--- | :--- |
| `START-CAMPUSFLOW.bat` | Menyalakan Docker Desktop bila perlu, membuat `.env`, cek port, build + start semua container, lalu verifikasi kesehatan & Web UI |
| `VERIFY-HEALTH.bat` / `VERIFY-HEALTH.ps1` | Memeriksa 29 titik: container, job inisialisasi, port, dan setiap Web UI |
| `OPEN-DASHBOARDS.bat` | Membuka semua Web UI di browser default |
| `STOP-CAMPUSFLOW.bat` | Menghentikan semua container, **data tetap aman** |
| `RESTORE-WAREHOUSE-BASELINE.bat` | Mengembalikan isi `warehouse_db` ke baseline UAS resmi (238 baris) dalam satu transaksi, tanpa menghapus volume. Meminta konfirmasi `RESTORE` |
| `RESET-CAMPUSFLOW.bat` | Reset total (menghapus semua volume data) — hanya untuk pemulihan |

Platform terdiri dari **18 container**: 13 layanan permanen + 5 container inisialisasi sekali-jalan (`postgres-init`, `minio-init`, `kafka-init`, `airflow-init`, `gitea-init`). Container inisialisasi berstatus **`Exited (0)`** setelah selesai — itu kondisi normal, bukan error.

---

## 2. Prerequisites

- Windows 10/11 64-bit dengan **WSL2** aktif.
- **Docker Desktop** versi terbaru dalam kondisi *Engine running*.
- RAM fisik 16 GB (alokasikan ≥ 8 GB untuk WSL2 via `%USERPROFILE%\.wslconfig`), CPU ≥ 4 core, disk kosong ≥ 20 GB.
- Koneksi internet saat start pertama (image ±6–8 GB + build image Airflow + paket Spark).

---

## 3. Quick Start

1. Buka **Docker Desktop** (launcher juga akan mencoba membukanya otomatis).
2. **Double-click `START-CAMPUSFLOW.bat`.**
3. Tunggu sampai muncul `STATUS: READY` dan `CAMPUSFLOW IS READY FOR USE!`  
   Start pertama 5–15 menit; selama menunggu, progres ditampilkan seperti:
   ```text
     [  60s] 21/29 OK - menunggu: Airflow API Server, Airflow UI (web UI), Gitea admin/org/repo (gitea-init), ...
   ```
4. Jalankan `OPEN-DASHBOARDS.bat` (atau `START-CAMPUSFLOW.bat --open`).

Dari PowerShell: `.\START-CAMPUSFLOW.bat` (opsi: `--open`, `--no-build`, `--no-pause`).

---

## 4. Akses Dashboard & Kredensial

| Layanan | URL | Kredensial default |
|:---|:---|:---|
| **Apache Airflow** | http://localhost:8080 | `admin` / `admin123` |
| **Gitea** | http://localhost:3000 | `administrator` / `admin123` (`admin` dilarang oleh Gitea) |
| **MinIO Console** | http://localhost:9001 | `admin` / `admin123` |
| **Spark Master** | http://localhost:8081 | – |
| **Spark Worker** | http://localhost:8082 | – |
| **Spark Job Runner** | http://localhost:5050 | – |
| **Mock REST API (Swagger)** | http://localhost:8000/docs | – |
| **Webhook Receiver** | http://localhost:5001 | – |
| **PostgreSQL** | `localhost:5432` | `admin` / `admin123` (superuser) |

---

## 5. Contoh Keluaran Verifikasi

```text
============================================================
 CAMPUSFLOW - STARTUP VERIFICATION
============================================================
[PASS] PostgreSQL (container)                 status=running, health=healthy
[PASS] PostgreSQL port 5432                   open
[PASS] Bootstrap database (postgres-init)     status=exited
[PASS] MinIO (container)                      status=running
[PASS] MinIO S3 API                           HTTP 200
[PASS] MinIO Console (web UI)                 HTTP 200
[PASS] Bucket campusflow (minio-init)         status=exited
[PASS] Kafka broker                           status=running, health=healthy
...
[PASS] Gitea act_runner (registered)          registered
[PASS] Airflow DAG terdaftar                  campusflow_canteen_e2e_dag

STATUS: READY  (412 detik)
```

Jika ada `[FAIL]`, script menampilkan 20 baris log terakhir dari container yang bermasalah.

---

## 6. Menghentikan Platform

Double-click **`STOP-CAMPUSFLOW.bat`** (atau `STOP-CAMPUSFLOW.bat -y`). Volume PostgreSQL, MinIO, Kafka, Gitea, act_runner, log Airflow, dan cache paket Spark **tidak dihapus** dan langsung dipakai lagi pada start berikutnya.

---

## 7. Troubleshooting & FAQ

**Q1: "Docker Engine is not reachable"** — Buka Docker Desktop, tunggu *Engine running* (launcher menunggu hingga 4 menit), jalankan ulang.

**Q2: Port 5432/8080/3000 sudah dipakai** — Launcher menyebut nama prosesnya. Contoh PostgreSQL lokal: `services.msc` → stop service `postgresql-x64-*`.

**Q3: Ada `[FAIL]` saat verifikasi** — Tunggu 1–2 menit lalu jalankan `VERIFY-HEALTH.bat` lagi. Bila tetap gagal:
```powershell
docker compose -p dpw-p14-campusflow ps -a
docker logs <nama-container>
```

**Q4: Container `*-init` berstatus Exited** — Normal bila `Exited (0)`. Bila exit code ≠ 0, lihat `docker logs <nama>-init`.

Panduan lengkap: `Documentation/02-Operations/TROUBLESHOOTING.md`.
