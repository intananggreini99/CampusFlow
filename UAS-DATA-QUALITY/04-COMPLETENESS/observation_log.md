# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E2 COMPLETENESS (SCN-E2-COMP)

> **Pengisi bagian ini:** M3 — Jundullah Al Mudrik (NIM 3324600015), GRP-01  
> **Cakupan M3:** Validation-Boundary R04–R05 sesuai alokasi kelompok. Full-Stack E2 R01 dijalankan oleh M2, sehingga tidak termasuk dalam log slice M3 ini.  
> **Mesin:** `PC-M3`  
> Angka diambil dari `experiment_result.json`, `ground_truth_manifest.json`, dan `run_manifest.json` pada setiap run. Full-Stack, jika dibahas kelompok, harus tetap dipisahkan dari statistik Validation-Boundary.

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, tanggal data `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E2-COMP` (fault profile `E2_COMPLETENESS`, configured fault rate `0,15`)
- **Run Number:** `4, 5` (Validation-Boundary, slice M3)
- **Waktu Eksekusi (UTC):** `2026-12-13T22:16:35Z` (run 04 dan 05)

| Run | Mode | Batch ID | Seed | Record omission | Checksum payload hasil injeksi |
|---|---|---|---:|---:|---|
| 4 | validation | `BATCH-GRP-01-SCN-E2-COMP-R04` | 3488182414 | 22 | `d527452c4cc24796cdbd9a3cb010dfb25d2a722eef15abee018f2caedcfb0cee` |
| 5 | validation | `BATCH-GRP-01-SCN-E2-COMP-R05` | 257078103 | 26 | `6e5c719edf236a202da5d5c253d0cfa34dfbfc1f981b4847dfb18dce26eff60a` |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:** Kedua run Validation-Boundary selesai dengan `execution_status=COMPLETED`; run manifest mencatat operator `M3`, mesin `PC-M3`, dan mode `validation`. Pemeriksaan ini tidak menjalankan layanan Full-Stack.
- **Checksum Dataset Dasar (`SHA-256`):**
  - `canonical_records_sha256`: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - `raw_file_sha256`: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Checksum dataset input pada kedua hasil run cocok dengan checksum kanonis tersebut.
- **Mode Eksekusi:** `validation` (Validation-Boundary)
- **Waktu referensi batch:** `2026-11-22T20:00:00Z`

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R04–R05

| Run | Record masuk | Valid | Quarantined | Quarantine rate | Omitted | Completeness | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 |
|---|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|---:|---:|
| 4 | 478 | 425 | 53 | 11,0879% | 22 | 95,6% | INVALID / REJECTED | 53 | 0 | 425 | 0 | 1,0 | 1,0 | 1,0 |
| 5 | 474 | 425 | 49 | 10,3376% | 26 | 94,8% | INVALID / REJECTED | 49 | 0 | 425 | 0 | 1,0 | 1,0 | 1,0 |

Komposisi fault pada ground truth (masing-masing 75 fault per run):

| Run | Missing field | Missing value | Record omission | Total fault |
|---|---:|---:|---:|---:|
| 4 | 24 | 29 | 22 | 75 |
| 5 | 30 | 19 | 26 | 75 |

- **Rekonsiliasi kelengkapan:** R04 `500 expected – 478 observed = 22 omitted`, completeness `0,956`; R05 `500 expected – 474 observed = 26 omitted`, completeness `0,948`. Seluruh ID yang diharapkan hadir atau tercatat sebagai omisi; `unaccounted_missing_ids=0`.
- **Makna metrik deteksi:** TP/FP/TN/FN dan precision/recall/F1 dievaluasi pada record yang teramati. Record omission dihitung terpisah pada rekonsiliasi dataset, bukan sebagai FN dalam confusion matrix tingkat record.
- **Quarantine rate:** 11,0879% pada R04 dan 10,3376% pada R05; keduanya melewati ambang pipeline 10%, sehingga branch `INVALID` dan pipeline `REJECTED`.
- **Durasi validasi:** R04 `0,021614` detik; R05 `0,025380` detik.

---

## 4. Anomali atau Error yang Ditemukan
1. **Dataset kehilangan transaksi sebelum validasi record.** R04 hanya memuat 478 dari 500 transaksi yang diharapkan (22 omisi); R05 memuat 474 (26 omisi). Kelengkapan turun menjadi 95,6% dan 94,8%.
2. **Fault kelengkapan yang masih teramati seluruhnya dikarantina.** R04 mengarantina 53 record rusak; R05 mengarantina 49. Tidak ada false positive maupun false negative pada record yang masuk.
3. **Kedua batch ditolak.** Quarantine rate R04 11,0879% dan R05 10,3376%, masing-masing melebihi gerbang 10%. Pengurangan jumlah record akibat omission juga tampak pada rekonsiliasi ID expected-vs-observed, bukan pada jumlah karantina.

---

## 5. Diagnosis Kelompok
- Validator kontrak mendeteksi anomali yang masih tampak dalam record, seperti field yang hilang atau nilai kosong, sehingga precision dan recall per-record masing-masing 1,0. Namun, record yang dihilangkan sepenuhnya tidak dapat ditemukan hanya dengan validasi baris; deteksinya memerlukan rekonsiliasi jumlah/ID transaksi terhadap manifest atau sumber yang diharapkan.
- Karena itu, completeness harus dilaporkan terpisah dari quarantine rate. Pada R04–R05, 48 transaksi hilang secara keseluruhan, sedangkan 102 record yang teramati dikarantina. Persentase karantina dihitung dari record teramati dan tidak menggantikan perhitungan kelengkapan terhadap 500 record yang diharapkan.
- Seed berbeda menghasilkan variasi jumlah record omission (22 vs. 26) dan komposisi field/key errors, tetapi kedua run memperlihatkan perilaku yang sama: seluruh fault yang teramati tertangkap dan pipeline ditolak karena quarantine rate melewati ambang.
- **Rekomendasi:** Pertahankan pemeriksaan contract per-record dan tambahkan rekonsiliasi ID transaksi terhadap manifest/sumber upstream sebelum pipeline menandai batch lengkap. Laporkan jumlah omission dan completeness rate sebagai gerbang kualitas tersendiri.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Dataset / Manifest dasar:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_04/run_manifest.json`
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_05/run_manifest.json`
- **Ground truth dan hasil per run:**
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_04/ground_truth_manifest.json`, `injected_dataset.json`, `valid_output.json`, `quarantine_output.json`, `experiment_result.json`
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_05/ground_truth_manifest.json`, `injected_dataset.json`, `valid_output.json`, `quarantine_output.json`, `experiment_result.json`
- **Ringkasan dan log:**
  - `member_M3/results/GRP-01/experiment_summary.csv`
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_04/execution_log.txt`
  - `member_M3/results/GRP-01/SCN-E2-COMP/run_05/execution_log.txt`
