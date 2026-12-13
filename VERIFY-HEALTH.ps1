# ==============================================================================
# CampusFlow - Comprehensive Health Verification Script (VERIFY-HEALTH.ps1)
# Project: DPW Pertemuan 14 - dpw-p14-campusflow
#
# Usage:
#   .\VERIFY-HEALTH.ps1                         # wait up to 15 minutes for READY
#   .\VERIFY-HEALTH.ps1 -TimeoutSeconds 60      # quick check
#   .\VERIFY-HEALTH.ps1 -PortCheckOnly          # pre-flight: are the host ports free?
#
# Compatible with Windows PowerShell 5.1 (default on Windows 11) and PowerShell 7.
# NOTE: keep this file ASCII-only (and saved with a UTF-8 BOM). If an editor ever drops
# the BOM, Windows PowerShell 5.1 reads the file with the ANSI code page, where a UTF-8
# em dash contains byte 0x94 (a "smart" quote) and would break string parsing.
# ==============================================================================

[CmdletBinding()]
param (
    [int]$TimeoutSeconds = 900,
    [int]$RetryInterval = 10,
    [switch]$PortCheckOnly,
    [switch]$SkipDagCheck
)

$ErrorActionPreference = "Continue"
$ProjectName = "dpw-p14-campusflow"
if ($PSScriptRoot) { Set-Location -LiteralPath $PSScriptRoot }

# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------
function Read-DotEnv {
    param ([string]$Path)
    $values = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $values }
    foreach ($line in Get-Content -LiteralPath $Path) {
        $trimmed = $line.Trim()
        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith("#")) { continue }
        $idx = $trimmed.IndexOf("=")
        if ($idx -lt 1) { continue }
        $key = $trimmed.Substring(0, $idx).Trim()
        $val = $trimmed.Substring($idx + 1).Trim()
        if ($val.Length -ge 2) {
            $first = $val.Substring(0, 1)
            $last = $val.Substring($val.Length - 1, 1)
            if (($first -eq "'" -and $last -eq "'") -or ($first -eq '"' -and $last -eq '"')) {
                $val = $val.Substring(1, $val.Length - 2)
            }
        }
        $values[$key] = $val
    }
    return $values
}

function Get-EnvValue {
    param ([hashtable]$Values, [string]$Key, [string]$Default)
    if ($Values.ContainsKey($Key) -and $Values[$Key]) { return $Values[$Key] }
    return $Default
}

function Test-HttpEndpoint {
    param ([string]$Url, [int]$TimeoutSec = 5)
    $result = @{ Ok = $false; Code = 0; Error = "" }
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Timeout = $TimeoutSec * 1000
        $req.ReadWriteTimeout = $TimeoutSec * 1000
        $req.Method = "GET"
        $req.AllowAutoRedirect = $true
        $req.Proxy = $null            # localhost must never go through a corporate proxy
        $req.UserAgent = "CampusFlow-VerifyHealth"
        $resp = $req.GetResponse()
        $result.Code = [int]$resp.StatusCode
        $resp.Close()
    } catch [System.Net.WebException] {
        if ($_.Exception.Response) {
            $result.Code = [int]$_.Exception.Response.StatusCode
            $_.Exception.Response.Close()
        } else {
            $result.Error = $_.Exception.Message
        }
    } catch {
        $result.Error = $_.Exception.Message
    }
    # 401 = the server answers but wants a login (Airflow/Gitea with authentication on).
    $result.Ok = (($result.Code -ge 200 -and $result.Code -lt 400) -or $result.Code -eq 401)
    return $result
}

function Test-TcpPort {
    param ([string]$HostName = "127.0.0.1", [int]$Port, [int]$TimeoutMs = 2000)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) { return $false }
        $client.EndConnect($iar)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Get-ContainerState {
    param ([string]$Name)
    $fmt = '{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}|{{.State.ExitCode}}|{{.RestartCount}}'
    $raw = docker inspect --format $fmt $Name 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $raw) {
        return @{ Exists = $false; Status = "not-found"; Health = "none"; ExitCode = -1; Restarts = 0 }
    }
    $parts = ("$raw").Trim().Split("|")
    return @{
        Exists   = $true
        Status   = $parts[0]
        Health   = $parts[1]
        ExitCode = [int]$parts[2]
        Restarts = [int]$parts[3]
    }
}

function Get-PortOwner {
    param ([int]$Port)
    try {
        $conn = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction Stop | Select-Object -First 1
        if ($conn) {
            $proc = Get-Process -Id $conn.OwningProcess -ErrorAction SilentlyContinue
            if ($proc) { return $proc.ProcessName }
            return "pid " + $conn.OwningProcess
        }
    } catch {
        return $null
    }
    return $null
}

# ------------------------------------------------------------------------------
# Pre-flight: host port conflicts
# ------------------------------------------------------------------------------
$RequiredPorts = @(
    @{ Port = 5432; Service = "PostgreSQL" },
    @{ Port = 9000; Service = "MinIO API" },
    @{ Port = 9001; Service = "MinIO Console" },
    @{ Port = 8000; Service = "Mock REST API" },
    @{ Port = 9092; Service = "Kafka" },
    @{ Port = 7077; Service = "Spark Master RPC" },
    @{ Port = 8081; Service = "Spark Master UI" },
    @{ Port = 8082; Service = "Spark Worker UI" },
    @{ Port = 5050; Service = "Spark Job Runner" },
    @{ Port = 4040; Service = "Spark Application UI" },
    @{ Port = 8080; Service = "Airflow UI" },
    @{ Port = 5001; Service = "Webhook Receiver" },
    @{ Port = 3000; Service = "Gitea UI" },
    @{ Port = 2222; Service = "Gitea SSH" }
)
$DockerProcessNames = @("com.docker.backend", "com.docker.proxy", "vpnkit", "wslrelay", "docker-proxy", "dockerd", "Docker Desktop")

if ($PortCheckOnly) {
    Write-Host "Checking host ports used by CampusFlow..." -ForegroundColor DarkGray
    $conflicts = 0
    foreach ($p in $RequiredPorts) {
        $owner = Get-PortOwner -Port $p.Port
        if ($owner -and ($DockerProcessNames -notcontains $owner)) {
            Write-Host ("[WARN] Port {0} ({1}) sudah dipakai oleh proses '{2}'." -f $p.Port, $p.Service, $owner) -ForegroundColor Yellow
            $conflicts++
        }
    }
    if ($conflicts -gt 0) {
        Write-Host "Hentikan aplikasi di atas (mis. PostgreSQL lokal: services.msc -> stop 'postgresql-x64-*')" -ForegroundColor Yellow
        Write-Host "atau container lain yang memakai port tersebut, lalu jalankan ulang." -ForegroundColor Yellow
        exit 2
    }
    Write-Host "[OK] Semua port host yang dibutuhkan tersedia (atau sudah dipakai oleh Docker)." -ForegroundColor Green
    exit 0
}

# ------------------------------------------------------------------------------
# Check definitions
# ------------------------------------------------------------------------------
# Kind: healthy  -> container running AND healthcheck healthy
#       running  -> container running
#       job      -> one-shot init container that must exit with code 0
#       http     -> HTTP status 2xx/3xx from the host
#       tcp      -> TCP port reachable from the host
#       runner   -> act_runner running AND registered (/data/.runner exists)
$Checks = @(
    @{ Name = "PostgreSQL (container)";        Kind = "healthy"; Target = "campusflow-postgres" },
    @{ Name = "PostgreSQL port 5432";          Kind = "tcp";     Target = 5432 },
    @{ Name = "Bootstrap database (postgres-init)"; Kind = "job"; Target = "postgres-init" },
    @{ Name = "MinIO (container)";             Kind = "running"; Target = "minio" },
    @{ Name = "MinIO S3 API";                  Kind = "http";    Target = "http://localhost:9000/minio/health/live" },
    @{ Name = "MinIO Console (web UI)";        Kind = "http";    Target = "http://localhost:9001/" },
    @{ Name = "Bucket campusflow (minio-init)"; Kind = "job";    Target = "minio-init" },
    @{ Name = "Kafka broker";                  Kind = "healthy"; Target = "kafka" },
    @{ Name = "Kafka port 9092";               Kind = "tcp";     Target = 9092 },
    @{ Name = "Kafka topic (kafka-init)";      Kind = "job";     Target = "kafka-init" },
    @{ Name = "Mock REST API (container)";     Kind = "healthy"; Target = "mock-rest-api" },
    @{ Name = "Mock REST API Swagger (web UI)"; Kind = "http";   Target = "http://localhost:8000/docs" },
    @{ Name = "Spark Master";                  Kind = "healthy"; Target = "spark-master" },
    @{ Name = "Spark Master UI (web UI)";      Kind = "http";    Target = "http://localhost:8081/" },
    @{ Name = "Spark Worker";                  Kind = "healthy"; Target = "spark-worker" },
    @{ Name = "Spark Worker UI (web UI)";      Kind = "http";    Target = "http://localhost:8082/" },
    @{ Name = "Spark Job Runner (web UI)";     Kind = "http";    Target = "http://localhost:5050/" },
    @{ Name = "Airflow init (airflow-init)";   Kind = "job";     Target = "airflow-init" },
    @{ Name = "Airflow API Server";            Kind = "healthy"; Target = "airflow-api-server" },
    @{ Name = "Airflow UI (web UI)";           Kind = "http";    Target = "http://localhost:8080/" },
    @{ Name = "Airflow Scheduler";             Kind = "healthy"; Target = "airflow-scheduler" },
    @{ Name = "Airflow DAG Processor";         Kind = "healthy"; Target = "airflow-dag-processor" },
    @{ Name = "Airflow Triggerer";             Kind = "healthy"; Target = "airflow-triggerer" },
    @{ Name = "Webhook Receiver";              Kind = "healthy"; Target = "webhook-receiver" },
    @{ Name = "Webhook Receiver (web UI)";     Kind = "http";    Target = "http://localhost:5001/" },
    @{ Name = "Gitea";                         Kind = "healthy"; Target = "gitea" },
    @{ Name = "Gitea UI (web UI)";             Kind = "http";    Target = "http://localhost:3000/" },
    @{ Name = "Gitea admin/org/repo (gitea-init)"; Kind = "job"; Target = "gitea-init" },
    @{ Name = "Gitea act_runner (registered)"; Kind = "runner";  Target = "act_runner" }
)

function Invoke-Check {
    param ($Check)
    $r = @{ Ok = $false; Detail = ""; Fatal = $false }
    switch ($Check.Kind) {
        "healthy" {
            $s = Get-ContainerState -Name $Check.Target
            $r.Ok = ($s.Status -eq "running" -and ($s.Health -eq "healthy" -or $s.Health -eq "none"))
            $r.Detail = "status=" + $s.Status + ", health=" + $s.Health
            if ($s.Restarts -ge 5) { $r.Detail += ", restarts=" + $s.Restarts }
            if (-not $s.Exists) { $r.Detail = "container not found" }
        }
        "running" {
            $s = Get-ContainerState -Name $Check.Target
            $r.Ok = ($s.Status -eq "running")
            $r.Detail = "status=" + $s.Status
        }
        "job" {
            $s = Get-ContainerState -Name $Check.Target
            $r.Ok = ($s.Status -eq "exited" -and $s.ExitCode -eq 0)
            if ($s.Status -eq "exited" -and $s.ExitCode -ne 0) {
                $r.Fatal = $true
                $r.Detail = "FAILED with exit code " + $s.ExitCode
            } elseif (-not $s.Exists) {
                $r.Detail = "not started yet"
            } else {
                $r.Detail = "status=" + $s.Status
            }
        }
        "http" {
            $h = Test-HttpEndpoint -Url $Check.Target
            $r.Ok = $h.Ok
            if ($h.Code -gt 0) { $r.Detail = "HTTP " + $h.Code } else { $r.Detail = "no response" }
        }
        "tcp" {
            $r.Ok = Test-TcpPort -Port $Check.Target
            if ($r.Ok) { $r.Detail = "open" } else { $r.Detail = "closed" }
        }
        "runner" {
            $s = Get-ContainerState -Name $Check.Target
            if ($s.Status -eq "running") {
                docker exec $Check.Target sh -c "test -s /data/.runner" 2>$null | Out-Null
                $r.Ok = ($LASTEXITCODE -eq 0)
                if ($r.Ok) { $r.Detail = "registered" } else { $r.Detail = "running, not registered yet" }
            } else {
                $r.Detail = "status=" + $s.Status
            }
        }
    }
    return $r
}

# ------------------------------------------------------------------------------
# Main polling loop
# ------------------------------------------------------------------------------
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " CAMPUSFLOW - STARTUP VERIFICATION" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

docker info *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Docker Engine tidak dapat dihubungi. Jalankan Docker Desktop terlebih dulu." -ForegroundColor Red
    exit 1
}

Write-Host ("Polling {0} checks (maks {1} detik, interval {2} detik)..." -f $Checks.Count, $TimeoutSeconds, $RetryInterval) -ForegroundColor DarkGray
Write-Host "Start pertama (build image + unduh paket) bisa memakan waktu 5-15 menit." -ForegroundColor DarkGray

$timer = [System.Diagnostics.Stopwatch]::StartNew()
$results = [ordered]@{}
$allPass = $false
$fatal = $false

while ($true) {
    $pending = @()
    foreach ($c in $Checks) {
        $res = Invoke-Check -Check $c
        $results[$c.Name] = $res
        if (-not $res.Ok) { $pending += $c.Name }
        if ($res.Fatal) { $fatal = $true }
    }
    $okCount = $Checks.Count - $pending.Count
    if ($pending.Count -eq 0) { $allPass = $true; break }
    if ($fatal) { break }
    if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { break }
    $preview = ($pending | Select-Object -First 4) -join ", "
    if ($pending.Count -gt 4) { $preview += ", ..." }
    Write-Host ("  [{0,4}s] {1}/{2} OK - menunggu: {3}" -f [int]$timer.Elapsed.TotalSeconds, $okCount, $Checks.Count, $preview) -ForegroundColor DarkGray
    Start-Sleep -Seconds $RetryInterval
}
$timer.Stop()

# ------------------------------------------------------------------------------
# Report
# ------------------------------------------------------------------------------
Write-Host ""
foreach ($name in $results.Keys) {
    $res = $results[$name]
    if ($res.Ok) {
        Write-Host ("[PASS] {0,-38} {1}" -f $name, $res.Detail) -ForegroundColor Green
    } else {
        Write-Host ("[FAIL] {0,-38} {1}" -f $name, $res.Detail) -ForegroundColor Red
    }
}

$envValues = Read-DotEnv -Path (Join-Path (Get-Location) ".env")

if ($allPass -and -not $SkipDagCheck) {
    $dagList = docker exec airflow-scheduler airflow dags list --output plain 2>$null
    if ("$dagList" -match "campusflow_canteen_e2e_dag") {
        Write-Host ("[PASS] {0,-38} {1}" -f "Airflow DAG terdaftar", "campusflow_canteen_e2e_dag") -ForegroundColor Green
    } else {
        Write-Host ("[INFO] {0,-38} {1}" -f "Airflow DAG terdaftar", "belum terlihat (DAG processor masih mem-parsing, cek lagi 1 menit)") -ForegroundColor Yellow
    }
}

# Official UAS baseline of warehouse_db (loaded by postgres-init from init-warehouse-baseline.sql).
# Informational only: it never changes the READY / NOT READY status.
if ($allPass) {
    $whUser = Get-EnvValue $envValues "WAREHOUSE_DB_USER" "warehouse_user"
    $whDb = Get-EnvValue $envValues "WAREHOUSE_DB_NAME" "warehouse_db"
    $whRows = docker exec campusflow-postgres psql -U $whUser -d $whDb -t -A -c "SELECT COUNT(*) FROM gold.fct_canteen_transactions;" 2>$null
    $whRows = ("" + $whRows).Trim()
    if ($whRows -eq "238") {
        Write-Host ("[PASS] {0,-38} {1}" -f "Baseline warehouse_db", "238 baris (baseline resmi UAS)") -ForegroundColor Green
    } elseif ($whRows -match '^[0-9]+$') {
        Write-Host ("[INFO] {0,-38} {1}" -f "Baseline warehouse_db", ($whRows + " baris, bukan 238 - untuk UAS jalankan RESTORE-WAREHOUSE-BASELINE.bat")) -ForegroundColor Yellow
    } else {
        Write-Host ("[INFO] {0,-38} {1}" -f "Baseline warehouse_db", "belum dapat dibaca (cek lagi setelah postgres-init selesai)") -ForegroundColor Yellow
    }
}

Write-Host ""
if ($allPass) {
    $giteaUser = Get-EnvValue $envValues "GITEA_ADMIN_USER" "administrator"
    $giteaPass = Get-EnvValue $envValues "GITEA_ADMIN_PASSWORD" "admin123"
    $minioUser = Get-EnvValue $envValues "MINIO_ROOT_USER" "admin"
    $minioPass = Get-EnvValue $envValues "MINIO_ROOT_PASSWORD" "admin123"
    $afUser = Get-EnvValue $envValues "AIRFLOW_ADMIN_USERNAME" "admin"
    $afPass = Get-EnvValue $envValues "AIRFLOW_ADMIN_PASSWORD" "admin123"
    $pgUser = Get-EnvValue $envValues "POSTGRES_USER" "admin"
    $pgPass = Get-EnvValue $envValues "POSTGRES_PASSWORD" "admin123"
    Write-Host ("STATUS: READY  ({0} detik)" -f [int]$timer.Elapsed.TotalSeconds) -ForegroundColor Green
    Write-Host ""
    Write-Host "Web UI (buka di browser):" -ForegroundColor Yellow
    Write-Host ("  Airflow           : http://localhost:8080   (login: {0} / {1})" -f $afUser, $afPass)
    Write-Host ("  Gitea             : http://localhost:3000   (login: {0} / {1})" -f $giteaUser, $giteaPass)
    Write-Host ("  MinIO Console     : http://localhost:9001   (login: {0} / {1})" -f $minioUser, $minioPass)
    Write-Host  "  Spark Master      : http://localhost:8081"
    Write-Host  "  Spark Worker      : http://localhost:8082"
    Write-Host  "  Spark Job Runner  : http://localhost:5050"
    Write-Host  "  Mock REST API     : http://localhost:8000/docs"
    Write-Host  "  Webhook Receiver  : http://localhost:5001"
    Write-Host ("  PostgreSQL        : localhost:5432  (superuser: {0} / {1})" -f $pgUser, $pgPass)
    Write-Host  "  Kafka             : localhost:9092  (topic campusflow.canteen.transactions)"
    Write-Host ""
    Write-Host "Jalankan pipeline: Airflow UI -> DAG campusflow_canteen_e2e_dag -> Trigger." -ForegroundColor DarkGray
    Write-Host "Mode UAS: jangan trigger manual (menambah data ke warehouse_db); pakai UAS-DATA-QUALITY\scripts\uas-run.ps1." -ForegroundColor DarkGray
    exit 0
}

if ($fatal) {
    Write-Host "STATUS: FAILED - sebuah container inisialisasi gagal." -ForegroundColor Red
} else {
    Write-Host ("STATUS: NOT READY - belum semua layanan sehat dalam {0} detik." -f $TimeoutSeconds) -ForegroundColor Red
}
Write-Host ""
Write-Host "Diagnosa otomatis (20 baris log terakhir dari layanan yang gagal):" -ForegroundColor Yellow
$failedContainers = @()
foreach ($c in $Checks) {
    if (-not $results[$c.Name].Ok -and $c.Kind -ne "http" -and $c.Kind -ne "tcp") { $failedContainers += $c.Target }
}
foreach ($name in ($failedContainers | Select-Object -Unique)) {
    Write-Host ("----- docker logs --tail 20 {0} -----" -f $name) -ForegroundColor DarkYellow
    docker logs --tail 20 $name 2>&1 | ForEach-Object { Write-Host ("  " + $_) }
}
Write-Host ""
Write-Host "Langkah berikutnya:" -ForegroundColor Yellow
Write-Host "  1. docker compose -p $ProjectName ps -a"
Write-Host "  2. Jalankan lagi VERIFY-HEALTH.bat (layanan mungkin masih start)."
Write-Host "  3. Lihat Documentation\02-Operations\TROUBLESHOOTING.md"
exit 1
