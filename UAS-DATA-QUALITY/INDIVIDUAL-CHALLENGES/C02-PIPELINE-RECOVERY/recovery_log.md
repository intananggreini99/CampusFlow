# CHALLENGE OBSERVATION & EXECUTION LOG (INDIVIDUAL)

- **Student ID (NIM):** `3324600018`
- **Group ID:** `GRP-01` | **Member Slot:** `M4`
- **Challenge ID:** `C02`
- **Tanggal & Waktu Eksekusi (UTC):** `2026-12-14T08:07Z` s.d. `2026-12-14T08:08Z`
- **Infrastruktur Lokal:** `CampusFlow local copy (Docker Desktop, 13 container aktif)`

## 1. Kondisi Awal & Perintah yang Dijalankan
```powershell
docker compose up -d --no-build
powershell -ExecutionPolicy Bypass -File "UAS-DATA-QUALITY\scripts\uas-preflight.ps1" -CheckDocker -StudentUasRoot "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C02-PIPELINE-RECOVERY\preflight_before"

python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E0 --repetitions 5 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C02-PIPELINE-RECOVERY\work" --member-id M4
Remove-Item "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C02-PIPELINE-RECOVERY\work\GRP-01\SCN-E0-BASE\run_04\run_manifest.json" -Force

python -m experiments.run_experiment --group-id GRP-01 --dataset-path "UAS-DATA-QUALITY\01-ENVIRONMENT\generated\GRP-01\GRP-01_DS-GRP-01.csv" --scenario E0 --repetitions 5 --mode validation --output-root "UAS-DATA-QUALITY\INDIVIDUAL-CHALLENGES\C02-PIPELINE-RECOVERY\work" --member-id M4 --resume

docker compose exec -T postgres psql -U warehouse_user -d warehouse_db -t -A -c "SELECT COUNT(*) FROM gold.fct_canteen_transactions;"
```

## 2. Expected vs Actual Result
| Pemeriksaan | Expected | Actual |
|---|---|---|
| `VERIFY-HEALTH.ps1` (29 cek) | semua `[PASS]`, `STATUS: READY` | 29/29 cek `[PASS]`, `STATUS: READY (3 detik)` |
| Baseline `warehouse_db` (dari `VERIFY-HEALTH`) | 238 baris | `[PASS] Baseline warehouse_db 238 baris (baseline resmi UAS)` |
| Preflight `-CheckDocker` | READY, 13 container | `[OK] Klasifikasi mesin: READY`, `[INFO] Docker CampusFlow containers aktif: 13` |
| Airflow API | sehat | `[PASS] Airflow API healthcheck OK.` |
| dbt runtime di `airflow-scheduler` | tersedia | `[PASS] Toolchain dbt tersedia` |
| Database `warehouse_exp_db` | siap | `[PASS] Isolated Postgres DB 'warehouse_exp_db' siap.` |
| Hasil run pertama E0 5× | 5/5 COMPLETED | `[COMPLETED] Completed=5/5 Failed=0` |
| `--resume` setelah `run_04` rusak | 4 run `SKIPPED_ALREADY_COMPLETED`, `run_04` `COMPLETED` | tepat seperti expected (lihat tabel) |
| `warehouse_db` | tetap 238 baris | **238** |

Status akhir `group_execution_summary.json` (hasil `--resume`): `planned_runs = 5`, `completed_runs = 5`, `failed_runs_count = 0`, `overall_status = COMPLETED`.

| Run | Status |
|---|---|
| `SCN-E0-BASE` run 1 | `SKIPPED_ALREADY_COMPLETED` |
| `SCN-E0-BASE` run 2 | `SKIPPED_ALREADY_COMPLETED` |
| `SCN-E0-BASE` run 3 | `SKIPPED_ALREADY_COMPLETED` |
| `SCN-E0-BASE` run 4 | `COMPLETED` (dipulihkan) |
| `SCN-E0-BASE` run 5 | `SKIPPED_ALREADY_COMPLETED` |

## 3. Penjelasan Singkat & Diagnosis / Trade-off
- **Gangguan yang disimulasikan:** `run_manifest.json` milik `run_04` dihapus. Manifest adalah penanda bahwa run sudah selesai, jadi run itu terlihat belum pernah jalan walaupun folder run dan hasilnya masih ada.
- **Cara `--resume` memulihkan:** runner memeriksa manifest per run. Run 1, 2, 3, dan 5 punya manifest `COMPLETED`, jadi dilewati dengan status `SKIPPED_ALREADY_COMPLETED`. `run_04` tanpa manifest dijalankan ulang dan ditulis kembali sebagai `COMPLETED`.
- **Mengapa bukan `-Force`:** `-Force` akan menjalankan ulang kelima run dan menimpa hasil run yang sudah sah. Itu membuat bukti lama hilang dan menambah run ganda. `--resume` hanya mengerjakan bagian yang hilang.
- **Bukti lingkungan tidak tercemar:** mode validation tidak menulis ke Postgres produksi. Jumlah baris `gold.fct_canteen_transactions` tetap `238` sebelum dan sesudah latihan, dan `dataset_immutability_verified = true` pada setiap run.
- **Preflight biasa vs `-CheckDocker`:** preflight biasa hanya memeriksa config, Dataset A, dan Python. `-CheckDocker` menambah pemeriksaan 13 container, health Airflow API, toolchain dbt di `airflow-scheduler`, kesiapan `warehouse_exp_db`, dan ruang disk. Pemeriksaan itu yang membuktikan prasyarat runtime untuk recovery memang ada.

## 4. Referensi Bukti & Checksum
- **Preflight:** `INDIVIDUAL-CHALLENGES/C02-PIPELINE-RECOVERY/preflight_before/01-ENVIRONMENT/preflight_GRP-01.json`
- **Ringkasan run:** `INDIVIDUAL-CHALLENGES/C02-PIPELINE-RECOVERY/work/GRP-01/group_execution_summary.json`
- **Run target:** `INDIVIDUAL-CHALLENGES/C02-PIPELINE-RECOVERY/work/GRP-01/SCN-E0-BASE/run_04/run_manifest.json`
- **Checksum Dataset:** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Verifikasi warehouse:** hasil `SELECT COUNT(*)` = `238`
- **Bukti `VERIFY-HEALTH`:** `29/29` cek `[PASS]`, `STATUS: READY (3 detik)`, lalu `[PASS] Airflow DAG terdaftar campusflow_canteen_e2e_dag` dan `[PASS] Baseline warehouse_db 238 baris (baseline resmi UAS)`. Total baris `[PASS]` pada log = `31` (29 cek + 2 baris tambahan).
