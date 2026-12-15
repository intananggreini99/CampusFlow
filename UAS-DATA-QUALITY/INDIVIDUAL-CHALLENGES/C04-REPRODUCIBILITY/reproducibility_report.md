# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

<!-- markdownlint-disable MD013 -->

- **Student ID (NIM):** `3324600006`
- **Group ID:** `GRP-01` | **Member Slot:** `M1`
- **Challenge ID:** `C04`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T05:04:10Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Docker Desktop / Python 3.11.9, pydantic 2.14.4)`

> **Tujuan:** Membuktikan bahwa pembangkitan Dataset B deterministik: seed yang sama menghasilkan data identik byte demi byte, sedangkan seed berbeda menghasilkan data yang berbeda total.
>
> **Temuan utama:** Seed A (`202601`) yang dibangkitkan dua kali identik dengan Dataset B resmi (`a226166e…f7dc`). Seed B (`202701`) menghasilkan dataset lain (`f64ff123…ea3a`), tetapi tetap 500 record valid.
>
> **Cara membaca:** Setiap langkah di bagian 1 berisi perintah yang dijalankan, screenshot praktikum, lalu **Yang terlihat** (angka atau status yang dibaca dari layar) dan **Mengapa penting** (alasan langkah itu wajib dan apa yang dibuktikannya).

## 1. Kondisi Awal & Perintah yang Dijalankan

**Kondisi awal:** `config/group_config.json` kelompok berisi `group_date 2026-11-22` dan `generation_seed 202601`; generator `generate_csv.py` dan wrapper `uas-generate-data.ps1` utuh. Semua output diarahkan ke folder terisolasi `INDIVIDUAL-CHALLENGES/C04-REPRODUCIBILITY/` dengan `-OutputDir`, sehingga Dataset B resmi kelompok tidak tertimpa. Seed B dibuat dari salinan config, bukan dengan mengubah config utama.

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

### Langkah 1 — Bangkitkan seed A ke run_seedA_1

```powershell
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -OutputDir "$IC\C04-REPRODUCIBILITY\run_seedA_1"
```

![Gambar 23. Output generator dan isi CSV run_seedA_1](bukti/gambar-23.png)

*Gambar 23. Output generator dan isi CSV run_seedA_1.*

> **Yang terlihat:** Seed 202601, Records 500, `[PASS] Verified 500 records (0 errors)`, Canonical SHA-256 a226166e…f7dc. CSV dimulai TXN-20261122-QL696 (Annisa Permata).
>
> **Mengapa penting:** Run pertama menjadi acuan untuk dua run berikutnya. `-OutputDir` wajib: tanpa itu, skrip menargetkan folder Dataset B resmi yang sudah dikunci dan berhenti dengan `[BLOCKED]`.

![Gambar 24. Manifest run_seedA_1](bukti/gambar-24.png)

*Gambar 24. Manifest run_seedA_1.*

> **Yang terlihat:** generation_seed 202601, record_count 500, unique_transaction_ids 500, raw_file_sha256 4112107b…9637, canonical a226166e…f7dc, reproducibility_status DETERMINISTIC_SEEDED, generation_timestamp 2026-12-14T05:04:10Z.
>
> **Mengapa penting:** Manifest adalah bukti tertulis yang dibandingkan antar-run. Kedua hash di sini sama persis dengan Dataset B resmi, jadi data yang dibangkitkan ulang identik dengan data yang dipakai di seluruh eksperimen kelompok.

### Langkah 2 — Ulangi seed A ke run_seedA_2

```powershell
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -OutputDir "$IC\C04-REPRODUCIBILITY\run_seedA_2"
```

![Gambar 25. Output generator dan isi CSV run_seedA_2](bukti/gambar-25.png)

*Gambar 25. Output generator dan isi CSV run_seedA_2.*

> **Yang terlihat:** Canonical SHA-256 sama, a226166e…f7dc. Baris-baris pertama CSV sama dengan run_seedA_1 (QL696, YZK54, RQ2QH, D338Y, dan seterusnya).
>
> **Mengapa penting:** Pengulangan inilah inti reproducibility: proses yang sama di waktu berbeda menghasilkan data yang sama. Satu run saja tidak membuktikan apa pun.

![Gambar 26. Manifest run_seedA_2](bukti/gambar-26.png)

*Gambar 26. Manifest run_seedA_2.*

> **Yang terlihat:** Kedua hash sama dengan run_seedA_1, tetapi generation_timestamp 2026-12-14T05:06:37Z, 2 menit 27 detik setelah run pertama.
>
> **Mengapa penting:** Waktu pembuatan berbeda tetapi hash sama. Artinya waktu pembuatan tidak ikut di-hash, hanya isi data. Ini juga membuktikan file benar-benar dibangkitkan ulang, bukan disalin dari run pertama.

### Langkah 3 — Buat salinan config dengan seed +100

```powershell
$cfg = Get-Content "UAS-DATA-QUALITY\config\group_config.json" -Raw | ConvertFrom-Json
$cfg.generation_seed = [int]$cfg.generation_seed + 100
$cfg | ConvertTo-Json -Depth 5 | Set-Content "$IC\C04-REPRODUCIBILITY\seedB_config.json" -Encoding UTF8
```

![Gambar 27. Isi seedB_config.json](bukti/gambar-27.png)

*Gambar 27. Isi seedB_config.json.*

> **Yang terlihat:** generation_seed 202701. group_id GRP-01, keempat anggota, dataset_id DS-GRP-01, group_date 2026-11-22, dan target_records 500 tidak berubah.
>
> **Mengapa penting:** Seed B dibuat dari salinan agar `group_config.json` utama, yang dikunci dan dipakai seluruh kelompok, tetap 202601. Hanya satu nilai yang berubah, sehingga perbedaan hasil nanti pasti berasal dari seed.

### Langkah 4 — Bangkitkan seed B dari salinan config

```powershell
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -GroupConfigPath "$IC\C04-REPRODUCIBILITY\seedB_config.json" -OutputDir "$IC\C04-REPRODUCIBILITY\run_seedB"
```

![Gambar 28. Output generator dan isi CSV run_seedB](bukti/gambar-28.png)

*Gambar 28. Output generator dan isi CSV run_seedB.*

> **Yang terlihat:** Seed 202701, `[PASS] Verified 500 records (0 errors)`, Canonical SHA-256 f64ff123…ea3a. CSV dimulai TXN-20261122-VTYRL (Siti Rahma, STALL-03).
>
> **Mengapa penting:** Ini kontrol negatif: membuktikan hash memang peka terhadap seed. Data seed B tetap lolos verifikasi, jadi seed lain menghasilkan dataset yang sah tetapi berbeda total.

![Gambar 29. Manifest run_seedB](bukti/gambar-29.png)

*Gambar 29. Manifest run_seedB.*

> **Yang terlihat:** generation_seed 202701, raw_file_sha256 3a5edc3f…7f9c, canonical f64ff123…ea3a, record_count 500, unique_transaction_ids 500.
>
> **Mengapa penting:** Kedua hash berubah total walau seed hanya dinaikkan 100. Inilah bukti kriptografis bahwa anggota yang memakai seed berbeda akan ditolak saat merge.

### Langkah 5 — Bandingkan ketiga manifest dengan Dataset B resmi

```powershell
"run_seedA_1","run_seedA_2","run_seedB" | ForEach-Object { $m = Get-Content "$IC\C04-REPRODUCIBILITY\$_\GRP-01_dataset_manifest.json" -Raw | ConvertFrom-Json; [pscustomobject]@{ Folder=$_; Seed=$m.generation_seed; Records=$m.record_count; Canonical=$m.canonical_records_sha256 } } | Format-Table -AutoSize
```

![Gambar 30. Perbandingan tiga manifest](bukti/gambar-30.png)

*Gambar 30. Perbandingan tiga manifest.*

> **Yang terlihat:** run_seedA_1 dan run_seedA_2: seed 202601, 500 record, a226166e…f7dc. run_seedB: seed 202701, 500 record, f64ff123…ea3a.
>
> **Mengapa penting:** Ringkasan satu layar untuk laporan dan demo. Angkanya dibaca langsung dari manifest, bukan disalin manual, sehingga bebas salah ketik.

```powershell
(Get-Content "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_dataset_manifest.json" -Raw | ConvertFrom-Json).canonical_records_sha256
```

![Gambar 31. Canonical hash Dataset B resmi](bukti/gambar-31.png)

*Gambar 31. Canonical hash Dataset B resmi.*

> **Yang terlihat:** a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc.
>
> **Mengapa penting:** Menutup rantai bukti: seed A yang dibangkitkan ulang sama dengan Dataset B yang dipakai di 30 run kelompok. Hash ini juga yang dipakai sebagai `-ExpectedDatasetChecksum` saat merge.

### Langkah 6 — Pastikan config utama tetap seed kelompok

```powershell
(Get-Content "UAS-DATA-QUALITY\config\group_config.json" -Raw | ConvertFrom-Json).generation_seed
```

![Gambar 32. generation_seed di group_config.json utama](bukti/gambar-32.png)

*Gambar 32. generation_seed di group_config.json utama.*

> **Yang terlihat:** 202601.
>
> **Mengapa penting:** Membuktikan challenge tidak mengubah config kelompok. Bila nilai ini berubah, Dataset B yang dibangkitkan berikutnya tidak lagi sama dengan milik anggota lain, dan merge menolak checksum-nya.

## 2. Expected vs Actual Result

- **Expected:** `run_seedA_1` dan `run_seedA_2` memiliki `canonical_records_sha256` yang 100% identik dengan Dataset B resmi kelompok; `run_seedB` memiliki `canonical_records_sha256` berbeda namun tetap `500` record valid dengan `0` quarantine.
- **Actual:** Seed A dua kali menghasilkan canonical `a226166e…f7dc` dan raw `4112107b…9637`, identik dengan Dataset B resmi. Seed B (`202701`) menghasilkan canonical `f64ff123…ea3a` dan raw `3a5edc3f…7f9c`, dengan `[PASS] Verified 500 records (0 errors)`. Config utama tetap `202601`. **Status: sesuai expected.**

| Folder | `generation_seed` | Record | `canonical_records_sha256` | `raw_file_sha256` | Sama dengan Dataset B resmi |
| :--- | :---: | :---: | :--- | :--- | :---: |
| Dataset B resmi (`01-ENVIRONMENT/generated/GRP-01/`) | `202601` | `500` | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | acuan |
| `run_seedA_1` | `202601` | `500` | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | **Ya** |
| `run_seedA_2` | `202601` | `500` | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | **Ya** |
| `run_seedB` | `202701` | `500` | `f64ff123144776b86aee04f0e6dfb27e66e54fa776c415748190d4d04262ea3a` | `3a5edc3f7cdfd927b3c852f564fb988fddb9485b540a1292b98e0f62d2ce7f9c` | Tidak |

| Folder | `generation_timestamp` | Baris pertama CSV |
| :--- | :--- | :--- |
| `run_seedA_1` | `2026-12-14T05:04:10Z` | `TXN-20261122-QL696` (Annisa Permata) |
| `run_seedA_2` | `2026-12-14T05:06:37Z` | `TXN-20261122-QL696` (Annisa Permata) |
| `run_seedB` | `2026-12-14T05:14:15Z` | `TXN-20261122-VTYRL` (Siti Rahma) |

## 3. Penjelasan Singkat & Diagnosis / Trade-off

- **Determinisme terbukti:** dua run seed A yang dibangkitkan 2 menit 27 detik terpisah menghasilkan hash identik. `generation_timestamp` berbeda tetapi tidak ikut di-hash, jadi hash yang sama berarti isi data sama, dan file benar-benar dibangkitkan ulang, bukan disalin.
- **Kepekaan terhadap seed:** menaikkan seed `100` mengubah kedua hash total, dan tidak ada satu pun dari `500` `transaction_id` seed A yang muncul di seed B. Data seed B tetap lolos verifikasi (`500` record, `0` error), jadi seed lain menghasilkan dataset yang sah tetapi berbeda.
- **Mengapa keempat komputer wajib menghasilkan `canonical_records_sha256` yang sama:** merge kelompok menggabungkan 30 run dari empat mesin dan menolak checksum yang berbeda (`-ExpectedDatasetChecksum`). Hash yang sama membuktikan semua anggota menguji data yang persis sama, sehingga perbedaan hasil antar-run hanya berasal dari fault yang disuntikkan.
- **`raw_file_sha256` vs `canonical_records_sha256`:** raw adalah hash byte file CSV dan berubah bila format file berubah walau datanya sama (misalnya dibuka lalu disimpan ulang dengan Excel). Canonical adalah hash record yang diserialisasi ke JSON kanonik (kunci diurutkan, tanpa spasi, UTF-8; `compute_canonical_sha256` di `experiments/__init__.py`), jadi hanya berubah bila isi data berubah.
- **`generation_seed` vs `fault_injection_seed`:** `generation_seed` (`202601`) membentuk dataset bersih dan dipakai sekali untuk seluruh kelompok. `fault_injection_seed` berbeda per skenario dan run (misalnya E1 R01 = `4054240050`) dan menentukan record mana yang dirusak. Keduanya dipisah agar dataset tetap, sementara gangguannya bervariasi dan bisa diulang.
- **Bila satu anggota memakai seed lain:** baseline-nya berbeda, checksum tidak cocok, merge menolak run anggota itu, dan perbandingan E0–E4 antar-run tidak lagi sah.
- **Proteksi config utama:** `group_config.json` utama tetap `202601` (Gambar 32); seed B hanya ada di `seedB_config.json`.

## 4. Referensi Bukti & Checksum (jika relevan)

- **Log / Artifact Path:** path relatif terhadap `$IC\C04-REPRODUCIBILITY\`. Arti tiap file:

| Bukti | Yang dilihat | Yang dibuktikan |
| :--- | :--- | :--- |
| `run_seedA_1\GRP-01_dataset_manifest.json` dan `run_seedA_2\…` | Seed 202601, kedua hash, DETERMINISTIC_SEEDED | Seed sama menghasilkan dataset sama di run berbeda |
| `run_seedB\GRP-01_dataset_manifest.json` | Seed 202701, hash berbeda, 500 record, 500 ID unik | Seed berbeda menghasilkan dataset lain yang tetap valid |
| `GRP-01_DS-GRP-01.csv` di tiap folder | 500 baris transaksi | Data yang di-hash; baris pertama bisa ditunjukkan saat demo |
| `seedB_config.json` | Salinan config dengan generation_seed 202701 | Seed B dibuat dari salinan, bukan dengan mengubah config kelompok |
| generation_timestamp di manifest | Berbeda di setiap run | Waktu pembuatan tidak ikut di-hash |
| Baris [PASS] Verified 500 records (0 errors) | Output terminal langkah 1, 2, 4 | 500 record, kolom kanonik lengkap, transaction_id unik, timestamp pada group_date |

- **Checksum / Hash (jika ada):**
  - Seed A canonical: `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
  - Seed A raw: `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637`
  - Seed B canonical: `f64ff123144776b86aee04f0e6dfb27e66e54fa776c415748190d4d04262ea3a`
  - Seed B raw: `3a5edc3f7cdfd927b3c852f564fb988fddb9485b540a1292b98e0f62d2ce7f9c`

### Evidence checklist spesifikasi

| Item checklist (`challenges/C04-REPRODUCIBILITY.md`, butir 8) | Status | Bukti |
| :--- | :---: | :--- |
| Manifest dan CSV di `run_seedA_1/`, `run_seedA_2/`, `run_seedB/`, serta `seedB_config.json` | ✓ | Langkah 1–4 (Gambar 23–29) |
| `reproducibility_report.md`: tabel 3 SHA-256 dan peran `generation_seed` vs `fault_injection_seed` | ✓ | Bagian 2 dan 3 laporan ini |

Kondisi gagal di spesifikasi (mengedit `group_config.json` utama, lupa `-OutputDir`) tidak terjadi: config utama tetap `202601` (Gambar 32).
