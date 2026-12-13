# Folder data batch CSV (di-mount read-only ke Airflow: /opt/campusflow/data/batch)

| File | Fungsi |
| :--- | :--- |
| `canteen_transactions_seed.csv` | **Dataset A UAS** (500 record, file resmi dosen dari rilis `DPW-Pertemuan-14-main 4.zip`). Dikunci SHA-256 di `UAS-DATA-QUALITY/config/uas_locked_checksums.sha256`: raw `4c76492c...`, canonical `43b9293f...`. |
| `canteen_transactions_default.csv` | CSV demo bawaan proyek. DAG hanya memakainya bila Dataset A tidak ada, supaya pipeline tetap berjalan. |

Urutan yang dibaca DAG `campusflow_canteen_e2e_dag` (tanpa `input_path` di `dag_run.conf`):
1. `canteen_transactions_seed.csv` (Dataset A)
2. `canteen_transactions_default.csv` (cadangan)

Jangan mengubah isi atau menyimpan ulang Dataset A dengan Excel atau editor teks: satu byte berbeda
(misalnya akhir baris berubah menjadi CRLF) membuat pemeriksaan checksum `uas-preflight.ps1` gagal.
Cek cepat di PowerShell: `Get-FileHash "canteen_transactions_seed.csv" -Algorithm SHA256` harus
berawalan `4C76492C`.
