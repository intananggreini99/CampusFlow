# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

- **Student ID (NIM):** `3324600018`
- **Group ID:** `GRP-01` | **Member Slot:** `M4`
- **Challenge ID:** `C01`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T08:06:19Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Python 3.12.10, mode validation, Docker tidak dipakai)`

## 1. Kondisi Awal & Perintah yang Dijalankan
Dataset: `UAS-DATA-QUALITY/01-ENVIRONMENT/generated/GRP-01/GRP-01_DS-GRP-01.csv` (500 record, canonical SHA-256 `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`).

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E1 --repetitions 1 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C01-FAULT-DIAGNOSIS\work" --member-id M4
python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E3 --repetitions 1 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C01-FAULT-DIAGNOSIS\work" --member-id M4 --resume
```

Kedua perintah berakhir `[COMPLETED] Completed=1/1 Failed=0 DatasetImmutable=True`.

## 2. Expected vs Actual Result

| Aspek | Expected | Actual |
|---|---|---|
| E1 `SCN-E1-ACC` recall | sekitar 0,55–0,68 | **0,6533** (49 dari 75 fault) |
| E1 precision / F1 | tinggi | **1,0** / **0,7903** |
| E1 record valid / karantina | sebagian fault dikarantina | 451 / **49** (quarantine rate 9,8%) |
| E3 `SCN-E3-CONS` karantina | 0 | **0** |
| E3 recall / FN | 0,0 / 75 | **0,0** / **75** |
| Status batch | VALID | **VALID** pada kedua skenario |

Rincian fault E1 yang tertangkap dan yang lolos:

| Jenis fault | Disuntik | Karantina (TP) | Lolos (FN) |
|---|---|---|---|
| `E1_INVALID_ENUM` | 20 | 20 | 0 |
| `E1_OUT_OF_RANGE_QTY` | 15 | 15 | 0 |
| `E1_ARITHMETIC_TOTAL_MISMATCH` | 14 | 14 | 0 |
| `E1_SEMANTIC_PRICE_MISMATCH` | 15 | 0 | **15** |
| `E1_SEMANTIC_UNKNOWN_ITEM` | 11 | 0 | **11** |
| **Total** | **75** | **49** | **26** |

Rincian fault E3: `E3_DUPLICATE_CONFLICT` 22, `E3_MENU_STALL_MISMATCH` 21, `E3_STALL_NAME_MISMATCH` 17, `E3_STUDENT_MAJOR_MISMATCH` 15. Total 75 disuntik, 0 dikarantina, 75 lolos.

### Contoh payload
1. **Tertangkap (E1 aritmetika):** `TXN-20261122-QL696`, `quantity = 3`, `unit_price = 12000`, tetapi `total_amount = 41000`. `error_reasons` = "total_amount (41000.0) does not match quantity (3) * unit_price (12000.0)". Record masuk `quarantine_output.json`.
2. **Lolos - E1 semantik harga:** `TXN-20261122-TK4XN`, item `Soto Ayam Komplit`, `unit_price = 20500`. Harga ini tidak sama dengan katalog stan `STALL-02`, tetapi tipe dan aritmetika tetap benar, jadi record masuk `valid_output.json`.
3. **Lolos - E1 item tidak dikenal:** `TXN-20261122-GOL9D`, `item_name = "Menu Khusus Tidak Terdaftar"`. Field tetap string yang sah, jadi validator meloloskannya.
4. **Lolos - E3 duplikat:** `TXN-20261122-H5OD5` adalah salinan `transaction_id` dengan isi yang berbeda. Record tidak punya pasangan yang diperiksa, jadi tidak ada aturan duplikat yang terpicu.

## 3. Penjelasan Singkat & Diagnosis / Trade-off
- **Komponen yang bekerja:** `BatchValidator` dengan kontrak pydantic memeriksa satu record pada satu waktu: tipe data, enum, rentang nilai, dan aritmetika `quantity * unit_price = total_amount`. Ketiga jenis fault struktural E1 melanggar aturan ini, sehingga 49 record masuk karantina dan `quarantine_output.json` terisi. Quarantine writer juga bekerja: jumlah record di file sama dengan `invalid_records` pada `experiment_result.json`.
- **Komponen yang tidak bekerja:** validator tidak membaca data referensi (katalog harga dan daftar menu stan), sehingga 26 fault semantik E1 lolos. Validator juga tidak membandingkan record dengan record lain atau dengan tabel mahasiswa, sehingga seluruh 75 fault E3 lolos.
- **Bukti hitungan:** `TP = 49`, `FN = 26` pada E1, dan `TP = 0`, `FN = 75`, `TN = 425` pada E3. Angka ini cocok dengan isi `quarantine_output.json` (49 record pada E1, 0 record pada E3).
- **Dampak hilir:** fault E1 semantik menggeser harga dan nama menu di Silver/Gold tanpa peringatan. Fault E3 `duplicate_conflict` baru terlihat di Spark Silver (deduplikasi) atau di dbt/Postgres (kunci unik), sehingga record bermasalah sudah masuk Bronze lebih dulu. Batch E3 tetap `VALID` karena quarantine rate 0% di bawah gerbang 10%, walaupun 15% record rusak.

## 4. Referensi Bukti & Checksum
- **Log / Artifact Path:**
  - `INDIVIDUAL-CHALLENGES/C01-FAULT-DIAGNOSIS/work/GRP-01/SCN-E1-ACC/run_01/` (`execution_log.txt`, `quarantine_output.json`, `valid_output.json`, `experiment_result.json`)
  - `INDIVIDUAL-CHALLENGES/C01-FAULT-DIAGNOSIS/work/GRP-01/SCN-E3-CONS/run_01/` (`execution_log.txt`, `ground_truth_manifest.json`, `experiment_result.json`)
- **Checksum Dataset:** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` (sama sebelum dan sesudah run)
