# Requires a NEW, separately prepared disposable PostgreSQL database with
# the exact 308-migration SwiftPress baseline. This script NEVER creates,
# clones, resets, drops, links to, or updates hosted Supabase.
# Usage: .\scripts\verify-correction02-disposable.ps1 -ContainerName YOUR_LOCAL_QA_CONTAINER -DatabaseName swiftpress_pkg_c02_disposable_run1
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$ContainerName,

  [Parameter(Mandatory = $true)]
  [string]$DatabaseName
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
Get-Content -LiteralPath $qa -Raw |
  docker exec -i $ContainerName psql -X -U postgres -d $DatabaseName -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) { throw 'Correction #2 protected database pgTAP failed.' }
Write-Host 'DRAFT database fixture passed. This does NOT authorize hosted Supabase deployment.' -ForegroundColor Green
