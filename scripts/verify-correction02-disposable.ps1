# CORRECTION #2 — local-only, disposable database verification.
# Assumes the established QA database has the exact first 284 canonical migrations.
# NO hosted project access; NO drop/reset; NO modification of the source QA database.
# Creates a NEW database in the SAME local Docker PostgreSQL container using
# PostgreSQL TEMPLATE, replays only the 24 later migrations on that copy,
# applies the DRAFT C02 SQL, and runs rollback-only pgTAP. On any failure,
# the disposable database remains for inspection. Never auto-deletes it.
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$ContainerName,

  [Parameter(Mandatory = $true)]
  [string]$DatabaseName,

  [Parameter(Mandatory = $true)]
  [string]$SourceDatabase
)

$ErrorActionPreference = 'Stop'
$expectedSource = 'swiftpress_reliability_qa_20261110'
$latestSourceVersion = '20261201162000'
$latestTargetVersion = '20261201181200'

if ($ContainerName -ne 'swiftpress-three-corrections-qa-20261110') {
  throw 'Unexpected Docker container. This script only targets the established local QA container.'
}
if ($SourceDatabase -ne $expectedSource) {
  throw 'Unexpected QA source database. No changes have been made.'
}
if ($DatabaseName -notmatch '^swiftpress_pkg_c02_disposable_[a-z0-9_]{1,40}$') {
  throw 'Target must be a NEW swiftpress_pkg_c02_disposable_* database.'
}
if ($DatabaseName -eq $SourceDatabase) {
  throw 'The original QA database cannot be a disposable test target.'
}
if ($env:DOCKER_HOST -and $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') {
  throw 'Remote Docker endpoints are not permitted.'
}

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$migrationsDir = Join-Path $root 'supabase\migrations'
$draft = Join-Path $root 'supabase\drafts\correction02_protected_transfer_provenance_REVIEW_ONLY.sql'
$qa = Join-Path $root 'supabase\drafts\correction02_provenance_disposable_pgtap_REVIEW_ONLY.sql'
foreach ($p in @($migrationsDir, $draft, $qa)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Required local file missing: $p" }
}

# The source must be an exact subset of the local canonical 308-file migration
# history, not just a database with 284 rows and a matching max(version).
$files = @(Get-ChildItem -LiteralPath $migrationsDir -File -Filter '*.sql' | Sort-Object Name)
$canonical = @(
  foreach ($file in $files) {
    if ($file.Name -cnotmatch '^([0-9]{14})_([a-z0-9_]+)\.sql$') {
      throw "Unexpected migration filename: $($file.Name)"
    }
    [pscustomobject]@{
      Version = $Matches[1]
      Name = $Matches[2]
      FullName = $file.FullName
    }
  }
)
if ($canonical.Count -ne 308) {
  throw "Expected exactly 308 canonical migration files, found $($canonical.Count). Use the latest approved review branch."
}
$repoVersions = @($canonical | ForEach-Object { $_.Version })
if (@($repoVersions | Select-Object -Unique).Count -ne 308 -or $repoVersions[-1] -cne $latestTargetVersion) {
  throw 'Canonical migrations contain duplicates or a different latest version. STOP.'
}
$expectedExisting = @($canonical | Where-Object { $_.Version -cle $latestSourceVersion })
$pending = @($canonical | Where-Object { $_.Version -cgt $latestSourceVersion })
if ($expectedExisting.Count -ne 284 -or $pending.Count -ne 24 -or
    $expectedExisting[-1].Version -cne $latestSourceVersion) {
  throw 'Unexpected expected 284+24 migration split. STOP.'
}

$running = @(docker ps --filter "name=^/$ContainerName$" --format '{{.Names}}')
if ($LASTEXITCODE -ne 0 -or $running.Count -ne 1 -or $running[0] -cne $ContainerName) {
  throw 'The exact previously verified QA container must be running.'
}
docker exec $ContainerName pg_isready -U postgres
if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL is not ready.' }

function Read-MigrationVersions {
  param([string]$DbName)
  # All database names are already prevalidated; this is SELECT-only.
  $versions = @(docker exec $ContainerName psql -X -U postgres -d $DbName -Atqc 'SELECT version FROM supabase_migrations.schema_migrations ORDER BY version;')
  if ($LASTEXITCODE -ne 0) { throw "Unable to inspect migration history of $DbName." }
  foreach ($version in $versions) {
    if ($version -cnotmatch '^[0-9]{14}$') { throw "Invalid version in $DbName." }
  }
  return $versions
}
$sourceVersions = @(Read-MigrationVersions -DbName $SourceDatabase)
# Diagnose migration history drift before any clone or SQL operation.
# Listing versions is read-only; differences must be reviewed, not bypassed.
$expectedVersions = @($expectedExisting | ForEach-Object { $_.Version })
if ($sourceVersions.Count -ne 284 -or
    [string]::Join(',', $sourceVersions) -cne [string]::Join(',', $expectedVersions)) {
  $onlyInSource = @($sourceVersions | Where-Object { $_ -cnotin $expectedVersions })
  $onlyInRepo = @($expectedVersions | Where-Object { $_ -cnotin $sourceVersions })
  $firstMismatch = -1
  for ($i = 0; $i -lt [Math]::Min($sourceVersions.Count, $expectedVersions.Count); $i++) {
    if ($sourceVersions[$i] -cne $expectedVersions[$i]) {
      $firstMismatch = $i
      break
    }
  }
  Write-Warning "QA history mismatch. Source migrations: $($sourceVersions.Count); expected canonical prefix: $($expectedVersions.Count)."
  Write-Host "Versions only in source QA ($($onlyInSource.Count)):"
  $onlyInSource | Select-Object -First 30 | ForEach-Object { Write-Host "  $_" }
  Write-Host "Versions only in canonical prefix ($($onlyInRepo.Count)):"
  $onlyInRepo | Select-Object -First 30 | ForEach-Object { Write-Host "  $_" }
  if ($firstMismatch -ge 0) {
    Write-Host "First position mismatch at index $($firstMismatch + 1): source=$($sourceVersions[$firstMismatch]); expected=$($expectedVersions[$firstMismatch])"
  }
  if ($onlyInSource.Count -eq 0 -and $onlyInRepo.Count -eq 0) {
    Write-Warning 'Version sets match but order or duplicate entries differ. Investigate before cloning.'
  }
  throw 'Migration histories differ. STOP: no database cloned and no SQL applied. Share the mismatch report for review.'
}
Write-Host 'Original QA database: exact first 284 migrations verified. It will remain unchanged.' -ForegroundColor Green

$targetRows = @(docker exec $ContainerName psql -X -U postgres -d postgres -Atqc "SELECT datname FROM pg_database WHERE datname = '$DatabaseName';")
if ($LASTEXITCODE -ne 0) { throw 'Cannot verify that disposable target database does not exist.' }
if ($targetRows.Count -ne 0) {
  throw "Target database $DatabaseName already exists. Nothing will be overwritten."
}
Write-Host "Creating a NEW disposable database from the existing QA template: $DatabaseName" -ForegroundColor Yellow
docker exec $ContainerName createdb -U postgres -T $SourceDatabase $DatabaseName
if ($LASTEXITCODE -ne 0) {
  throw 'Template clone failed (possibly due to source connections). No source connections were terminated.'
}
$copyVersions = @(Read-MigrationVersions -DbName $DatabaseName)
if ([string]::Join(',', $copyVersions) -cne [string]::Join(',', $sourceVersions)) {
  throw 'Cloned database history differs from source. Stop; inspect the disposable database.'
}

# Upgrade ONLY the disposable clone. Keep exact known-good migration ordering.
# psql runs each canonical SQL file; a successful file is then recorded with
# version+name in disposable migration history. statements=NULL is acceptable
# ONLY here as a disposable test-history marker; do not use in production.
foreach ($migration in $pending) {
  Write-Host "Applying disposable-only migration $($migration.Version) $($migration.Name)" -ForegroundColor Cyan
  Get-Content -LiteralPath $migration.FullName -Raw |
    docker exec -i $ContainerName psql -X -q -U postgres -d $DatabaseName -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) {
    throw "Migration $($migration.Version) failed in disposable database. Original QA is unchanged."
  }
  $insert = "INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES('$($migration.Version)','$($migration.Name)',NULL);"
  docker exec $ContainerName psql -X -q -U postgres -d $DatabaseName -v ON_ERROR_STOP=1 -c $insert
  if ($LASTEXITCODE -ne 0) {
    throw "Disposable migration history could not record $($migration.Version). Stop."
  }
}
$finalVersions = @(Read-MigrationVersions -DbName $DatabaseName)
if ($finalVersions.Count -ne 308 -or
    [string]::Join(',', $finalVersions) -cne [string]::Join(',', $repoVersions)) {
  throw 'Disposable 308-migration baseline validation failed. Do not run draft SQL.'
}
$sourceRecheck = @(Read-MigrationVersions -DbName $SourceDatabase)
if ([string]::Join(',', $sourceRecheck) -cne [string]::Join(',', $sourceVersions)) {
  throw 'Source history changed during testing. Stop and investigate.'
}
Write-Host 'Disposable database now matches all 308 canonical migration versions.' -ForegroundColor Green

Write-Host 'Applying Correction #2 REVIEW-ONLY SQL to the disposable database.' -ForegroundColor Yellow
Get-Content -LiteralPath $draft -Raw |
  docker exec -i $ContainerName psql -X -q -U postgres -d $DatabaseName -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) {
  throw 'Correction #2 draft SQL failed. Retain disposable database for diagnosis; never change the original.'
}

Write-Host 'Running rollback-only Correction #2 pgTAP fixture.' -ForegroundColor Yellow
$tapOutput = @(Get-Content -LiteralPath $qa -Raw |
  docker exec -i $ContainerName psql -X -q -A -t -U postgres -d $DatabaseName -v ON_ERROR_STOP=1)
$tapExitCode = $LASTEXITCODE
$tapOutput | ForEach-Object { Write-Output $_ }
$failed = @($tapOutput | Where-Object { $_ -match '^\s*not ok\s+\d+' -or $_ -match '^\s*#\s*Looks like you failed' }).Count
$passed = @($tapOutput | Where-Object { $_ -match '^\s*ok\s+\d+' }).Count
if ($tapExitCode -ne 0 -or $failed -gt 0 -or $passed -lt 10) {
  throw 'Correction #2 PostgreSQL assertions failed or did not execute. Original QA is unchanged.'
}
Write-Host "DRAFT pgTAP passed $passed assertions in disposable database only." -ForegroundColor Green
Write-Host 'This is not a production migration or release authorization.' -ForegroundColor Yellow
