# 🎓 CampusFlow — End-to-End Smart Campus Data Platform
> **Mata Kuliah:** Desain & Pemrograman Web (DPW) — Pertemuan 14  
> **Target Project:** `dpw-p14-campusflow`  
> **Arsitektur:** Microservices Containerized Architecture (Docker Compose)  
> **Revisi keandalan:** lihat [`PERBAIKAN-DAN-PENGUJIAN.md`](PERBAIKAN-DAN-PENGUJIAN.md) untuk daftar bug yang diperbaiki dan hasil pengujian.

---

## 📌 1. Deskripsi Platform

**CampusFlow** adalah platform pipeline data kampus yang mengintegrasikan ingestion data transaksi kantin (REST API, CSV batch, Kafka stream), object storage, batch processing Spark + Delta Lake, data warehouse PostgreSQL + dbt, workflow orchestration Airflow, alerting berbasis webhook, serta GitOps CI/CD (Gitea + act_runner).

### Arsitektur Multi-Layer
1. **Layer 1 — Data Source & Ingestion**
   - **Mock REST API (FastAPI):** endpoint transaksi kantin (`http://localhost:8000/docs`).
   - **Apache Kafka (KRaft):** broker streaming tanpa Zookeeper (`localhost:9092`, topic `campusflow.canteen.transactions`). Topic dibuat dan diisi 100 event contoh secara otomatis (`kafka-init`).
2. **Layer 2 — Processing & Storage**
   - **Apache Spark 3.5.1 Standalone:** Master (`http://localhost:8081`), Worker (`http://localhost:8082`), dan **Spark Job Runner** (`http://localhost:5050`) yang dipanggil Airflow.
   - **MinIO:** S3-compatible data lake (`http://localhost:9001`, API `localhost:9000`, bucket `campusflow` dibuat otomatis oleh `minio-init`).
   - **PostgreSQL 16 khusus:** `airflow_db`, `gitea_db`, `warehouse_db` beserta user-nya dibuat otomatis oleh `postgres-init`.
3. **Layer 3 — Orchestration & Monitoring**
   - **Apache Airflow 3.4.0** (image lokal `campusflow-airflow:3.4.0` = Airflow + confluent-kafka + dbt): API Server/UI (`http://localhost:8080`), Scheduler, DAG Processor, Triggerer. DAG utama: `campusflow_canteen_e2e_dag`.
   - **Webhook Receiver (FastAPI):** penerima alert kegagalan (`http://localhost:5001`).
4. **Layer 4 — CI/CD & GitOps**
   - **Gitea 1.24:** Git server (`http://localhost:3000`). Admin, organisasi `campusflow`, dan repo `campusflow-pipeline` dibuat otomatis oleh `gitea-init`.
   - **Gitea act_runner:** runner CI lokal, **terdaftar otomatis** memakai `GITEA_RUNNER_REGISTRATION_TOKEN`.

Total **18 container**: 13 layanan yang terus berjalan + 5 container inisialisasi sekali-jalan (`postgres-init`, `minio-init`, `kafka-init`, `airflow-init`, `gitea-init`) yang **berhenti dengan status `Exited (0)`** setelah selesai — itu normal.

---

## ⚙️ 2. Prasyarat Sistem

- **OS:** Windows 10/11 64-bit (WSL2), Linux, atau macOS.
- **Docker Desktop** terbaru dengan backend **WSL2** dan Docker Compose v2.
- **Resource:** CPU ≥ 4 core, **RAM untuk Docker/WSL2 ≥ 8 GB** (16 GB RAM fisik disarankan), disk kosong ≥ 20 GB.
- **Internet** saat start pertama (mengunduh image ±6–8 GB, membangun image Airflow, dan paket Spark ±300 MB).
- **Port bebas:** `5432, 8080, 3000, 2222, 9000, 9001, 8081, 8082, 7077, 4040, 5050, 8000, 5001, 9092`.  
  `START-CAMPUSFLOW.bat` memeriksa port ini otomatis dan menyebutkan aplikasi yang memakainya (contoh umum: PostgreSQL lokal di 5432).

**Mengatur memori WSL2 (disarankan):** buat file `%USERPROFILE%\.wslconfig` berisi:
```ini
[wsl2]
memory=8GB
processors=4
```
lalu jalankan `wsl --shutdown` di PowerShell dan buka ulang Docker Desktop.

---

## 🚀 3. Menjalankan Platform

### Metode A — One-Click Launcher (direkomendasikan, Windows)
Double-click **`START-CAMPUSFLOW.bat`** (atau jalankan dari terminal). Script akan:
1. Memastikan Docker Engine aktif (mencoba menyalakan Docker Desktop bila belum).
2. Membuat `.env` dari `.env.example` bila belum ada (nilai default lokal sudah siap pakai).
3. Memeriksa konflik port host.
4. Membangun image lokal dan menjalankan semua container (`docker compose up -d --build`).
5. Menjalankan `VERIFY-HEALTH.ps1` (hingga 15 menit) yang memeriksa **setiap container, setiap job inisialisasi, dan setiap Web UI**, lalu mencetak URL + kredensial.

Opsi: `START-CAMPUSFLOW.bat --open` (membuka semua dashboard di browser), `--no-build` (restart cepat), `--no-pause`.

> ⏱️ **Start pertama** biasanya 5–15 menit (unduh image + build). Start berikutnya ±1–3 menit.

### Metode B — Docker Compose manual
```powershell
copy .env.example .env          # hanya sekali
docker compose -p dpw-p14-campusflow up -d --build
powershell -NoProfile -ExecutionPolicy Bypass -File .\VERIFY-HEALTH.ps1
```

---

## 🔑 4. Dashboard, Port, dan Kredensial (default `.env.example`)

| Layanan | URL / Host | Username | Password | Keterangan |
| :--- | :--- | :--- | :--- | :--- |
| **Apache Airflow UI** | [http://localhost:8080](http://localhost:8080) | `admin` | `admin123` | Halaman login aktif (`AIRFLOW__CORE__SIMPLE_AUTH_MANAGER_ALL_ADMINS=false`) |
| **Gitea** | [http://localhost:3000](http://localhost:3000) | `administrator` | `admin123` | `admin` adalah nama terlarang di Gitea; repo `campusflow/campusflow-pipeline` |
| **MinIO Console** | [http://localhost:9001](http://localhost:9001) | `admin` | `admin123` | Bucket `campusflow` |
| **MinIO S3 API** | `http://localhost:9000` | `admin` | `admin123` | Endpoint S3 untuk SDK/CLI |
| **Spark Master UI** | [http://localhost:8081](http://localhost:8081) | – | – | RPC `spark://localhost:7077` |
| **Spark Worker UI** | [http://localhost:8082](http://localhost:8082) | – | – | 1 core / 1 GB |
| **Spark Job Runner** | [http://localhost:5050](http://localhost:5050) | – | – | Halaman status; JSON di `/health`, `/status` |
| **Spark Application UI** | [http://localhost:4040](http://localhost:4040) | – | – | Hanya aktif **selama** job Spark berjalan |
| **Mock REST API** | [http://localhost:8000/docs](http://localhost:8000/docs) | – | – | Swagger UI (`/` diarahkan ke `/docs`) |
| **Webhook Receiver** | [http://localhost:5001](http://localhost:5001) | – | – | Dashboard alert; API `POST /alert`, `GET /alerts` |
| **Kafka (KRaft)** | `localhost:9092` | – | – | PLAINTEXT |
| **PostgreSQL 16 (root)** | `localhost:5432` | `admin` | `admin123` | Superuser; disinkronkan dari `.env` setiap start |

Semua login manusia memakai `admin` / `admin123` (Gitea: `administrator` / `admin123`). Ubah di `.env` lalu jalankan ulang `START-CAMPUSFLOW.bat`; nilai baru juga berlaku pada volume lama.

Akun layanan internal (dipakai antar-container, dibuat/disinkronkan otomatis oleh `postgres-init`; kredensial warehouse dikunci kontrak Layer 2):
- `airflow_db` → `airflow_user` / `rQ5vN8mX2wK9tL4yP7zB1cV6nH3sF0jT`
- `gitea_db` → `gitea_user` / `gitea_secret123`
- `warehouse_db` → `warehouse_user` / `warehouse_secret123` (schema `staging` dan `gold`)
- `warehouse_exp_db` → `warehouse_user` / `warehouse_secret123` (database eksperimen UAS yang terisolasi, struktur sama dengan `warehouse_db`)

> **Inisialisasi otomatis database:** pada volume baru, [`init-databases.sql`](init-databases.sql) membuat user dan database di atas (idempoten). Service `postgres-init` berjalan **setiap start** dan menyelaraskan ulang semua user, password (dari `.env`), database, DDL warehouse, serta `warehouse_exp_db`, juga pada volume lama. `airflow-init` punya *self-healing bootstrap* tambahan untuk `airflow_db` yang tidak pernah memblokir start.

Membuka semua dashboard sekaligus: **`OPEN-DASHBOARDS.bat`**.

---

## 🧪 5. Verifikasi & Pengujian

### 5.1 Verifikasi otomatis
```powershell
VERIFY-HEALTH.bat                       # cek cepat (default 120 detik)
.\VERIFY-HEALTH.ps1 -TimeoutSeconds 900 # tunggu sampai siap (start pertama)
```
Ekspektasi: semua baris `[PASS]` (29 pemeriksaan: container, 5 job inisialisasi, port, 8 Web UI, dan endpoint S3 MinIO) lalu `STATUS: READY`.  
Jika ada yang gagal, script langsung menampilkan 20 baris log terakhir dari container terkait.

### 5.2 Pengujian manual (PowerShell)
> Di Windows PowerShell 5.1, `curl` adalah alias `Invoke-WebRequest`; gunakan **`curl.exe`**.

```powershell
# A. Database
docker exec campusflow-postgres psql -U postgres -c "\l"
docker logs postgres-init

# B. Topic Kafka (harus muncul campusflow.canteen.transactions)
docker exec kafka kafka-topics --bootstrap-server localhost:9092 --list

# C. Bucket MinIO (log harus berakhir "Status: PASSED")
docker logs minio-init

# D. Mock REST API
curl.exe -s "http://localhost:8000/api/v1/transactions?limit=1"

# E. Spark Job Runner
curl.exe -s http://localhost:5050/health

# F. DAG Airflow terdaftar
docker exec airflow-scheduler airflow dags list

# G. Webhook Receiver (HTTP 201, lalu buka http://localhost:5001)
$now  = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
$body = @{ alert_id="ALT-TEST-001"; timestamp=$now; severity="INFO"; dag_id="manual_test";
           task_id="verify"; execution_date=$now; error_message="Verifikasi CampusFlow berhasil";
           log_url="http://localhost:8080" } | ConvertTo-Json
Invoke-RestMethod -Method Post -Uri http://localhost:5001/alert -ContentType "application/json" -Body $body
```

### 5.3 Menjalankan pipeline end-to-end
1. Buka Airflow (http://localhost:8080) → DAG **`campusflow_canteen_e2e_dag`** → tombol **Trigger**.  
   Atau: `docker exec airflow-scheduler airflow dags trigger campusflow_canteen_e2e_dag`
2. Ekspektasi: seluruh task hijau sampai `pipeline_success` (run pertama ±3–8 menit di WSL2).
3. Hasil: MinIO `campusflow/raw/…`, `delta/bronze_…`, `delta/silver_…`; Spark Master UI → *Completed Applications*; tabel `gold.*` di `warehouse_db`; Spark Job Runner (5050) menampilkan status run terakhir.

Contoh query warehouse:
```powershell
docker exec campusflow-postgres psql -U warehouse_user -d warehouse_db -c "SELECT s.canteen_stall_name, a.total_orders, a.gross_revenue FROM gold.agg_daily_stall_revenue a JOIN gold.dim_canteen_stalls s USING (stall_key) ORDER BY a.gross_revenue DESC;"
```

### 5.4 Eksperimen UAS Data Quality (opsional)

Paket `UAS-DATA-QUALITY/` dan mesin eksperimen `experiments/` memakai pipeline yang sama tanpa mengganggu data produksi:
- DAG menerima `dag_run.conf`, misalnya `output_namespace`, `db_name`, `input_path`, `csv_limit`, `rest_limit`, `kafka_max_records`, `max_error_rate_percent`, `batch_id`, dan `experiment_id`. Bila `output_namespace` diisi, semua objek MinIO ditulis di bawah namespace tersebut, dan Spark/dbt memakai `warehouse_exp_db`.
- Pengaman: namespace eksperimen ditolak bila diarahkan ke `warehouse_db`, dan `reset_staging`/`--full-refresh` tidak pernah dijalankan di `warehouse_db`.
- **Dataset A** (`1. Data Source & Ingestion/data/batch/canteen_transactions_seed.csv`, 500 record) kini disertakan dari rilis dosen dan dikunci SHA-256 (`4c76492c…`). Jangan dibuka lalu disimpan ulang dengan Excel/editor. Bila file ini hilang, DAG memakai `canteen_transactions_default.csv`.
- **Baseline `warehouse_db` (238 baris)** dari `init-warehouse-baseline.sql` dimuat otomatis oleh `postgres-init` selama tabel warehouse masih kosong (volume baru maupun lama). `VERIFY-HEALTH` menampilkan baris `Baseline warehouse_db`. Trigger manual DAG pada langkah 5.3 menambah data ke `warehouse_db`; untuk mengembalikannya ke 238 baris jalankan `RESTORE-WAREHOUSE-BASELINE.bat` (ketik `RESTORE`). Volume tidak dihapus dan `warehouse_exp_db` tidak disentuh.
- Mulai dari [`UAS-DATA-QUALITY/START-HERE.md`](UAS-DATA-QUALITY/START-HERE.md), lalu jalankan `uas-preflight.ps1 -CheckDocker` setelah `START-CAMPUSFLOW.bat` selesai.

---

## 🛑 6. Mematikan & Reset

| Aksi | Perintah | Data |
| :--- | :--- | :--- |
| Stop aman | `STOP-CAMPUSFLOW.bat` (atau `-y` tanpa konfirmasi) | **Disimpan** |
| Kembalikan `warehouse_db` ke baseline UAS (238 baris) | `RESTORE-WAREHOUSE-BASELINE.bat` (ketik `RESTORE`) | Hanya isi tabel warehouse `warehouse_db` yang diganti |
| Reset total | `RESET-CAMPUSFLOW.bat` (ketik `RESET`) | **Dihapus semua** |

Gunakan reset hanya bila platform rusak parah. Mengubah password di `.env` **tidak** memerlukan reset: superuser PostgreSQL, akun aplikasi, admin Gitea, dan login Airflow/MinIO disinkronkan setiap start.

---

## 🔁 7. GitDagBundle / GitOps (opsional)

Default: Airflow membaca DAG dari folder `3. Orchestration & Monitoring/dags` yang di-mount → DAG langsung muncul setelah start.  
Mode GitOps (Airflow menarik DAG dari repo Gitea) tersedia lewat file tambahan:
1. Push project ke `http://localhost:3000/campusflow/campusflow-pipeline` (login admin Gitea) sehingga path `3. Orchestration & Monitoring/dags/campusflow_canteen_e2e_dag.py` ada di branch `main`.
2. `docker compose -p dpw-p14-campusflow -f docker-compose.yml -f docker-compose.gitops.yml up -d`

Koneksi Git `conn_gitea_repo` sudah didefinisikan untuk semua container Airflow lewat variabel `AIRFLOW_CONN_CONN_GITEA_REPO` (login `GITEA_ADMIN_USER` / `GITEA_ADMIN_PASSWORD` dari `.env`). Hanya pada mode GitOps `airflow-dag-processor` menunggu Gitea *healthy*. Pada mode default, Airflow tidak bergantung pada Gitea.

Job CI `verify-deployment` di `.gitea/workflows/ci-cd.yaml` hanya lulus pada mode ini.

---

## 🩺 8. Troubleshooting Singkat

| Gejala | Solusi |
| :--- | :--- |
| `port is already allocated` | Hentikan aplikasi yang memakai port (lihat output langkah 3 launcher), lalu jalankan ulang. |
| Container `Exited (137)` / restart terus | Memori WSL2 kurang → atur `.wslconfig` (bagian 2). |
| http://localhost:8080 *refused to connect* | Lihat `docker compose -p dpw-p14-campusflow ps -a`: bila `airflow-init` *Exited (1)*, baca `docker logs airflow-init`. Revisi 2026-12-04 menghapus penyebab utama (chmod di folder Windows). |
| `postgres-init` gagal login | Baca `docker logs campusflow-postgres` (baris `[ensure-superuser]`); superuser disinkronkan otomatis dari `POSTGRES_USER`/`POSTGRES_PASSWORD`. |
| Task `run_spark_transformations` lambat pada run pertama | Paket Spark masih diunduh (lihat http://localhost:5050 → *Package warm-up*). Tunggu `ok`, lalu *Clear/retry* task. |
| `act_runner` tidak terdaftar | Pastikan `GITEA_RUNNER_REGISTRATION_TOKEN` (≥ 32 karakter) sama untuk Gitea & runner; jika volume runner lama: `docker volume rm campusflow_act_runner_data`. |
| Proxy kantor/kampus | Pastikan Docker Desktop → Settings → Resources → Proxies mengecualikan `localhost` dan nama service internal. |

Panduan lengkap: [`Documentation/02-Operations/TROUBLESHOOTING.md`](Documentation/02-Operations/TROUBLESHOOTING.md).

---

## 📁 9. Struktur Direktori

```text
.
├── .env.example                 # Template konfigurasi (default lokal siap pakai)
├── docker-compose.yml           # Spesifikasi Compose utama (18 container)
├── docker-compose.gitops.yml    # Override opsional: Airflow GitDagBundle dari Gitea
├── START-CAMPUSFLOW.bat         # Launcher satu klik
├── STOP-CAMPUSFLOW.bat          # Shutdown aman (volume dipertahankan)
├── RESET-CAMPUSFLOW.bat         # Reset total (hapus volume)
├── RESTORE-WAREHOUSE-BASELINE.bat # Kembalikan warehouse_db ke baseline UAS 238 baris (tanpa hapus volume)
├── VERIFY-HEALTH.bat / .ps1     # Verifikasi container + Web UI
├── OPEN-DASHBOARDS.bat          # Buka semua Web UI di browser
├── PERBAIKAN-DAN-PENGUJIAN.md   # Laporan perbaikan & hasil pengujian
├── init-databases.sql           # Inisialisasi database pada volume baru (idempoten)
├── init-warehouse-baseline.sql  # Baseline resmi warehouse_db (238 baris), dimuat oleh postgres-init
├── platform-init/postgres/      # Bootstrap database (postgres-init, termasuk warehouse_exp_db)
├── 1. Data Source & Ingestion/  # Mock API, Kafka scripts + seed, CSV (Dataset A + default)
├── 2. Processing & Storage/     # Spark jobs + runner, DDL warehouse, dbt (layer 2)
├── 3. Orchestration & Monitoring/ # Airflow DAG, plugins, Dockerfile.airflow, webhook
├── 4. CI-CD & Deployment/       # Gitea init, act_runner config, workflow CI
├── experiments/                 # Mesin eksperimen data quality (fault injection, ground truth, skor)
├── UAS-DATA-QUALITY/            # Paket UAS mahasiswa (panduan, skrip PowerShell, config terkunci)
├── Jurnal/                      # Referensi jurnal
├── tools/reliability-tests/     # Harness pengujian keandalan (Linux/WSL)
├── Documentation/               # Panduan operasional & mahasiswa
└── architecture/                # Kontrak & catatan arsitektur
```

---
*CampusFlow — DPW Pertemuan 14 © 2026. All rights reserved.*
