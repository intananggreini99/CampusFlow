@echo off
setlocal EnableExtensions DisableDelayedExpansion

:: ==============================================================================
:: CampusFlow -- One-Click Student Launcher (START-CAMPUSFLOW.bat)
:: Project: DPW Pertemuan 14 -- dpw-p14-campusflow
:: Target : Windows 11 / Docker Desktop (WSL2 backend)
::
:: Options:
::   --no-pause   do not wait for a key press at the end (for automation)
::   --open       open all web dashboards in the default browser when READY
::   --no-build   skip "docker compose build" (faster restart, uses existing images)
:: ==============================================================================

title CampusFlow Platform Launcher
cd /d "%~dp0"

set "CF_PROJECT=dpw-p14-campusflow"
set "CF_PAUSE=0"
set "CF_OPEN=0"
set "CF_BUILD=--build"

:: Pause at the end when the script was started by double-click (window would close).
:: (No pipe here: the left side of a pipe runs in a child cmd without delayed expansion.)
setlocal EnableDelayedExpansion
set "CF_CMDLINE=!cmdcmdline!"
if /i not "!CF_CMDLINE:%~nx0=!"=="!CF_CMDLINE!" set "CF_PAUSE=1"
endlocal & set "CF_PAUSE=%CF_PAUSE%"

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="--no-pause" set "CF_PAUSE=0"
if /i "%~1"=="--open" set "CF_OPEN=1"
if /i "%~1"=="--no-build" set "CF_BUILD="
shift
goto parse_args
:args_done

echo ============================================================
echo   CAMPUSFLOW PLATFORM -- STARTUP LAUNCHER
echo ============================================================
echo Root directory: "%CD%"
echo.

:: ------------------------------------------------------------------------------
:: Step 1: Docker CLI + Engine
:: ------------------------------------------------------------------------------
echo [1/6] Checking Docker Engine readiness...
where docker >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Perintah 'docker' tidak ditemukan.
    echo         Install Docker Desktop for Windows: https://docs.docker.com/desktop/setup/install/windows-install/
    goto fail
)
docker info >nul 2>&1
if not errorlevel 1 goto docker_ready

echo [INFO] Docker Engine belum aktif. Mencoba menjalankan Docker Desktop...
set "CF_DD_EXE=%ProgramFiles%\Docker\Docker\Docker Desktop.exe"
if exist "%CF_DD_EXE%" (
    start "" "%CF_DD_EXE%"
) else (
    echo [WARN] Docker Desktop.exe tidak ditemukan di lokasi default. Buka Docker Desktop secara manual.
)
set /a CF_WAIT=0
:wait_docker
timeout /t 5 /nobreak >nul
docker info >nul 2>&1
if not errorlevel 1 goto docker_ready
set /a CF_WAIT+=5
if %CF_WAIT% GEQ 240 (
    echo [ERROR] Docker Engine tidak dapat dihubungi setelah 240 detik.
    echo         1. Buka Docker Desktop dari Start Menu dan tunggu status "Engine running".
    echo         2. Pastikan WSL2 aktif: jalankan "wsl --status" di PowerShell.
    echo         3. Jalankan lagi START-CAMPUSFLOW.bat
    goto fail
)
echo        ... menunggu Docker Engine (%CF_WAIT% detik)
goto wait_docker

:docker_ready
echo [OK] Docker Engine is active and reachable.
docker compose version >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker Compose v2 tidak tersedia. Update Docker Desktop ke versi terbaru.
    goto fail
)
echo.

:: ------------------------------------------------------------------------------
:: Step 2: Configuration files
:: ------------------------------------------------------------------------------
echo [2/6] Validating configuration files...
if not exist "docker-compose.yml" (
    echo [ERROR] File 'docker-compose.yml' tidak ditemukan di folder ini.
    echo         Jalankan script ini dari folder root project Pertemuan 14.
    goto fail
)
if not exist ".env" (
    if not exist ".env.example" (
        echo [ERROR] File '.env' dan '.env.example' tidak ditemukan.
        goto fail
    )
    copy /y ".env.example" ".env" >nul
    if errorlevel 1 (
        echo [ERROR] Gagal membuat file .env dari .env.example
        goto fail
    )
    echo [INFO] File .env belum ada - dibuat otomatis dari .env.example ^(default lokal^).
)
:: .env from an older template (before the admin / admin123 credentials): back it up and
:: recreate it, otherwise the old passwords would stay in use.
findstr /b /c:"CAMPUSFLOW_ENV_VERSION=2" ".env" >nul 2>&1
if not errorlevel 1 goto env_current
set "CF_TS="
for /f "delims=" %%t in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss" 2^>nul') do set "CF_TS=%%t"
if not defined CF_TS set "CF_TS=lama"
copy /y ".env" ".env.backup-%CF_TS%" >nul
if errorlevel 1 (
    echo [ERROR] Gagal mencadangkan .env lama.
    goto fail
)
copy /y ".env.example" ".env" >nul
if errorlevel 1 (
    echo [ERROR] Gagal membuat .env baru dari .env.example
    goto fail
)
echo [INFO] .env versi lama dicadangkan sebagai .env.backup-%CF_TS%
echo        .env baru dibuat dari .env.example: login semua layanan admin / admin123
echo        ^(Gitea: administrator / admin123^).
:env_current
docker compose -p %CF_PROJECT% config --quiet
if errorlevel 1 (
    echo [ERROR] Validasi konfigurasi Compose gagal.
    echo         Jalankan: docker compose -p %CF_PROJECT% config
    goto fail
)
echo [OK] Configuration files validated successfully.
echo.

:: ------------------------------------------------------------------------------
:: Step 3: Host port pre-check (only when CampusFlow is not running yet)
:: ------------------------------------------------------------------------------
echo [3/6] Checking host port availability...
set "CF_RUNNING="
for /f "delims=" %%i in ('docker ps -q --filter "label=com.docker.compose.project=%CF_PROJECT%" 2^>nul') do set "CF_RUNNING=1"
if defined CF_RUNNING (
    echo [INFO] Sebagian container CampusFlow sudah berjalan - pengecekan port dilewati.
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VERIFY-HEALTH.ps1" -PortCheckOnly
    if errorlevel 2 (
        echo [WARN] Ada port yang dipakai aplikasi lain. Layanan terkait akan gagal start.
        echo        Tutup aplikasi tersebut lalu jalankan ulang, atau tekan Ctrl+C untuk batal.
        timeout /t 10
    )
)
echo.

:: ------------------------------------------------------------------------------
:: Step 4: Build + launch
:: ------------------------------------------------------------------------------
echo [4/6] Building images and launching CampusFlow services (project: %CF_PROJECT%)...
echo       Start pertama mengunduh/membangun image (beberapa GB) - mohon tunggu.
docker compose -p %CF_PROJECT% up -d %CF_BUILD% --remove-orphans
if errorlevel 1 (
    echo.
    echo [ERROR] docker compose up gagal. Status container saat ini:
    docker compose -p %CF_PROJECT% ps -a
    echo.
    echo Penyebab umum:
    echo   - Port host sudah dipakai aplikasi lain ^(lihat langkah 3^).
    echo   - Memori WSL2 terlalu kecil. Disarankan minimal 8 GB ^(lihat README, .wslconfig^).
    echo   - Koneksi internet terputus saat mengunduh image.
    echo Jalankan lagi START-CAMPUSFLOW.bat setelah masalah diperbaiki.
    echo.
    echo Diagnosa layanan:
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VERIFY-HEALTH.ps1" -TimeoutSeconds 30 -RetryInterval 5 -SkipDagCheck
    goto fail
)
echo [OK] Docker Compose up completed.
echo.

:: ------------------------------------------------------------------------------
:: Step 5: Health verification (all containers + every web UI)
:: ------------------------------------------------------------------------------
echo [5/6] Verifying platform health and web UI availability...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VERIFY-HEALTH.ps1" -TimeoutSeconds 900
if errorlevel 1 (
    echo.
    echo [WARNING] Beberapa layanan belum sehat. Periksa diagnosa di atas.
    echo           Anda dapat menjalankan VERIFY-HEALTH.bat lagi beberapa menit kemudian.
    goto fail
)

:: ------------------------------------------------------------------------------
:: Step 6: Done
:: ------------------------------------------------------------------------------
echo.
echo [6/6] Platform siap.
if "%CF_OPEN%"=="1" call "%~dp0OPEN-DASHBOARDS.bat" --no-pause
echo ============================================================
echo   CAMPUSFLOW IS READY FOR USE!
echo   Buka semua dashboard: OPEN-DASHBOARDS.bat
echo ============================================================
if "%CF_PAUSE%"=="1" pause
exit /b 0

:fail
echo.
if "%CF_PAUSE%"=="1" pause
exit /b 1
