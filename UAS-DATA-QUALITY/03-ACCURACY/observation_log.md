# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E1 ACCURACY (SCN-E1-ACC)

> **Pengisi bagian ini:** M1 — Intan Dwi Anggreini (NIM 3324600006), ketua GRP-01
> **Cakupan:** E1 Validation-Boundary R01–R02 dan Full-Stack R01 milik M1. Bagian R03–R05 diisi M2 lalu digabung ke file ini (lihat bagian 7).
> **Mesin:** `PC-M1` (Windows, Docker Desktop, project di `D:\DataPreprocessingWorkflow\Praktikum\UAS\DPW-Pertemuan-14-main`)
> Semua angka diambil dari file hasil run dan screenshot terminal di `Panduan_tugas_M1_UAS_Data_Quality_CampusFlow.docx` (Langkah 4 dan 5). Angka Full-Stack disajikan terpisah dan tidak masuk mean/std.

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, group_date `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E1-ACC` (fault profile `E1_ACCURACY`, configured fault rate 0,15 → 75 dari 500 record disuntik fault)
- **Run Number:** `1, 2` (Validation-Boundary, slice M1) dan `1` (Full-Stack)
- **Waktu Eksekusi (UTC):** `2026-12-13T16:16:41Z` untuk R01 dan R02 Validation-Boundary (execution_id `EXEC-GRP-01-VAL-SCN-E1-ACC-R0x-M1-20261213T161641`)

| Run | Mode | Batch ID | fault_injection_seed | injected_payload_checksum_sha256 | Waktu eksekusi (UTC) |
|---|---|---|---|---|---|
| 1 | validation | `BATCH-GRP-01-SCN-E1-ACC-R01` | 4054240050 | `a508b713b3bd081d9ed35b71f47541134e4c8715cf85d0db6dcde0a5d2414d7e` | 2026-12-13T16:16:41Z |
| 2 | validation | `BATCH-GRP-01-SCN-E1-ACC-R02` | 67243314 | `4a617d1a1a73e1d7f3adbfbb1bb1d6dd7b4b3c17a4e06e851886e90f5624dad4` | 2026-12-13T16:16:41Z |
| 1 | fullstack | `FS-BATCH-GRP-01-SCN-E1-ACC-R01` | sama dengan run 1 validation | – | 2026-12-13T19:08:16Z (DAG run `fs_GRP-01_SCN-E1-ACC_r01_20261213T190816`) |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:**
  - Validation-Boundary: `uas-preflight.ps1` → `[OK] Klasifikasi mesin: READY_WITH_LIMITATION` (wajar untuk mode ini karena pemeriksaan Docker dilewati). Konfigurasi GRP-01 valid, integritas file terkunci dan Dataset A cocok, `Python 3.11.9 | pydantic 2.14.4 | Dataset A: 500 records | Core matrix: 25 runs`. Dry-run: `Planned Runs: 7`, `RefTime=2026-11-22T20:00:00Z`.
  - Full-Stack: `VERIFY-HEALTH.bat` → semua `[PASS]`, `STATUS: READY`, baseline `warehouse_db` 238 baris. `uas-preflight.ps1 -CheckDocker` → 13 container aktif, Airflow API OK, dbt tersedia, `warehouse_exp_db` siap → `READY`. Spark Job Runner: Package warm-up `ok`.
- **Checksum Dataset Dasar (`SHA-256`):**
  - canonical_records_sha256: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - raw_file_sha256: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
- **Mode Eksekusi:** `validation` (R01–R02) dan `fullstack` (R01, temuan terpisah)

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R01–R02

| Run | Masuk | Valid | Quarantined | Quarantine rate | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 | Accuracy | TNR | FPR |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 500 | 451 | 49 | 9,8% | VALID / SUCCESS | 49 | 0 | 425 | 26 | 1,0 | 0,6533 | 0,7903 | 0,948 | 1,0 | 0,0 |
| 2 | 500 | 460 | 40 | 8,0% | VALID / SUCCESS | 40 | 0 | 425 | 35 | 1,0 | 0,5333 | 0,6956 | 0,930 | 1,0 | 0,0 |

- **Jumlah Record Masuk:** `500` per run (75 record berfault, 425 bersih)
- **Jumlah Record Valid:** R01 `451`, R02 `460`
- **Jumlah Record Quarantined:** R01 `49`, R02 `40`
- **Quarantine Rate (%):** R01 `9,8`, R02 `8,0`
- **Pipeline / Branch Status:** `VALID` / `SUCCESS` pada kedua run (quarantine rate ≤ gerbang 10%)
- **Metrik Deteksi (`TP`, `FP`, `TN`, `FN`, `Precision`, `Recall`, `F1`, `TNR`, `FPR`):**
  - R01: `TP=49, FP=0, TN=425, FN=26, Precision=1,0, Recall=0,6533, F1=0,7903, TNR=1,0, FPR=0,0`
  - R02: `TP=40, FP=0, TN=425, FN=35, Precision=1,0, Recall=0,5333, F1=0,6956, TNR=1,0, FPR=0,0`
- **Completeness / Arrival Lag (khusus E2 / E4):** tidak berlaku untuk E1. Sebagai kontrol: expected 500, observed 500, omission 0, completeness_rate 1,0 pada kedua run.
- **Durasi Eksekusi:** `< 1 detik` per run (start_time = end_time = 2026-12-13T16:16:41Z). Nilai presisi ada di kolom `processing_duration_seconds` pada `experiment_summary.csv`.

**Rincian deteksi per jenis fault** (disuntik / dikarantina / lolos sebagai false negative):

| Jenis fault | Sifat | R01 | R02 |
|---|---|---|---|
| `E1_ARITHMETIC_TOTAL_MISMATCH` | aritmetika | 14 / 14 / 0 | 13 / 13 / 0 |
| `E1_INVALID_ENUM` | sintaks (enum) | 20 / 20 / 0 | 11 / 11 / 0 |
| `E1_OUT_OF_RANGE_QTY` | sintaks (rentang) | 15 / 15 / 0 | 16 / 16 / 0 |
| `E1_SEMANTIC_PRICE_MISMATCH` | semantik | 15 / 0 / 15 | 22 / 0 / 22 |
| `E1_SEMANTIC_UNKNOWN_ITEM` | semantik | 11 / 0 / 11 | 13 / 0 / 13 |
| **Total** | | **75 / 49 / 26** | **75 / 40 / 35** |

### 3.2 Full-Stack R01 (temuan terpisah, tidak digabung ke mean/std)
- **DAG run:** `fs_GRP-01_SCN-E1-ACC_r01_20261213T190816`, Airflow `airflow_state=success`
- **Durasi Airflow:** `381,088 detik` (6m 21s di halaman Dag Runs). Tahap Spark (ingest_to_bronze, transform_to_silver, load_silver_to_warehouse, semua `rc=0`): 334,9 detik.
- **Jumlah Record Masuk / Valid / Quarantined:** `500 / 451 / 49` (`[FULLSTACK DONE] ... valid=451 quar=49`), sama dengan Validation-Boundary R01
- **Quarantine Rate (%):** `9,8`
- **Branch / Pipeline Status:** `VALID / SUCCESS` (sesuai yang diharapkan: VALID, karena 9,8% ≤ 10%)
- **Metrik Deteksi:** `TP=49, FP=0, TN=425, FN=26, Precision=1,0, Recall=0,6533, F1=0,7903` (classifier_accuracy 0,948; identik dengan Validation-Boundary R01)
- **Baris gold di warehouse_exp_db / uji dbt:** `postgres_gold_fct_rows=415` (sama dengan `postgres_staging_batch_rows` = 415), `dbt_test_pass=57`, `dbt_test_fail=0`
- **production_warehouse_db_rows:** `238` (sesuai yang diharapkan: 238; `warehouse_db` produksi tidak tersentuh)
- **Hasil akhir slice Full-Stack M1:** `[COMPLETED] Group=GRP-01 Completed=2/2 Failed=0 DatasetImmutable=True`

---

## 4. Anomali atau Error yang Ditemukan
1. **Semua fault semantik lolos sebagai false negative.** R01: 26 FN (15 harga tidak sesuai katalog, 11 item tidak dikenal). R02: 35 FN (22 dan 13). Sebaliknya, semua fault aritmetika, enum, dan rentang tertangkap.
2. **Contoh record yang dikarantina (R01, true positive):** `TXN-20261122-QL696`, Roti Bakar Coklat Keju di Kedai Kopi Mahasiswa, `quantity=3`, `unit_price=12000`, `total_amount=41000`. Fault `E1_ARITHMETIC_TOTAL_MISMATCH`. Pesan validator: `total_amount (41000.0) does not match quantity (3) * unit_price (12000.0) = 36000.0`.
   Pesan validator lain yang muncul: `item_category` harus `FOOD`/`BEVERAGE`/`SNACK`; `payment_status` harus `SUCCESS`/`PENDING`/`FAILED`; `payment_method` harus `QRIS`/`KTM_PAY`/`CASH`/`BANK_TRANSFER`; `quantity` harus ≤ 50.
3. **Contoh false negative (R01):** `TXN-20261122-TK4XN`, Soto Ayam Komplit di Warung Soto Lamongan, `quantity=2`, `unit_price=20500`, `total_amount=41000`. Fault `E1_SEMANTIC_PRICE_MISMATCH`: harga katalog seharusnya 18.000. Record ini masuk `valid_output.json` karena tipe, enum, rentang, dan aritmetikanya (2 × 20.500 = 41.000) semuanya benar.
4. **Quarantine rate meremehkan tingkat kerusakan sebenarnya.** Fault yang disuntikkan 15% (75 record), tetapi yang terdeteksi hanya 9,8% (R01) dan 8,0% (R02). Akibatnya batch tetap lolos gerbang 10% dengan status VALID. R01 hanya 0,2 poin di bawah gerbang.
5. **Full-Stack E1 sempat gagal tiga kali karena batas waktu, bukan karena data.** Riwayat dari halaman Dag Runs Airflow (WIB):

   | Percobaan | DAG run E1 | State | Durasi | Catatan |
   |---|---|---|---|---|
   | 1 | `..._20261213T164128` (23:41 WIB) | Success | 7m 48s | Runner: `Timed out waiting for DAG run ... after 420s` (antre di belakang E0). Spark 418,5 s. |
   | 2 | `..._20261213T173733` (00:37 WIB) | Failed | 20m 49s | Spark E1 butuh 624,1 s, melewati batas tunggu task Spark di DAG (sekitar 585 s). |
   | 3 | `..._20261213T184222` (01:42 WIB) | Failed | 5m 32s | Runner mencatat FAILED kurang dari 2 menit setelah trigger, saat DAG run masih antre di belakang E0. |
   | 4 | `..._20261213T190816` (02:08 WIB) | **Success** | 6m 21s | `[FULLSTACK DONE] ... airflow_state=success dur=381.088s valid=451 quar=49` |

   Rincian penyebab dan perbaikannya ada di `02-BASELINE/observation_log.md` bagian 4–5.

---

## 5. Diagnosis Kelompok
- **Validator hanya memeriksa sintaks dan aritmetika, tidak memeriksa makna.** Validator kontrak (pydantic) di batas validasi memeriksa tipe data, nilai enum (`item_category`, `payment_method`, `payment_status`), rentang (`quantity` ≤ 50), dan konsistensi `total_amount = quantity × unit_price`. Validator tidak mencocokkan record dengan data referensi (katalog menu: nama item dan harga per kedai). Karena itu:
  - fault aritmetika, enum, dan rentang selalu tertangkap: precision 1,0 dan FP 0 (tidak ada record bersih yang ikut dikarantina);
  - fault semantik (`E1_SEMANTIC_PRICE_MISMATCH`, `E1_SEMANTIC_UNKNOWN_ITEM`) selalu lolos, karena record-nya tetap konsisten secara internal.
- **Recall ditentukan oleh komposisi fault, bukan oleh ketelitian validator.** Recall sama persis dengan proporsi fault non-semantik: R01 49/75 = 0,6533 (26 semantik), R02 40/75 = 0,5333 (35 semantik). Perbedaan antar-run berasal dari seed fault yang menentukan campuran jenis fault, sedangkan perilaku validatornya sama.
- **Dampak ke gerbang kualitas.** Gerbang 10% hanya melihat record yang dikarantina, sehingga fault semantik tidak terhitung. Batch dengan 15% record rusak tetap dinyatakan VALID, dan record ber-harga salah masuk ke Silver dan Gold, lalu mempengaruhi agregat pendapatan per kedai.
- **Konsistensi antar-lapisan.** Full-Stack R01 menghasilkan 451 valid / 49 karantina, sama dengan Validation-Boundary R01, artinya validasi kontrak di DAG Airflow berperilaku sama dengan validator di batas validasi.
- **Rekomendasi.** Tambahkan validasi berbasis data referensi, misalnya lookup ke katalog menu (nama item dan harga per kedai) di tahap validasi atau uji `relationships`/`accepted_values` di dbt pada lapisan Silver, supaya fault semantik ikut terdeteksi dan quarantine rate mencerminkan tingkat kerusakan sebenarnya.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Preflight / Manifest:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M1/results/GRP-01/SCN-E1-ACC/run_01/` dan `run_02/` → `run_manifest.json`, `ground_truth_manifest.json` (berisi `injected_by_type` dan fault per record)
  - `member_M1/results_fullstack/GRP-01/fullstack_execution_manifest.json`
- **Valid / Quarantine Output:**
  - `member_M1/results/GRP-01/SCN-E1-ACC/run_0X/valid_output.json` (berisi contoh FN `TXN-20261122-TK4XN` pada run_01) dan `quarantine_output.json` (berisi `TXN-20261122-QL696` pada run_01)
  - salinan: `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_0X/`
  - Full-Stack: `member_M1/results_fullstack/GRP-01/SCN-E1-ACC/run_01/` (termasuk `fullstack_pipeline_evidence.json`)
- **Result JSON / Summary CSV:**
  - `member_M1/results/GRP-01/experiment_summary.csv`, `experiment_results.json`, `SCN-E1-ACC/run_0X/experiment_result.json`
  - `UAS-DATA-QUALITY/08-REPORTING/GRP-01/experiment_summary.csv`
  - `member_M1/results_fullstack/GRP-01/fullstack_run_summary.csv`
- **Log / Screenshot (jika ada):**
  - `member_M1/results/GRP-01/SCN-E1-ACC/run_0X/execution_log.txt`
  - `member_M1/results_fullstack/GRP-01/SCN-E1-ACC/run_01/execution_log.txt`
  - Screenshot di `Panduan_tugas_M1_UAS_Data_Quality_CampusFlow.docx`: run slice Validation-Boundary (`Completed=7/7`), terminal run Full-Stack (`Completed=2/2`), Spark Job Runner (E1 334,9 s), dan halaman Dag Runs Airflow.

---

## 7. Bagian M2 (R03–R05)
*(Diisi M2: ulangi bagian 1 dan 3 untuk R03–R05, lalu perbarui ringkasan gabungan R01–R05 di bawah.)*

| Run | Operator | Valid | Quarantined | Quarantine rate | Precision | Recall | F1 |
|---|---|---|---|---|---|---|---|
| 1 | M1 | 451 | 49 | 9,8% | 1,0 | 0,6533 | 0,7903 |
| 2 | M1 | 460 | 40 | 8,0% | 1,0 | 0,5333 | 0,6956 |
| 3 | M2 | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` |
| 4 | M2 | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` |
| 5 | M2 | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` | `<ISI>` |


---

# OBSERVATION LOG — `SCN-E1-ACC` (Bagian M2: R03–R05)

- **Group ID:** `GRP-01` | **Member:** `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Catatan Penggabungan:** Bagian **E1 R03–R05 milik M2** untuk digabungkan dengan **E1 R01–R02 milik M1**.

---

### Run 03 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_03`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R03`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:27Z` | `end_time = 2026-12-13T20:14:27Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_03/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `453` |
| **Record Karantina (`invalid_records`)** | `47` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `9.4%` |
| **TP / FP / TN / FN** | `47` / `0` / `425` / `28` |
| **Precision / Recall / F1-Score** | `1.0` / `0.6267` / `0.7705` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |

---

### Run 04 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_04`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R04`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:27Z` | `end_time = 2026-12-13T20:14:28Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_04/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `458` |
| **Record Karantina (`invalid_records`)** | `42` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `8.4%` |
| **TP / FP / TN / FN** | `42` / `0` / `425` / `33` |
| **Precision / Recall / F1-Score** | `1.0` / `0.56` / `0.7179` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |

---

### Run 05 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_05`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R05`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:28Z` | `end_time = 2026-12-13T20:14:28Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_05/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `454` |
| **Record Karantina (`invalid_records`)** | `46` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `9.2%` |
| **TP / FP / TN / FN** | `46` / `0` / `425` / `29` |
| **Precision / Recall / F1-Score** | `1.0` / `0.6133` / `0.7603` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |


---

## Bahan Diagnosis (`SCN-E1-ACC` R03–R05)
- Validator (`BatchValidator`) menangkap seluruh gangguan sintaks dan aritmetika lokal (misalnya `total_amount` tidak cocok atau enum salah), sehingga `precision = 1,0`.
- Gangguan semantik seperti harga katalog atau nama item yang salah lolos ke `valid_output.json` sebagai *false negative*, sehingga `recall` tertahan di kisaran `~0,6`.

