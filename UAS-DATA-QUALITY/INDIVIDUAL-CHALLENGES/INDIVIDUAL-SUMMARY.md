# INDIVIDUAL CHALLENGE SUMMARY — `3324600015 (Jundullah Al Mudrik)`

- **Group ID:** `GRP-01` | **Member Role:** `M3`
- **Tanggal Penyelesaian:** `2026-12-14`
- **Status Kesiapan Random Demonstration:** `BELUM SEPENUHNYA TERVERIFIKASI`

---

## Ringkasan Pelaksanaan C01–C04 (Infrastruktur Lokal Sendiri)

| Challenge | Judul | Status Eksekusi | Path Bukti Utama | Temuan Kunci & Checksum / Angka Aktual |
| :---: | :--- | :---: | :--- | :--- |
| **C01** | Fault Diagnosis | `EXECUTED – VERIFICATION PENDING` | `C01-FAULT-DIAGNOSIS/work/GRP-01/` | E1 dan E3 berhasil dijalankan masing-masing 1 kali. Nilai Recall E1 dan jumlah False Negative E3 masih perlu diambil dari `experiment_result.json`. |
| **C02** | Pipeline Recovery | `EXECUTED – VERIFICATION PENDING` | `C02-PIPELINE-RECOVERY/work/GRP-01/` | Preflight `-CheckDocker` berhasil. E0 berhasil dijalankan 5/5 sebelum dan sesudah penghapusan manifest `run_04`. Verifikasi status resume dan jumlah data warehouse masih diperlukan. |
| **C03** | Data Quality Trade-off | `EXECUTED – VERIFICATION PENDING` | `C03-DATA-QUALITY-TRADEOFF/work/GRP-01/` | E2 dan E4 berhasil dijalankan masing-masing 5/5. Ringkasan E2 telah disimpan sebagai `experiment_summary_E2.csv`; angka quarantine rate dan hasil SLA perlu diverifikasi dari kedua CSV. |
| **C04** | Reproducibility | `VERIFIED – HASH COMPARISON` | `C04-REPRODUCIBILITY/` | Seed A menghasilkan SHA-256 identik pada dua kali generate: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`. Seed B menghasilkan hash berbeda: `f64ff123144776b86aee04f0e6dfb27e66e54fa776c415748190d4d04262ea3a`. |

---

## Refleksi Teknis Singkat per Challenge

1. **C01 (Fault Diagnosis):** Eksperimen E1 dan E3 berhasil dieksekusi pada dataset GRP-01 dengan status proses selesai dan tanpa kegagalan eksekusi. Hasil tersebut menjadi dasar untuk menganalisis performa diagnosis pada E1 serta dampak gangguan terhadap False Negative dan quarantine pada E3. Nilai Recall, FN, dan komponen terdampak akan dilengkapi berdasarkan artefak hasil eksperimen.

2. **C02 (Pipeline Recovery):** Preflight berhasil memvalidasi konfigurasi, integritas dataset, lingkungan Python, Docker, Airflow, dan kesiapan database eksperimen. Setelah manifest `run_04` dihapus, eksperimen E0 dijalankan kembali menggunakan opsi `--resume` dan proses melaporkan 5/5 selesai. Namun, status pemulihan setiap run dan jumlah record warehouse masih harus diverifikasi sebelum recovery dinyatakan berhasil sepenuhnya.

3. **C03 (Data Quality Trade-off):** Eksperimen E2 dan E4 berhasil dijalankan masing-masing sebanyak lima kali. Hasil E2 disimpan secara terpisah agar tidak tertimpa oleh ringkasan E4. Analisis akan membandingkan quarantine rate E2 terhadap batas 10% serta memeriksa apakah E4 menghilangkan quarantine dengan konsekuensi pelanggaran SLA.

4. **C04 (Reproducibility):** Pengujian dilakukan dengan menghasilkan dataset dua kali menggunakan Seed A dan satu kali menggunakan Seed B. Dua hasil Seed A memiliki SHA-256 identik, sedangkan Seed B memiliki SHA-256 berbeda. Hasil ini menunjukkan konsistensi keluaran untuk seed yang sama dan perubahan keluaran ketika seed diubah. Perbandingan dengan hash resmi Dataset B kelompok masih perlu dilakukan apabila manifest M1 tersedia.

---

## Status Pengumpulan

- **Individual bundle complete:** `true`
- **Missing items:** `[]`
- **Jumlah file bukti:**
  - C01: `17`
  - C02: `39`
  - C03: `74`
  - C04: `7`
- **Bundle:** `GRP-01_3324600015_INDIVIDUAL_CHALLENGE.zip`
- **SHA-256 bundle:** `d8c1db50d6dd0ebfc934bd15f42c1e60fd54abeb5b3585d4c12bab46adeacf68`

Catatan: Status kelengkapan bundle menunjukkan file bukti yang diwajibkan telah terkumpul menurut pemeriksaan script. Status tersebut tidak otomatis membuktikan bahwa seluruh hasil eksperimen dan analisis sudah benar.
