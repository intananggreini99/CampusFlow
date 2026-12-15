# LAPORAN AKHIR EKSPERIMEN UAS DATA QUALITY — CAMPUSFLOW

<!-- markdownlint-disable MD013 -->

> **Sumber angka:** seluruh angka, checksum, tabel, dan grafik di laporan ini diambil dari hasil eksekusi aktual GRP-01: `merged/results/GRP-01/` (25 run Validation-Boundary), `merged/results_fullstack/GRP-01/` (5 run Full-Stack), `UAS-DATA-QUALITY/07-QUALITY-SCORE/GRP-01/`, log observasi `02-BASELINE/` s.d. `06-TIMELINESS/`, dan folder `member_M1` s.d. `member_M4`. Skor yang berstatus `NOT_AVAILABLE` atau `BLOCKED_PENDING_LECTURER_APPROVAL` ditulis apa adanya.

---

## 1. Identitas Kelompok & Informasi Reproduksibilitas

- **Group ID:** `GRP-01`
- **Tanggal Pelaksanaan:** `2026-12-13` s.d. `2026-12-15` (run pertama `2026-12-13T16:16:40Z`, run terakhir `2026-12-14T06:48:01Z`, konsolidasi `2026-12-15T03:03:51Z`, analisis `2026-12-15T03:07:20Z`)
- **Generation Seed & Formula Version:** `202601` | `peixoto2025-v1` & configuration_checksum `52cda3cbb7281e4a0cdc0c1dd69e1b65d4ab260340d2019b3862bdae2375350e`
- **Daftar Anggota (4 Mahasiswa):**
  1. `3324600006 — Intan Dwi Anggreini` (M1, mesin `PC-M1`, 7 run Validation-Boundary + 2 run Full-Stack)
  2. `3324600023 — Kayla Nuansa Ceria` (M2, mesin `PC-M2`, 6 run Validation-Boundary + 1 run Full-Stack)
  3. `3324600015 — Jundullah Al Mudrik` (M3, mesin `PC-M3`, 6 run Validation-Boundary + 1 run Full-Stack)
  4. `3324600018 — Muhamad Nur Rasyid` (M4, mesin `HOST-6929f6092f`, 6 run Validation-Boundary + 1 run Full-Stack)

---

## 2. Dataset Identity & Checksum (Dataset A & Dataset B)

| Atribut | Dataset A (Common Control) | Dataset B (Group-Generated) |
| :--- | :--- | :--- |
| **Dataset ID** | `seed_csv_l1` (`DS-CTRL-500`) | `DS-GRP-01` |
| **Lokasi File** | `1. Data Source & Ingestion/data/batch/canteen_transactions_seed.csv` | `01-ENVIRONMENT/generated/GRP-01/GRP-01_DS-GRP-01.csv` |
| **Jumlah Record** | `500` | `500` (500 `transaction_id` unik) |
| **Tanggal Transaksi** | `2026-11-21` | `2026-11-22` |
| **Generation Seed** | *(Statis)* | `202601` |
| **Raw File SHA-256** | `4c76492c66757744f02203c9819d37344fbbd5baaec9af826461adf611828494` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` |
| **Canonical SHA-256** | `43b9293f72c668c5e6b51eccd3e35520ab3b06c961517be7e4acaa650ecc3d54` | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` |

Dataset B dibangkitkan `2026-12-13T15:50:45Z` oleh `canonical-v2-seeded` dengan status `DETERMINISTIC_SEEDED`. Checksum Dataset A diverifikasi preflight (file terkunci cocok). Seluruh 30 run memakai `canonical_records_sha256` Dataset B yang sama; merge kelompok menolak run dengan checksum berbeda (`-ExpectedDatasetChecksum`).

---

## 3. Environment Verification & Experiment Execution Summary

- **Hasil `uas-preflight.ps1`:** `PASS` / `READY_WITH_LIMITATION` pada `2026-12-14T22:33:03Z` (`01-ENVIRONMENT/preflight_GRP-01.json`, ditulis terakhir di laptop M1). Python `3.11.9`, pydantic `2.14.4`, Dataset A `500` record, matrix `25` run, sisa disk `16.58` GB. `READY_WITH_LIMITATION` adalah klasifikasi normal untuk preflight tanpa `-CheckDocker`.
- **Status Layanan / Mode Eksekusi:**

| Anggota | Mesin | Lingkungan | Verifikasi Validation-Boundary | Verifikasi Full-Stack |
| :--- | :--- | :--- | :--- | :--- |
| M1 | `PC-M1` | Windows, Python 3.11.9, pydantic 2.14.4, Docker Desktop (8 CPU) | `READY_WITH_LIMITATION` | `VERIFY-HEALTH` READY (`warehouse_db` 238 baris); `-CheckDocker` READY: 13 container, Airflow API sehat, dbt tersedia, `warehouse_exp_db` siap |
| M2 | `PC-M2` | Linux (laptop ThinkPad) | PASS | Run E2 tercatat `airflow_state=success`; `warehouse_db` 238 sebelum dan sesudah run |
| M3 | `PC-M3` | Windows (laptop Dell), Python 3.10.11 | PASS | Run E3 tercatat `airflow_state=success`; port dan timeout Spark disesuaikan (lihat bagian 10) |
| M4 | `HOST-6929f6092f` | Windows, Python 3.12.10, pydantic 2.14.2 | `READY_WITH_LIMITATION` | 13 container CampusFlow di mesin yang sama; run E4 `airflow_state=success` |

Mode Validation-Boundary (25 run) menjadi sumber statistik; mode Full-Stack (5 run) menjadi bukti integrasi MinIO → Airflow → validasi kontrak → Spark (Bronze/Silver) → dbt → `warehouse_exp_db`. Konsolidasi mencatat `modes_strictly_separated_in_statistics: true`.

- **Ringkasan Eksekusi (`group_execution_summary.json`):** Planned `25`, Completed `25`, Failed `0`, status `COMPLETED`, `multi_environment_consolidated: true`, Dataset Immutability `True` (`dataset_canonical_sha256_before` = `_after` = `a226166e…f7dc`). Full-Stack: 5/5 run `airflow_state=success`. Analisis: Included `25`, Excluded `0`, Missing `0`.

| Anggota | `machine_ids` | Validation-Boundary | Full-Stack | Alokasi |
| :--- | :--- | ---: | ---: | :--- |
| M1 | `PC-M1` | 7 | 2 | E0 R01–R05, E1 R01–R02; FS E0, E1 |
| M2 | `PC-M2` | 6 | 1 | E1 R03–R05, E2 R01–R03; FS E2 |
| M3 | `PC-M3` | 6 | 1 | E2 R04–R05, E3 R01–R04; FS E3 |
| M4 | `HOST-6929f6092f` | 6 | 1 | E3 R05, E4 R01–R05; FS E4 |

---

## 4. Ringkasan Statistik Skenario E0–E4 (5 Repetisi)

Sumber: `07-QUALITY-SCORE/GRP-01/scenario_statistics.csv` (85 baris; std = sample std, ddof = 1). Tabel ini memuat metrik utama per skenario; baris dengan `Valid Runs` 0 berarti metrik tersebut `N/A` di kelima run dan tidak diubah menjadi `0`.

| Scenario | Kategori Metrik | Metrik | Valid Runs | Mean | Std | Min | Max | Median |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `SCN-E0-BASE` | Validator | `quarantine_rate_percent` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E0-BASE` | Validator | `specificity_tnr` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E0-BASE` | Validator | `false_positive_rate` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E0-BASE` | Validator | `confusion_matrix_accuracy` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E0-BASE` | Validator | `precision` | 0 | `N/A` | `N/A` | `N/A` | `N/A` | `N/A` |
| `SCN-E0-BASE` | Validator | `recall` | 0 | `N/A` | `N/A` | `N/A` | `N/A` | `N/A` |
| `SCN-E0-BASE` | Dimensi data | `completeness_rate` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E1-ACC` | Validator | `quarantine_rate_percent` | 5 | `8.96` | `0.74027` | `8.0` | `9.8` | `9.2` |
| `SCN-E1-ACC` | Validator | `precision` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E1-ACC` | Validator | `recall` | 5 | `0.59732` | `0.049355` | `0.5333` | `0.6533` | `0.6133` |
| `SCN-E1-ACC` | Validator | `f1_score` | 5 | `0.74692` | `0.039028` | `0.6956` | `0.7903` | `0.7603` |
| `SCN-E1-ACC` | Validator | `confusion_matrix_accuracy` | 5 | `0.9396` | `0.007403` | `0.93` | `0.948` | `0.942` |
| `SCN-E1-ACC` | Dimensi data | `valid_output_ratio` | 5 | `0.9104` | `0.007403` | `0.902` | `0.92` | `0.908` |
| `SCN-E1-ACC` | Dimensi data | `post_quarantine_purity` | 5 | `0.933705` | `0.007578` | `0.923913` | `0.94235` | `0.936123` |
| `SCN-E2-COMP` | Validator | `quarantine_rate_percent` | 5 | `10.63596` | `0.604529` | `9.7665` | `11.2735` | `10.7143` |
| `SCN-E2-COMP` | Validator | `precision` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E2-COMP` | Validator | `recall` | 5 | `1.0` | `0.0` | `1.0` | `1.0` | `1.0` |
| `SCN-E2-COMP` | Dimensi data | `completeness_rate` | 5 | `0.9512` | `0.006419` | `0.942` | `0.958` | `0.952` |
| `SCN-E2-COMP` | Dimensi data | `content_completeness_ratio` | 5 | `0.89364` | `0.006045` | `0.887265` | `0.902335` | `0.892857` |
| `SCN-E2-COMP` | Dimensi data | `eq7_completeness_ratio` | 5 | `0.85` | `0.0` | `0.85` | `0.85` | `0.85` |
| `SCN-E2-COMP` | Dimensi data | `omission_count` | 5 | `24.4` | `3.209361` | `21.0` | `29.0` | `24.0` |
| `SCN-E3-CONS` | Validator | `quarantine_rate_percent` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E3-CONS` | Validator | `precision` | 0 | `N/A` | `N/A` | `N/A` | `N/A` | `N/A` |
| `SCN-E3-CONS` | Validator | `recall` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E3-CONS` | Validator | `f1_score` | 0 | `N/A` | `N/A` | `N/A` | `N/A` | `N/A` |
| `SCN-E3-CONS` | Validator | `confusion_matrix_accuracy` | 5 | `0.85` | `0.0` | `0.85` | `0.85` | `0.85` |
| `SCN-E3-CONS` | Dimensi data | `post_quarantine_purity` | 5 | `0.85` | `0.0` | `0.85` | `0.85` | `0.85` |
| `SCN-E4-TIME` | Validator | `quarantine_rate_percent` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E4-TIME` | Validator | `precision` | 0 | `N/A` | `N/A` | `N/A` | `N/A` | `N/A` |
| `SCN-E4-TIME` | Validator | `recall` | 5 | `0.0` | `0.0` | `0.0` | `0.0` | `0.0` |
| `SCN-E4-TIME` | Validator | `confusion_matrix_accuracy` | 5 | `0.85` | `0.0` | `0.85` | `0.85` | `0.85` |
| `SCN-E4-TIME` | Dimensi data | `post_quarantine_purity` | 5 | `0.85` | `0.0` | `0.85` | `0.85` | `0.85` |
| `SCN-E4-TIME` | Dimensi data | `sla_breach_count` | 5 | `75.0` | `0.0` | `75.0` | `75.0` | `75.0` |

Durasi validasi per run sangat kecil di semua skenario: rata-rata `processing_duration_seconds` per skenario `0.016181`–`0.019089` detik untuk sekitar 500 record.

---

## 5. Validator Performance Analysis (`E0`–`E4`)

Metrik di bagian ini mengukur keputusan `BatchValidator` (karantina vs valid) terhadap kunci jawaban `ground_truth_manifest.json`, bukan nilai WQS dimensi kualitas data.

- **E0 (Baseline):** 500/500 record valid dan 0 dikarantina di kelima run; TNR `1.0`, FPR `0.0`, confusion-matrix accuracy `1.0`. Precision, recall, dan F1 bernilai `N/A` karena tidak ada fault yang disuntikkan (TP + FP = 0 dan TP + FN = 0, pembagi nol). E0 membuktikan validator tidak menolak data bersih, sehingga karantina di E1–E4 berasal dari fault yang disuntikkan.
- **E1 (Accuracy):** dari 375 fault di 5 run, 224 tertangkap dan 151 lolos. Semua fault aritmetika (77), enum tidak valid (77), dan quantity di luar 1–50 (70) tertangkap; semua fault semantik harga tidak sesuai katalog (78) dan item tidak dikenal (73) lolos dengan alasan `passed_existing_contract`. Precision `1.0` di semua run, recall rata-rata `0.59732` (`0.5333`–`0.6533`), F1 rata-rata `0.74692`. Contoh tertangkap: `TXN-20261122-QL696` (3 × 12.000 ≠ 41.000). Contoh lolos: `TXN-20261122-TK4XN` (2 × 20.500 = 41.000 konsisten, tetapi harga katalog 18.000).
- **E2 (Completeness):** semua record yang datang dengan kolom hilang atau nilai kosong tertangkap (253 record di 5 run; precision, recall, F1 `1.0`). Sebaliknya, 122 record yang dihilangkan (omission) tidak pernah sampai ke validator dan hanya terlihat lewat rekonsiliasi ID (`completeness_rate` rata-rata `0.9512`). Quarantine rate berkisar `9.7665`–`11.2735`% di sekitar gerbang 10%: empat run `INVALID`, satu run (R03) `VALID` (rincian di bagian 6).
- **E3 (Consistency):** 0 dari 375 fault terdeteksi (recall `0.0`, FN 75 per run, quarantine `0.0%`, batch `VALID`). Rinciannya: relasi menu–stan 102, duplikat bertentangan 88, nama–ID stan 82, dan mahasiswa–jurusan 103. `BatchValidator` memeriksa satu record terhadap kontrak tanpa tabel referensi dan tanpa membandingkan antar-record, sehingga setiap record yang dilihat sendiri tetap sah. Precision dan F1 `N/A` (TP + FP = 0).
- **E4 (Timeliness):** 0 dari 375 fault terdeteksi (recall `0.0`, FN 75 per run), walaupun `sla_breach_count` = 75 di setiap run. Rentang `event_ts` E4 adalah `2026-11-20T07:00:19Z`–`2026-11-23T20:00:00Z`, sedangkan E0 hanya `2026-11-22`. Kedatangan terlambat mencapai lag 345.600 detik (96 jam), timestamp masa depan berlag −86.400 detik, padahal batas SLA 86.400 detik (E0 R01: lag maksimum 46.781 detik). Jenis fault: terlambat 122, masa depan 132, tanggal ID ≠ timestamp 121. Validator hanya memeriksa format timestamp, bukan selisih waktunya.

**Rincian per run E1 (sumber: `experiment_summary.csv`):**

| Run | Operator | Valid | Dikarantina | Quarantine rate | TP / FN | Recall | F1 | Gerbang 10% |
| :---: | :---: | ---: | ---: | ---: | :---: | ---: | ---: | :---: |
| R01 | M1 | 451 | 49 | `9.8%` | 49 / 26 | `0.6533` | `0.7903` | `VALID` |
| R02 | M1 | 460 | 40 | `8.0%` | 40 / 35 | `0.5333` | `0.6956` | `VALID` |
| R03 | M2 | 453 | 47 | `9.4%` | 47 / 28 | `0.6267` | `0.7705` | `VALID` |
| R04 | M2 | 458 | 42 | `8.4%` | 42 / 33 | `0.56` | `0.7179` | `VALID` |
| R05 | M2 | 454 | 46 | `9.2%` | 46 / 29 | `0.6133` | `0.7603` | `VALID` |

### Temuan Full-Stack (5 run, bukti integrasi — tidak masuk statistik di atas)

Sumber: `merged/results_fullstack/GRP-01/fullstack_run_summary.csv` dan `fullstack_pipeline_evidence.json` tiap run.

| Skenario | Anggota / mesin | DAG run | Durasi (dtk) | Cabang | Valid / karantina | Gold `warehouse_exp_db` | dbt test | `warehouse_db` produksi |
| :--- | :--- | :--- | ---: | :--- | :---: | ---: | :---: | :--- |
| `SCN-E0-BASE` | M1 / `PC-M1` | `fs_GRP-01_SCN-E0-BASE_r01_20261213T190105` | `429.758` | `VALID` | 500 / 0 | 462 | 57/57 | 238 (tidak berubah) |
| `SCN-E1-ACC` | M1 / `PC-M1` | `fs_GRP-01_SCN-E1-ACC_r01_20261213T190816` | `381.088` | `VALID` | 451 / 49 | 415 | 57/57 | 238 (tidak berubah) |
| `SCN-E2-COMP` | M2 / `PC-M2` | `fs_GRP-01_SCN-E2-COMP_r01_20261213T204208` | `10.206` | `INVALID` (reject + webhook HTTP 201) | 425 / 54 | 0 | dilewati | 238 (tidak berubah) |
| `SCN-E3-CONS` | M3 / `PC-M3` | `fs_GRP-01_SCN-E3-CONS_r01_20261214T064801` | `344.477` | `VALID` | 500 / 0 | 443 | 57/57 | 329 staging / 0 Gold, sama sebelum dan sesudah |
| `SCN-E4-TIME` | M4 / `HOST-6929f6092f` | `fs_GRP-01_SCN-E4-TIME_r01_20261214T061350` | `407.729` | `VALID` | 500 / 0 | 462 | 57/57 | 238 (tidak berubah) |

Angka valid/karantina Full-Stack sama dengan run R01 Validation-Boundary di setiap skenario. Seluruh run berakhir `airflow_state=success`. Pada E2, cabang `reject_invalid_data` dan `send_validation_webhook_alert` berjalan, sedangkan Spark, dbt, dan pemeriksaan kualitas dilewati, sehingga Gold 0. Pada E0, E1, E3, dan E4, seluruh 57 uji dbt lulus. Jumlah baris Gold lebih kecil dari jumlah record valid karena Silver membuang transaksi `payment_status = FAILED` (38 di Dataset B) lalu mendeduplikasi `transaction_id`.

---

## 6. Data Quality Dimension Analysis

Definisi (dari `experiments/aggregate_results.py`): `completeness_rate` (Eq. 3) = record diterima / record diharapkan; `content_completeness_ratio` (Eq. 2) = record diterima tanpa fault kelengkapan / record diterima; `eq7_completeness_ratio` = record diterima tanpa fault kelengkapan / record diharapkan; `valid_output_ratio` = record valid / record diterima; `post_quarantine_purity` = TN / record valid; `sla_breach_count` = record dengan lag di luar batas SLA 24 jam.

| Scenario | `completeness_rate` | `content_completeness_ratio` | `eq7_completeness_ratio` | `omission_count` | `valid_output_ratio` | `post_quarantine_purity` | `sla_breach_count` |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `SCN-E0-BASE` | `1.0` | `1.0` | `1.0` | `0.0` | `1.0` | `1.0` | `0.0` |
| `SCN-E1-ACC` | `1.0` | `1.0` | `1.0` | `0.0` | `0.9104` | `0.933705` | `0.0` |
| `SCN-E2-COMP` | `0.9512` | `0.89364` | `0.85` | `24.4` | `0.89364` | `1.0` | `0.0` |
| `SCN-E3-CONS` | `1.0` | `1.0` | `1.0` | `0.0` | `1.0` | `0.85` | `0.0` |
| `SCN-E4-TIME` | `1.0` | `1.0` | `1.0` | `0.0` | `1.0` | `0.85` | `75.0` |

*Nilai adalah rata-rata 5 run (`scenario_statistics.csv`).*

- **Completeness (E2).** Fault 15% yang sama menghasilkan keputusan berbeda karena record yang dihilangkan tidak ikut dihitung: `quarantine_rate = (75 − omisi) / (500 − omisi)`. R03, dengan omisi terbanyak (29) dan completeness terendah (`0.942`), justru menjadi satu-satunya run yang lolos gerbang.

| Run | Operator | Diterima | Omisi | Kolom hilang / nilai kosong | Dikarantina | Quarantine rate | Gerbang 10% | `completeness_rate` | `content_completeness_ratio` |
| :---: | :---: | ---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: |
| R01 | M2 | 479 | 21 | 27 / 27 | 54 | `11.2735%` | `INVALID` | `0.958` | `0.887265` |
| R02 | M2 | 476 | 24 | 18 / 33 | 51 | `10.7143%` | `INVALID` | `0.952` | `0.892857` |
| R03 | M2 | 471 | 29 | 15 / 31 | 46 | `9.7665%` | `VALID` | `0.942` | `0.902335` |
| R04 | M3 | 478 | 22 | 24 / 29 | 53 | `11.0879%` | `INVALID` | `0.956` | `0.889121` |
| R05 | M3 | 474 | 26 | 30 / 19 | 49 | `10.3376%` | `INVALID` | `0.948` | `0.896624` |

- **Accuracy (E1).** `post_quarantine_purity` rata-rata `0.933705`: rata-rata 6,6% record di output valid (5,8–7,6% per run) masih membawa fault semantik.
- **Consistency (E3) dan Timeliness (E4).** `post_quarantine_purity` `0.85` di setiap run: 75 dari 500 record valid adalah fault yang tidak terdeteksi. Dimensi kelengkapan tetap `1.0`, sehingga kerusakan ini tidak terlihat dari metrik completeness.
- **Timeliness (E4).** `sla_breach_count` = 75 di setiap run, sedangkan E0–E3 = 0.

| Run E4 | Terlambat | Timestamp masa depan | Tanggal ID ≠ timestamp | `sla_breach_count` | Dikarantina | `min_event_ts` | `max_event_ts` |
| :---: | ---: | ---: | ---: | ---: | ---: | :--- | :--- |
| R01 | 23 | 27 | 25 | 75 | 0 | `2026-11-20T07:42:41Z` | `2026-11-23T20:00:00Z` |
| R02 | 23 | 22 | 30 | 75 | 0 | `2026-11-20T07:36:08Z` | `2026-11-23T20:00:00Z` |
| R03 | 27 | 29 | 19 | 75 | 0 | `2026-11-20T07:12:34Z` | `2026-11-23T20:00:00Z` |
| R04 | 30 | 23 | 22 | 75 | 0 | `2026-11-20T07:00:19Z` | `2026-11-23T20:00:00Z` |
| R05 | 19 | 31 | 25 | 75 | 0 | `2026-11-20T08:59:56Z` | `2026-11-23T20:00:00Z` |

---

## 7. Weighted Quality Score (`WQS`) Calculation & Interpretation

- **Status Konfigurasi (`score_manifest.json`):** `BLOCKED_PENDING_LECTURER_APPROVAL` (`config_approval_status: PENDING_LECTURER_APPROVAL`).
- **Referensi Sumber (`quality_score_summary.csv`):** `07-QUALITY-SCORE/GRP-01/quality_score_summary.csv`; kolom `wqs` bernilai `NOT_AVAILABLE` untuk kelima skenario.
- **Bobot & Formula:** formula `peixoto2025-v1` (Peixoto dkk., 2025). Alasan dari `quality_score_results.json`: *"Dimension weights (w_a, w_c / 4-dim) and CampusFlow accuracy numerator adaptation require explicit lecturer approval."* Bobot `w_a` dan `w_c` di `experiments/configs/quality_score_config.json` masih `null` dan menunggu persetujuan dosen, sehingga kelompok tidak menghitung dan tidak mengarang angka WQS. Bobot contoh dari makalah tidak dipakai. Observasi dimensi yang menjadi masukan WQS tersedia di bagian 6.

---

## 8. Longitudinal Analysis (`LWQS` & `QSD`)

- **Status (`score_manifest.json`):** LWQS `NOT_AVAILABLE`, QSD `NOT_AVAILABLE`.
- **Alasan / Interpretasi (jika valid):** *"Repeatability runs (run_01..run_05) and experimental scenarios (E0..E4) are not chronological historical time blocks; additionally weights, historical_window_m, and decay_parameter_beta are PENDING_LECTURER_APPROVAL."* Lima repetisi per skenario adalah uji pengulangan (*repeatability trials*) yang dijalankan berdekatan dengan seed fault berbeda, bukan blok waktu historis yang kronologis; parameter `historical_window_m` dan `decay_parameter_beta` juga belum disetujui. Karena itu LWQS dan QSD tidak dihitung dan tidak ada grafik longitudinal.

---

## 9. Graphs & Evidence References

- **Grafik Skenario & Variasi Repetisi:**
  - `07-QUALITY-SCORE/GRP-01/figures/scenario_comparison.png` (`scenario_comparison_data.csv`)
  - `07-QUALITY-SCORE/GRP-01/figures/repetition_variation.png` (`repetition_variation_data.csv`)
- **Grafik Longitudinal (`jika valid`):** tidak ada; status `NOT_AVAILABLE` (bagian 8).
- **Bundle & SHA-256 Archive:** `submissions/GRP-01_UAS_BUNDLE.zip` & `submissions/GRP-01_UAS_BUNDLE.sha256`, dibuat dengan `uas-collect.ps1 -GroupId GRP-01 -ResultsDir "$PWD\merged\results\GRP-01"` setelah laporan ini final.

![Gambar 1. Perbandingan skenario E0–E4: metrik dimensi data (kiri) dan kinerja validator (kanan)](../07-QUALITY-SCORE/GRP-01/figures/scenario_comparison.png)

*Gambar 1.* Kiri: completeness `1.0` kecuali E2 (`0.9512`), purity turun di E1 (`0.9337`), E3, dan E4 (`0.85`). Kanan: precision `1.0` di E1 dan E2, recall E1 `0.5973`, E3 dan E4 hanya memiliki accuracy keputusan `0.85` (precision dan F1 `N/A`).

![Gambar 2. Rata-rata dan simpangan baku 5 repetisi per skenario terhadap gerbang 10%](../07-QUALITY-SCORE/GRP-01/figures/repetition_variation.png)

*Gambar 2.* Quarantine rate E1 (rata-rata 8,96%) berada di bawah garis gerbang 10%, E2 (10,64%) sedikit di atasnya, dan E3/E4 di 0%. Error bar recall E1 menunjukkan variasi antar-run (`std 0.049355`).

**Bukti lain:**

- Konsolidasi: `merged/results/GRP-01/multi_env_consolidation_manifest.json`, `group_execution_summary.json`, `experiment_summary.csv`.
- Full-Stack: `merged/results_fullstack/GRP-01/fullstack_run_summary.csv`, `fullstack_execution_manifest.json`, dan `fullstack_pipeline_evidence.json` di `member_Mx/results_fullstack/`.
- Analisis: `07-QUALITY-SCORE/GRP-01/score_manifest.json`, `statistical_summary.json`, `quality_score_results.json`.
- Log observasi: `02-BASELINE/` s.d. `06-TIMELINESS/observation_log.md`.

---

## 10. Limitations, Research Findings & Conclusions

- **Tata Kelola Evidence:**
  - *Validation-Boundary Evidence* (25 run) dipakai untuk membandingkan `E0–E4`, mengukur kinerja deteksi (`TP/FP/TN/FN`, `Recall`), dan mengamati metrik `completeness`, `consistency`, & `timeliness`. Lima run Full-Stack disajikan terpisah sebagai bukti integrasi.
  - Metrik `classifier_accuracy` / `confusion_matrix_accuracy` mengukur akurasi klasifikasi validator dan **bukan** nilai *Data Accuracy* untuk perhitungan WQS; 5 repetisi adalah *repeatability trials* dan bukan deret waktu longitudinal (`LWQS/QSD = NOT_AVAILABLE`).
- **Temuan Keterbatasan Teknis (dari hasil GRP-01, tanpa mengubah kode internal):**
  1. **Fault accuracy semantik lolos.** 151 dari 375 fault E1 (seluruh harga tidak sesuai katalog dan item tidak dikenal) lolos validator kontrak baris-tunggal. Pada Full-Stack E1, 24 dari 26 fault semantik R01 sampai di Gold (2 lainnya terbuang karena `payment_status = FAILED`).
  2. **Validator stateless tidak mendeteksi E3 dan E4.** Recall `0.0` dan FN 75 di kesepuluh run E3 dan E4; quarantine rate `0.0%`, sehingga batch tetap `VALID`.
  3. **Gerbang 10% bergantung pada komposisi fault.** E2 R01, R02, R04, R05 mendapat keputusan `INVALID` (`10.3376`–`11.2735%`), yang di pipeline penuh berarti batch ditolak dan webhook dikirim (terlihat pada Full-Stack E2), sedangkan R03 (`9.7665%`) diteruskan ke hilir justru karena kehilangan 29 record. Pada E1, kelima run lolos (`8.0`–`9.8%`) walaupun 15% record rusak, karena fault semantik tidak ikut terhitung.
  4. **Spark mendeduplikasi tetapi tidak menyelesaikan konflik relasional.** Pada Full-Stack E3, Silver membuang 38 transaksi `FAILED` lalu menghapus 19 versi duplikat berdasarkan timestamp terbaru (500 → 462 → 443 baris Gold), tanpa menilai versi mana yang benar. Sebanyak 48 fault relasional (menu–stan 20, nama stan 15, jurusan 13) tetap tersimpan di Gold.
  5. **Fault timeliness mencapai Gold.** Pada Full-Stack E4, 72 dari 75 fault waktu tersimpan di Gold, dan `gold_agg_rows` menjadi 15 baris (E0: 5), karena pendapatan harian tersebar ke tanggal `2026-11-20` dan `2026-11-23` di luar tanggal kelompok `2026-11-22`.
  6. **`dbt test` 57/57 PASS tidak menjamin kualitas data.** Seluruh uji dbt lulus pada Full-Stack E1, E3, dan E4, padahal Gold memuat fault semantik, relasional, dan waktu di atas.
  7. **Penyimpangan lingkungan yang dicatat apa adanya:**
     - M1: batas CPU `spark-master` dan `spark-worker` dinaikkan dari 1,5 ke 3,0 lewat `docker-compose.override.yml` dan batas tunggu runner dari 420 ke 900 detik, setelah tiga percobaan Full-Stack gagal karena batas waktu (tahap Spark 418–643 detik). Dataset, logika pipeline, dan evaluasi tidak diubah.
     - M3: port Postgres/Gitea (5439/3003), `SPARK_SUBMIT_TIMEOUT` (600 → 1500), retry dan timeout task Spark di DAG, serta pembacaan port di `run_fullstack.py` disesuaikan untuk laptop M3. `warehouse_db` di laptop M3 tidak berada di baseline 238 (staging 329, Gold 0) tetapi tidak berubah selama run.
     - Python M1 3.11.9 dan M3 3.10.11 di bawah syarat 3.12+; preflight tetap lolos. Machine ID M4 tercatat `HOST-6929f6092f` karena run tanpa `-MachineId`.
     - Full-Stack E2 yang dipakai adalah run resmi `fs_GRP-01_SCN-E2-COMP_r01_20261213T204208` (`PC-M2`); run ulang M2 dengan `--force` tidak dipakai.
     - Full-Stack hanya satu run per skenario, jadi tidak dipakai untuk statistik.
- **Informasi Reproduksibilitas:** `dataset_id` `DS-GRP-01`, `generation_seed` `202601`, `formula_version` `peixoto2025-v1`, `configuration_checksum` `52cda3cbb7281e4a0cdc0c1dd69e1b65d4ab260340d2019b3862bdae2375350e`, `experiment_matrix_checksum` `cf06ec774f41582a7cc9f186455bd1dd7b91741fc2bcf469f2a59f803a0f0f69`, `score_manifest.json` (25 run tertelusur di `run_traceability`). `fault_injection_seed` per run:

| Scenario | R01 | R02 | R03 | R04 | R05 |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `SCN-E0-BASE` | `1574241510` | `1580123434` | `1455854206` | `2085941349` | `2041195849` |
| `SCN-E1-ACC` | `4054240050` | `67243314` | `3755542396` | `2917173280` | `3170535292` |
| `SCN-E2-COMP` | `2037936505` | `2182100628` | `429635789` | `3488182414` | `257078103` |
| `SCN-E3-CONS` | `2137158715` | `2866910721` | `3672358492` | `2220013943` | `2873342325` |
| `SCN-E4-TIME` | `262464867` | `1217029895` | `4138353108` | `2334862920` | `292628424` |

- **Ringkasan Observasi Empiris:**
  1. Validator tidak pernah salah menolak data bersih: FP = 0 dan precision `1.0` di setiap run yang memiliki deteksi.
  2. Validator menangkap seluruh fault yang terlihat di dalam satu record (aritmetika, enum, rentang, kolom hilang, nilai kosong): 224 fault E1 dan 253 fault E2.
  3. Validator tidak menangkap fault yang memerlukan referensi, perbandingan antar-record, atau pengecekan waktu: 151 fault semantik E1, 375 fault E3, dan 375 fault E4 lolos.
  4. Gerbang 10% hanya mengukur record yang datang dan ditolak; record yang hilang (E2) dan fault yang lolos (E1, E3, E4) membuat batch tampak lebih sehat daripada isinya.
  5. Pada pipeline penuh, data yang lolos validasi sampai ke Gold `warehouse_exp_db` dengan uji dbt 57/57 lulus, dan `warehouse_db` produksi tidak berubah di kelima run.
