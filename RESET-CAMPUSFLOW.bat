@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ==============================================================================
:: CampusFlow -- FULL RESET (RESET-CAMPUSFLOW.bat)
::
:: Stops the platform AND DELETES ALL DATA VOLUMES (PostgreSQL, MinIO, Kafka,
:: Gitea, act_runner, Airflow logs, Spark package cache). Use only to recover from
:: a broken state, e.g. after changing POSTGRES_PASSWORD in .env.
:: ==============================================================================
title CampusFlow Platform RESET
cd /d "%~dp0"
set "CF_PROJECT=dpw-p14-campusflow"

echo ============================================================
echo   CAMPUSFLOW -- FULL RESET (SEMUA DATA AKAN DIHAPUS)
echo ============================================================
echo Volume yang akan dihapus: campusflow_postgres_data, campusflow_minio_data,
echo campusflow_kafka_data, campusflow_gitea_data, campusflow_act_runner_data,
echo campusflow_airflow_logs, campusflow_spark_ivy
echo.
set "CF_CONFIRM="
set /p "CF_CONFIRM=Ketik RESET (huruf besar) untuk melanjutkan: "
if not "%CF_CONFIRM%"=="RESET" (
    echo [CANCELLED] Reset dibatalkan. Tidak ada data yang dihapus.
    pause
    exit /b 0
)

docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker Engine tidak dapat dihubungi. Jalankan Docker Desktop terlebih dulu.
    pause
    exit /b 1
)

docker compose -p %CF_PROJECT% down -v --remove-orphans --timeout 60
if errorlevel 1 (
    echo [ERROR] Reset gagal. Coba tutup aplikasi yang memakai container, lalu ulangi.
    pause
    exit /b 1
)
echo.
echo [OK] Platform dihentikan dan seluruh volume data dihapus.
echo      Jalankan START-CAMPUSFLOW.bat untuk memulai dari awal.
pause
exit /b 0
