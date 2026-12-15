# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

<!-- markdownlint-disable MD013 -->

- **Student ID (NIM):** `3324600006`
- **Group ID:** `GRP-01` | **Member Slot:** `M1`
- **Challenge ID:** `C03`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T03:43:08Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Docker Desktop / Python 3.11.9, pydantic 2.14.4)`

> **Tujuan:** Menunjukkan bahwa gerbang 10% (`quarantine_rate`) bisa salah mengambil keputusan: meloloskan batch yang kehilangan data (E2) dan batch yang melanggar SLA waktu (E4).
>
> **Temuan utama:** Dengan fault 15% yang sama, 4 dari 5 run E2 ditolak dan hanya R03 yang lolos (`9.77%`), justru karena record yang hilang paling banyak. Kelima run E4 lolos dengan karantina `0%`, padahal masing-masing membawa 75 pelanggaran SLA.
>
> **Cara membaca:** Setiap langkah di bagian 1 berisi perintah yang dijalankan, screenshot praktikum, lalu **Yang terlihat** (angka atau status yang dibaca dari layar) dan **Mengapa penting** (alasan langkah itu wajib dan apa yang dibuktikannya).

## 1. Kondisi Awal & Perintah yang Dijalankan

**Kondisi awal:** Dataset B GRP-01 tersedia (`500` record). Kode `BatchValidator` dan threshold produksi `max_error_rate_percent = 10%` tidak diubah. Output diarahkan ke folder terisolasi `INDIVIDUAL-CHALLENGES/C03-DATA-QUALITY-TRADEOFF/work/`, bukan ke `04-COMPLETENESS/` atau `06-TIMELINESS/` milik kelompok.

### Langkah 0 — Siapkan variabel sesi dan template laporan

Perintah di laporan ini memakai dua variabel sesi PowerShell. Variabel hilang saat jendela ditutup, jadi definisikan ulang di setiap jendela baru. Template laporan disalin sekali di awal praktikum.

```powershell
$DS = "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv"
$IC = "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES"
Copy-Item "UAS-DATA-QUALITY\templates\challenge_observation_template.md" "$IC\C01-FAULT-DIAGNOSIS\diagnosis_report.md"
Copy-Item "UAS-DATA-QUALITY\templates\challenge_observation_template.md" "$IC\C02-PIPELINE-RECOVERY\recovery_log.md"
Copy-Item "UAS-DATA-QUALITY\templates\challenge_observation_template.md" "$IC\C03-DATA-QUALITY-TRADEOFF\tradeoff_analysis.md"
Copy-Item "UAS-DATA-QUALITY\templates\challenge_observation_template.md" "$IC\C04-REPRODUCIBILITY\reproducibility_report.md"
```

![Gambar 1. Definisi $DS dan $IC, lalu penyalinan empat template laporan](bukti/gambar-01.png)

*Gambar 1. Definisi `$DS` dan `$IC`, lalu penyalinan empat template laporan.*

> **Yang terlihat:** Kedua variabel terdefinisi dan keempat perintah `Copy-Item` selesai tanpa pesan error.
>
> **Mengapa penting:** Semua perintah berikutnya memakai `$DS` dan `$IC`. Bila salah satunya kosong, runner gagal dengan `Group dataset not found` atau menulis bukti ke folder yang salah. Template disalin di awal agar keempat laporan berformat sama dan sudah berada di folder challenge masing-masing, terpisah dari bukti kelompok.

### Langkah 1 — Jalankan E2 lima kali

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E2 --repetitions 5 --mode validation --output-root "$IC\C03-DATA-QUALITY-TRADEOFF\work" --member-id M1
```

![Gambar 15. Lima run E2 ke folder C03](bukti/gambar-15.png)

*Gambar 15. Lima run E2 ke folder C03.*

> **Yang terlihat:** `Completed=5/5 Failed=0 DatasetImmutable=True`.
>
> **Mengapa penting:** E2 menguji kelengkapan data lewat tiga jenis fault: kolom hilang, nilai kosong, dan record yang dihilangkan (omisi). Lima run diperlukan karena komposisi ketiganya berbeda di setiap run, dan perbedaan itulah yang membuat keputusan gerbang berbeda.

### Langkah 2 — Salin ringkasan E2 sebelum menjalankan E4

```powershell
Copy-Item "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\experiment_summary.csv" "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\experiment_summary_E2.csv"
```

![Gambar 16. Penyalinan experiment_summary.csv menjadi experiment_summary_E2.csv](bukti/gambar-16.png)

*Gambar 16. Penyalinan experiment_summary.csv menjadi experiment_summary_E2.csv.*

> **Yang terlihat:** Perintah selesai tanpa error.
>
> **Mengapa penting:** `experiment_summary.csv` ditimpa setiap kali runner dipanggil. Tanpa salinan ini, tabel E2 hilang begitu E4 dijalankan dan harus disusun ulang dari lima `experiment_result.json`.

### Langkah 3 — Jalankan E4 lima kali dengan `--resume`

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E4 --repetitions 5 --mode validation --output-root "$IC\C03-DATA-QUALITY-TRADEOFF\work" --member-id M1 --resume
```

![Gambar 17. Lima run E4 ke folder C03](bukti/gambar-17.png)

*Gambar 17. Lima run E4 ke folder C03.*

> **Yang terlihat:** `Completed=5/5 Failed=0 DatasetImmutable=True`.
>
> **Mengapa penting:** E4 menguji ketepatan waktu: record terlambat, timestamp di masa depan, dan tanggal di ID yang tidak cocok dengan timestamp. `--resume` menjaga run E2 di folder yang sama tetap utuh.

### Langkah 4 — Tampilkan keputusan gerbang 10%

```powershell
Import-Csv "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\experiment_summary_E2.csv" | Select-Object scenario_id, run_number, input_records, omission_count, invalid_records, quarantine_rate_percent, completeness_rate, branch_decision, @{n='gate10'; e={ if ([double]$_.quarantine_rate_percent -gt 10) {'INVALID_REJECT'} else {'VALID_PASS'} }} | Format-Table
```

![Gambar 18. Keputusan gerbang untuk lima run E2](bukti/gambar-18.png)

*Gambar 18. Keputusan gerbang untuk lima run E2.*

> **Yang terlihat:** R01 11,27% INVALID; R02 10,71% INVALID; R03 9,77% VALID; R04 11,09% INVALID; R05 10,34% INVALID. Kolom gate10 yang dihitung sendiri sama dengan branch_decision dari runner.
>
> **Mengapa penting:** Kolom gate10 membuktikan bahwa keputusan runner memang aturan "lebih dari 10% = INVALID". Tabel ini juga memperlihatkan paradoks utama C03: R03 punya completeness terendah (0,942, omisi 29) tetapi menjadi satu-satunya run yang lolos.

```powershell
Import-Csv "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\experiment_summary.csv" | Select-Object scenario_id, run_number, input_records, invalid_records, quarantine_rate_percent, false_negatives, recall, branch_decision | Format-Table
```

![Gambar 19. Keputusan gerbang untuk lima run E4](bukti/gambar-19.png)

*Gambar 19. Keputusan gerbang untuk lima run E4.*

> **Yang terlihat:** Kelima run: input 500, invalid 0, quarantine rate 0,0, false_negatives 75, recall 0,0, branch_decision VALID.
>
> **Mengapa penting:** Gerbang 10% sama sekali tidak bereaksi terhadap pelanggaran waktu: semua batch lolos walau 15% record-nya bermasalah. Inilah contoh false pass yang wajib dibahas di `tradeoff_analysis.md`.

### Langkah 5 — Tampilkan jenis fault waktu dan lag-nya (E4 run_01)

```powershell
$g = Get-Content "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\SCN-E4-TIME\run_01\ground_truth_manifest.json" -Raw | ConvertFrom-Json
$g.records | Where-Object { $_.fault_type } | Group-Object fault_type | ForEach-Object { $lag = $_.Group | ForEach-Object { $_.timeliness_metadata.arrival_lag_seconds } | Measure-Object -Minimum -Maximum; "{0}: {1} record, lag {2} s.d. {3} detik" -f $_.Name, $_.Count, $lag.Minimum, $lag.Maximum }
```

![Gambar 20. Jenis fault waktu dan rentang lag di E4 run_01](bukti/gambar-20.png)

*Gambar 20. Jenis fault waktu dan rentang lag di E4 run_01.*

> **Yang terlihat:** E4_TXN_DATE_MISMATCH 25 record, lag 176.156–217.039 detik; E4_DELAYED_ARRIVAL 23 record, lag 345.600 detik; E4_FUTURE_EVENT_TIMESTAMP 27 record, lag −86.400 detik. Totalnya 75.
>
> **Mengapa penting:** Lag dibandingkan dengan batas SLA 86.400 detik (24 jam). Ketiga jenis melanggarnya: terlambat 96 jam, selisih 49–60 jam, atau 24 jam di masa depan. Validator hanya memeriksa format timestamp, bukan selisih waktunya, sehingga pelanggaran ini hanya terlihat di ground truth.

### Langkah 6 — Simpan potongan output E2 run_03

```powershell
$r = "$IC\C03-DATA-QUALITY-TRADEOFF\work\GRP-01\SCN-E2-COMP\run_03"
(Get-Content "$r\quarantine_output.json" -Raw | ConvertFrom-Json) | Select-Object -First 3 | ConvertTo-Json -Depth 6 | Set-Content "$IC\C03-DATA-QUALITY-TRADEOFF\potongan_E2_run03_quarantine.json"
```

![Gambar 21. Isi potongan_E2_run03_quarantine.json](bukti/gambar-21.png)

*Gambar 21. Isi potongan_E2_run03_quarantine.json.*

> **Yang terlihat:** Entri pertama: TXN-20261122-GOL9D (Soto Daging Sapi) tanpa kolom student_name. error_reasons: field student_name, pesan Field required, tipe `missing`; rejected_at 2026-12-14T03:43:09Z.
>
> **Mengapa penting:** Membuktikan bahwa fault "kolom hilang" tertangkap validator dengan alasan per kolom. Checklist C03 meminta potongan output, dan tiga record dalam file kecil lebih mudah diperiksa daripada file penuh.

```powershell
(Get-Content "$r\valid_output.json" -Raw | ConvertFrom-Json) | Select-Object -First 3 | ConvertTo-Json -Depth 6 | Set-Content "$IC\C03-DATA-QUALITY-TRADEOFF\potongan_E2_run03_valid.json"
```

![Gambar 22. Isi potongan_E2_run03_valid.json](bukti/gambar-22.png)

*Gambar 22. Isi potongan_E2_run03_valid.json.*

> **Yang terlihat:** Record valid pertama TXN-20261122-YZK54 (Intan Nuraini, Nasi Rames Barokah 5 × 15.000 = 75.000) dengan 15 kolom lengkap.
>
> **Mengapa penting:** Pembanding untuk Gambar 21: record yang lolos utuh dan konsisten. Record yang dihilangkan (omisi) tidak muncul di kedua file. Ketiadaannya hanya terlihat lewat dataset_level_reconciliation di `experiment_result.json`, bukan lewat validator.

## 2. Expected vs Actual Result

- **Expected:** Tabel perbandingan 5 run E2 dan 5 run E4 yang memperlihatkan efek variasi komposisi fault (*omission* vs *missing value*) terhadap gerbang `10%`; E4 lolos dengan karantina `0%` walau membawa SLA breach.
- **Actual:** E2: 4 run `INVALID` (R01 `11.27%`, R02 `10.71%`, R04 `11.09%`, R05 `10.34%`) dan 1 run `VALID` (R03 `9.77%`, omisi terbanyak `29`). E4: kelima run `VALID`, karantina `0%`, `FN 75`, `sla_breach_count 75` per run. Kolom `gate10` hitungan sendiri sama dengan `branch_decision` runner. **Status: sesuai expected.**

### E2 (Completeness)

| Run | Diterima | Omisi | Kolom hilang / nilai kosong | Dikarantina | `quarantine_rate_percent` | Gerbang 10% | `completeness_rate` |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| R01 | `479` | `21` | `27 / 27` | `54` | `11.2735` | `INVALID` | `0.958` |
| R02 | `476` | `24` | `18 / 33` | `51` | `10.7143` | `INVALID` | `0.952` |
| R03 | `471` | `29` | `15 / 31` | `46` | `9.7665` | **`VALID`** | `0.942` |
| R04 | `478` | `22` | `24 / 29` | `53` | `11.0879` | `INVALID` | `0.956` |
| R05 | `474` | `26` | `30 / 19` | `49` | `10.3376` | `INVALID` | `0.948` |

*Kolom hilang dan nilai kosong diambil dari `injected_by_type` di `ground_truth_manifest.json` tiap run; jumlah keduanya sama dengan record yang dikarantina.* Di kelima run, precision dan recall `1.0`, dan `425` record valid semuanya bersih.

### E4 (Timeliness)

| Run | Terlambat | Masa depan | Tanggal ID ≠ timestamp | Dikarantina | Gerbang 10% | `sla_breach_count` |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| R01 | `23` | `27` | `25` | `0 (0%)` | `VALID` | `75` |
| R02 | `23` | `22` | `30` | `0 (0%)` | `VALID` | `75` |
| R03 | `27` | `29` | `19` | `0 (0%)` | `VALID` | `75` |
| R04 | `30` | `23` | `22` | `0 (0%)` | `VALID` | `75` |
| R05 | `19` | `31` | `25` | `0 (0%)` | `VALID` | `75` |

Lag E4 run_01 terhadap batas SLA `86400` detik (24 jam, acuan `2026-11-22T20:00:00Z`): terlambat `345600` detik (96 jam), timestamp masa depan `-86400` detik, tanggal ID tidak cocok `176156–217039` detik (49–60 jam).

## 3. Penjelasan Singkat & Diagnosis / Trade-off

- **Mengapa fault 15% yang sama memberi keputusan berbeda di E2:** record yang dihilangkan (omisi) tidak pernah datang, jadi tidak masuk pembilang maupun penyebut. `quarantine_rate = (75 − omisi) / (500 − omisi)`. R03: `46 / 471 = 9.77%` → VALID; R01: `54 / 479 = 11.27%` → INVALID. Dari rumus ini, run dengan omisi `28` atau lebih selalu lolos gerbang: semakin banyak data hilang, semakin mudah batch dinyatakan VALID.
- **Hubungan `quarantine_rate` dan `completeness_rate`:** `completeness = (500 − omisi) / 500`. Run dengan completeness terendah (R03, `0.942`) justru punya quarantine rate terendah. Gerbang 10% tidak melihat data yang tidak datang; record hilang hanya terlihat lewat `dataset_level_reconciliation` (`expected_count 500`, `observed_count 471`, `omission_count 29`).
- **Mengapa E4 karantina `0%` bukan berarti aman:** validator memeriksa format timestamp, bukan selisih waktunya. `75` record per run melanggar SLA 24 jam. `post_quarantine_purity = TN / jumlah record valid` hanya `425 / 500 = 0.85` di E4 (di E2 `425 / 425 = 1.0`).
- **False pass:** E2 R03 lolos padahal 29 transaksi (`5.8%`) tidak pernah sampai, sehingga Gold dan agregat pendapatan harian kurang. E4 lolos dengan 15% record melanggar SLA, sehingga laporan "real-time" berisi data basi atau bertanggal masa depan.
- **False rejection:** E2 R01 ditolak padahal `425` record valid bersih. Seluruh batch diblokir, Gold tidak bertambah, dan dashboard terlambat.
- **Threshold terlalu ketat (1–2%):** hampir setiap batch ditolak oleh segelintir record rusak, data selalu tertunda, dan alert menjadi kebisingan yang diabaikan.
- **Threshold terlalu longgar (25–30%):** batch dengan seperempat data rusak masuk Gold, dan angka bisnis salah tanpa peringatan.
- **Kesimpulan:** gerbang 10% hanya mengukur record yang datang lalu ditolak. Ia perlu dilengkapi pemeriksaan kelengkapan (jumlah diterima vs diharapkan) dan ketepatan waktu (lag > 24 jam). `classifier_accuracy` mengukur ketepatan validator, bukan *Data Accuracy*. Threshold produksi tidak diubah selama challenge.

## 4. Referensi Bukti & Checksum (jika relevan)

- **Log / Artifact Path:** path relatif terhadap `$IC\C03-DATA-QUALITY-TRADEOFF\`. Arti tiap file:

| Bukti | Yang dilihat | Yang dibuktikan |
| :--- | :--- | :--- |
| `work\GRP-01\experiment_summary_E2.csv` | Lima baris E2: input, omisi, invalid, quarantine rate, completeness, branch_decision | Keputusan gerbang tiap run dan hubungannya dengan omisi |
| `work\GRP-01\experiment_summary.csv` | Lima baris E4: karantina 0, FN 75, VALID | Gerbang 10% tidak bereaksi terhadap pelanggaran waktu |
| `work\GRP-01\SCN-E2-COMP\run_03\quarantine_output.json` | 46 entri: Field required, valid string, minimal 2 karakter, pola STD-YYYY-NNN/STALL-NN | Kolom hilang dan nilai kosong selalu tertangkap |
| `work\GRP-01\SCN-E2-COMP\run_03\experiment_result.json` | dataset_level_reconciliation: expected 500, observed 471, omisi 29, daftar 29 ID | Record hilang hanya terlihat lewat rekonsiliasi jumlah |
| `work\GRP-01\SCN-E4-TIME\run_01\ground_truth_manifest.json` | timeliness_metadata per record: event_timestamp, arrival, lag, max_staleness | Pelanggaran SLA per record |
| `work\GRP-01\SCN-E4-TIME\run_01\experiment_result.json` | timeliness_summary: on_time 425, sla_breach_count 75 | Ringkasan pelanggaran waktu yang tidak terlihat di karantina |
| `potongan_E2_run03_quarantine.json`, `potongan_E2_run03_valid.json` | Tiga record pertama tiap file | Potongan output yang diminta checklist C03 |

- **Checksum / Hash (jika ada):** Dataset B canonical `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`, tidak berubah selama 10 run (`DatasetImmutable=True`).

### Evidence checklist spesifikasi

| Item checklist (`challenges/C03-DATA-QUALITY-TRADEOFF.md`, butir 8) | Status | Bukti |
| :--- | :---: | :--- |
| `work/GRP-01/experiment_summary.csv` | ✓ | Langkah 4 (Gambar 19, E4); salinan E2 `experiment_summary_E2.csv` (Gambar 18) |
| Potongan `valid_output.json` dan `quarantine_output.json` untuk satu run E2 | ✓ | Langkah 6 (Gambar 21–22, run_03) |
| `tradeoff_analysis.md` (false pass vs false rejection) | ✓ | Bagian 3 laporan ini |

Kondisi gagal di spesifikasi (mengubah `max_error_rate_percent` atau `BatchValidator`, mencampur hasil ke `04-COMPLETENESS/`, menyamakan `classifier_accuracy` dengan *Data Accuracy*) tidak terjadi.
