param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('seed','remove')]
  [string]$Action,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$expectedProjectRef = 'xmnjzalsoamrqsliybqr'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env.local'
$cliPath = Join-Path $repoRoot 'node_modules\.bin\supabase.cmd'
$sqlPath = Join-Path $repoRoot 'supabase/operations/demo-finishing-stock.sql'
if (-not (Test-Path -LiteralPath $envPath)) { throw 'Missing .env.local. No database action was run.' }
if (-not (Test-Path -LiteralPath $cliPath)) { throw 'Supabase CLI is missing from node_modules. No database action was run.' }
if (-not (Test-Path -LiteralPath $sqlPath)) { throw "Missing SQL fixture: $sqlPath. No database action was run." }

$urlLine = Get-Content -LiteralPath $envPath | Where-Object { $_ -match '^\s*NEXT_PUBLIC_SUPABASE_URL\s*=' } | Select-Object -First 1
if (-not $urlLine) { throw 'NEXT_PUBLIC_SUPABASE_URL is missing. No database action was run.' }
$url = ($urlLine -replace '^\s*NEXT_PUBLIC_SUPABASE_URL\s*=\s*','').Trim().Trim('"').Trim("'")
$projectRef = ([uri]$url).Host.Split('.')[0]
if ($projectRef -ne $expectedProjectRef) {
  throw "Target guard stopped: expected $expectedProjectRef, found $projectRef. No database action was run."
}

# Isolate CLI project discovery from any previously linked repository.
$work = Join-Path ([IO.Path]::GetTempPath()) ('swiftpress-stock-' + [guid]::NewGuid())
$target = New-Item -ItemType Directory -Path (Join-Path $work 'supabase/.temp') -Force
$refPath = Join-Path $target.FullName 'project-ref'
$inputPath = Join-Path $work 'demo.sql'
Push-Location $repoRoot
try {
  $env:SUPABASE_TELEMETRY_DISABLED = 'true'
  $sql = (Get-Content -LiteralPath $sqlPath -Raw).Replace('__ACTION__', $Action.ToLowerInvariant())
  if ($DryRun) { $sql = $sql.Replace('COMMIT;', 'ROLLBACK;') }
  [IO.File]::WriteAllText($refPath, $expectedProjectRef)
  [IO.File]::WriteAllText($inputPath, $sql)
  & $cliPath db query --workdir $work --linked --project-ref $expectedProjectRef --file $inputPath
  if ($LASTEXITCODE -ne 0) { throw "Supabase fixture action '$Action' failed with exit code $LASTEXITCODE." }
} finally {
  Pop-Location
  Remove-Item -LiteralPath $inputPath,$refPath -ErrorAction SilentlyContinue
  foreach ($directory in @($target.FullName, (Join-Path $work 'supabase'), $work)) {
    if (-not (Get-ChildItem -LiteralPath $directory -Force)) { Remove-Item -LiteralPath $directory }
  }
}
