# CORRECTION #2 — local-only, disposable database verification.
# Verifies the 284 source migrations by canonical NAME and exact SQL fingerprint.
# Seven known QA-only version aliases are allowed only if their SQL matches production.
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
$manifestFile = Join-Path $root 'supabase\drafts\correction02_production_baseline_evidence_REVIEW_ONLY.json'
foreach ($p in @($migrationsDir, $draft, $qa, $manifestFile)) {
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
# Compare actual SQL stored in the migration ledger against immutable
# production read-only evidence, keyed by unique migration name (not timestamp).
# The seven QA-only version aliases are accepted only with exact SQL hashes.
$baseline = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
if ($baseline.history.Count -ne 308 -or $baseline.criticalFunctions.Count -lt 10 -or
    $baseline.sourceCount -ne 284 -or $baseline.expectedCount -ne 308 -or
    $baseline.lastVersion -cne $latestTargetVersion) {
  throw 'Pinned production evidence is incomplete or unexpected.'
}
$hostedByName = @{}
foreach ($record in $baseline.history) {
  if ($hostedByName.ContainsKey([string]$record.name)) { throw 'Duplicate pinned production migration name.' }
  $hostedByName[[string]$record.name] = $record
}
if ($hostedByName.Count -ne 308) { throw 'Pinned production migration names are incomplete.' }
$aliases = @{}
foreach ($prop in $baseline.aliases.PSObject.Properties) { $aliases[$prop.Name] = [string]$prop.Value }
if ($aliases.Count -ne 7) { throw 'Expected exactly seven explicitly approved QA timestamp aliases.' }

$sqlHistory = @'
SELECT version || chr(9) || name || chr(9) ||
  md5(coalesce(array_to_string(statements,chr(31)),'NULL'))
FROM supabase_migrations.schema_migrations ORDER BY version;
'@
function Read-MigrationEvidence {
  param([string]$DbName)
  $lines = @(docker exec $ContainerName psql -X -U postgres -d $DbName -Atq -v ON_ERROR_STOP=1 -c $sqlHistory)
  if ($LASTEXITCODE -ne 0) { throw "Cannot read migration SQL fingerprints from $DbName." }
  $result = @()
  foreach ($line in $lines) {
    $parts = ([string]$line).Split([char]9)
    if ($parts.Count -ne 3 -or $parts[0] -cnotmatch '^[0-9]{14}$' -or
        $parts[1] -cnotmatch '^[a-z0-9_]+$' -or
        $parts[2] -cnotmatch '^[0-9a-f]{32}$') { throw "Invalid migration history row in $DbName." }
    $result += [pscustomobject]@{ Version=$parts[0]; Name=$parts[1]; Hash=$parts[2] }
  }
  return $result
}
$sourceHistory = @(Read-MigrationEvidence -DbName $SourceDatabase)
$sourceMismatch = @()
$seenSourceNames = @{}
foreach ($row in $sourceHistory) {
  if ($seenSourceNames.ContainsKey($row.Name)) {
    $sourceMismatch += "DUPLICATE NAME: $($row.Name)"
    continue
  }
  $seenSourceNames[$row.Name] = $true
  if (-not $hostedByName.ContainsKey($row.Name)) {
    $sourceMismatch += "UNKNOWN NAME: $($row.Name) ($($row.Version))"
    continue
  }
  $expected = $hostedByName[$row.Name]
  $allowedVersion = if ($aliases.ContainsKey($row.Name)) { $aliases[$row.Name] } else { [string]$expected.version }
  if ($row.Version -cne $allowedVersion) {
    $sourceMismatch += "VERSION: $($row.Name) QA=$($row.Version) allowed=$allowedVersion"
  }
  if ($row.Hash -cne [string]$expected.sql_md5) {
    $sourceMismatch += "SQL HASH: $($row.Name) QA=$($row.Hash) production=$($expected.sql_md5)"
  }
  if ([string]$expected.version -cgt $latestSourceVersion) {
    $sourceMismatch += "UNEXPECTED FUTURE NAME IN QA: $($row.Name)"
  }
}
$expectedNames = @($baseline.history | Where-Object { [string]$_.version -cle $latestSourceVersion } |
  ForEach-Object { [string]$_.name })
foreach ($name in $expectedNames) {
  if (-not $seenSourceNames.ContainsKey($name)) { $sourceMismatch += "MISSING NAME: $name" }
}
if ($sourceHistory.Count -ne 284 -or $sourceMismatch.Count -gt 0) {
  Write-Warning "QA baseline mismatch: $($sourceHistory.Count) entries, $($sourceMismatch.Count) differences."
  $sourceMismatch | Select-Object -First 45 | ForEach-Object { Write-Host $_ }
  throw 'QA SQL evidence differs from production. STOP before cloning or executing any SQL.'
}
Write-Host 'QA source verified: 284 migration names and SQL fingerprints match production.' -ForegroundColor Green
Write-Host 'Seven timestamp aliases are compatible by exact SQL evidence; original QA history is untouched.' -ForegroundColor Green

# Never clone when the source has already been modified or the target exists.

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
$copyHistory = @(Read-MigrationEvidence -DbName $DatabaseName)
if ($copyHistory.Count -ne $sourceHistory.Count) {
  throw 'Disposable clone migration count does not match source. STOP.'
}
for ($i=0; $i -lt $sourceHistory.Count; $i++) {
  if ($copyHistory[$i].Version -cne $sourceHistory[$i].Version -or
      $copyHistory[$i].Name -cne $sourceHistory[$i].Name -or
      $copyHistory[$i].Hash -cne $sourceHistory[$i].Hash) {
    throw 'Disposable clone migration evidence differs from original QA source.'
  }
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
$finalHistory = @(Read-MigrationEvidence -DbName $DatabaseName)
$expectedNew = @($baseline.history | Where-Object { [string]$_.version -cgt $latestSourceVersion })
if ($expectedNew.Count -ne 24 -or $finalHistory.Count -ne 308) {
  throw 'Disposable history does not contain the 308 required migrations.'
}
$finalNames = @($finalHistory | ForEach-Object { $_.Name })
if (@($finalNames | Select-Object -Unique).Count -ne 308) {
  throw 'Disposable migration history contains duplicate names.'
}
foreach ($record in $baseline.history) {
  if ($record.name -cnotin $finalNames) {
    throw "Missing canonical migration in disposable baseline: $($record.name)"
  }
}
$sourceRecheck = @(Read-MigrationEvidence -DbName $SourceDatabase)
if ($sourceRecheck.Count -ne $sourceHistory.Count) {
  throw 'Original QA migration count unexpectedly changed. STOP.'
}
for($i=0;$i -lt $sourceHistory.Count;$i++){
 if ($sourceHistory[$i].Version -cne $sourceRecheck[$i].Version -or
     $sourceHistory[$i].Name -cne $sourceRecheck[$i].Name -or
     $sourceHistory[$i].Hash -cne $sourceRecheck[$i].Hash) {
    throw 'Original QA migration evidence unexpectedly changed. STOP.'
 }
}

# Actual PostgreSQL FUNCTION-level parity is required before testing C02.
# These ten protected transfer/package definitions must equal hosted production.
$functionSql = @'
SELECT p.oid::regprocedure::text || chr(9) ||
 md5(pg_get_functiondef(p.oid)) || chr(9) ||
 pg_get_userbyid(p.proowner) || chr(9) ||
 CASE WHEN p.prosecdef THEN 'true' ELSE 'false' END
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE (n.nspname='public' AND p.proname IN
 ('current_profile_id','decide_interbranch_stock','is_branch_admin_for',
  'reconcile_inventory_packages','request_interbranch_stock',
  'swiftpress_emit_interbranch_transfer_notification','swiftpress_transfer_lock_item'))
OR (n.nspname='swiftpress_inventory_packages' AND p.proname IN
 ('observe_ledger','supports','photo_supports'))
ORDER BY p.oid::regprocedure::text;
'@
$functionRows = @(docker exec $ContainerName psql -X -U postgres -d $DatabaseName -Atq -v ON_ERROR_STOP=1 -c $functionSql)
if ($LASTEXITCODE -ne 0) { throw 'Protected function fingerprint read failed.' }
$actualFunctionBySignature = @{}
foreach ($line in $functionRows) {
  $parts=([string]$line).Split([char]9)
  if ($parts.Count -ne 4) { throw 'Invalid protected function fingerprint output.' }
  if ($actualFunctionBySignature.ContainsKey($parts[0])) { throw 'Duplicate function signature.' }
  $actualFunctionBySignature[$parts[0]] = $parts
}
$functionErrors = @()
foreach ($entry in $baseline.criticalFunctions) {
  # regprocedure usually omits explicit public for public functions.
  $signature = [string]$entry.signature
  if ($signature.StartsWith('public.')) { $signature = $signature.Substring(7) }
  if (-not $actualFunctionBySignature.ContainsKey($signature)) {
    $functionErrors += "MISSING protected function: $signature"
    continue
  }
  $row=$actualFunctionBySignature[$signature]
  $sec=if ($entry.security_definer) { 'true' } else { 'false' }
  if ($row[1] -cne [string]$entry.md5 -or $row[2] -cne [string]$entry.owner -or $row[3] -cne $sec) {
    $functionErrors += "DRIFT protected function: $signature QA hash=$($row[1]) production=$($entry.md5); owner=$($row[2]); definer=$($row[3])"
  }
}
if ($functionErrors.Count -gt 0) {
  $functionErrors | ForEach-Object { Write-Warning $_ }
  throw 'Protected transfer and package function definitions differ from production. Do not test draft.'
}
Write-Host 'Disposable 308-name migration baseline and critical protected function fingerprints verified.' -ForegroundColor Green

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
