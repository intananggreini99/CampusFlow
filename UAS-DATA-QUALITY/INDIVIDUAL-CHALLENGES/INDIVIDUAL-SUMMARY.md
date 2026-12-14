# INDIVIDUAL CHALLENGE SUMMARY — `3324600018 (Muhamad Nur Rasyid)`

- **Group ID:** `GRP-01` | **Member Role:** `M4`
- **Tanggal Penyelesaian:** `2026-12-14`
- **Status Kesiapan Random Demonstration:** `SIAP UNTUK SEMUA C01–C04`

---

## Bundle Individu

- **Nama file:** `GRP-01_3324600018_INDIVIDUAL_CHALLENGE.zip`
- **Lokasi:** `UAS-DATA-QUALITY/submissions/`
- **SHA-256:** `d16b6e11358796bc34efdaa70258d34691b28c32b10e75ab262716b032e7dcbc`
- **File checksum:** `GRP-01_3324600018_INDIVIDUAL_CHALLENGE.sha256` (UTF-8 tanpa BOM)
- **Catatan:** nilai di atas adalah hash ZIP final di folder `submissions/`. Ringkasan ini ada di dalam ZIP, jadi salinan di dalam ZIP memuat hash build sebelumnya. Acuan resmi tetap file `.sha256`.

---

## Ringkasan Pelaksanaan C01–C04 (Infrastruktur Lokal Sendiri)

| Challenge | Judul | Status Eksekusi | Path Bukti Utama | Temuan Kunci & Checksum / Angka Aktual |
| :---: | :--- | :---: | :--- | :--- |
| **C01** | Fault Diagnosis | `DONE` | `C01-FAULT-DIAGNOSIS/` | E1: recall 0,6533 (TP 49, FN 26); E3: karantina 0, recall 0,0, FN 75 |
| **C02** | Pipeline Recovery | `DONE` | `C02-PIPELINE-RECOVERY/` | `VERIFY-HEALTH` 29/29 cek `[PASS]`, `STATUS: READY`, baseline 238 baris; preflight `-CheckDocker` READY (13 container); `--resume` memulihkan `run_04` saja; `warehouse_db` tetap 238 |
| **C03** | Data Quality Trade-off | `DONE` | `C03-DATA-QUALITY-TRADEOFF/` | E2 quarantine rate 9,77%–11,27% (4 run ditolak, 1 lolos); E4 karantina 0% dengan 75 pelanggaran SLA per run |
| **C04** | Reproducibility | `DONE` | `C04-REPRODUCIBILITY/` | Seed A dua kali = `a226166e…e863f7dc` (sama dengan Dataset B); Seed B = `f64ff123…4262ea3a` (berbeda) |

---

## Refleksi Teknis Singkat per Challenge
1. **C01 (Fault Diagnosis):** Validator menangkap 49 fault struktural E1 (enum, rentang, aritmetika) dan meloloskan 26 fault semantik karena tidak membaca katalog. Seluruh 75 fault E3 lolos karena validator tidak membandingkan record dengan record lain atau dengan data referensi.
2. **C02 (Pipeline Recovery):** `run_manifest.json` milik `run_04` saya hapus, lalu `--resume` melewati empat run yang sudah selesai dan memulihkan `run_04` saja. `-Force` tidak dipakai, dan `warehouse_db` tetap 238 baris.
3. **C03 (Data Quality Trade-off):** Gerbang 10% memakai rasio terhadap record masuk, jadi record omission menggeser rasio. Empat run E2 ditolak dan satu lolos (9,77%). E4 selalu lolos dengan karantina 0% walaupun 15% record melanggar SLA waktu.
4. **C04 (Reproducibility):** Dua pembangkitan dengan seed `202601` memberi hash kanonik yang sama persis dengan Dataset B. Seed `202701` memberi hash berbeda pada 500 record yang tetap sah. Ini membuktikan determinisme dan sekaligus randomisasi yang terkendali.
