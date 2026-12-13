@echo off
setlocal EnableExtensions DisableDelayedExpansion

:: ==============================================================================
:: CampusFlow -- Graceful Shutdown Script (STOP-CAMPUSFLOW.bat)
:: Project: DPW Pertemuan 14 -- dpw-p14-campusflow
:: Target : Windows 11 / Docker Desktop
::
:: Usage: STOP-CAMPUSFLOW.bat [-y|/y|--yes] [--no-pause]
:: Data volumes (PostgreSQL, MinIO, Kafka, Gitea, Airflow logs) are ALWAYS kept.
:: ==============================================================================

title CampusFlow Platform Shutdown
cd /d "%~dp0"

set "CF_PROJECT=dpw-p14-campusflow"
set "CF_PAUSE=0"
set "CF_YES=0"

:: (No pipe here: the left side of a pipe runs in a child cmd without delayed expansion.)
setlocal EnableDelayedExpansion
set "CF_CMDLINE=!cmdcmdline!"
if /i not "!CF_CMDLINE:%~nx0=!"=="!CF_CMDLINE!" set "CF_PAUSE=1"
endlocal & set "CF_PAUSE=%CF_PAUSE%"

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="-y" set "CF_YES=1"
if /i "%~1"=="/y" set "CF_YES=1"
if /i "%~1"=="--yes" set "CF_YES=1"
if /i "%~1"=="--no-pause" set "CF_PAUSE=0"
shift
goto parse_args
:args_done

echo ============================================================
echo   CAMPUSFLOW PLATFORM -- GRACEFUL SHUTDOWN
echo ============================================================
echo Root directory: "%CD%"
echo.

:: Step 1: Check Docker Engine availability
echo [1/3] Checking Docker Engine readiness...
docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker Engine is not reachable!
    echo Please make sure Docker Desktop is running.
    goto fail
)
echo [OK] Docker Engine is reachable.
echo.

:: Step 2: Shutdown confirmation (non-interactive bypass with -y, /y or --yes)
if "%CF_YES%"=="1" goto do_shutdown
echo This will gracefully stop all CampusFlow containers.
echo Persistent volumes (PostgreSQL, MinIO, Kafka, Gitea) will be PRESERVED.
echo.
set "CONFIRM=Y"
set /p "CONFIRM=Are you sure you want to stop CampusFlow? (Y/N) [default: Y]: "
if /i "%CONFIRM%"=="n" goto cancelled
if /i "%CONFIRM%"=="no" goto cancelled

:do_shutdown
echo.
echo [2/3] Stopping CampusFlow containers (project: %CF_PROJECT%)...
:: STRICT SAFETY RULE: NEVER use -v here. Volumes must be preserved.
docker compose -p %CF_PROJECT% down --remove-orphans --timeout 60
if errorlevel 1 (
    echo [ERROR] Docker Compose shutdown encountered an error!
    goto fail
)
echo [OK] Docker Compose shutdown completed.
echo.

:: Step 3: Verify container shutdown
echo [3/3] Verifying container shutdown status...
set /a RUNNING_COUNT=0
for /f "delims=" %%i in ('docker ps -q --filter "label=com.docker.compose.project=%CF_PROJECT%" 2^>nul') do set /a RUNNING_COUNT+=1
if %RUNNING_COUNT% GTR 0 (
    echo [WARNING] There are still %RUNNING_COUNT% containers running in %CF_PROJECT%!
    docker ps --filter "label=com.docker.compose.project=%CF_PROJECT%"
    goto fail
)

echo [OK] All CampusFlow containers have stopped safely.
echo.
echo ============================================================
echo   CAMPUSFLOW HAS STOPPED SUCCESSFULLY
echo   All database and storage volumes remain safely preserved.
echo ============================================================
if "%CF_PAUSE%"=="1" pause
exit /b 0

:cancelled
echo [CANCELLED] Shutdown cancelled by user.
if "%CF_PAUSE%"=="1" pause
exit /b 0

:fail
echo.
if "%CF_PAUSE%"=="1" pause
exit /b 1
