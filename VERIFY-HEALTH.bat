@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ==============================================================================
:: CampusFlow -- Health verification wrapper (VERIFY-HEALTH.bat)
:: Usage: VERIFY-HEALTH.bat [-TimeoutSeconds 60] [-PortCheckOnly] [--no-pause]
:: ==============================================================================
cd /d "%~dp0"

set "CF_PAUSE=0"
setlocal EnableDelayedExpansion
set "CF_CMDLINE=!cmdcmdline!"
if /i not "!CF_CMDLINE:%~nx0=!"=="!CF_CMDLINE!" set "CF_PAUSE=1"
endlocal & set "CF_PAUSE=%CF_PAUSE%"

set "CF_ARGS="
:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="--no-pause" (
    set "CF_PAUSE=0"
) else (
    set "CF_ARGS=%CF_ARGS% %1"
)
shift
goto parse_args
:args_done

:: Default for a manual check: 120 s (START-CAMPUSFLOW.bat passes 900 s).
if not defined CF_ARGS set "CF_ARGS=-TimeoutSeconds 120"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0VERIFY-HEALTH.ps1" %CF_ARGS%
set "EXIT_CODE=%ERRORLEVEL%"

if "%CF_PAUSE%"=="1" pause
exit /b %EXIT_CODE%
