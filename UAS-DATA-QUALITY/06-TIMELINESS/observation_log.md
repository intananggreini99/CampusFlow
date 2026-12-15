# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E4 TIMELINESS (SCN-E4-TIME)

> **Pengisi bagian ini:** Muhamad Nur Rasyid (NIM `3324600018`) — slot `M4` GRP-01
> **Cakupan:** seluruh 5 run Validation-Boundary E4 milik M4 (R01–R05). Tidak ada bagian anggota lain untuk skenario ini.
> **Mesin:** `HOST-6929f6092f` (Windows, Python 3.12.10). Run Validation-Boundary tanpa Docker; run Full-Stack memakai 13 container Docker CampusFlow pada mesin yang sama.
> Semua angka diambil langsung dari `experiment_summary.csv`, `run_manifest.json`, dan `ground_truth_manifest.json` pada run M4.

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, group_date `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E4-TIME` (fault profile `E4_TIMELINESS`, configured fault rate 0,15 → 75 dari 500 record disuntik fault)
- **Run Number:** `1, 2, 3, 4, 5` (Validation-Boundary, slice M4)
- **Waktu Eksekusi (UTC):** `2026-12-14T04:47:48Z` s.d. `2026-12-14T04:47:49Z`

| Run | Mode | Batch ID | fault_injection_seed | injected_payload_checksum_sha256 |
|---|---|---|---|---|
| 1 | validation | `BATCH-GRP-01-SCN-E4-TIME-R01` | 262464867 | `c76441b8cb726208c0a9c9967d7c8ce13b740adbe48593a9946d90f4eed35ede` |
| 2 | validation | `BATCH-GRP-01-SCN-E4-TIME-R02` | 1217029895 | `ee4229e65af9b4332edacc5cb021a708e818e5b563811de548160907b5867c7d` |
| 3 | validation | `BATCH-GRP-01-SCN-E4-TIME-R03` | 4138353108 | `552752ce720eb4417d6e495b3763b3fdd5bc6904b5d0a3b2f06e3f9133f9616b` |
| 4 | validation | `BATCH-GRP-01-SCN-E4-TIME-R04` | 2334862920 | `d4a304c0358c5778a4155f6faf80aa0966dc16ab935a7f37e38caceff275ff8b` |
| 5 | validation | `BATCH-GRP-01-SCN-E4-TIME-R05` | 292628424 | `887d5f8e69a340e3274d0d8a2e6712ce21e7a4f4697e6a2723a33279b0491ca3` |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:** `uas-preflight.ps1` → `[OK] Klasifikasi mesin: READY_WITH_LIMITATION`. Konfigurasi GRP-01 valid, SHA-256 file terkunci dan Dataset A cocok, `Python 3.12.10 | pydantic 2.14.2 | Dataset A: 500 records | Core matrix: 25 runs`. Dry-run: `Planned Runs: 6`, `RefTime=2026-11-22T20:00:00Z`.
- **Checksum Dataset Dasar (`SHA-256`):**
  - canonical_records_sha256: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - raw_file_sha256: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Dataset tetap sama sebelum dan sesudah run (`dataset_immutability_verified = true`).
- **Mode Eksekusi:** `validation`

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R01–R05

| Run | Masuk | Valid | Quarantined | Quarantine rate | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 | Accuracy | TNR | FPR | Durasi (s) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 | 0,032036 |
| 2 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 | 0,014159 |
| 3 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 | 0,016671 |
| 4 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 | 0,016785 |
| 5 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 | 0,013006 |

- **Jumlah Record Masuk:** `500` per run (75 record berfault, 425 bersih)
- **Jumlah Record Valid:** `500` pada kelima run
- **Jumlah Record Quarantined:** `0` pada kelima run
- **Quarantine Rate (%):** `0,0` pada kelima run
- **Pipeline / Branch Status:** `VALID` / `SUCCESS` pada kelima run
- **Metrik Deteksi:** `TP=0, FP=0, TN=425, FN=75, Precision=N/A, Recall=0,0, F1=N/A, TNR=1,0, FPR=0,0` pada kelima run
- **Completeness / Arrival Lag:** expected 500, observed 500, omission 0, completeness_rate 1,0 pada kelima run. `min_event_ts` = `2026-11-20T07:00:19Z` s.d. `2026-11-20T08:59:56Z`; `max_event_ts` = `2026-11-23T20:00:00Z` (event masa depan, 24 jam setelah `batch_reference_time` `2026-11-22T20:00:00Z`). `max_staleness_seconds = 86400`.
- **Durasi Eksekusi:** 0,013–0,032 detik per run (latensi 0,026–0,064 ms per record).

**Rincian fault E4 (disuntik / dikarantina / lolos sebagai false negative):**

| Jenis fault | R01 | R02 | R03 | R04 | R05 |
|---|---|---|---|---|---|
| `E4_DELAYED_ARRIVAL` | 23 / 0 / 23 | 23 / 0 / 23 | 27 / 0 / 27 | 30 / 0 / 30 | 19 / 0 / 19 |
| `E4_FUTURE_EVENT_TIMESTAMP` | 27 / 0 / 27 | 22 / 0 / 22 | 29 / 0 / 29 | 23 / 0 / 23 | 31 / 0 / 31 |
| `E4_TXN_DATE_MISMATCH` | 25 / 0 / 25 | 30 / 0 / 30 | 19 / 0 / 19 | 22 / 0 / 22 | 25 / 0 / 25 |
| **Total** | **75 / 0 / 75** | **75 / 0 / 75** | **75 / 0 / 75** | **75 / 0 / 75** | **75 / 0 / 75** |

---

## 4. Anomali atau Error yang Ditemukan
1. **Semua 75 fault timeliness lolos sebagai false negative pada kelima run.** Tidak ada record E4 yang masuk karantina, sehingga `recall = 0,0` dan `detection_rate = 0,0`.
2. **Contoh `E4_TXN_DATE_MISMATCH` (lolos):** `TXN-20261122-39XSM`, `event_timestamp = 2026-11-20T11:09:29Z` sementara tanggal transaksi seharusnya `2026-11-22`. `arrival_lag_seconds = 204631` (> `max_staleness_seconds = 86400`). Record tetap masuk `valid_output.json`.
3. **Contoh `E4_FUTURE_EVENT_TIMESTAMP`:** record dengan `max_event_ts = 2026-11-23T20:00:00Z`, yaitu 24 jam setelah `batch_reference_time`. Tidak ada penolakan.
4. **Batch tetap VALID.** Quarantine rate 0% jauh di bawah gerbang 10%, walaupun 15% record melanggar SLA waktu.

---

## 5. Diagnosis Kelompok
- **`BatchValidator` tidak memeriksa waktu.** Kontrak validasi hanya memeriksa tipe `timestamp`, bukan hubungan `event_timestamp` dengan `batch_reference_time` atau dengan `max_staleness_seconds`. Karena itu future timestamp, keterlambatan > 24 jam, dan tanggal transaksi yang berbeda tidak pernah menjadi alasan karantina.
- **Tidak ada aturan SLA di lapisan validasi.** `arrival_lag_seconds` dan `max_staleness_seconds` sudah dihitung di ground truth, tetapi nilai itu tidak dipakai sebagai gerbang. Akibatnya E4 selalu menghasilkan `quarantine_rate = 0%`.
- **Efek ke angka kualitas.** `accuracy` 0,85 pada kelima run hanya berarti 425 record bersih dikenali benar. Skor ini tidak membuktikan pipeline dapat menegakkan timeliness. Karena hasilnya identik di semua seed, terlihat bahwa perilaku ini berasal dari validator, bukan dari komposisi fault.
- **Dampak bisnis.** Transaksi basi atau bertanggal masa depan tetap masuk Silver dan Gold, sehingga laporan pendapatan harian dan tren waktu bisa salah tanpa ada peringatan.
- **Rekomendasi.** Tambahkan aturan waktu di batas validasi: tolak `event_timestamp > batch_reference_time` dan tolak `arrival_lag_seconds > max_staleness_seconds`. Tambahkan juga uji dbt `accepted_values`/`not_null` pada kolom waktu di Silver, serta peringatan Airflow bila jumlah record terlambat melewati ambang.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Preflight / Manifest:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M4/results/GRP-01/group_execution_summary.json`
- **Valid / Quarantine Output:**
  - `member_M4/results/GRP-01/SCN-E4-TIME/run_01` .. `run_05` → `valid_output.json` (berisi 75 record E4 yang lolos) dan `quarantine_output.json` (kosong)
  - salinan: `UAS-DATA-QUALITY/06-TIMELINESS/GRP-01/SCN-E4-TIME/run_01` .. `run_05`
- **Result JSON / Summary CSV:**
  - `member_M4/results/GRP-01/experiment_summary.csv`
  - `member_M4/results/GRP-01/SCN-E4-TIME/run_0X/experiment_result.json`
  - `member_M4/results/GRP-01/SCN-E4-TIME/run_0X/run_manifest.json` (berisi `environment_identity`, `member_id = M4`)
- **Log / Screenshot (jika ada):**
  - `member_M4/results/GRP-01/SCN-E4-TIME/run_0X/execution_log.txt`

---

## 7. Temuan Full-Stack (FS E4 R01) — Terpisah dari Statistik Validation-Boundary

> Bagian ini berdiri sendiri. Angka Full-Stack **tidak** dimasukkan ke mean/std pada bagian 3.1.

- **Mode:** `fullstack` (MinIO → Airflow `campusflow_canteen_e2e_dag` → kontrak validasi → Spark Bronze/Silver → `warehouse_exp_db` → dbt Gold)
- **DAG run:** `fs_GRP-01_SCN-E4-TIME_r01_20261214T061350`
- **Batch ID:** `FS-BATCH-GRP-01-SCN-E4-TIME-R01` (seed fault `262464867`, `RefTime = 2026-11-22T20:00:00Z`)

| Metrik | Nilai |
|---|---|
| Airflow state / durasi | `success` / 407,729 detik |
| Record masuk / valid / karantina | 500 / 500 / 0 |
| Quarantine rate | 0,0% |
| Branch / pipeline | `VALID` / `SUCCESS` |
| TP / FP / TN / FN | 0 / 0 / 425 / 75 |
| Recall / accuracy / TNR | 0,0 / 0,85 / 1,0 |
| Spark staging batch rows | 462 |
| Gold `fct_canteen_transactions` | 462 baris (462 transaction_id unik) |
| Gold `agg_daily_stall_revenue` | 15 baris |
| dbt test | 57 lulus, 0 gagal |
| `warehouse_db` (produksi) sebelum → sesudah | 238 → 238 baris (`production_db_untouched = true`) |
| Dataset immutability | `true` (hash sama sebelum dan sesudah run) |

- **Perbandingan dengan Validation-Boundary (dari `fullstack_comparison.csv`):** `detection_identical = true`. Rata-rata record valid 500 (lokal) vs 500 (Full-Stack); rata-rata recall 0,0 vs 0,0; completeness 1,0 vs 1,0. Yang berbeda hanya durasi: 0,0042 detik per run lokal vs 407,729 detik untuk satu siklus penuh lewat container.
- **Kesimpulan Full-Stack:** validator di dalam container memberi keputusan yang sama dengan validator lokal untuk E4 — 75 fault timeliness tetap lolos, karantina 0%. Jadi blind spot waktu bukan akibat mode validation lokal, melainkan perilaku kontrak validasi itu sendiri. Batch juga lolos gerbang 10% lalu masuk ke Gold.
- **Catatan angka Gold:** 500 record lolos validasi, tetapi hanya 462 record mencapai staging/warehouse. Angka 462 ini sama dengan nilai historis GRP-01 untuk FS E4 R01 di panduan, dan semua 57 uji dbt lulus. Penyebab 38 record tidak masuk belum diukur di run ini; perlu dicek terpisah di log Spark bila ingin dijelaskan.
- **Catatan eksekusi:** tiga percobaan pertama gagal karena laptop lambat. Satu Spark call melewati batas 585 detik di DAG dan klien berhenti menunggu di 420 detik (`Timed out waiting for DAG run`). Run berhasil setelah container Spark di-restart sehingga tidak ada job sisa yang berjalan bersamaan.
- **Bukti Full-Stack:**
  - `member_M4/results_fullstack/GRP-01/fullstack_run_summary.csv`
  - `member_M4/results_fullstack/GRP-01/fullstack_comparison.csv`
  - `member_M4/results_fullstack/GRP-01/fullstack_execution_manifest.json`
  - `member_M4/results_fullstack/GRP-01/SCN-E4-TIME/run_01/fullstack_pipeline_evidence.json`
  - `member_M4/results_fullstack/GRP-01/SCN-E4-TIME/run_01/run_manifest.json`

