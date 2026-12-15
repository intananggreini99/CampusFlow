# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

<!-- markdownlint-disable MD013 -->

- **Student ID (NIM):** `3324600006`
- **Group ID:** `GRP-01` | **Member Slot:** `M1`
- **Challenge ID:** `C01`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T02:11:58Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Docker Desktop / Python 3.11.9, pydantic 2.14.4)`

> **Tujuan:** Membuktikan fault mana yang tertangkap `BatchValidator` dan mana yang lolos, dengan membandingkan output validator terhadap kunci jawaban (`ground_truth_manifest.json`).
>
> **Temuan utama:** E1 mengkarantina 49 dari 75 record berfault (`recall 0.6533`), sedangkan E3 tidak mengkarantina satu pun (`FN 75`). Penyebabnya sama: `BatchValidator` hanya memeriksa satu record terhadap kontrak, tanpa data referensi dan tanpa membandingkan antar-record.
>
> **Cara membaca:** Setiap langkah di bagian 1 berisi perintah yang dijalankan, screenshot praktikum, lalu **Yang terlihat** (angka atau status yang dibaca dari layar) dan **Mengapa penting** (alasan langkah itu wajib dan apa yang dibuktikannya).

## 1. Kondisi Awal & Perintah yang Dijalankan

**Kondisi awal:** Dataset B GRP-01 tersedia di `01-ENVIRONMENT/generated/GRP-01/` (`500` record, canonical `a226166e…f7dc`), `group_config.json` valid, dan seluruh output diarahkan ke folder terisolasi `INDIVIDUAL-CHALLENGES/C01-FAULT-DIAGNOSIS/work/` (tidak menyentuh `experiments/results/` maupun folder bukti kelompok). `BatchValidator` tidak diubah.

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

### Langkah 1 — Jalankan E1 satu kali

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E1 --repetitions 1 --mode validation --output-root "$IC\C01-FAULT-DIAGNOSIS\work" --member-id M1
```

![Gambar 2. Run E1 ke folder C01](bukti/gambar-02.png)

*Gambar 2. Run E1 ke folder C01.*

> **Yang terlihat:** `[COMPLETED] Group=GRP-01 Completed=1/1 Failed=0 DatasetImmutable=True`; ringkasan ditulis ke `C01-FAULT-DIAGNOSIS\work\GRP-01\`.
>
> **Mengapa penting:** E1 menyuntikkan 75 fault akurasi (sintaks, aritmetika, semantik) ke salinan Dataset B. Satu run cukup karena seed fault diturunkan dari grup, skenario, dan nomor run, sehingga hasilnya identik dengan E1 R01 kelompok dan bisa dibandingkan langsung. `DatasetImmutable=True` memastikan Dataset B asli tidak ikut berubah.

### Langkah 2 — Jalankan E3 ke folder yang sama dengan `--resume`

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E3 --repetitions 1 --mode validation --output-root "$IC\C01-FAULT-DIAGNOSIS\work" --member-id M1 --resume
```

![Gambar 3. Run E3 ke folder C01 dengan --resume](bukti/gambar-03.png)

*Gambar 3. Run E3 ke folder C01 dengan --resume.*

> **Yang terlihat:** `Completed=1/1 Failed=0 DatasetImmutable=True` untuk E3.
>
> **Mengapa penting:** E3 menguji konsistensi antar-record: duplikat ID, relasi menu–stan, ID–nama stan, dan mahasiswa–jurusan. `--resume` (sesuai spesifikasi C01) melewati run yang sudah COMPLETED, jadi run E1 di folder yang sama aman. Tanpa `--resume`, perintah yang tidak sengaja diulang berhenti dengan `[BLOCKED / ERROR] Run already completed`.

### Langkah 3 — Bandingkan confusion matrix E1 dan E3

```powershell
"SCN-E1-ACC","SCN-E3-CONS" | ForEach-Object { $e = (Get-Content "$IC\C01-FAULT-DIAGNOSIS\work\GRP-01\$_\run_01\experiment_result.json" -Raw | ConvertFrom-Json).ground_truth_comparison.record_level_evaluation; [pscustomobject]@{ Skenario=$_; TP=$e.confusion_matrix.true_positives; FP=$e.confusion_matrix.false_positives; TN=$e.confusion_matrix.true_negatives; FN=$e.confusion_matrix.false_negatives; Precision=$e.metrics.precision; Recall=$e.metrics.recall; QRate=$e.metrics.quarantine_rate_percent } } | Format-Table
```

![Gambar 4. Confusion matrix E1 dan E3 dalam satu tabel](bukti/gambar-04.png)

*Gambar 4. Confusion matrix E1 dan E3 dalam satu tabel.*

> **Yang terlihat:** E1: TP 49, FP 0, TN 425, FN 26, precision 1,0, recall 0,6533, QRate 9,8. E3: TP 0, FP 0, TN 425, FN 75, recall 0,0, QRate 0,0. Precision E3 kosong karena pembaginya nol.
>
> **Mengapa penting:** Ini angka inti C01. TP dan FN dihitung dengan mencocokkan output validator ke kunci jawaban, bukan dari laporan validator sendiri. FP 0 di kedua run berarti tidak ada record bersih yang ikut ditolak, jadi masalahnya murni fault yang lolos. TN 425 adalah 500 record dikurangi 75 record berfault.

### Langkah 4 — Tampilkan jenis fault yang disuntikkan

```powershell
(Get-Content "$IC\C01-FAULT-DIAGNOSIS\work\GRP-01\SCN-E1-ACC\run_01\ground_truth_manifest.json" -Raw | ConvertFrom-Json).injected_by_type
```

![Gambar 5. Jenis fault E1 dari kunci jawaban](bukti/gambar-05.png)

*Gambar 5. Jenis fault E1 dari kunci jawaban.*

> **Yang terlihat:** Arithmetic total mismatch 14, semantic price mismatch 15, semantic unknown item 11, invalid enum 20, out-of-range qty 15. Totalnya 75.
>
> **Mengapa penting:** Rincian ini menjelaskan asal FN 26: price mismatch 15 + unknown item 11 = 26, yaitu dua jenis fault semantik yang hanya bisa dideteksi dengan katalog menu. Tiga jenis lainnya (14 + 20 + 15 = 49) sama persis dengan TP.

```powershell
(Get-Content "$IC\C01-FAULT-DIAGNOSIS\work\GRP-01\SCN-E3-CONS\run_01\ground_truth_manifest.json" -Raw | ConvertFrom-Json).injected_by_type
```

![Gambar 6. Jenis fault E3 dari kunci jawaban](bukti/gambar-06.png)

*Gambar 6. Jenis fault E3 dari kunci jawaban.*

> **Yang terlihat:** Menu–stall mismatch 21, duplicate conflict 22, stall name mismatch 17, student–major mismatch 15. Totalnya 75.
>
> **Mengapa penting:** Keempat jenis E3 butuh record lain (duplikat ID) atau tabel referensi (menu per stan, jurusan per mahasiswa) untuk dideteksi. BatchValidator tidak punya keduanya, sehingga seluruh 75 fault lolos. Inilah penjelasan FN 75 di Gambar 4.

### Langkah 5 — Tampilkan satu payload yang dikarantina

```powershell
(Get-Content "$IC\C01-FAULT-DIAGNOSIS\work\GRP-01\SCN-E1-ACC\run_01\quarantine_output.json" -Raw | ConvertFrom-Json) | Where-Object { $_.record.transaction_id -eq "TXN-20261122-QL696" } | ConvertTo-Json -Depth 6
```

![Gambar 7. Payload TXN-20261122-QL696 di quarantine_output.json E1](bukti/gambar-07.png)

*Gambar 7. Payload TXN-20261122-QL696 di quarantine_output.json E1.*

> **Yang terlihat:** Annisa Permata membeli Roti Bakar Coklat Keju di Kedai Kopi Mahasiswa: quantity 3 × unit_price 12.000 = 36.000, tetapi total_amount 41.000. error_reasons bertipe `value_error` dengan pesan total_amount does not match; rejected_at 2026-12-14T02:11:58Z.
>
> **Mengapa penting:** Laporan C01 wajib memuat contoh payload. Payload ini membuktikan bahwa setiap record yang dikarantina punya alasan penolakan yang bisa ditelusuri, dan rejected_at mencatat kapan penolakan terjadi. Perintah ini juga cara tercepat menunjukkan TP saat demo.

## 2. Expected vs Actual Result

- **Expected:** `SCN-E1-ACC run_01` mengkarantina sebagian fault sintaks/aritmetika (`recall` sekitar `0.55–0.68`) dan meloloskan fault semantik ke `valid_output.json`; `SCN-E3-CONS run_01` menghasilkan `quarantine = 0`, `recall = 0.0`, `FN = 75`.
- **Actual:** E1: `valid = 451`, `quarantine = 49`, `TP 49 / FP 0 / TN 425 / FN 26`, `precision 1.0`, `recall 0.6533`. E3: `valid = 500`, `quarantine = 0`, `TP 0 / FP 0 / TN 425 / FN 75`, `recall 0.0`. Kedua run `Completed=1/1`, `DatasetImmutable=True`. **Status: sesuai expected.**

| Metrik | `SCN-E1-ACC run_01` | `SCN-E3-CONS run_01` |
| :--- | :---: | :---: |
| Record masuk / valid / dikarantina | `500 / 451 / 49` | `500 / 500 / 0` |
| Quarantine rate | `9.8%` | `0.0%` |
| TP / FP / TN / FN | `49 / 0 / 425 / 26` | `0 / 0 / 425 / 75` |
| Precision / Recall | `1.0 / 0.6533` | `null (pembagi nol) / 0.0` |
| Accuracy klasifikasi | `0.948` | `0.85` |
| `fault_injection_seed` | `4054240050` | `2137158715` |

| Jenis fault (`injected_by_type`) | Sifat | Disuntik / dikarantina / lolos |
| :--- | :--- | :---: |
| `E1_ARITHMETIC_TOTAL_MISMATCH` | aritmetika | `14 / 14 / 0` |
| `E1_INVALID_ENUM` | sintaks (enum) | `20 / 20 / 0` |
| `E1_OUT_OF_RANGE_QTY` | sintaks (rentang 1–50) | `15 / 15 / 0` |
| `E1_SEMANTIC_PRICE_MISMATCH` | semantik (harga katalog) | `15 / 0 / 15` |
| `E1_SEMANTIC_UNKNOWN_ITEM` | semantik (item tidak dikenal) | `11 / 0 / 11` |
| `E3_DUPLICATE_CONFLICT` | antar-record | `22 / 0 / 22` |
| `E3_MENU_STALL_MISMATCH` | relasi menu–stan | `21 / 0 / 21` |
| `E3_STALL_NAME_MISMATCH` | relasi ID–nama stan | `17 / 0 / 17` |
| `E3_STUDENT_MAJOR_MISMATCH` | relasi mahasiswa–jurusan | `15 / 0 / 15` |

## 3. Penjelasan Singkat & Diagnosis / Trade-off

- **Komponen yang bekerja:** `BatchValidator` (kontrak Pydantic `CanteenTransactionContract`, dipakai task `validate_data_contract` di DAG) dan penulis karantina (`quarantine_output.json` di mode validation; `quarantine/invalid_transactions/` di MinIO pada pipeline Full-Stack).
- **Mengapa fault sintaks dan aritmetika tertangkap (TP 49):** kontrak memeriksa enum (`item_category`, `payment_method`, `payment_status`), rentang `quantity` 1–50, dan aturan `total_amount = quantity × unit_price`. Ketiganya bisa diperiksa di dalam satu record: `14 + 20 + 15 = 49`. Precision `1.0` berarti tidak ada record bersih yang ikut ditolak.
- **Mengapa fault semantik E1 lolos (FN 26):** `15` price mismatch + `11` unknown item = `26`. Validator tidak mencocokkan harga dan nama item dengan katalog menu, jadi record yang hitungannya konsisten tetap dianggap valid. Semua tercatat di `missed_faults` dengan alasan `passed_existing_contract`.
- **Mengapa seluruh E3 lolos (FN 75):** `BatchValidator` memeriksa record satu per satu. Ia tidak membandingkan `transaction_id` antar-record (duplikat) dan tidak punya tabel referensi menu per stan, nama per ID stan, atau jurusan per mahasiswa.
- **Dampak bila diteruskan ke Bronze/Silver/Gold:**
  - Bronze menyimpan semua record apa adanya, termasuk 26 fault E1 dan 75 fault E3.
  - Silver membuang duplikat per `transaction_id` dan menyisakan versi ber-timestamp terbaru, sehingga satu transaksi asli hilang diam-diam (`duplicate_conflict`).
  - Gold: `fct_canteen_transactions` memuat harga yang salah; `agg_daily_stall_revenue` keliru karena harga salah dan pendapatan tercatat di stan yang salah; `dim_students` dapat menyimpan jurusan yang keliru.

**Contoh payload 1 — dikarantina (TP, E1 aritmetika).** Sumber: `SCN-E1-ACC/run_01/quarantine_output.json`.

```json
{
  "record": {
    "transaction_id": "TXN-20261122-QL696",
    "student_name": "Annisa Permata",
    "canteen_stall_name": "Kedai Kopi Mahasiswa",
    "item_name": "Roti Bakar Coklat Keju",
    "quantity": 3,
    "unit_price": 12000.0,
    "total_amount": 41000.0
  },
  "error_reasons": [
    {
      "field": "record",
      "message": "Value error, total_amount (41000.0) does not match quantity (3) * unit_price (12000.0) = 36000.0",
      "type": "value_error"
    }
  ],
  "rejected_at": "2026-12-14T02:11:58Z"
}
```

Field lain dipersingkat; payload lengkap ada di file sumber dan Gambar 7.

**Contoh payload 2 — false negative (E1 semantik).** Sumber: `SCN-E1-ACC/run_01/valid_output.json`; kunci jawaban di `ground_truth_manifest.json` (`fault_type: E1_SEMANTIC_PRICE_MISMATCH`, `expected_menu_unit_price: 18000.0`).

```json
{
  "transaction_id": "TXN-20261122-TK4XN",
  "student_name": "Nabila Azzahra",
  "canteen_stall_name": "Warung Soto Lamongan",
  "item_name": "Soto Ayam Komplit",
  "quantity": 2,
  "unit_price": 20500.0,
  "total_amount": 41000.0,
  "payment_status": "SUCCESS"
}
```

Hitungan `2 × 20.500 = 41.000` konsisten, sehingga lolos kontrak, padahal harga katalog `18.000`.

**Contoh false negative E3 (duplikat bertentangan).** `TXN-20261122-H5OD5` muncul dua kali di `SCN-E3-CONS/run_01/valid_output.json`: Farhan Maulana, Air Mineral `2 × 3.000 = 6.000` (aslinya `TXN-20261122-59U67`), dan Alifia Zahra, Kentang Goreng `10.000`. Masing-masing valid bila dilihat sendiri.

**Contoh false negative E3 (relasi).** `TXN-20261122-759DY`: Aditya Wijaya tercatat jurusan Teknik Telekomunikasi, padahal referensinya Sains Data Terapan (`E3_STUDENT_MAJOR_MISMATCH`).

## 4. Referensi Bukti & Checksum (jika relevan)

- **Log / Artifact Path:** path relatif terhadap `$IC\C01-FAULT-DIAGNOSIS\work\GRP-01\`. Arti tiap file:

| Bukti | Yang dilihat | Yang dibuktikan |
| :--- | :--- | :--- |
| `SCN-E1-ACC\run_01\execution_log.txt` | by_type, metrics valid=451 quar=49, conservation=True, status=COMPLETED | Run berjalan dan tidak ada record hilang (451 + 49 = 500) |
| `SCN-E1-ACC\run_01\quarantine_output.json` | 49 entri, masing-masing dengan error_reasons dan rejected_at | Setiap TP punya alasan per kolom: total tidak cocok, enum salah, quantity di luar 1–50 |
| `SCN-E1-ACC\run_01\valid_output.json` | 451 record, termasuk 26 fault semantik | Fault yang lolos benar-benar diteruskan ke Bronze/Silver/Gold |
| `SCN-E1-ACC\run_01\ground_truth_manifest.json` | injected_by_type; per record fault_type, violations, reference_values | Kunci jawaban independen untuk membedakan TP dan FN lewat transaction_id |
| `SCN-E1-ACC\run_01\experiment_result.json` | confusion_matrix, by_dimension (75/49/26), missed_faults 26 entri (passed_existing_contract) | TP/FN dan recall berasal dari pencocokan dengan kunci jawaban |
| `SCN-E3-CONS\run_01\experiment_result.json` | confusion_matrix 0/0/425/75, missed_faults 75 entri | Bukti utama E3: validator meloloskan seluruh konflik |
| `SCN-E3-CONS\run_01\valid_output.json` | 500 record, termasuk dua record ber-transaction_id sama | Duplikat yang bertentangan masuk utuh ke output valid |
| `experiment_summary.csv` | Hanya berisi E3 (ditimpa pemanggilan kedua) | Jangan dipakai untuk angka E1 |

- **Checksum / Hash (jika ada):** `dataset_checksum` (canonical) `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`; `dataset_raw_sha256` `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`.

### Evidence checklist spesifikasi

| Item checklist (`challenges/C01-FAULT-DIAGNOSIS.md`, butir 8) | Status | Bukti |
| :--- | :---: | :--- |
| `SCN-E1-ACC/run_01/execution_log.txt` dan `quarantine_output.json` | ✓ | Langkah 1 dan 5 (Gambar 2, 7) |
| `SCN-E3-CONS/run_01/experiment_result.json` | ✓ | Langkah 2 dan 3 (Gambar 3, 4) |
| `diagnosis_report.md`: tabel Expected vs Actual, komponen terdampak, 2 contoh payload quarantine/false-negative | ✓ | Bagian 2 dan 3 laporan ini |

Kondisi gagal di spesifikasi (salah `--dataset-path`, lupa `--resume` pada pemanggilan kedua, mengedit `validator.py`) tidak terjadi.
