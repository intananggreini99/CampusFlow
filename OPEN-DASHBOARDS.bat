@echo off
setlocal EnableExtensions
:: ==============================================================================
:: CampusFlow -- open every web UI in the default browser (OPEN-DASHBOARDS.bat)
:: ==============================================================================
echo Membuka dashboard CampusFlow di browser...
start "" "http://localhost:8080"
start "" "http://localhost:3000"
start "" "http://localhost:9001"
start "" "http://localhost:8081"
start "" "http://localhost:8082"
start "" "http://localhost:5050"
start "" "http://localhost:8000/docs"
start "" "http://localhost:5001"
echo.
echo   Airflow           http://localhost:8080
echo   Gitea             http://localhost:3000
echo   MinIO Console     http://localhost:9001
echo   Spark Master      http://localhost:8081
echo   Spark Worker      http://localhost:8082
echo   Spark Job Runner  http://localhost:5050
echo   Mock REST API     http://localhost:8000/docs
echo   Webhook Receiver  http://localhost:5001
echo.
echo Kredensial ada di README.md / file .env
if /i not "%~1"=="--no-pause" timeout /t 5 >nul
exit /b 0
