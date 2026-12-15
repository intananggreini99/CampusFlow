# LOG OBSERVASI EKSPERIMEN UAS CAMPUSFLOW — E3 CONSISTENCY (SCN-E3-CONS)

> **Pengisi bagian ini:** M3 — Jundullah Al Mudrik (NIM 3324600015), GRP-01  
> **Cakupan M3:** Validation-Boundary R01–R04 dan Full-Stack R01 sesuai alokasi kelompok. Full-Stack dicatat terpisah dan tidak digabungkan ke statistik Validation-Boundary.  
> **Mesin:** `PC-M3`  
> Angka diambil dari artefak hasil run M3, termasuk `experiment_result.json`, `ground_truth_manifest.json`, `run_manifest.json`, dan bukti pipeline Full-Stack.

---

## 1. Identitas Run
- **Group ID:** `GRP-01`
- **Dataset ID:** `DS-GRP-01` (Dataset B, generation_seed `202601`, tanggal data `2026-11-22`, 500 record)
- **Scenario ID:** `SCN-E3-CONS` (fault profile `E3_CONSISTENCY`, configured fault rate `0,15` → 75 record berfault per run)
- **Run Number:** `1, 2, 3, 4` (Validation-Boundary) dan `1` (Full-Stack)
- **Waktu Eksekusi (UTC):** Validation-Boundary `2026-12-13T22:16:35Z` (R01–R03) dan `2026-12-13T22:16:36Z` (R04); Full-Stack mulai `2026-12-14T06:48:01Z`

| Run | Mode | Batch ID | Seed | Checksum payload hasil injeksi |
|---|---|---|---:|---|
| 1 | validation | `BATCH-GRP-01-SCN-E3-CONS-R01` | 2137158715 | `144db18f6a86730314cd6f5b11cd0534aef0373aba1531f4041462b83230183a` |
| 2 | validation | `BATCH-GRP-01-SCN-E3-CONS-R02` | 2866910721 | `1812f66cd2ba57eb4d77c9b11af395daf81aec384c10ccd74757677ed67fbaa3` |
| 3 | validation | `BATCH-GRP-01-SCN-E3-CONS-R03` | 3672358492 | `15a58e046eb06016e39e218e15c27e620c3d8525e759235cb758dd246d352f4d` |
| 4 | validation | `BATCH-GRP-01-SCN-E3-CONS-R04` | 2220013943 | `5fe456f52e3c0e0675b778e49f1ef8626ec5e69c41111eefe185513ae9361a81` |
| 1 | fullstack | `FS-BATCH-GRP-01-SCN-E3-CONS-R01` | 2137158715 | `144db18f6a86730314cd6f5b11cd0534aef0373aba1531f4041462b83230183a` |

---

## 2. Kondisi Awal (Pre-Run State)
- **Status Service / Environment:**
  - Validation-Boundary: seluruh empat run tercatat `execution_status=COMPLETED`, operator `M3`, mesin `PC-M3`, dan mode `validation`.
  - Full-Stack: run tercatat selesai; Airflow DAG berstatus `success` dan semua task pipeline yang dijalankan berhasil.
- **Checksum Dataset Dasar (`SHA-256`):**
  - `canonical_records_sha256`: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - `raw_file_sha256`: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Checksum dataset input pada seluruh run cocok dengan checksum kanonis tersebut.
- **Mode Eksekusi:** `validation` (R01–R04, statistik utama) dan `fullstack` (R01, temuan terpisah)

---

## 3. Hasil yang Diamati (Observed Results)

### 3.1 Validation-Boundary R01–R04

| Run | Masuk | Valid | Quarantined | Quarantine rate | Branch / Pipeline | TP | FP | TN | FN | Precision | Recall | F1 | TNR | FPR | Durasi |
|---|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 1,0 | 0,0 | 0,013711 dtk |
| 2 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 1,0 | 0,0 | 0,015648 dtk |
| 3 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 1,0 | 0,0 | 0,014195 dtk |
| 4 | 500 | 500 | 0 | 0,0% | VALID / SUCCESS | 0 | 0 | 425 | 75 | N/A | 0,0 | N/A | 1,0 | 0,0 | 0,014598 dtk |

Komposisi 75 fault konsistensi yang disuntikkan per run:

| Run | Mismatch stall | Mismatch major mahasiswa | Mismatch menu-stall | Konflik duplikat | Total fault |
|---|---:|---:|---:|---:|---:|
| 1 | 17 | 15 | 21 | 22 | 75 |
| 2 | 24 | 21 | 13 | 17 | 75 |
| 3 | 15 | 25 | 23 | 12 | 75 |
| 4 | 12 | 19 | 28 | 16 | 75 |

- **Ringkasan empat run:** 2.000 record masuk dan valid; 0 dikarantina. Seluruh 300 fault E3 terlewat sebagai false negative; 1.700 record bersih tercatat sebagai true negative. Recall `0,0`, accuracy `0,85`, TNR `1,0`, FPR `0,0`. Precision dan F1 `N/A` karena tidak ada true positive maupun false positive (tidak ada prediksi karantina).
- **Completeness:** expected 500, observed 500, omission 0, completeness rate `1,0` di setiap run. E3 menguji konsistensi, bukan omission.
- Pada semua run, `evaluation_valid=true` dan rekonsiliasi record tetap valid. Tidak ada record yang dikarantina meskipun ground truth berisi 75 fault per run.

### 3.2 Full-Stack R01 (terpisah dari statistik Validation-Boundary)
- **DAG run:** `fs_GRP-01_SCN-E3-CONS_r01_20261214T064801`, Airflow `success`
- **Durasi Airflow / pipeline:** `344,477 detik`; tahap Spark `run_spark_transformations` sukses dalam `285,933 detik`.
- **Jumlah Record Masuk / Valid / Quarantined:** `500 / 500 / 0`
- **Quarantine rate dan status:** `0,0%`, branch `VALID`, pipeline `SUCCESS`
- **Metrik deteksi:** `TP=0, FP=0, TN=425, FN=75`; precision `N/A`, recall `0,0`, F1 `N/A`, TNR `1,0`, FPR `0,0`.
- **Warehouse eksperimen dan dbt:** `443` baris pada tabel gold fact (`gold_fct_rows`); seluruh `57` uji dbt lulus, `0` gagal. Angka baris warehouse tidak mengubah hasil deteksi tingkat record di atas.
- Payload injeksi sama dengan Validation-Boundary R01 karena seed sama. Full-Stack juga menerima seluruh fault tanpa mengarantina record.

---

## 4. Anomali atau Error yang Ditemukan
1. **Seluruh fault relasional lolos validasi.** Pada masing-masing run Validation-Boundary, 75 fault (kombinasi mismatch nama kantin, jurusan mahasiswa, relasi menu-kantin, dan konflik duplikat) menjadi false negative. Tidak ada false positive.
2. **Contoh fault yang luput (R01):** transaksi `TXN-20261122-MAN9L` memiliki `E3_MENU_STALL_MISMATCH` dan alasan evaluasi `passed_existing_contract`; record tetap berada di output valid.
3. **Batch tetap berstatus sukses meski memiliki fault.** Quarantine rate `0,0%` membuat branch `VALID` / pipeline `SUCCESS` untuk keempat run. Full-Stack R01 memperlihatkan hasil yang sama: Airflow sukses, tidak ada karantina, tetapi 75 false negative.
4. **Uji dbt Full-Stack lulus 57/57.** Lulusnya rangkaian uji yang ada tidak membuktikan empat jenis konsistensi E3 telah diperiksa; fault-fault tersebut tetap lolos ke alur Full-Stack.

---

## 5. Diagnosis Kelompok
- Validator kontrak yang berjalan di batas validasi menangani aturan per-record, tetapi hasil E3 menunjukkan belum ada pemeriksaan yang efektif untuk relasi lintas entitas maupun konflik lintas record yang disuntikkan. Nilai-nilai salah yang tetap lolos aturan kontrak dasar tidak memicu karantina.
- Validasi baris saja tidak cukup untuk menguji konsistensi referensial. Pemeriksaan perlu membandingkan stall dengan sumber referensi kantin, menu dengan stall yang valid, serta mahasiswa dengan referensi identitas/atribut yang sesuai. Konflik duplikat membutuhkan aturan eksplisit pada kunci transaksi dan penanganan duplikasi yang bertentangan.
- Keempat run menggunakan checksum dataset dasar yang sama; seed fault berbeda menghasilkan variasi komposisi fault, tetapi tidak mengubah hasil deteksi. Seluruh 300 fault dalam slice M3 terlewat. Ini menunjukkan celah sistematis pada cakupan aturan, bukan false negative acak karena satu seed.
- Hasil Full-Stack memperkuat temuan: data berfault tetap menghasilkan branch `VALID` / pipeline `SUCCESS`, dan 57 uji dbt yang tersedia tidak menangkap kondisi E3 pada run ini.
- **Rekomendasi:** Tambahkan pemeriksaan referensial/relasional dan konflik duplikat sebelum keputusan branch, lalu buat uji dbt khusus untuk hubungan menu-kantin, mahasiswa-kantin sesuai aturan bisnis, serta konsistensi kunci transaksi. Tambahkan kasus uji yang gagal bila setiap jenis fault E3 lolos.

---

## 6. Bukti Pendukung (Evidence Paths)
- **Dataset / Manifest dasar:**
  - `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_dataset_manifest.json`
  - `member_M3/results/GRP-01/SCN-E3-CONS/run_0X/run_manifest.json`
  - `member_M3/results_fullstack/GRP-01/SCN-E3-CONS/run_01/run_manifest.json`
- **Validation-Boundary R01–R04:**
  - Setiap folder `member_M3/results/GRP-01/SCN-E3-CONS/run_01/` hingga `run_04/` berisi `ground_truth_manifest.json`, `injected_dataset.json`, `valid_output.json`, `quarantine_output.json`, `experiment_result.json`, dan `execution_log.txt`.
  - Contoh false negative R01: `member_M3/results/GRP-01/SCN-E3-CONS/run_01/experiment_result.json` dan `valid_output.json` (transaksi `TXN-20261122-MAN9L`).
- **Full-Stack R01:**
  - `member_M3/results_fullstack/GRP-01/SCN-E3-CONS/run_01/experiment_result.json`
  - `member_M3/results_fullstack/GRP-01/SCN-E3-CONS/run_01/ground_truth_manifest.json`
  - `member_M3/results_fullstack/GRP-01/SCN-E3-CONS/run_01/fullstack_pipeline_evidence.json`
  - `member_M3/results_fullstack/GRP-01/SCN-E3-CONS/run_01/execution_log.txt`
- **Ringkasan:** `member_M3/results/GRP-01/experiment_summary.csv` dan `member_M3/results_fullstack/GRP-01/experiment_summary.csv`


---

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

