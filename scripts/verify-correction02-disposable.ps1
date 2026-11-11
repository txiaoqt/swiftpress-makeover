# Fast, protected Correction #2 QA: optionally clone the established QA
# baseline into a NEW database inside the SAME local PostgreSQL Docker container.
# Never modifies the original source database, drops databases, resets Docker,
# links Supabase or updates hosted production. It stops if a source connection
# prevents PostgreSQL template cloning; it never terminates those connections.
# Example: .\scripts\verify-correction02-disposable.ps1 -ContainerName swiftpress-three-corrections-qa-20261110 -SourceDatabase swiftpress_reliability_qa_20261110 -DatabaseName swiftpress_pkg_c02_disposable_run1
# Omitting SourceDatabase retains the original 'verify existing clone' behavior.
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$ContainerName,

  [Parameter(Mandatory = $true)]
  [string]$DatabaseName,

  [Parameter(Mandatory = $false)]
  [string]$SourceDatabase
)

$ErrorActionPreference = 'Stop'
if ($DatabaseName -notmatch '^swiftpress_pkg_c02_disposable_[a-z0-9_]{1,40}$') {
  throw 'Only a separately prepared database named swiftpress_pkg_c02_disposable_* is allowed.'
}
if ($ContainerName -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,100}$') {
  throw 'Invalid local QA Docker container name.'
}
if ($env:DOCKER_HOST -and $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') {
  throw 'Remote Docker targets are prohibited.'
}
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$draft = Join-Path $root 'supabase\drafts\correction02_protected_transfer_provenance_REVIEW_ONLY.sql'
$qa = Join-Path $root 'supabase\drafts\correction02_provenance_disposable_pgtap_REVIEW_ONLY.sql'
foreach ($path in @($draft, $qa)) {
  if (-not (Test-Path -LiteralPath $path)) { throw "Missing draft fixture: $path" }
}
$which = (docker ps --format '{{.Names}}' | Where-Object { $_ -eq $ContainerName })
if ($LASTEXITCODE -ne 0 -or @($which).Count -ne 1) {
  throw 'The exact local QA Docker container must be running.'
}
# A SourceDatabase parameter is deliberately restricted to the previously
# established SwiftPress isolated QA baseline; do not clone hosted production.
if ($SourceDatabase) {
  if ($SourceDatabase -ne 'swiftpress_reliability_qa_20261110') {
    throw 'Unexpected source database. Only the original isolated SwiftPress QA baseline is permitted.'
  }
  if ($SourceDatabase -eq $DatabaseName) {
    throw 'Source and disposable target databases must never be identical.'
  }

  # Validate the source without making any changes to it.
  $sourceCheck = docker exec $ContainerName psql -X -U postgres -d $SourceDatabase -Atqc @'
SELECT CASE WHEN current_database() = 'swiftpress_reliability_qa_20261110'
 AND to_regclass('public.inventory_transactions') IS NOT NULL
 AND to_regclass('swiftpress_inventory_packages.scopes') IS NOT NULL
 AND to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL
 AND (SELECT count(*) FROM supabase_migrations.schema_migrations) = 308
 AND (SELECT max(version) FROM supabase_migrations.schema_migrations) = '20261201181200'
 THEN 'VERIFIED_QA_SOURCE' ELSE 'STOP' END;
'@
  if ($LASTEXITCODE -ne 0 -or @($sourceCheck | Where-Object { $_ -eq 'VERIFIED_QA_SOURCE' }).Count -ne 1) {
    throw 'Original QA source differs from expected 308-migration state. No clone created.'
  }

  # Do not overwrite or drop any existing database, even a previous failed run.
  $targetExists = docker exec $ContainerName psql -X -U postgres -d postgres -Atqc "SELECT count(*) FROM pg_database WHERE datname='$DatabaseName';"
  if ($LASTEXITCODE -ne 0 -or @($targetExists | Where-Object { $_ -eq '0' }).Count -ne 1) {
    throw 'Disposable database already exists or could not be checked. Nothing will be overwritten.'
  }

  Write-Host 'Creating isolated database by PostgreSQL TEMPLATE; no schema replay needed.' -ForegroundColor Yellow
  docker exec $ContainerName createdb -U postgres -T $SourceDatabase $DatabaseName
  if ($LASTEXITCODE -ne 0) {
    throw 'Safe template clone failed. No active source connections were terminated. Check the source and try a separately prepared dump/restore.'
  }
  Write-Host 'Disposable clone created. Original QA source remains unchanged.' -ForegroundColor Green
}

$testConnection = docker exec $ContainerName psql -X -U postgres -d $DatabaseName -Atqc @'
SELECT CASE WHEN current_database() LIKE 'swiftpress_pkg_c02_disposable_%'
 AND to_regclass('public.inventory_transactions') IS NOT NULL
 AND to_regclass('swiftpress_inventory_packages.scopes') IS NOT NULL
 AND (SELECT count(*) FROM supabase_migrations.schema_migrations) = 308
 AND (SELECT max(version) FROM supabase_migrations.schema_migrations) = '20261201181200'
 AND to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL
 THEN 'SAFE_DISPOSABLE_BASELINE' ELSE 'STOP' END;
'@
if ($LASTEXITCODE -ne 0 -or @($testConnection | Where-Object { $_ -eq 'SAFE_DISPOSABLE_BASELINE' }).Count -ne 1) {
  throw 'Disposable baseline is absent, differs from hosted 308 migrations, or draft already loaded. STOP.'
}
Write-Host 'Verified isolated 308-migration database. Applying review SQL ONLY to the named disposable database.' -ForegroundColor Yellow

# Do not use the CLI --linked flag here. A standalone psql session connected
# only to the explicitly verified disposable DB is the entire target.
Get-Content -LiteralPath $draft -Raw |
  docker exec -i $ContainerName psql -X -U postgres -d $DatabaseName -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) { throw 'Draft PostgreSQL deployment failed. Do not continue.' }

Write-Host 'Running transaction-rollback pgTAP fixture against disposable DB.' -ForegroundColor Yellow
$tapOutput = @(Get-Content -LiteralPath $qa -Raw |
  docker exec -i $ContainerName psql -X -U postgres -d $DatabaseName -v ON_ERROR_STOP=1)
$tapExitCode = $LASTEXITCODE
$tapOutput | ForEach-Object { Write-Output $_ }
$tapFailed = @($tapOutput | Where-Object { $_ -match '^(?:not ok\s+\d+|#\s+Looks like you failed|#\s+Failed test)' }).Count -gt 0
if ($tapExitCode -ne 0 -or $tapFailed) {
  throw 'Correction #2 pgTAP returned SQL errors or failing assertions. Inspect output; original QA database is unchanged.'
}
# finish() emits test-plan output; guard against an empty or silently skipped fixture.
if (-not @($tapOutput | Where-Object { $_ -match '^\s*ok\s+\d+' }).Count) {
  throw 'pgTAP produced no passing assertions. Do not treat the fixture as verified.'
}
Write-Host 'Review SQL executed and pgTAP reported no failing assertions on the isolated clone. This does NOT authorize production.' -ForegroundColor Green
