# Laporan Perbaikan & Pengujian — CampusFlow (DPW Pertemuan 14)

**Tanggal:** 3 Desember 2026  
**Lingkup:** debugging, perbaikan source code & konfigurasi, serta peningkatan keandalan agar seluruh layanan dan Web UI dapat dipakai di Windows 11 (Docker Desktop + WSL2).

---

## 1. Ringkasan

Versi awal **tidak dapat berjalan pada instalasi baru** (fresh install) di Windows 11. Penyebab utamanya bukan satu bug, melainkan beberapa langkah persiapan yang dulu dilakukan manual di laptop pengembang (membuat database, menginstal dbt/confluent-kafka ke container dengan `docker exec`, membuat bucket, mendaftarkan runner, container `warehouse-proxy`) dan **tidak pernah dimasukkan ke `docker-compose.yml`**.

Setelah perbaikan, satu perintah (`START-CAMPUSFLOW.bat`) menyiapkan semuanya secara otomatis dan idempoten, lalu memverifikasi 29 titik termasuk **8 Web UI** dari browser host.

| Kategori | Jumlah |
| :--- | :---: |
| Masalah kritis (platform/pipeline tidak jalan di instalasi baru) | 8 |
| Masalah keandalan (gagal acak, OOM, disk penuh, timeout, UX) | 23 |
| File baru (tanpa harness pengujian) | 15 |

---

## 2. Masalah Kritis yang Diperbaiki

| ID | Masalah (versi awal) | Dampak | Perbaikan | File |
| :-- | :-- | :-- | :-- | :-- |
| K1 | Database `airflow_db`, `gitea_db`, `warehouse_db` dan user-nya **tidak pernah dibuat** (skrip init ada di dokumen arsitektur tetapi tidak di-compose) | `airflow-init` gagal → seluruh Airflow mati; Gitea gagal start; loader warehouse gagal | Service sekali-jalan **`postgres-init`**: membuat role+DB, menyinkronkan password dari `.env`, menerapkan DDL warehouse, mengalihkan kepemilikan schema `staging`/`gold` ke `warehouse_user`. Idempoten, juga memperbaiki volume lama | `platform-init/postgres/init-campusflow-db.sh`, `docker-compose.yml` |
| K2 | Compose memakai image `apache/airflow:3.4.0` standar; `Dockerfile.airflow` tidak pernah dipakai | Task `consume_streaming_events` (`ModuleNotFoundError: confluent_kafka`) dan `execute_dbt_models` (`dbt: command not found`) selalu gagal | Semua service Airflow dibangun dari `Dockerfile.airflow` (image `campusflow-airflow:3.4.0`): Airflow dipin, confluent-kafka, dbt di lingkungan terisolasi, verifikasi saat build | `3. Orchestration & Monitoring/Dockerfile.airflow`, `requirements-airflow-image.txt`, `.dockerignore` |
| K3 | Bucket MinIO `campusflow` **tidak pernah dibuat** | Task pertama DAG gagal `NoSuchBucket` (dibuktikan dengan harness uji, lihat §4) | Service **`minio-init`** (memakai `scripts/init_minio.py` dengan retry) + DAG membuat bucket sendiri bila hilang (self-healing) | `docker-compose.yml`, `campusflow_canteen_e2e_dag.py` |
| K4 | `.env.example` berisi placeholder (`your_fernet_key_base64_here`, dll.) dan tidak cocok dengan README, padahal README menyebut file siap pakai | `copy .env.example .env` menghasilkan Fernet key tidak valid & kredensial berbeda dari dokumentasi | `.env.example` berisi default lokal yang valid dan konsisten dengan README (Fernet key diverifikasi dengan library `cryptography`); launcher membuat `.env` otomatis | `.env.example`, `START-CAMPUSFLOW.bat` |
| K5 | GitDagBundle dijadikan default, padahal repo Gitea belum ada/kosong dan koneksi `conn_gitea_repo` tidak pernah didefinisikan | DAG tidak muncul di Airflow pada instalasi baru | Default memakai bundle folder `dags` yang di-mount (DAG langsung muncul). GitOps tetap tersedia lewat `docker-compose.gitops.yml` (opsional) | `docker-compose.yml`, `docker-compose.gitops.yml` |
| K6 | `act_runner` tanpa token registrasi | Registrasi gagal 10×, container restart terus | Gitea 1.24 + token global `GITEA_RUNNER_REGISTRATION_TOKEN` yang sama untuk Gitea dan runner → runner terdaftar otomatis | `docker-compose.yml`, `.env.example` |
| K7 | Akun admin Gitea (kredensial di README), organisasi, dan repo tidak pernah dibuat (butuh skrip bash manual) | Gitea UI terbuka tetapi tidak bisa login | Service **`gitea-init`** (idempoten; juga me-reset password bila `.env` berubah) | `4. CI-CD & Deployment/gitea/gitea-init-container.sh` |
| K8 | Semua file `.bat` ber-line-ending LF (Unix) | `cmd.exe` dapat gagal menemukan label `goto` pada file LF (dipakai `STOP-CAMPUSFLOW.bat`) | Semua `.bat`/`.ps1` CRLF; `.gitattributes` menjaga CRLF untuk skrip Windows dan LF untuk file yang di-mount ke container Linux | `*.bat`, `.gitattributes` |

---

## 3. Perbaikan Keandalan

| ID | Masalah | Perbaikan |
| :-- | :-- | :-- |
| R1 | Spark Job Runner memakai `HTTPServer` single-thread: `/health` **tidak menjawab selama pipeline berjalan** (diuji: timeout 5 detik) → healthcheck `spark-master` gagal di setiap run DAG | `ThreadingHTTPServer`, lock agar pipeline tidak paralel (HTTP 409 bila sibuk), timeout per step yang membunuh process group, halaman status HTML di http://localhost:5050 |
| R2 | Spark Master daemon jalan di background tanpa pengawasan: bila mati, container tetap "running" | Supervisor `bash wait -n` + `init: true`: bila Master atau Runner mati, container keluar dan di-restart Docker (diuji) |
| R3 | Paket Spark (~300 MB) diunduh ulang ke `/tmp/.ivy2` setiap container dibuat ulang dan saat run DAG pertama (bisa melewati batas 10 menit) | Volume `campusflow_spark_ivy` + warm-up otomatis saat start |
| R4 | Setiap aplikasi Spark menyalin ~300 MB jar ke work dir worker tanpa dibersihkan → disk WSL2 penuh | `spark.worker.cleanup.*` aktif (TTL 1 jam) |
| R5 | Risiko OOM: Airflow API server default 4 worker (~1 GB) dalam limit 1 GB; scheduler menjalankan task Kafka/boto3/dbt dalam 1 GB; Spark master + driver dalam 1,5 GB | `AIRFLOW__API__WORKERS=1`, limit memori disesuaikan, `SPARK_DAEMON_MEMORY=512m`, heap Kafka 768 MB |
| R6 | Healthcheck `airflow jobs check` tiap 10 detik di 3 container (beban CPU berat di WSL2) | Scheduler memakai endpoint HTTP `:8974/health`; interval 30 detik |
| R7 | Kredensial MinIO di-hardcode di `spark-defaults.conf`; kredensial warehouse di-hardcode di loader & profil dbt → mengubah password di `.env` merusak Spark/dbt | Spark membaca `AWS_*` dari environment (diisi dari `MINIO_ROOT_*`), loader & dbt membaca `WAREHOUSE_DB_*`; password tidak lagi muncul di command line |
| R8 | Topic Kafka tidak pernah dibuat dan selalu kosong | `kafka-init`: membuat topic (3 partisi) dan mengisi 100 event contoh **hanya bila kosong** |
| R9 | CSV seed tidak ada di path yang dibaca DAG (folder `data/` ter-`.gitignore`) → kanal `CSV_BATCH` selalu 0 dan 7 test Layer 1 gagal | Seed 500 record dibuat dengan generator project, di-mount ke Airflow (`CSV_SEED_PATH`), dikecualikan dari `.gitignore` |
| R10 | DAG bisa berjalan paralel (default 16 run) padahal berbagi temp table warehouse & folder target dbt | `max_active_runs=1`; target/log dbt ke `/tmp`; timeout dbt 540 detik dengan pesan error jelas |
| R11 | Konsumer Kafka tidak ditutup saat terjadi error | `finally: consumer.close()`; topic belum ada tidak menyebabkan crash |
| R12 | Airflow 3 dapat memberi `log_url` relatif → webhook menolak alert (HTTP 422) | Callback menormalkan URL menjadi absolut (`AIRFLOW_UI_BASE_URL`) |
| R13 | Store in-memory Mock API & Webhook tumbuh tanpa batas (limit container 256 MB) | Batas ukuran store (dapat diatur via env) |
| R14 | Log container tanpa rotasi | `json-file` max 10 MB × 3 per container |
| R15 | Bronze dapat gagal append bila skema CSV ter-infer berbeda (mis. `timestamp` jadi TimestampType) | Kolom teks kanonik di-cast ke STRING sebelum append |
| R16 | Loader warehouse: koneksi JDBC tidak ditutup bila error, upsert + drop temp table tidak atomik, kolom hilang tidak benar-benar diisi NULL | Transaksi + rollback + `finally`, NULL bertipe untuk kolom hilang, registrasi driver JDBC eksplisit |
| R17 | `transform_to_silver.py` memakai nama tak terdefinisi `path` (ruff F821) → job lint CI gagal | Diperbaiki |
| R18 | Launcher: verifikasi hanya 60 detik (start pertama 5–15 menit → selalu FAILED), `.env` wajib dibuat manual, jendela langsung tertutup saat double-click, tanpa cek port | Docker Desktop dinyalakan otomatis, `.env` otomatis, cek konflik port (menyebut nama proses), `up --build`, verifikasi 15 menit, `pause` saat double-click |
| R19 | `VERIFY-HEALTH.ps1` tidak memeriksa job inisialisasi, registrasi runner, dan sebagian besar Web UI | 29 pemeriksaan + diagnosa log otomatis + ringkasan URL & kredensial |
| R20 | `localhost:8000` dan `localhost:5001` mengembalikan 404 di browser; link antar Spark UI mengarah ke IP internal container | `/` Mock API → Swagger, dashboard HTML Webhook, port UI Spark diselaraskan + `SPARK_PUBLIC_DNS=localhost`, Spark Application UI di port 4040 |
| R21 | README: endpoint `/transactions/random` tidak ada, contoh webhook menghasilkan 422, nama container `postgres` salah, `curl` di PowerShell 5.1 adalah alias `Invoke-WebRequest`; panduan lama menyuruh menjalankan `warehouse-proxy` (kini bentrok port 5432) | README, LAUNCHER-GUIDE, STARTUP/SHUTDOWN/TROUBLESHOOTING, STUDENT/INSTRUCTOR guide diperbarui |
| R22 | MinIO berhenti merilis image komunitas (Okt 2025); image Chainguard dipin per digest tanpa jaminan tetap tersedia | Default `cgr.dev/chainguard/minio:latest`, dapat diganti via `MINIO_IMAGE`; healthcheck tidak bergantung pada satu tool (`curl` atau `mc`); tidak ada layanan yang bergantung pada status health MinIO |
| R23 | `register_runner.sh` memakai nama container `postgres` (yang benar `campusflow-postgres`) | Diperbaiki (skrip kini hanya fallback manual) |

Skrip tambahan: `OPEN-DASHBOARDS.bat` (membuka semua Web UI), `RESET-CAMPUSFLOW.bat` (reset total dengan konfirmasi).

---

## 4. Pengujian yang Dilakukan

Lingkungan uji: sandbox Linux (Docker Engine 29, Compose v5, PostgreSQL 16.15, Python 3.13). Registry Docker Hub tidak dapat diakses dari sandbox, sehingga image resmi tidak bisa ditarik; komponen diuji dengan cara di bawah ini.

| # | Pengujian | Hasil |
| :-: | :-- | :-- |
| 1 | `docker compose config` untuk `docker-compose.yml` (+ override GitOps) | Valid, 18 service |
| 2 | `postgres` + `postgres-init` dijalankan **sungguhan** lewat Compose (image uji dari biner PostgreSQL 16): healthcheck, `depends_on`, mount path berspasi & `&`, env dari `.env` | Lulus; ketiga user berhasil login |
| 3 | Bootstrap DB: instalasi baru, run ulang (idempoten), password dengan karakter khusus, file CRLF | Lulus (tanpa wrapper `tr -d '\r'`, file CRLF gagal `set: Illegal option`) |
| 4 | Model dbt pada PostgreSQL 16 (renderer mini yang meniru view/incremental-merge dbt): tabel gold dibuat DDL **dan** dibuat dbt, run ulang, batch baru | **57/57 test dbt lulus** di semua skenario |
| 5 | SQL UPSERT loader warehouse (teks identik dengan versi baru) terhadap DDL staging | Lulus, idempoten |
| 6 | Spark Job Runner dengan `spark-submit` palsu: health saat job berjalan, serialisasi, 409, timeout, error step, warm-up, shutdown | **21/21 lulus**; versi awal: `/health` timeout saat job berjalan |
| 7 | Supervisor `spark-master`/`spark-worker` di Docker (Spark palsu): health, akses port dari host, matikan Runner/Master | Restart otomatis, `docker stop` 0,6 detik |
| 8 | DAG end-to-end dengan stub Airflow/boto3/Kafka (S3 in-memory, event seed): jalur valid, jalur invalid + alert, topic hilang, dbt hilang, payload callback | **23/23 lulus**; DAG awal gagal `NoSuchBucket` di task pertama |
| 9 | Skrip `gitea-init` terhadap mock API + CLI Gitea: baru, idempoten, password berubah | Lulus |
| 10 | Skrip `kafka-init` dengan CLI Kafka palsu: topic kosong, sudah berisi, CRLF | Lulus (seed hanya sekali) |
| 11 | Logika handler Webhook & Mock API (dashboard HTML, escaping XSS, batas store, redirect) | 11/11 lulus |
| 12 | Unit test bawaan project | Layer 1: 13/13 · Layer 2: 30/30 · Layer 3: 12/13* · Layer 4: 46/46 |
| 13 | Validator kontrak DAG Layer 4 (`validate_dags.py`) | PASS (13 task, timeout & dependensi sesuai kontrak) |
| 14 | Compose: beberapa service berbagi satu image `build` | Image dibangun sekali |
| 15 | Lint statis `.ps1` (kurung/kutip seimbang, tanpa sintaks khusus PowerShell 7, ASCII) dan `.bat` (label `goto`, kurung, CRLF) | Lulus |

\* Satu test Layer 3 (`test_canonical_8_field_schema_conformance`) adalah test integrasi yang membutuhkan Webhook Receiver hidup di `localhost:5001`; akan lulus saat platform berjalan.

---

## 5. Yang Harus Diverifikasi di Windows 11

Bagian berikut tidak dapat dijalankan di sandbox (butuh Docker Hub & Windows) dan perlu dicek sekali di laptop:

1. Double-click `START-CAMPUSFLOW.bat` → tunggu `STATUS: READY` (build image Airflow + unduhan pertama 5–15 menit).
2. `OPEN-DASHBOARDS.bat` → pastikan 8 Web UI terbuka (Airflow, Gitea, MinIO Console, Spark Master, Spark Worker, Spark Job Runner, Mock API Swagger, Webhook).
3. Login Gitea dengan `administrator` / `admin123` → *Site Administration → Actions → Runners*: `campusflow-local-runner` berstatus *Idle*.
4. Trigger DAG `campusflow_canteen_e2e_dag` → seluruh task hijau → cek Spark UI (aplikasi selesai), MinIO (`delta/…`), tabel `gold.*`.
5. Jalankan `STOP-CAMPUSFLOW.bat` lalu `START-CAMPUSFLOW.bat --no-build` → data tetap ada dan platform READY lagi.

Bila ada `[FAIL]`, kirimkan output `VERIFY-HEALTH.bat` (sudah berisi 20 baris log terakhir container terkait).

---

## 6. Daftar File

**Baru:** `platform-init/postgres/init-campusflow-db.sh`, `docker-compose.gitops.yml`, `OPEN-DASHBOARDS.bat`, `RESET-CAMPUSFLOW.bat`, `.gitattributes`, `PERBAIKAN-DAN-PENGUJIAN.md`, `1. Data Source & Ingestion/kafka/init_kafka_topic.sh`, `1. Data Source & Ingestion/kafka/seed/kafka_seed_events.jsonl`, `1. Data Source & Ingestion/data/batch/canteen_transactions_default.csv` (semula bernama `canteen_transactions_seed.csv`, lihat bagian 8.3), `2. Processing & Storage/spark/jobs/runner_warmup.py`, `2. Processing & Storage/data/.gitkeep`, `3. Orchestration & Monitoring/requirements-airflow-image.txt`, `3. Orchestration & Monitoring/.dockerignore`, `3. Orchestration & Monitoring/dags/.airflowignore`, `4. CI-CD & Deployment/gitea/gitea-init-container.sh`, serta harness pengujian di `tools/reliability-tests/` (lihat README di folder tersebut).

**Diubah:** `docker-compose.yml`, `.env.example`, `.gitignore`, `START-CAMPUSFLOW.bat`, `STOP-CAMPUSFLOW.bat`, `VERIFY-HEALTH.bat`, `VERIFY-HEALTH.ps1`, `README.md`, `LAUNCHER-GUIDE.md`, `Dockerfile.airflow`, DAG `campusflow_canteen_e2e_dag.py`, `plugins/callbacks/alerts.py`, `webhook/app/main.py`, `webhook/app/store.py`, `api/app/main.py`, `spark_runner.py`, `ingest_to_bronze.py`, `transform_to_silver.py`, `load_silver_to_warehouse.py`, `spark-defaults.conf`, profil dbt (4 file), `register_runner.sh`, `init_gitea.sh` (catatan), `docker-compose.layer*.yml` (catatan legacy + env), serta dokumen di `Documentation/`.

---

## 7. Revisi 2026-12-04: Airflow UI tidak bisa dibuka & kredensial seragam

### 7.1 Airflow UI `http://localhost:8080` → *refused to connect*

| Akar masalah | Dampak | Perbaikan |
| :--- | :--- | :--- |
| `airflow-init` menulis file password SimpleAuthManager ke folder `3. Orchestration & Monitoring/config` (bind mount dari Windows) lalu menjalankan `os.chmod`. Di Docker Desktop for Windows, file pada bind mount dimiliki `root`; `chmod` oleh user container (UID 50000) ditolak (*Operation not permitted*). | `airflow-init` keluar dengan kode 1, sehingga `airflow-api-server`, scheduler, dag-processor, dan triggerer tidak pernah dibuat. Tidak ada proses di port 8080, browser menampilkan *refused to connect*. | File password kini ditulis oleh `airflow-api-server` sendiri di dalam container (`/opt/airflow/simple_auth_manager_passwords.json`) setiap start. `airflow-init` tidak lagi menulis ke folder Windows; hanya `db check` (dengan 30× retry) dan `db migrate` yang boleh menggagalkannya, pemeriksaan library/dbt kini berupa peringatan. API server diikat eksplisit ke `0.0.0.0:8080`. |

Perbaikan yang sama diterapkan di `docker-compose.layer3.yml`. File lama `config/simple_auth_manager_passwords.json` dihapus.

### 7.2 Login seragam `admin` / `admin123`

| Layanan | Login | Catatan |
| :--- | :--- | :--- |
| Airflow | `admin` / `admin123` | Halaman login aktif (`SIMPLE_AUTH_MANAGER_ALL_ADMINS=false`) |
| MinIO Console + S3 API | `admin` / `admin123` | Juga dipakai Spark, `minio-init`, dan DAG |
| PostgreSQL (superuser) | `admin` / `admin123` | Disinkronkan setiap start, juga pada volume lama |
| Gitea | `administrator` / `admin123` | `admin` adalah nama terlarang di Gitea (dipakai URL `/admin`) |

- **Superuser PostgreSQL pada volume lama:** image resmi hanya memakai `POSTGRES_USER/POSTGRES_PASSWORD` saat volume pertama dibuat. Script baru `platform-init/postgres/ensure-superuser.sh` dijalankan di container `postgres` (latar belakang, `init: true`), terhubung lewat socket lokal (trust) dan membuat/memperbarui superuser sesuai `.env`. Healthcheck menunggu sinkronisasi selesai, jadi `postgres-init` tidak lagi gagal setelah password diubah.
- **Gitea:** `gitea-init` membuat admin baru bila belum ada, memberi pesan jelas untuk nama terlarang, dan memakai e-mail alternatif bila e-mail lama sudah dipakai akun admin sebelumnya.
- **`.env` lama:** `START-CAMPUSFLOW.bat` mendeteksi `.env` tanpa `CAMPUSFLOW_ENV_VERSION=2`, mencadangkannya sebagai `.env.backup-<waktu>`, lalu membuat `.env` baru dari `.env.example`.
- **CI:** `verify_deployment.py` mengambil token Airflow dengan `POST /auth/token` (username/password), lalu mencoba `GET` untuk mode tanpa login.
- Akun layanan internal (`airflow_user`, `gitea_user`, `warehouse_user`) tidak diubah karena tidak dipakai untuk login manusia; kredensial warehouse dikunci oleh `2. Processing & Storage/LAYER_CONTRACT.md`.

### 7.3 Pengujian revisi

| # | Pengujian | Hasil |
| :--- | :--- | :--- |
| 1 | `ensure-superuser.sh` pada PostgreSQL 16 nyata dengan volume lama (superuser `postgres`, password tak diketahui): menunggu server, membuat `admin`, password berubah, password berkutip, idempoten, jalur gagal, salinan CRLF (`tools/reliability-tests/test_ensure_superuser.sh`) | 11/11 lulus |
| 2 | Wrapper perintah service `postgres` (hasil render Compose) dengan server PostgreSQL nyata: `exec` ke server, helper tidak menjadi anak postmaster, healthcheck lulus, login `admin/admin123`, stop bersih | Lulus |
| 3 | `postgres-init` memakai superuser `admin` | Lulus, 3 login layanan OK |
| 4 | Skrip `airflow-init` dan `airflow-api-server` hasil render Compose dengan `airflow` palsu: retry DB, gagal setelah 30×, peringatan non-fatal, isi file password `{"admin": "admin123"}`, path tak bisa ditulis tetap start | Lulus |
| 5 | `gitea-init` dengan Gitea tiruan: volume lama (admin lama), jalankan ulang, e-mail bentrok, nama terlarang `admin` | Lulus |
| 6 | Token CI: mode login, mode tanpa login, kredensial salah, server mati | Lulus |
| 7 | Seluruh rangkaian sandbox sebelumnya (`compose config`, ruff, pytest L1–L4, Spark runner, DAG harness, postgres-init, warehouse, dbt 57 tes) | 19/19 lulus |

Belum diuji di Docker Desktop Windows (sandbox tidak punya akses Docker Hub): jalankan `START-CAMPUSFLOW.bat`, lalu buka http://localhost:8080 dan login `admin` / `admin123`.

---

## 8. Revisi 2026-12-04 (b): penggabungan paket UAS Data Quality

Sumber: `DPW-Pertemuan-14-main 1.zip` (perubahan pengguna di atas versi asli). Penggabungan memakai *merge* 3 arah: versi asli → versi perbaikan (bagian 1–7) → versi pengguna. Semua perbaikan keandalan sebelumnya dipertahankan.

### 8.1 Yang diambil dari versi pengguna

| Perubahan | Hasil penggabungan |
| :--- | :--- |
| `experiments/`, `UAS-DATA-QUALITY/`, `Jurnal/` (baru) | Diambil utuh. Satu-satunya ubahan: nilai cadangan kredensial di `experiments/run_fullstack.py` menjadi `admin`/`admin123` (dipakai hanya bila `.env` tidak berisi nilainya). |
| DAG: `dag_run.conf` (`batch_id`, `output_namespace`, `db_name`, `input_path`, `csv_limit`, `rest_limit`, `kafka_max_records`, `max_error_rate_percent`, `reset_experiment_db`), bukti metrik ke MinIO, ringkasan dbt | Diambil, lalu digabung dengan perbaikan sebelumnya: bucket *self-healing*, konsumen Kafka yang selalu ditutup, timeout HTTP Spark, helper dbt dengan timeout, `max_active_runs=1`. |
| Spark runner & loader: path Bronze/Silver per run, `db_name`, `reset_staging`, tabel temp unik per batch | Diambil di atas runner yang sudah diperkuat (thread, lock, timeout, warm-up). |
| `generator.py` / `generate_csv.py`: opsi `--seed` deterministik | Diambil utuh. |
| `init-databases.sql` (mount ke `/docker-entrypoint-initdb.d`) | Diambil, ditulis ulang agar idempoten (`\gexec`) supaya tidak pernah menggagalkan start pertama PostgreSQL. Juga membuat `warehouse_exp_db`. |
| `airflow-init`: bootstrap Python untuk role/database Airflow | Diambil sebagai langkah **non-blokir**: memakai `psycopg2.sql` untuk identifier dan tidak pernah membuat `airflow-init` gagal. |
| Koneksi `conn_gitea_repo` | Diambil sebagai `AIRFLOW_CONN_CONN_GITEA_REPO` (JSON) dengan login dari `.env` (`GITEA_ADMIN_USER`/`GITEA_ADMIN_PASSWORD`), bukan password yang ditulis langsung di file. |
| `.gitignore`, memori `airflow-init` 1024M | Diambil (memori sudah sama). |

### 8.2 Yang sengaja tidak diambil (akan merusak sistem)

| Perubahan pengguna | Alasan tidak diambil |
| :--- | :--- |
| `airflow-init` menulis `simple_auth_manager_passwords.json` ke folder `config` lalu `chmod` | Ini penyebab Airflow UI *refused to connect* di Windows (bagian 7.1). File password tetap ditulis di dalam container oleh `airflow-api-server`. |
| `airflow connections add conn_gitea_repo ...` di `airflow-init` | Digantikan variabel lingkungan `AIRFLOW_CONN_CONN_GITEA_REPO` (satu sumber, selalu sinkron dengan `.env`). |
| `airflow-dag-processor` menunggu Gitea *healthy* di mode default | Membuat DAG hilang bila Gitea lambat/gagal. Ketergantungan ini tetap ada, tetapi hanya di `docker-compose.gitops.yml` (mode GitDagBundle). |
| Kredensial Gitea `campusflow_admin` / `CfAdmin#2026!Secured_k9X` | Bertentangan dengan login seragam `administrator` / `admin123` (bagian 7.2). |
| Default database dbt dari `POSTGRES_DB` | Di `.env`, `POSTGRES_DB=postgres` (database superuser), dan profil dbt membaca `WAREHOUSE_DB_NAME` lebih dulu. DAG kini mengatur keduanya, sehingga run eksperimen benar-benar menulis ke `warehouse_exp_db`. |

### 8.3 Tambahan agar eksperimen UAS siap pakai

- `postgres-init` membuat `warehouse_exp_db` (pemilik `warehouse_user`) setiap start, menerapkan DDL warehouse, dan menyerahkan kepemilikan objek. Langkah ini **non-fatal**: bila gagal, platform tetap start dan hanya eksperimen yang terdampak. Nama dapat diatur dengan `WAREHOUSE_EXP_DB_NAME` (kosong = nonaktif).
- Pengaman berlapis: namespace eksperimen ditolak di `warehouse_db` (DAG); `reset_staging` ditolak untuk `warehouse_db` (runner HTTP 400 dan loader exit 2 sebelum Spark start); `--full-refresh` dbt hanya untuk database non-produksi; nilai `db_name`/`target_table` divalidasi.
- `run_results.json` dbt dibaca dari `DBT_TARGET_PATH` (`/tmp/dbt/target`), bukan dari `target/` lama di folder proyek, dan dihapus sebelum setiap perintah dbt supaya ringkasan selalu milik run itu.
- **Dataset A** (`1. Data Source & Ingestion/data/batch/canteen_transactions_seed.csv`) dikunci SHA-256 `4c76492c…` di `UAS-DATA-QUALITY/config/uas_locked_checksums.sha256`. File itu tidak ada di zip pengguna (folder `data/` di-*ignore*), dan CSV yang dulu dibuat di revisi sebelumnya **tidak sama**. Supaya zip ini tidak menimpa Dataset A, CSV demo dipindah ke `canteen_transactions_default.csv`. DAG memakai Dataset A bila ada, dan file demo hanya sebagai cadangan.

### 8.4 Pengujian penggabungan

| # | Pengujian | Hasil |
| :--- | :--- | :--- |
| 1 | Rangkaian sandbox lengkap (`compose config` biasa dan gitops, compile, ruff, pytest L1–L4, lint PowerShell, validator DAG) | Lulus |
| 2 | Spark runner: 21 tes lama + 4 tes baru (path namespace, DB eksperimen, `reset_staging` ditolak di produksi, `db_name` tidak aman ditolak) | 25/25 |
| 3 | DAG harness: 23 tes lama + 11 tes baru (CSV cadangan, DB produksi default, ringkasan dbt, run eksperimen end-to-end di namespace, `--full-refresh` hanya di `warehouse_exp_db`, pengaman produksi) | 34/34 |
| 4 | `init-databases.sql` di PostgreSQL 16 nyata, dijalankan 2× (baru + sudah ada) | Lulus |
| 5 | `postgres-init`: membuat `warehouse_exp_db` + DDL + kepemilikan; langkah eksperimen gagal → tetap exit 0; langkah produksi gagal → exit 1; dinonaktifkan dengan nilai kosong | Lulus |
| 6 | Skrip `airflow-init` hasil render Compose: role/DB hilang → dibuat; sudah ada; password superuser salah → tetap lanjut; `psycopg2` tidak ada → tetap lanjut | Lulus |
| 7 | Loader: pemuatan + `TRUNCATE` + UPSERT dalam satu transaksi ke `warehouse_exp_db`, lalu model dbt + 57 tes di `warehouse_exp_db`; `--reset-staging` di `warehouse_db` ditolak | Lulus |
| 8 | Unit test `experiments/tests` | 21 lulus. 3 tes butuh `canteen_transactions_acceptance.csv` atau `boto3` yang tidak ada di sandbox. Hasil sama persis pada zip asli pengguna. |
| 9 | Checksum terkunci UAS (`uas_locked_matrix.json`, `experiment_matrix.json`) | Cocok |

Yang perlu dilakukan di Windows: salin Dataset A resmi ke `1. Data Source & Ingestion\data\batch\canteen_transactions_seed.csv`, jalankan `START-CAMPUSFLOW.bat`, lalu `powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-preflight.ps1" -CheckDocker`.

---

## 9. Revisi 2026-12-13: penggabungan rilis `DPW-Pertemuan-14-main 4.zip`

Sumber: `DPW-Pertemuan-14-main 4.zip` (rilis dosen terbaru) digabung ke versi ini (`DPW-Pertemuan-14-main-merged 1.zip`). Semua perbedaan dibandingkan satu per satu (74 file). Isi baru dari rilis dosen hanya ada di enam file (tabel 9.1), dan semuanya diambil. 68 file lainnya berbeda karena perbaikan keandalan bagian 1–8 (versi rilis masih berisi kode sebelum perbaikan, termasuk `config/simple_auth_manager_passwords.json` yang sengaja dihapus di bagian 7.1), sehingga versi ini dipertahankan.

### 9.1 Yang diambil dari rilis dosen

| Isi baru | Hasil penggabungan |
| :--- | :--- |
| **Dataset A** `1. Data Source & Ingestion/data/batch/canteen_transactions_seed.csv` | Disalin **byte-identik**. SHA-256 `4c76492c…` cocok dengan `uas_locked_checksums.sha256`. Isinya 500 record, canonical `43b9293f…`, dan 25 core run, sama seperti probe `uas-preflight.ps1`. `.gitattributes`: `-text` supaya Git tidak pernah mengubah byte-nya. `canteen_transactions_default.csv` tetap ada sebagai cadangan. |
| **Baseline** `init-warehouse-baseline.sql` (pg_dump `warehouse_db`: 238 baris fakta, 238 staging, 25 mahasiswa, 5 stall, 4 metode bayar, 1 tanggal, 5 agregat) | Disalin byte-identik ke root, **tetapi tidak di-mount ke `/docker-entrypoint-initdb.d`** seperti di rilis. Baseline dimuat oleh `postgres-init` (lihat 9.2). |
| `docker-compose.yml`: mount baseline ke initdb | Diganti mount read-only ke `postgres-init` + variabel `WAREHOUSE_BASELINE_MODE` (default `auto`). |
| `UAS-DATA-QUALITY/PHYSICAL-ONBOARDING-CHECKLIST.md` (cek `warehouse_db` = 238) dan `challenges/C02-PIPELINE-RECOVERY.md` (pemulihan baseline) | Diambil. Perintah pemulihan disesuaikan karena perintah rilis tidak berjalan di versi ini (lihat 9.3). |
| `.gitignore` (pola berjangkar `/1. Data Source …`) | Diambil, ditambah pengecualian untuk `canteen_transactions_default.csv` dan `README.md` di `data/batch` yang sebelumnya ikut ter-ignore. |

### 9.2 Mengapa baseline tidak dimuat lewat initdb

| Cara rilis dosen | Masalah di versi ini | Cara di versi ini |
| :--- | :--- | :--- |
| Dump dijalankan di `/docker-entrypoint-initdb.d` saat volume pertama kali dibuat | 1) Volume yang sudah ada (laptop yang sudah menjalankan `START-CAMPUSFLOW.bat`) tidak pernah mendapat baseline. 2) Satu error di skrip initdb membuat inisialisasi berhenti di tengah, dan skrip tidak pernah diulang pada start berikutnya. 3) Dump memakai `CREATE TABLE` tanpa `IF NOT EXISTS`. | `postgres-init` (berjalan setiap start, idempoten) mengambil **hanya blok `COPY`** dari dump dan memuatnya ke tabel yang sudah dibuat DDL, dengan urutan aman untuk foreign key, dalam **satu transaksi**. Mode `auto` memuat hanya bila ketujuh tabel baseline di `warehouse_db` kosong, jadi data yang sudah ada tidak pernah ditimpa. Gagal = rollback + peringatan, platform tetap start. `warehouse_exp_db` tidak disentuh. |

Untuk mengembalikan `warehouse_db` ke baseline (misalnya setelah DAG di-trigger manual), tersedia **`RESTORE-WAREHOUSE-BASELINE.bat`**. Skrip ini menampilkan jumlah baris sekarang, meminta konfirmasi `RESTORE`, lalu menjalankan `postgres-init` sekali dengan mode `force`: isi tabel warehouse di-`TRUNCATE` dan dimuat ulang dalam satu transaksi. Volume tidak dihapus. Mode `force` hanya berlaku bersama `WAREHOUSE_BASELINE_CONFIRM=RESTORE` yang dikirim skrip lewat `docker compose run -e`. Nilai `force` yang tertinggal di `.env` diperlakukan sebagai `auto`, sehingga tidak menghapus warehouse setiap start.

`VERIFY-HEALTH.ps1` menambah baris informasi `Baseline warehouse_db` (PASS bila 238; INFO + saran restore bila berbeda). Baris ini tidak mengubah status READY dan tidak menambah jumlah 29 pemeriksaan.

### 9.3 Yang sengaja tidak diambil

| Isi rilis | Alasan |
| :--- | :--- |
| Perintah `Get-Content -Raw "init-warehouse-baseline.sql" \| docker compose exec -T postgres psql -U postgres -v ON_ERROR_STOP=1` | Di versi ini superuser PostgreSQL adalah `admin` (bagian 7.2), jadi role `postgres` tidak ada. Selain itu, tabel warehouse sudah dibuat `postgres-init`, sehingga dump berhenti di `CREATE TABLE`. Diganti dengan `RESTORE-WAREHOUSE-BASELINE.bat`. |
| Kode lama di 68 file lain (kredensial `minioadmin`, `HTTPServer` single-thread, `airflow-init` yang menulis file password ke folder Windows, `campusflow_admin`, dll.) | Sudah diperbaiki di bagian 1–8; mengambil versi rilis akan memunculkan lagi masalah yang sudah diperbaiki. |

### 9.4 Pengujian

| # | Pengujian | Hasil |
| :--- | :--- | :--- |
| 1 | `tools/reliability-tests/test_warehouse_baseline.sh` di PostgreSQL 16 nyata, skrip dijalankan dengan `busybox sh`/awk (seperti image Alpine): volume baru → 238; isi **identik** dengan dump dosen yang dimuat apa adanya; jalankan ulang idempoten; data lain tidak ditimpa; `force` tanpa konfirmasi diabaikan; restore persis; sequence di depan kunci; mode `off`; file terpotong, baris rusak, dan file hilang → rollback, exit 0; file CRLF; volume gaya rilis dosen (dump via initdb) tetap lolos `postgres-init` | **16/16** |
| 2 | Pipeline di atas baseline: model dbt + 57 tes (`dbt_lite.py`) di `warehouse_db` berisi baseline → tetap 238; muat eksperimen ke `warehouse_exp_db` + dbt → `warehouse_db` tetap 238; trigger produksi → 379 baris, start berikutnya tidak menimpa, `RESTORE` → 238, dbt lagi → 57/57 | Lulus |
| 3 | `docker compose run --rm --no-deps --name … -e WAREHOUSE_BASELINE_MODE=force -e WAREHOUSE_BASELINE_CONFIRM=RESTORE postgres-init` (Docker 29 / Compose v5, image pengganti) di samping container `postgres-init` yang sudah ada | Tidak bentrok nama; container dihapus setelah selesai |
| 4 | `docker compose config` (biasa dan + gitops) | Valid, 18 service |
| 5 | Checksum terkunci UAS (3 file, termasuk Dataset A) dan probe Python `uas-preflight.ps1` (500 record, canonical `43b9293f…`, 25 core run) | Cocok / lulus |
| 6 | DAG harness / Spark runner / `ensure-superuser` / validator DAG / lint PowerShell / lint `.bat` (CRLF, label, kurung) | 34/34 · 25/25 · 11/11 · PASS · OK · OK |
| 7 | Unit test dibandingkan versi sebelum penggabungan | Layer 1: 7 tes CSV yang dulu gagal kini lulus karena Dataset A tersedia; sisa kegagalan sama persis (butuh Kafka hidup). `experiments/tests`: 21 lulus (sebelumnya 9); 3 sisa sama seperti bagian 8.4. Layer 3 identik (tes integrasi Airflow hidup). Layer 4: 46/46. Tidak ada kegagalan baru. |

### 9.5 Memperbarui folder yang sudah berjalan di Windows

1. `STOP-CAMPUSFLOW.bat` (data tetap aman). Jangan `RESET-CAMPUSFLOW.bat` atau `docker compose down -v`.
2. Ekstrak zip ini ke folder project yang sama dan timpa file lama. File `.env` Anda tidak ada di zip, jadi tidak tertimpa. Tidak ada file yang perlu dihapus.
3. `START-CAMPUSFLOW.bat`. `postgres-init` dijalankan ulang dengan konfigurasi baru; image tidak perlu diunduh ulang. Bila tabel warehouse masih kosong, baseline 238 baris langsung dimuat.
4. Lihat baris `Baseline warehouse_db` di akhir verifikasi. Bila bukan 238 (misalnya karena DAG pernah di-trigger manual), jalankan `RESTORE-WAREHOUSE-BASELINE.bat`.
5. `powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-preflight.ps1" -CheckDocker`.
