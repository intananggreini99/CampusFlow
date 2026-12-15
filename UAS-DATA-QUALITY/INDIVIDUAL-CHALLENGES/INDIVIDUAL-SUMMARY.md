# INDIVIDUAL CHALLENGE SUMMARY — `3324600006 (Intan Dwi Anggreini)`

<!-- markdownlint-disable MD013 -->

- **Group ID:** `GRP-01` | **Member Role:** `M1`
- **Tanggal Penyelesaian:** `2026-12-14`
- **Status Kesiapan Random Demonstration:** `SIAP UNTUK SEMUA C01–C04`

---

## Ringkasan Pelaksanaan C01–C04 (Infrastruktur Lokal Sendiri)

| Challenge | Judul | Status Eksekusi | Path Bukti Utama | Temuan Kunci & Checksum / Angka Aktual |
| :---: | :--- | :---: | :--- | :--- |
| **C01** | Fault Diagnosis | `DONE` | `C01-FAULT-DIAGNOSIS/work/GRP-01/` + `diagnosis_report.md` | E1 `recall 0.6533` (TP 49, FN 26 semantik, precision 1.0); E3 `quarantine 0`, `FN 75`; `BatchValidator` hanya memeriksa per record |
| **C02** | Pipeline Recovery | `DONE` | `C02-PIPELINE-RECOVERY/` + `recovery_log.md` | Preflight `-CheckDocker` READY (13 container, Airflow API OK, dbt tersedia); resume: run 1, 2, 3, 5 `SKIPPED_ALREADY_COMPLETED`, `run_04 COMPLETED`; `warehouse_db = 238` |
| **C03** | Data Quality Trade-off | `DONE` | `C03-DATA-QUALITY-TRADEOFF/work/GRP-01/` + `tradeoff_analysis.md` | E2: R01, R02, R04, R05 `INVALID` (10.34–11.27%), R03 `VALID` 9.77% dengan omisi 29; E4: karantina 0%, `sla_breach_count 75` per run |
| **C04** | Reproducibility | `DONE` | `C04-REPRODUCIBILITY/` + `reproducibility_report.md` | Seed A × 2 = `a226166e…f7dc` (identik Dataset B resmi); seed B `202701` = `f64ff123…ea3a`, 500 record valid |

---

## Refleksi Teknis Singkat per Challenge

1. **C01 (Fault Diagnosis):** Dengan mencocokkan `quarantine_output.json` dan `valid_output.json` terhadap `ground_truth_manifest.json`, terlihat bahwa `BatchValidator` menangkap semua fault sintaks dan aritmetika E1 (49) tanpa salah tolak, tetapi meloloskan 26 fault semantik dan seluruh 75 fault E3. Penyebabnya, kontrak hanya memeriksa satu record tanpa katalog menu, tabel referensi, atau perbandingan antar-record, sehingga duplikat dan relasi yang salah masuk ke Silver/Gold dan merusak agregat pendapatan.
2. **C02 (Pipeline Recovery):** Preflight `-CheckDocker` membuktikan stack sehat sebelum gangguan, lalu penghapusan manifest `run_04` mensimulasikan run yang terputus. `--resume` hanya menjalankan ulang `run_04` dan melewati empat run sah, berbeda dengan `-Force` yang menimpa bukti. `warehouse_db` tetap 238 baris, jadi recovery tidak mencemari database produksi dan tidak ada volume yang dihapus.
3. **C03 (Data Quality Trade-off):** Dengan fault 15% yang sama, hanya E2 R03 yang lolos gerbang 10% karena omisinya terbanyak: record yang tidak datang tidak dihitung, sehingga `(75 − 29) / 471 = 9.77%`. E4 lolos dengan karantina 0% walau 75 record per run melanggar SLA 24 jam (`post_quarantine_purity 0.85`). Gerbang 10% perlu dilengkapi pemeriksaan kelengkapan dan ketepatan waktu, karena threshold terlalu ketat memblokir data bersih dan terlalu longgar meloloskan data rusak.
4. **C04 (Reproducibility):** Dua run seed A yang dibangkitkan terpisah menghasilkan `canonical_records_sha256` dan `raw_file_sha256` identik dengan Dataset B resmi, walau `generation_timestamp` berbeda. Seed +100 mengubah kedua hash total dan menghasilkan 500 `transaction_id` yang sama sekali berbeda. Karena itu keempat anggota wajib memakai `generation_seed` yang sama, sedangkan variasi antar-run berasal dari `fault_injection_seed`.
