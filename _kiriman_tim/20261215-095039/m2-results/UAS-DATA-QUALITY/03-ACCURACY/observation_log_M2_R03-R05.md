# OBSERVATION LOG — `SCN-E1-ACC` (Bagian M2: R03–R05)

- **Group ID:** `GRP-01` | **Member:** `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Catatan Penggabungan:** Bagian **E1 R03–R05 milik M2** untuk digabungkan dengan **E1 R01–R02 milik M1**.

---

### Run 03 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_03`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R03`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:27Z` | `end_time = 2026-12-13T20:14:27Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_03/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `453` |
| **Record Karantina (`invalid_records`)** | `47` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `9.4%` |
| **TP / FP / TN / FN** | `47` / `0` / `425` / `28` |
| **Precision / Recall / F1-Score** | `1.0` / `0.6267` / `0.7705` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |

---

### Run 04 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_04`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R04`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:27Z` | `end_time = 2026-12-13T20:14:28Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_04/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `458` |
| **Record Karantina (`invalid_records`)** | `42` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `8.4%` |
| **TP / FP / TN / FN** | `42` / `0` / `425` / `33` |
| **Precision / Recall / F1-Score** | `1.0` / `0.56` / `0.7179` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |

---

### Run 05 — `SCN-E1-ACC`

#### Bagian 1 — Identitas Eksekusi & Environment
- **Group / Member:** `GRP-01` / `M2` (`3324600023` — Kayla Nuansa Ceria)
- **Scenario / Run:** `SCN-E1-ACC` / `run_05`
- **Batch ID:** `BATCH-GRP-01-SCN-E1-ACC-R05`
- **Waktu Eksekusi (`run_manifest.json`):** `start_time = 2026-12-13T20:14:28Z` | `end_time = 2026-12-13T20:14:28Z`
- **Checksum Dataset B (`canonical_records_sha256`):** `a226166e40541375527253aafc3811c03259f3350c8d133c5a01a2f7e863f7dc`
- **Status Environment:** PASS (sumber: `UAS-DATA-QUALITY/01-ENVIRONMENT/preflight_GRP-01.json`)
- **Sumber Manifest Run:** `UAS-DATA-QUALITY/03-ACCURACY/GRP-01/SCN-E1-ACC/run_05/run_manifest.json`

#### Bagian 3 — Metrik Observasi & Hasil Validasi
| Metrik | Nilai Aktual |
| :--- | :--- |
| **Record Masuk (`input_records`)** | `500` |
| **Record Valid (`valid_records`)** | `454` |
| **Record Karantina (`invalid_records`)** | `46` |
| **Quarantine Rate (`quarantine_rate_percent`)** | `9.2%` |
| **TP / FP / TN / FN** | `46` / `0` / `425` / `29` |
| **Precision / Recall / F1-Score** | `1.0` / `0.6133` / `0.7603` |
| **TNR (Specificity) / FPR** | `1.0` / `0.0` |
| **Completeness / Omission** | `completeness_rate = 1.0` \| `omission_count = 0` |
| **Branch Decision & Pipeline Status** | `branch_decision = VALID` \| `pipeline_status = SUCCESS` |


---

## Bahan Diagnosis (`SCN-E1-ACC` R03–R05)
- Validator (`BatchValidator`) menangkap seluruh gangguan sintaks dan aritmetika lokal (misalnya `total_amount` tidak cocok atau enum salah), sehingga `precision = 1,0`.
- Gangguan semantik seperti harga katalog atau nama item yang salah lolos ke `valid_output.json` sebagai *false negative*, sehingga `recall` tertahan di kisaran `~0,6`.
