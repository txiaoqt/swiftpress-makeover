param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('seed','remove')]
  [string]$Action
)

$ErrorActionPreference = 'Stop'
$expectedProjectRef = 'xmnjzalsoamrqsliybqr'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env.local'
$cliPath = Join-Path $repoRoot 'node_modules\.bin\supabase.cmd'
$sqlName = if ($Action -eq 'seed') { 'demo-preview-seed.sql' } else { 'demo-preview-remove.sql' }
$sqlPath = Join-Path $repoRoot "supabase\operations\$sqlName"

if (-not (Test-Path -LiteralPath $envPath)) { throw 'Missing .env.local. No database action was run.' }
if (-not (Test-Path -LiteralPath $cliPath)) { throw 'Supabase CLI is missing from node_modules. No database action was run.' }
if (-not (Test-Path -LiteralPath $sqlPath)) { throw "Missing SQL fixture: $sqlName. No database action was run." }

$urlLine = Get-Content -LiteralPath $envPath | Where-Object { $_ -match '^\s*NEXT_PUBLIC_SUPABASE_URL\s*=' } | Select-Object -First 1
if (-not $urlLine) { throw 'NEXT_PUBLIC_SUPABASE_URL is missing. No database action was run.' }
$url = ($urlLine -replace '^\s*NEXT_PUBLIC_SUPABASE_URL\s*=\s*','').Trim().Trim('"').Trim("'")
$projectRef = ([uri]$url).Host.Split('.')[0]
if ($projectRef -ne $expectedProjectRef) {
  throw "Target guard stopped: expected $expectedProjectRef, found $projectRef. No database action was run."
}

Push-Location $repoRoot
try {
  $env:SUPABASE_TELEMETRY_DISABLED = 'true'
  & $cliPath db query --linked --project-ref $expectedProjectRef --file $sqlPath
  if ($LASTEXITCODE -ne 0) { throw "Supabase fixture action '$Action' failed with exit code $LASTEXITCODE." }
} finally {
  Pop-Location
}
