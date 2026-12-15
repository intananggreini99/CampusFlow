# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E3 CONSISTENCY (SCN-E3-CONS)

> **Pengisi bagian ini:** Muhamad Nur Rasyid (NIM `3324600018`) — slot `M4` GRP-01
> **Cakupan:** E3 Validation-Boundary R05 milik M4. Bagian R01–R04 diisi M3 lalu digabung ke file ini (lihat bagian 7).
> **Mesin:** `HOST-6929f6092f` (Windows, Python 3.12.10, mode validation tanpa Docker)
> Semua angka diambil langsung dari `experiment_summary.csv`, `run_manifest.json`, dan `ground_truth_manifest.json` pada run M4.

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, group_date `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E3-CONS` (fault profile `E3_CONSISTENCY`, configured fault rate 0,15 → 75 dari 500 record disuntik fault)
- **Run Number:** `5` (Validation-Boundary, slice M4)
- **Waktu Eksekusi (UTC):** `2026-12-14T04:47:48Z` (execution_id `EXEC-GRP-01-VAL-SCN-E3-CONS-R05-M4-20261214T044748`)

| Run | Mode | Batch ID | fault_injection_seed | injected_payload_checksum_sha256 |
|---|---|---|---|---|
| 5 | validation | `BATCH-GRP-01-SCN-E3-CONS-R05` | 2873342325 | `5c3f253343db25afd9389c3626024534da7905665b8b903d0c14b8e63efb400b` |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:** `uas-preflight.ps1` → `[OK] Klasifikasi mesin: READY_WITH_LIMITATION`. Konfigurasi GRP-01 valid, SHA-256 file terkunci dan Dataset A cocok, `Python 3.12.10 | pydantic 2.14.2 | Dataset A: 500 records | Core matrix: 25 runs`. Dry-run: `Planned Runs: 6`, `RefTime=2026-11-22T20:00:00Z`. Docker tidak dipakai pada mode ini.
- **Checksum Dataset Dasar (`SHA-256`):**
  - canonical_records_sha256: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - raw_file_sha256: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Dataset tetap sama sebelum dan sesudah run (`dataset_immutability_verified = true`).
- **Mode Eksekusi:** `validation`

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R05

| Run | Masuk | Valid | Quarantined | Quarantine rate | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 | Accuracy | TNR | FPR |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 5 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 0,85 | 1,0 | 0,0 |

- **Jumlah Record Masuk:** `500` (75 record berfault, 425 bersih)
- **Jumlah Record Valid:** `500`
- **Jumlah Record Quarantined:** `0`
- **Quarantine Rate (%):** `0,0`
- **Pipeline / Branch Status:** `VALID` / `SUCCESS` (quarantine rate 0% ≤ gerbang 10%)
- **Metrik Deteksi:** `TP=0, FP=0, TN=425, FN=75, Precision=N/A, Recall=0,0, F1=N/A, TNR=1,0, FPR=0,0`
- **Completeness / Arrival Lag:** tidak berlaku untuk E3. Kontrol: expected 500, observed 500, omission 0, completeness_rate 1,0.
- **Durasi Eksekusi:** `0,034771` detik (`per_record_latency_ms = 0,069542`), start = end = `2026-12-14T04:47:48Z`.

**Rincian fault E3 (disuntik / dikarantina / lolos sebagai false negative):**

| Jenis fault | R05 |
|---|---|
| `E3_DUPLICATE_CONFLICT` | 21 / 0 / 21 |
| `E3_STUDENT_MAJOR_MISMATCH` | 23 / 0 / 23 |
| `E3_MENU_STALL_MISMATCH` | 17 / 0 / 17 |
| `E3_STALL_NAME_MISMATCH` | 14 / 0 / 14 |
| **Total** | **75 / 0 / 75** |

---

## 4. Anomali atau Error yang Ditemukan
1. **Semua 75 fault consistency lolos sebagai false negative.** Tidak satu pun record E3 masuk karantina, sehingga `recall = 0,0` dan `detection_rate = 0,0`.
2. **Contoh `E3_DUPLICATE_CONFLICT` (lolos):** `TXN-20261122-T8N84` dibuat dari `TXN-20261122-POTRH` dengan `quantity` dan `total_amount` yang berbeda. Record ini tidak memiliki pasangan yang terdeteksi, jadi tidak ada aturan duplikat yang terpicu di `BatchValidator`.
3. **Contoh `E3_STUDENT_MAJOR_MISMATCH` (lolos):** `TXN-20261122-GOL9D`, field `campus_major` diubah sehingga tidak cocok dengan data mahasiswa (`STD-2024-0xx`). Record tetap lolos karena tiap field masih bertipe benar.
4. **Batch tetap dinyatakan VALID.** Karena quarantine rate 0%, gerbang 10% tidak pernah tercapai, walaupun 15% record rusak.

---

## 5. Diagnosis Kelompok
- **`BatchValidator` memeriksa per baris, bukan antar baris atau antar tabel.** Validator kontrak (pydantic) memeriksa tipe, enum, rentang, dan aritmetika satu record. Validator tidak membandingkan `transaction_id` dengan record lain, tidak mencocokkan `campus_major` dengan tabel mahasiswa, dan tidak mencocokkan nama menu dengan stan.
- **Duplikasi baru terlihat di lapisan hilir.** `E3_DUPLICATE_CONFLICT` lolos dari validasi kontrak, lalu deduplikasi ada di Spark Silver dan konflik kunci ada di dbt/Postgres. Akibatnya record bermasalah masuk ke Bronze dan baru ditangani (atau gagal) di lapisan berikutnya, bukan di karantina.
- **Efek ke angka kualitas.** `quarantine_rate` 0% membuat batch tampak bersih. `accuracy` 0,85 hanya mencerminkan 425 TN dari 500 record; angka ini tidak boleh dibaca sebagai akurasi dimensi Consistency.
- **Rekomendasi.** Tambahkan uji relasional: `unique` pada `transaction_id` di Silver, `relationships` untuk `campus_major` → `dim_students` dan menu → `dim_canteen_stalls`, serta `accepted_values` untuk nama stan. Tanpa uji ini, fault E3 tidak akan pernah masuk karantina.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Preflight / Manifest:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M4/results/GRP-01/group_execution_summary.json`
- **Valid / Quarantine Output:**
  - `member_M4/results/GRP-01/SCN-E3-CONS/run_05/valid_output.json` (berisi 75 record E3 yang lolos)
  - `member_M4/results/GRP-01/SCN-E3-CONS/run_05/quarantine_output.json` (kosong)
  - salinan: `UAS-DATA-QUALITY/05-CONSISTENCY/GRP-01/SCN-E3-CONS/run_05/`
- **Result JSON / Summary CSV:**
  - `member_M4/results/GRP-01/experiment_summary.csv`
  - `member_M4/results/GRP-01/SCN-E3-CONS/run_05/experiment_result.json`
  - `member_M4/results/GRP-01/SCN-E3-CONS/run_05/run_manifest.json` (berisi `environment_identity`, `member_id = M4`)
- **Log / Screenshot (jika ada):**
  - `member_M4/results/GRP-01/SCN-E3-CONS/run_05/execution_log.txt`

---

## 7. Bagian M3 (R01–R04)
*(R01–R04 dijalankan M3. Angka di bawah dibaca dari `member_M3/results/GRP-01/experiment_summary.csv`; detail per run ada di `member_M3/results/GRP-01/SCN-E3-CONS/run_01..04/`.)*

| Run | Operator | Valid | Quarantined | Quarantine rate | Precision | Recall | F1 |
|---|---|---|---|---|---|---|---|
| 1 | M3 | 500 | 0 | 0,0% | N/A | 0,0 | N/A |
| 2 | M3 | 500 | 0 | 0,0% | N/A | 0,0 | N/A |
| 3 | M3 | 500 | 0 | 0,0% | N/A | 0,0 | N/A |
| 4 | M3 | 500 | 0 | 0,0% | N/A | 0,0 | N/A |
| 5 | M4 | 500 | 0 | 0,0% | N/A | 0,0 | N/A |

**Ringkasan gabungan E3 (5 run):** quarantine rate 0,0% pada semua run, recall 0,0, FN 75 per run, accuracy 0,85, branch `VALID`. Jadi 375 fault consistency (5 × 75) lolos tanpa karantina.
