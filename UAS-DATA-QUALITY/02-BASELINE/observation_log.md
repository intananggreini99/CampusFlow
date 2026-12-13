# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E0 BASELINE (SCN-E0-BASE)

> **Pengisi:** M1 — Intan Dwi Anggreini (NIM 3324600006), ketua GRP-01
> **Cakupan:** slice M1 untuk E0, yaitu Validation-Boundary R01–R05 (statistik utama) dan Full-Stack R01 (disajikan terpisah, tidak masuk mean/std).
> **Mesin:** `PC-M1` (Windows, Docker Desktop, project di `D:\DataPreprocessingWorkflow\Praktikum\UAS\DPW-Pertemuan-14-main`)
> Semua angka diambil dari file hasil run dan screenshot terminal di `Panduan_tugas_M1_UAS_Data_Quality_CampusFlow.docx` (Langkah 4 dan 5).

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, group_date `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E0-BASE` (fault profile `CLEAN_BASELINE`, configured fault rate 0,0)
- **Run Number:** `1, 2, 3, 4, 5` (Validation-Boundary) dan `1` (Full-Stack)
- **Waktu Eksekusi (UTC):** `2026-12-13T16:16:41Z` untuk kelima run Validation-Boundary (satu sesi `uas-run.ps1`; execution_id `EXEC-GRP-01-VAL-SCN-E0-BASE-R0x-M1-20261213T161641`)

| Run | Mode | Batch ID | fault_injection_seed | Waktu eksekusi (UTC) |
|---|---|---|---|---|
| 1 | validation | `BATCH-GRP-01-SCN-E0-BASE-R01` | 1574241510 | 2026-12-13T16:16:41Z |
| 2 | validation | `BATCH-GRP-01-SCN-E0-BASE-R02` | 1580123434 | 2026-12-13T16:16:41Z |
| 3 | validation | `BATCH-GRP-01-SCN-E0-BASE-R03` | 1455854206 | 2026-12-13T16:16:41Z |
| 4 | validation | `BATCH-GRP-01-SCN-E0-BASE-R04` | 2085941349 | 2026-12-13T16:16:41Z |
| 5 | validation | `BATCH-GRP-01-SCN-E0-BASE-R05` | 2041195849 | 2026-12-13T16:16:41Z |
| 1 | fullstack | `FS-BATCH-GRP-01-SCN-E0-BASE-R01` | sama dengan run 1 validation | 2026-12-13T19:01:05Z (DAG run `fs_GRP-01_SCN-E0-BASE_r01_20261213T190105`) |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:**
  - Validation-Boundary: `uas-preflight.ps1` → `[OK] Klasifikasi mesin: READY_WITH_LIMITATION` (wajar untuk mode ini karena pemeriksaan Docker dilewati). Konfigurasi GRP-01 valid, integritas file terkunci dan Dataset A cocok (SHA-256), `Python 3.11.9 | pydantic 2.14.4 | Dataset A: 500 records | Core matrix: 25 runs`, disk D: tersisa 16,7 GB. Dry-run: `Planned Runs: 7`, `RefTime=2026-11-22T20:00:00Z`.
  - Full-Stack: `VERIFY-HEALTH.bat` → semua cek `[PASS]`, `STATUS: READY`, `Baseline warehouse_db 238 baris (baseline resmi UAS)`. `uas-preflight.ps1 -CheckDocker` → 13 container aktif, Airflow API healthcheck OK, dbt tersedia di airflow-scheduler, `warehouse_exp_db` siap → `[OK] Klasifikasi mesin: READY`. Spark Job Runner (localhost:5050): Package warm-up `ok`.
  - Query `SELECT COUNT(*) FROM gold.fct_canteen_transactions;` pada `warehouse_db` → `238`.
- **Checksum Dataset Dasar (`SHA-256`):**
  - canonical_records_sha256: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` (sama dengan `CanonSHA256` saat dry-run)
  - raw_file_sha256: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Dataset A (`canteen_transactions_seed.csv`): `4c76492c66757744f02203c9819d37344fbbd5baaec9af826461adf611828494`
- **Mode Eksekusi:** `validation` (R01–R05, statistik utama) dan `fullstack` (R01, temuan terpisah)

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R01–R05

Hasil kelima run identik. Pada profil `CLEAN_BASELINE` tidak ada fault yang disuntikkan, sehingga `injected_payload_checksum_sha256` = checksum input (`a226166e…f7dc`).

| Run | Masuk | Valid | Quarantined | Quarantine rate | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 | TNR | FPR | Completeness |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 500 | 0 | N/A | N/A | N/A | 1,0 | 0,0 | 1,0 |
| 2 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 500 | 0 | N/A | N/A | N/A | 1,0 | 0,0 | 1,0 |
| 3 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 500 | 0 | N/A | N/A | N/A | 1,0 | 0,0 | 1,0 |
| 4 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 500 | 0 | N/A | N/A | N/A | 1,0 | 0,0 | 1,0 |
| 5 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 500 | 0 | N/A | N/A | N/A | 1,0 | 0,0 | 1,0 |

- **Jumlah Record Masuk:** `500` per run
- **Jumlah Record Valid:** `500` per run
- **Jumlah Record Quarantined:** `0` per run
- **Quarantine Rate (%):** `0,0` per run (mean 0,0; std 0,0)
- **Pipeline / Branch Status:** `VALID` / `SUCCESS` pada kelima run
- **Metrik Deteksi (`TP`, `FP`, `TN`, `FN`, `Precision`, `Recall`, `F1`, `TNR`, `FPR`):** `TP=0, FP=0, TN=500, FN=0, Precision=N/A, Recall=N/A, F1=N/A, TNR=1,0, FPR=0,0` (accuracy 1,0). Precision, recall, dan F1 bernilai N/A karena tidak ada record rusak yang bisa dideteksi (pembagi nol).
- **Completeness / Arrival Lag (khusus E2 / E4):** tidak berlaku untuk E0. Sebagai kontrol: expected 500, observed 500, omission 0, completeness_rate 1,0.
- **Durasi Eksekusi:** `< 1 detik` per run (start_time = end_time = 2026-12-13T16:16:41Z). Nilai presisi ada di kolom `processing_duration_seconds` pada `experiment_summary.csv`. Seluruh slice 7 run selesai dengan `[COMPLETED] Group=GRP-01 Completed=7/7 Failed=0 DatasetImmutable=True`.

### 3.2 Full-Stack R01 (temuan terpisah, tidak digabung ke mean/std)
- **DAG run:** `fs_GRP-01_SCN-E0-BASE_r01_20261213T190105`, Airflow `airflow_state=success`
- **Durasi Airflow:** `429,758 detik` (7m 10s di halaman Dag Runs)
- **Jumlah Record Masuk / Valid / Quarantined:** `500 / 500 / 0` (`[FULLSTACK DONE] ... valid=500 quar=0`)
- **Quarantine Rate (%):** `0,0`
- **Metrik Deteksi:** `TP=0, FP=0, TN=500, FN=0` (semua record bersih lolos ke valid_output)
- **Branch / Pipeline Status:** `<ISI: branch_decision / pipeline_status dari fullstack_run_summary.csv>` (yang diharapkan: VALID / SUCCESS)
- **Baris gold di warehouse_exp_db (`postgres_gold_fct_rows`):** `<ISI: kolom postgres_gold_fct_rows>`
- **Uji dbt (`dbt_test_pass` / `dbt_test_fail`):** `<ISI: kolom dbt_test_pass / dbt_test_fail>`
- **production_warehouse_db_rows:** `<ISI: kolom production_warehouse_db_rows>` (yang diharapkan: 238)
- **Hasil akhir slice Full-Stack M1:** `[COMPLETED] Group=GRP-01 Completed=2/2 Failed=0 DatasetImmutable=True`

---

## 4. Anomali atau Error yang Ditemukan
1. **Validation-Boundary: tidak ada anomali data.** Tidak ada false positive maupun false negative; 500 dari 500 record bersih lolos validasi pada kelima run.
2. **Full-Stack: tiga percobaan pertama gagal karena batas waktu, bukan karena data.** Riwayat dari halaman Dag Runs Airflow (waktu WIB):

   | Percobaan | DAG run E0 | State | Durasi | Batas tunggu runner | Catatan |
   |---|---|---|---|---|---|
   | 1 | `..._20261213T163423` (23:34 WIB) | Success | 9m 5s | 420 s | Runner mencatat `Timed out waiting for DAG run ... after 420s`, padahal DAG-nya kemudian selesai Success. |
   | 2 | `..._20261213T172231` (00:22 WIB) | Failed | 43m 54s | 900 s | Runner mencatat FAILED. |
   | 3 | `..._20261213T182720` (01:27 WIB) | Failed | 20m 34s | 900 s | Runner berhenti menunggu setelah 900 s (E1 dipicu tepat 900 s setelah E0). Pipeline Spark E0 sendiri `SUCCESS` tetapi butuh 642,7 s. |
   | 4 | `..._20261213T190105` (02:01 WIB) | **Success** | 7m 10s | 900 s | `[FULLSTACK DONE] ... airflow_state=success dur=429.758s valid=500 quar=0` |

   Hanya percobaan 4 yang menjadi hasil resmi. Hasil percobaan yang gagal tidak dipakai (foldernya dipindah ke `..\_arsip_M1\` bila disimpan).
3. **Durasi tahap Spark meningkat dari run ke run** sebelum perbaikan: 418,5 s → 624,1 s → 642,7 s (dari halaman Spark Job Runner localhost:5050). Di mesin pengembang, seluruh DAG hanya sekitar 144 s.
4. **`docker stats` saat tahap Spark berjalan** (sebelum perbaikan): `spark-master` CPU 137,93%, `spark-worker` CPU 148,99%, keduanya mentok di batas 1,5 CPU per container. Memori aman (1,323 GiB / 2 GiB dan 1020 MiB / 2 GiB). Docker Desktop memiliki 8 CPU dan 7,48 GB, sebagian besar tidak terpakai.
5. **Python host 3.11.9**, sedangkan panduan mensyaratkan 3.12+. Preflight tetap lolos dan semua run selesai, tetapi ini dicatat sebagai penyimpangan dari syarat lingkungan.
6. **Riwayat Airflow memuat satu DAG run manual** (`manual__2026-12-13T13:29:16`, 20:29 WIB, Success) dari sebelum eksperimen. Pemeriksaan VERIFY-HEALTH dan query psql menunjukkan `warehouse_db` tetap 238 baris, dan runner Full-Stack memverifikasi jumlah baris `warehouse_db` tidak berubah selama run (run berakhir COMPLETED).

---

## 5. Diagnosis Kelompok
- **Validator tidak menolak data bersih.** Validator kontrak (pydantic) memeriksa tipe, enum, rentang nilai, dan konsistensi aritmetika `total_amount = quantity × unit_price`. Dataset B dibangkitkan sesuai kontrak, sehingga 500/500 record lolos: TNR 1,0 dan FPR 0,0. Ini menjadi titik acuan (baseline) bahwa karantina pada skenario E1–E4 benar-benar disebabkan fault yang disuntikkan, bukan validator yang terlalu ketat.
- **Hasil reprodusibel.** Kelima run memakai fault_injection_seed berbeda, tetapi profil E0 tidak menyuntikkan fault, sehingga payload identik (checksum sama) dan hasilnya identik. Checksum Dataset B tidak berubah selama run (`DatasetImmutable=True`).
- **Validation-Boundary dan Full-Stack konsisten.** Run Full-Stack menghasilkan angka valid/karantina yang sama (500/0) setelah data melewati MinIO, Airflow, validasi kontrak, Spark, dbt, dan `warehouse_exp_db`.
- **Kegagalan Full-Stack adalah masalah kapasitas dan waktu, bukan pipeline.** Batas CPU per container Spark (1,5 CPU di `docker-compose.yml`) membuat tahap Spark berjalan 418–643 s di laptop ini. Akibatnya:
  - runner `uas-run.ps1` berhenti menunggu setelah 420 s, padahal DAG belum selesai;
  - task `run_spark_transformations` di DAG hanya menunggu Spark Job Runner sekitar 585 s (`SPARK_SUBMIT_TIMEOUT` 600 s dikurangi 15 s, `execution_timeout` 10 menit). Saat Spark melewati batas itu, task dianggap gagal lalu di-retry, sehingga Spark dijalankan ulang dan durasi DAG berlipat;
  - DAG dibatasi satu run aktif (`max_active_runs=1`), sehingga run E1 harus antre di belakang E0 yang belum selesai dan ikut kehabisan waktu.
- **Perbaikan yang diterapkan (penyimpangan dari prosedur standar, dicatat apa adanya):**
  1. Batas tunggu runner diperpanjang dari 420 s ke 900 s dengan memanggil runner yang sama dengan `uas-run.ps1` (`experiments.run_experiment`, argumen identik, `--resume`) dan hanya mengubah `dag_timeout_seconds=900`.
  2. Batas CPU `spark-master` dan `spark-worker` dinaikkan dari 1,5 ke 3,0 lewat `docker-compose.override.yml`; batas memori dan service lain tidak diubah. Kedua container dibuat ulang dengan `docker compose up -d --no-build spark-master spark-worker` (non-destruktif; volume tetap).
  3. DAG run yang masih aktif dari percobaan gagal dihentikan (ditandai Failed) sebelum run ulang.

  Setelah perbaikan, tahap Spark turun menjadi sekitar 335 s (E1: 334,9 s) dan kedua run Full-Stack selesai `success`. Dataset B, logika pipeline, dan cara evaluasi tidak diubah.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Preflight / Manifest:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json` (ditulis ulang setiap kali preflight atau run dijalankan)
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M1/results/GRP-01/SCN-E0-BASE/run_01 … run_05/run_manifest.json` dan `ground_truth_manifest.json`
  - `member_M1/results_fullstack/GRP-01/fullstack_execution_manifest.json`
- **Valid / Quarantine Output:**
  - `member_M1/results/GRP-01/SCN-E0-BASE/run_0X/valid_output.json` dan `quarantine_output.json`
  - salinan: `UAS-DATA-QUALITY/02-BASELINE/GRP-01/SCN-E0-BASE/run_0X/`
  - Full-Stack: `member_M1/results_fullstack/GRP-01/SCN-E0-BASE/run_01/` (termasuk `fullstack_pipeline_evidence.json`)
- **Result JSON / Summary CSV:**
  - `member_M1/results/GRP-01/experiment_summary.csv`, `experiment_results.json`, `group_execution_summary.json`
  - `UAS-DATA-QUALITY/08-REPORTING/GRP-01/experiment_summary.csv`
  - `member_M1/results_fullstack/GRP-01/fullstack_run_summary.csv`
- **Log / Screenshot (jika ada):**
  - `member_M1/results/GRP-01/SCN-E0-BASE/run_0X/execution_log.txt`
  - `member_M1/results_fullstack/GRP-01/SCN-E0-BASE/run_01/execution_log.txt`
  - Screenshot di `Panduan_tugas_M1_UAS_Data_Quality_CampusFlow.docx`: VERIFY-HEALTH (READY, 238 baris), preflight `-CheckDocker` (READY), dry-run dan run slice Validation-Boundary (`Completed=7/7`), dry-run Full-Stack, terminal run Full-Stack (`Completed=2/2`), Spark Job Runner, dan halaman Dag Runs Airflow.
