# Settle Up - one-time setup on Windows 10/11. Safe to re-run.
# Run from the project folder in PowerShell:
#   powershell -ExecutionPolicy Bypass -File scripts\setup-windows.ps1
#   (other Postgres port:  ... -File scripts\setup-windows.ps1 -PgPort 5434)
param([int]$PgPort = 5433)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot

function Say($m)  { Write-Host "`n> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "  OK  $m" -ForegroundColor Green }
function Warn($m) { Write-Host "  !   $m" -ForegroundColor Yellow }
function Has($c)  { [bool](Get-Command $c -ErrorAction SilentlyContinue) }
function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
$wingetArgs = @('--accept-source-agreements', '--accept-package-agreements', '-e')

# ---------- Node.js ----------
Say 'Node.js (>= 20)'
$needNode = -not (Has node)
if (-not $needNode) { $needNode = [int]((node -v).TrimStart('v').Split('.')[0]) -lt 20 }
if ($needNode) {
  Warn 'Installing Node.js LTS with winget'
  winget install --id OpenJS.NodeJS.LTS @wingetArgs
  Refresh-Path
}
Ok "node $(node -v), npm $(npm -v)"

# ---------- Docker Desktop ----------
Say 'Docker Desktop'
if (-not (Has docker)) {
  Warn 'Installing Docker Desktop with winget'
  winget install --id Docker.DockerDesktop @wingetArgs
  Warn 'Start Docker Desktop once (it may enable WSL 2 and ask for a restart), then run this script again.'
  exit 1
}
docker info *> $null
if ($LASTEXITCODE -ne 0) {
  Warn 'Docker Desktop is not running. Open it, wait for "Engine running", then run this script again.'
  exit 1
}
Ok (docker --version)

# ---------- Flutter ----------
Say 'Flutter'
$hasFlutter = Has flutter
if ($hasFlutter) {
  $fv = @(flutter --version 2>&1)
  Ok "$($fv[0])"
} else {
  Warn 'Flutter not found. Install it (https://docs.flutter.dev/get-started/install/windows), add flutter\bin to PATH, then re-run.'
}

# ---------- Postgres ----------
Say "Starting Postgres on port $PgPort"
Set-Location $Root
$ours = docker ps -q --filter 'name=^settleup-postgres$'
$busy = Get-NetTCPConnection -LocalPort $PgPort -State Listen -ErrorAction SilentlyContinue
if ($busy -and -not $ours) {
  Warn "Port $PgPort is already in use (process id $($busy[0].OwningProcess)). Re-run with -PgPort 5434"
  exit 1
}
$env:PG_PORT = "$PgPort"
docker compose rm -sf postgres *> $null
docker compose up -d postgres
Write-Host -NoNewline '  waiting for postgres'
do {
  Start-Sleep -Seconds 1; Write-Host -NoNewline '.'
  docker exec settleup-postgres pg_isready -U settleup -d settleup *> $null
} while ($LASTEXITCODE -ne 0)
Write-Host ''
Ok "postgres ready on localhost:$PgPort"

# ---------- Backend ----------
Say 'Backend dependencies, migrations, seed'
Set-Location (Join-Path $Root 'backend')
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
(Get-Content .env) -replace '@localhost:\d+/settleup', "@localhost:$PgPort/settleup" | Set-Content .env
npm install
npm run db:migrate
npm run db:seed
Ok 'backend ready - run: cd backend; npm run dev'

# ---------- App ----------
if ($hasFlutter) {
  Say 'Flutter platforms + packages'
  & (Join-Path $Root 'app\tool\setup_platforms.ps1')
  Ok 'app ready - run: cd app; flutter run -d chrome'
}

Say 'Done. See README.md for run commands.'
