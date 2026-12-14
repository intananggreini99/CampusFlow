# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

- **Student ID (NIM):** `3324600018`
- **Group ID:** `GRP-01` | **Member Slot:** `M4`
- **Challenge ID:** `C04`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T08:07Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Python 3.12.10, PowerShell, tanpa Docker)`

## 1. Kondisi Awal & Perintah yang Dijalankan
```powershell
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -GroupConfigPath "UAS-DATA-QUALITY\config\group_config.json" -OutputDir "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C04-REPRODUCIBILITY\run_seedA_1"
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -GroupConfigPath "UAS-DATA-QUALITY\config\group_config.json" -OutputDir "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C04-REPRODUCIBILITY\run_seedA_2"

python -c "import json; from pathlib import Path; cfg=json.loads(Path('UAS-DATA-QUALITY/config/group_config.json').read_text()); cfg['generation_seed']=int(cfg['generation_seed'])+100; Path('UAS-DATA-QUALITY/INDIVIDUAL-CHALLENGES/C04-REPRODUCIBILITY/seedB_config.json').write_text(json.dumps(cfg, indent=2))"
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-generate-data.ps1" -GroupConfigPath "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C04-REPRODUCIBILITY\seedB_config.json" -OutputDir "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C04-REPRODUCIBILITY\run_seedB"
```

`group_config.json` kelompok tidak diubah. Seed B (`202701`) hanya ada di salinan `seedB_config.json` di dalam folder C04. Dataset B resmi di `01-ENVIRONMENT/generated/GRP-01/` tidak ditimpa.

## 2. Expected vs Actual Result

| Folder | Seed | Record | `canonical_records_sha256` | `raw_file_sha256` | Hasil |
|---|---|---|---|---|---|
| `run_seedA_1` | 202601 | 500 | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | identik dengan Dataset B |
| `run_seedA_2` | 202601 | 500 | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | identik dengan Dataset B |
| `run_seedB` | 202701 | 500 | `f64ff123144776b86aee04f0e6dfb27e66e54fa776c415748190d4d04262ea3a` | `3a5edc3f7cdfd927b3c852f564fb988fddb9485b540a1292b98e0f62d2ce7f9c` | berbeda, 500 record, 0 error |
| Dataset B resmi | 202601 | 500 | `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc` | `4112107be8671b0e2e4e1abaf5d27a635e764405a92ae7081463ec3bb7609637` | acuan |

Setiap manifest lolos verifikasi generator: `[PASS] Verified 500 records (0 errors)`.

## 3. Penjelasan Singkat & Diagnosis / Trade-off
- **Determinisme terbukti:** dua pembangkitan dengan seed `202601` di dua folder berbeda menghasilkan hash kanonik yang sama persis, dan sama dengan Dataset B kelompok. Prosesnya hanya bergantung pada config (seed, tanggal, jumlah record), bukan pada waktu, mesin, atau urutan eksekusi.
- **Randomisasi terbukti:** menambah seed 100 (menjadi `202701`) mengubah hash kanonik dan hash file mentah. Perubahan satu angka seed mengubah seluruh isi dataset, jadi hash berfungsi sebagai sidik jari kriptografis.
- **`canonical_records_sha256` vs `raw_file_sha256`:** hash kanonik dihitung dari isi record yang sudah dinormalisasi (urutan field, format angka, urutan baris). Hash file mentah dihitung dari byte file CSV. Karena itu hash kanonik dapat sama walau file ditulis ulang, sedangkan hash mentah berubah bila ada perbedaan byte (misalnya akhir baris atau pemisah). Pada tiga run ini keduanya konsisten.
- **Mengapa `generation_seed` harus terpisah dari `fault_injection_seed`:** `generation_seed` menjamin dataset dasar yang sama untuk semua anggota dan semua run. `fault_injection_seed` hanya mengatur fault sintetis per run E0–E4. Kalau keduanya digabung, setiap run akan memakai dataset dasar berbeda dan perbandingan antar-run tidak lagi sah.
- **Mengapa empat anggota harus sama hash:** merge menolak checksum Dataset B yang berbeda. Hash yang sama membuktikan keempat mesin memakai dataset yang identik, sehingga selisih hasil berasal dari skenario, bukan dari data.

## 4. Referensi Bukti & Checksum
- **Manifest & CSV:** `INDIVIDUAL-CHALLENGES/C04-REPRODUCIBILITY/run_seedA_1/`, `run_seedA_2/`, `run_seedB/` (`GRP-01_dataset_manifest.json`, `GRP-01_DS-GRP-01.csv`)
- **Config uji:** `INDIVIDUAL-CHALLENGES/C04-REPRODUCIBILITY/seedB_config.json`
- **SHA-256 Seed A:** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **SHA-256 Seed B:** `f64ff123144776b86aee04f0e6dfb27e66e54fa776c415748190d4d04262ea3a`
