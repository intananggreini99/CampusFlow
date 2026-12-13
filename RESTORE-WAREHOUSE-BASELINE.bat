@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ==============================================================================
:: CampusFlow -- restore the official warehouse_db baseline (RESTORE-WAREHOUSE-BASELINE.bat)
::
:: Replaces the content of the warehouse tables in warehouse_db (gold.* and
:: staging.stg_canteen_transactions) with init-warehouse-baseline.sql (238 fact rows),
:: in ONE transaction. Nothing else is touched: no Docker volume is deleted, and
:: warehouse_exp_db, Airflow, Gitea, MinIO and Kafka keep all their data.
::
:: Use it when the UAS check "warehouse_db = 238 rows" fails, for example after a
:: manual DAG trigger wrote demo data into warehouse_db.
::
:: Usage:  RESTORE-WAREHOUSE-BASELINE.bat            (asks for confirmation)
::         RESTORE-WAREHOUSE-BASELINE.bat --yes      (no question, for scripts)
:: ==============================================================================
title CampusFlow - Restore baseline warehouse_db
cd /d "%~dp0"
set "CF_PROJECT=dpw-p14-campusflow"
set "CF_EXPECTED=238"
set "CF_YES=0"
if /i "%~1"=="--yes" set "CF_YES=1"

echo ============================================================
echo   CAMPUSFLOW -- RESTORE BASELINE warehouse_db (%CF_EXPECTED% baris)
echo ============================================================

docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker Engine tidak dapat dihubungi. Jalankan Docker Desktop terlebih dulu.
    goto fail
)
if not exist ".env" (
    echo [ERROR] File .env belum ada. Jalankan START-CAMPUSFLOW.bat terlebih dulu.
    goto fail
)
if not exist "init-warehouse-baseline.sql" (
    echo [ERROR] File init-warehouse-baseline.sql tidak ditemukan di folder project.
    goto fail
)

call :count_rows
if not defined CF_ROWS (
    echo [ERROR] Container campusflow-postgres belum berjalan atau warehouse_db belum siap.
    echo         Jalankan START-CAMPUSFLOW.bat lalu ulangi.
    goto fail
)
echo Isi sekarang : gold.fct_canteen_transactions di warehouse_db = %CF_ROWS% baris
echo Target       : baseline resmi = %CF_EXPECTED% baris
echo.
echo Yang diganti : tabel gold.* dan staging.stg_canteen_transactions di warehouse_db.
echo Yang TIDAK disentuh: warehouse_exp_db, Airflow, Gitea, MinIO, Kafka, volume Docker.
echo Pastikan tidak ada DAG run atau uas-run.ps1 yang sedang berjalan.
echo.
if "%CF_YES%"=="1" goto do_restore
set "CF_CONFIRM="
set /p "CF_CONFIRM=Ketik RESTORE (huruf besar) untuk melanjutkan: "
if not "%CF_CONFIRM%"=="RESTORE" (
    echo [CANCELLED] Dibatalkan. Tidak ada data yang diubah.
    goto end_ok
)

:do_restore
docker rm -f campusflow-restore-baseline >nul 2>&1
docker compose -p %CF_PROJECT% run --rm --no-deps --name campusflow-restore-baseline -e WAREHOUSE_BASELINE_MODE=force -e WAREHOUSE_BASELINE_CONFIRM=RESTORE postgres-init
if errorlevel 1 (
    echo [ERROR] postgres-init gagal dijalankan. Lihat pesan di atas.
    goto fail
)

call :count_rows
echo.
if "%CF_ROWS%"=="%CF_EXPECTED%" (
    echo [OK] warehouse_db kembali ke baseline resmi: %CF_ROWS% baris.
    goto end_ok
)
echo [ERROR] warehouse_db berisi %CF_ROWS% baris, bukan %CF_EXPECTED%. Tidak ada perubahan yang setengah jadi
echo         (pemuatan berjalan dalam satu transaksi). Lihat pesan [postgres-init] di atas.
goto fail

:count_rows
set "CF_ROWS="
for /f "delims=" %%R in ('docker exec campusflow-postgres psql -U warehouse_user -d warehouse_db -t -A -c "SELECT COUNT(*) FROM gold.fct_canteen_transactions;" 2^>nul') do set "CF_ROWS=%%R"
exit /b 0

:end_ok
if "%CF_YES%"=="0" pause
exit /b 0

:fail
if "%CF_YES%"=="0" pause
exit /b 1
