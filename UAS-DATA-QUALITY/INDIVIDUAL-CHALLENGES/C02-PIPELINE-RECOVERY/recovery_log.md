# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

<!-- markdownlint-disable MD013 -->

- **Student ID (NIM):** `3324600006`
- **Group ID:** `GRP-01` | **Member Slot:** `M1`
- **Challenge ID:** `C02`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T03:30:41Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Docker Desktop / Python 3.11.9, pydantic 2.14.4)`

> **Tujuan:** Membuktikan bahwa run yang terputus bisa dipulihkan dengan `--resume` tanpa menyentuh run lain, volume Docker, atau database produksi `warehouse_db`.
>
> **Temuan utama:** Empat run dilewati (`SKIPPED_ALREADY_COMPLETED`), hanya `run_04` yang dijalankan ulang, dan `warehouse_db` tetap `238` baris.
>
> **Cara membaca:** Setiap langkah di bagian 1 berisi perintah yang dijalankan, screenshot praktikum, lalu **Yang terlihat** (angka atau status yang dibaca dari layar) dan **Mengapa penting** (alasan langkah itu wajib dan apa yang dibuktikannya).

## 1. Kondisi Awal & Perintah yang Dijalankan

**Kondisi awal:** Stack CampusFlow lokal dinyalakan dengan `--no-build` (memakai `docker-compose.override.yml`, batas CPU Spark `3.0`), `VERIFY-HEALTH.bat` berstatus READY, dan `warehouse_db` berada pada baseline `238` baris. Semua output run diarahkan ke folder terisolasi `INDIVIDUAL-CHALLENGES/C02-PIPELINE-RECOVERY/`. Tidak ada `docker compose down -v`, `docker volume rm`, `RESET-CAMPUSFLOW.bat`, atau `-Force`.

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

### Langkah 1 — Nyalakan semua container tanpa build ulang

```powershell
docker compose up -d --no-build
```

![Gambar 8. Status container setelah docker compose up -d --no-build](bukti/gambar-08.png)

*Gambar 8. Status container setelah docker compose up -d --no-build.*

> **Yang terlihat:** `[+] up 18/18`. Ada 13 container layanan yang Running atau Healthy (postgres, kafka, spark-master, dan gitea Healthy). Lima container init (postgres-init, airflow-init, minio-init, kafka-init, gitea-init) berstatus Exited atau Started karena tugasnya hanya menyiapkan layanan.
>
> **Mengapa penting:** C02 adalah satu-satunya challenge yang butuh stack menyala, karena preflight memeriksa container, Airflow API, dbt, dan database. `--no-build` memakai image yang sudah ada, jadi image tidak dibangun ulang dan dbt di scheduler tidak hilang. File `docker-compose.override.yml` (CPU Spark 3,0) ikut terbaca. Perintah ini aman diulang.

### Langkah 2 — Inspeksi sebelum recovery (preflight `-CheckDocker`)

```powershell
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-preflight.ps1" -CheckDocker -StudentUasRoot "$IC\C02-PIPELINE-RECOVERY\preflight_before"
```

![Gambar 9. Preflight -CheckDocker dengan bukti diarahkan ke folder C02](bukti/gambar-09.png)

*Gambar 9. Preflight -CheckDocker dengan bukti diarahkan ke folder C02.*

> **Yang terlihat:** Tujuh baris [PASS] dan satu [INFO]: konfigurasi GRP-01 valid, checksum terkunci dan Dataset A cocok, Python 3.11.9 dan pydantic 2.14.4, 13 container aktif ([INFO]), Airflow API OK, dbt tersedia di airflow-scheduler, warehouse_exp_db siap, sisa disk D: 16,68 GB. Hasil akhirnya `[OK] Klasifikasi mesin: READY`.
>
> **Mengapa penting:** Recovery hanya bisa dinilai bila kondisi awal terbukti sehat. Tanpa preflight, kegagalan nanti tidak bisa dibedakan antara akibat gangguan atau stack yang memang rusak. `-StudentUasRoot` menulis JSON bukti ke `C02-PIPELINE-RECOVERY\preflight_before\`, sehingga `01-ENVIRONMENT\preflight_GRP-01.json` milik kelompok tidak tertimpa.

### Langkah 3 — Jalankan E0 lima kali

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E0 --repetitions 5 --mode validation --output-root "$IC\C02-PIPELINE-RECOVERY\work" --member-id M1
```

![Gambar 10. Lima run E0 ke folder C02](bukti/gambar-10.png)

*Gambar 10. Lima run E0 ke folder C02.*

> **Yang terlihat:** `Completed=5/5 Failed=0 DatasetImmutable=True`.
>
> **Mengapa penting:** Kelima run ini adalah kondisi "sebelum gangguan": lima manifest COMPLETED yang nanti harus dilewati oleh `--resume`. E0 dipakai karena hasilnya pasti (500 valid, 0 karantina), sehingga run yang dipulihkan mudah dicek kesamaannya.

### Langkah 4 — Simulasikan gangguan: hapus manifest run_04

```powershell
Remove-Item "$IC\C02-PIPELINE-RECOVERY\work\GRP-01\SCN-E0-BASE\run_04\run_manifest.json" -Force
```

![Gambar 11. Penghapusan run_manifest.json milik run_04](bukti/gambar-11.png)

*Gambar 11. Penghapusan run_manifest.json milik run_04.*

> **Yang terlihat:** Perintah selesai tanpa output. Tidak ada pesan error berarti file sudah terhapus.
>
> **Mengapa penting:** Ini meniru run yang terputus sebelum sempat mencatat dirinya selesai. Runner menganggap run selesai hanya bila `run_manifest.json` ada dan berstatus COMPLETED, jadi run_04 kini dianggap belum selesai walaupun file datanya masih ada. Hanya satu file yang dihapus agar dampak gangguan terukur.

### Langkah 5 — Pulihkan dengan `--resume`

```powershell
python -m experiments.run_experiment --group-id GRP-01 --dataset-path $DS --scenario E0 --repetitions 5 --mode validation --output-root "$IC\C02-PIPELINE-RECOVERY\work" --member-id M1 --resume | Tee-Object "$IC\C02-PIPELINE-RECOVERY\resume_output.txt"
```

![Gambar 12. Recovery dengan --resume, output disimpan ke resume_output.txt](bukti/gambar-12.png)

*Gambar 12. Recovery dengan --resume, output disimpan ke resume_output.txt.*

> **Yang terlihat:** `Completed=5/5 Failed=0 DatasetImmutable=True`.
>
> **Mengapa penting:** Inilah aksi recovery. `--resume` membaca manifest setiap run dan hanya menjalankan run yang belum COMPLETED. `Tee-Object` menyimpan output terminal ke file, karena tampilan terminal hilang saat jendela ditutup.

### Langkah 6 — Tampilkan status tiap run

```powershell
(Get-Content "$IC\C02-PIPELINE-RECOVERY\work\GRP-01\group_execution_summary.json" -Raw | ConvertFrom-Json).runs | Format-Table run_number, status
```

![Gambar 13. Status per run setelah recovery](bukti/gambar-13.png)

*Gambar 13. Status per run setelah recovery.*

> **Yang terlihat:** Run 1, 2, 3, dan 5 SKIPPED_ALREADY_COMPLETED; run 4 COMPLETED.
>
> **Mengapa penting:** `Completed=5/5` di Gambar 12 tidak membedakan run yang dijalankan ulang dari yang dilewati. Tabel ini bukti utama recovery selektif: hanya run yang rusak yang dieksekusi, sedangkan empat run sah tidak disentuh dan waktu aslinya tetap.

### Langkah 7 — Verifikasi warehouse_db setelah recovery

```powershell
docker compose exec -T postgres psql -U warehouse_user -d warehouse_db -t -A -c "SELECT COUNT(*) FROM gold.fct_canteen_transactions;" | Tee-Object "$IC\C02-PIPELINE-RECOVERY\warehouse_db_check.txt"
```

![Gambar 14. Jumlah baris gold.fct_canteen_transactions di warehouse_db](bukti/gambar-14.png)

*Gambar 14. Jumlah baris gold.fct_canteen_transactions di warehouse_db.*

> **Yang terlihat:** 238.
>
> **Mengapa penting:** Angka ini sama dengan baseline sebelum challenge, jadi recovery tidak mencemari database produksi. Mode validation memang tidak menulis ke Postgres, dan hitungan ini mengonfirmasinya. Hasilnya disimpan ke `warehouse_db_check.txt` sebagai bukti tertulis.

**Bila dbt hilang:** tidak terjadi di praktikum ini, karena preflight melaporkan `Toolchain dbt tersedia di airflow-scheduler`. Bila muncul `MISSING_DBT_RUNTIME`, pulihkan tanpa rebuild image lalu ulangi langkah 2: `docker compose exec -T airflow-scheduler uv tool install --with dbt-postgres dbt-core --python 3.12`

## 2. Expected vs Actual Result

- **Expected:** Preflight melaporkan `ACTIVE_CONTAINERS=13`, Airflow API sehat, dan READY; `--resume` melewati 4 run sukses (`SKIPPED_ALREADY_COMPLETED`) dan memulihkan tepat `run_04`; `warehouse_db` tetap `238` baris.
- **Actual:** Preflight `[OK] Klasifikasi mesin: READY` dengan 13 container aktif, Airflow API OK, dbt tersedia, dan `warehouse_exp_db` siap. Run awal E0 `Completed=5/5 Failed=0 DatasetImmutable=True`. Setelah `--resume`: run 1, 2, 3, 5 `SKIPPED_ALREADY_COMPLETED`, run 4 `COMPLETED`, `Completed=5/5`. `warehouse_db = 238`. **Status: sesuai expected.**

| Pemeriksaan | Expected | Actual | Status |
| :--- | :--- | :--- | :---: |
| `docker compose up -d --no-build` | Stack menyala tanpa build | `up 18/18`: 13 layanan Running/Healthy + 5 container init | Sesuai |
| Preflight `-CheckDocker` | 13 container, Airflow sehat, READY | 13 container, Airflow API OK, dbt tersedia, `warehouse_exp_db` siap, READY | Sesuai |
| E0 × 5 awal | `Completed=5/5` | `Completed=5/5 Failed=0 DatasetImmutable=True` | Sesuai |
| `--resume` | 4 dilewati, `run_04` pulih | Run 1, 2, 3, 5 `SKIPPED_ALREADY_COMPLETED`; run 4 `COMPLETED` | Sesuai |
| `warehouse_db` | `238` baris | `238` | Sesuai |

## 3. Penjelasan Singkat & Diagnosis / Trade-off

- **Inspeksi pra-recovery:** preflight `-CheckDocker` membuktikan stack sehat sebelum gangguan, sehingga hasil recovery tidak tercampur dengan kerusakan lain. `-StudentUasRoot` menulis JSON bukti ke `preflight_before/`, jadi `01-ENVIRONMENT/preflight_GRP-01.json` milik kelompok tidak tertimpa.
- **Gangguan yang disimulasikan:** runner menganggap sebuah run selesai hanya bila `run_manifest.json` ada dan berstatus `COMPLETED`. Menghapus manifest `run_04` meniru run yang terputus sebelum sempat mencatat dirinya selesai, tanpa merusak volume atau database.
- **Mengapa `--resume`, bukan `-Force`:** `-Force` mengeksekusi ulang kelima run dan menimpa bukti sah beserta waktunya. `--resume` membaca manifest setiap run dan hanya menjalankan run yang belum `COMPLETED`, sehingga empat run sah tidak tersentuh.
- **Mengapa bukan `docker compose down -v`:** perintah itu menghapus volume Postgres, MinIO, Kafka, Gitea, dan log Airflow, sehingga baseline `238` baris, metadata Airflow, data lake, dan repositori hilang, dan stack harus dibangun dari nol.
- **Preflight biasa vs `-CheckDocker`:** yang biasa hanya memeriksa config, checksum terkunci, Dataset A, dan Python (hasilnya `READY_WITH_LIMITATION`). `-CheckDocker` menambah jumlah container, Airflow API, dbt di `airflow-scheduler`, dan `warehouse_exp_db`.
- **Bukti produksi tidak tercemar:** `warehouse_db` `238` sebelum (VERIFY-HEALTH) dan sesudah recovery. Mode validation tidak menulis ke Postgres; run Full-Stack pun memakai `warehouse_exp_db` dan mencatat `production_db_untouched: true`.
- **Bila dbt hilang setelah `airflow-scheduler` dibuat ulang:** `docker compose exec -T airflow-scheduler uv tool install --with dbt-postgres dbt-core --python 3.12`, tanpa rebuild image, lalu jalankan preflight lagi.

## 4. Referensi Bukti & Checksum (jika relevan)

- **Log / Artifact Path:** path relatif terhadap `$IC\C02-PIPELINE-RECOVERY\`. Arti tiap file:

| Bukti | Yang dilihat | Yang dibuktikan |
| :--- | :--- | :--- |
| `preflight_before\01-ENVIRONMENT\preflight_GRP-01.json` | READY, ACTIVE_CONTAINERS=13, airflow_api HEALTHY, dbt READY, warehouse_exp_db READY, locked_checksums | Kondisi awal sehat dan file terkunci utuh sebelum recovery |
| `work\GRP-01\group_execution_summary.json` | planned 5, completed 5, failed 0, runs[] per run; `dataset_canonical_sha256_before` = `dataset_canonical_sha256_after` | Recovery selektif, dan Dataset B tidak berubah selama gangguan |
| `work\GRP-01\SCN-E0-BASE\run_04\run_manifest.json` | start_time lebih baru dari run_03 dan run_05 | run_04 benar-benar dijalankan ulang setelah gangguan |
| `work\GRP-01\SCN-E0-BASE\run_04\execution_log.txt` | resume_check=run_not_started, lalu valid=500 quar=0, COMPLETED | Runner mendeteksi run_04 belum selesai lalu menyelesaikannya dengan hasil yang sama |
| `resume_output.txt` | [COMPLETED] … Completed=5/5 Failed=0 | Rekaman terminal saat recovery |
| `warehouse_db_check.txt` | 238 | Database produksi tidak tercemar |

- **Checksum / Hash (jika ada):** `dataset_canonical_sha256_before` = `dataset_canonical_sha256_after` = `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` di `group_execution_summary.json` (`dataset_immutability_verified: true`).

### Evidence checklist spesifikasi

| Item checklist (`challenges/C02-PIPELINE-RECOVERY.md`, butir 8) | Status | Bukti |
| :--- | :---: | :--- |
| `preflight_before/01-ENVIRONMENT/preflight_GRP-01.json` | ✓ | Langkah 2 (Gambar 9) |
| `group_execution_summary.json` pasca `--resume` (`run_04` `COMPLETED`, lainnya `SKIPPED_ALREADY_COMPLETED`) | ✓ | Langkah 6 (Gambar 13) |
| Log verifikasi `warehouse_db = 238` dan `recovery_log.md` | ✓ | Langkah 7 (Gambar 14), `warehouse_db_check.txt`, laporan ini |

Kondisi gagal di spesifikasi (`docker compose down -v`, `-Force` alih-alih `--resume`, Docker mati saat `-CheckDocker`) tidak terjadi.
