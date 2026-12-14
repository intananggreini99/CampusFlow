# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

- **Student ID (NIM):** `3324600018`
- **Group ID:** `GRP-01` | **Member Slot:** `M4`
- **Challenge ID:** `C03`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T08:06:51Z` s.d. `2026-12-14T08:07Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Python 3.12.10, mode validation, Docker tidak dipakai)`

## 1. Kondisi Awal & Perintah yang Dijalankan
```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E2 --repetitions 5 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C03-DATA-QUALITY-TRADEOFF\work" --member-id M4
python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E4 --repetitions 5 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C03-DATA-QUALITY-TRADEOFF\work" --member-id M4 --resume
```

Threshold produksi `max_error_rate_percent = 10%` tidak diubah. `BatchValidator` tidak diubah.

Catatan teknis: pemanggilan E4 menulis ulang `experiment_summary.csv` hanya dari hasil E4. CSV lalu dibangun ulang dari kesepuluh folder run memakai exporter proyek `experiments.collector.export_experiment_results`, sehingga berisi 5 run E2 dan 5 run E4. File JSON per run tidak disentuh.

## 2. Expected vs Actual Result
**E2 Completeness (5 run)**

| Run | Record masuk | Valid | Karantina | Quarantine rate | Gate 10% | Completeness |
|---|---|---|---|---|---|---|
| 1 | 479 | 425 | 54 | **11,2735%** | `INVALID_REJECT` | 0,958 |
| 2 | 476 | 425 | 51 | **10,7143%** | `INVALID_REJECT` | 0,952 |
| 3 | 471 | 425 | 46 | **9,7665%** | `VALID_PASS` | 0,942 |
| 4 | 478 | 425 | 53 | **11,0879%** | `INVALID_REJECT` | 0,956 |
| 5 | 474 | 425 | 49 | **10,3376%** | `INVALID_REJECT` | 0,948 |

Recall E2 = 1,0 pada kelima run: setiap fault yang masuk ke input tertangkap. Record masuk selalu di bawah 500 karena sebagian fault berbentuk *record omission* (record hilang dari batch), jadi record itu tidak pernah sampai ke validator.

**E4 Timeliness (5 run)**

| Run | Record masuk | Valid | Karantina | Quarantine rate | Gate 10% | Completeness |
|---|---|---|---|---|---|---|
| 1 | 500 | 500 | 0 | 0,0% | `VALID_PASS` | 1,0 |
| 2 | 500 | 500 | 0 | 0,0% | `VALID_PASS` | 1,0 |
| 3 | 500 | 500 | 0 | 0,0% | `VALID_PASS` | 1,0 |
| 4 | 500 | 500 | 0 | 0,0% | `VALID_PASS` | 1,0 |
| 5 | 500 | 500 | 0 | 0,0% | `VALID_PASS` | 1,0 |

Recall E4 = 0,0 pada kelima run. Setiap run membawa 75 fault waktu (terlambat > SLA 24 jam, timestamp masa depan, dan tanggal transaksi tidak cocok) tetapi batch tetap `VALID`.

## 3. Penjelasan Singkat & Diagnosis / Trade-off
- **Mengapa E2 bisa di atas dan di bawah 10%:** profil fault ditetapkan 15%, tetapi record omission mengurangi jumlah record yang masuk. Gerbang memakai rasio `karantina / record masuk`, bukan `karantina / 500`. Saat omission besar, penyebut mengecil dan rasio naik (run 1: 54/479 = 11,27%). Saat lebih banyak fault berbentuk *missing value* dan omission kecil, rasio turun di bawah 10% (run 3: 46/471 = 9,77%). Jadi run dengan profil sama dapat lolos atau ditolak.
- **Efek gerbang terlalu ketat (misal 2%):** batch dengan satu-dua record rusak langsung ditolak. Ini aman untuk kualitas tetapi membuat pipeline sering berhenti, biaya operasional naik, dan data yang sebenarnya masih dapat dipakai ikut tertahan (*false rejection*).
- **Efek gerbang terlalu longgar (misal 25%):** batch dengan 20% record rusak tetap lolos. Data kotor masuk Bronze/Silver/Gold, laporan menjadi salah, dan biaya pembersihan pindah ke hilir (*false pass*). Pada run 3, 9,77% record rusak sudah lolos dengan gerbang 10%.
- **Mengapa E4 berbahaya walau 0% karantina:** `BatchValidator` hanya memeriksa tipe `timestamp`, bukan jarak waktu terhadap `batch_reference_time` (`2026-11-22T20:00:00Z`) atau `max_staleness_seconds` (86.400 detik). Karena format ISO-8601 tetap sah, 75 record per run lolos. Quarantine 0% bukan berarti data aman untuk pelaporan SLA: transaksi basi dan bertanggal masa depan tetap masuk Gold.
- **Kesimpulan trade-off:** satu angka `quarantine_rate` tidak cukup. Gerbang 10% harus dibaca bersama `completeness_rate` dan pemeriksaan SLA. Tanpa aturan waktu di validator, E4 selalu tampak bersih.

## 4. Referensi Bukti & Checksum
- **Summary CSV (10 run):** `INDIVIDUAL-CHALLENGES/C03-DATA-QUALITY-TRADEOFF/work/GRP-01/experiment_summary.csv`
- **Sampel output E2:** `INDIVIDUAL-CHALLENGES/C03-DATA-QUALITY-TRADEOFF/work/GRP-01/SCN-E2-COMP/run_01/valid_output.json` dan `quarantine_output.json`
- **Output E4:** `INDIVIDUAL-CHALLENGES/C03-DATA-QUALITY-TRADEOFF/work/GRP-01/SCN-E4-TIME/run_01` .. `run_05`
- **Checksum Dataset:** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` (tidak berubah)
