# Correction #2: ONE-SHOT, READ-ONLY forensic audit of the *existing* QA container.
# No CREATE/DROP, migration replay, permission changes, source edits, hosted access or resets.
# Compare all 284 local migration identities, full SQL hashes and all statement hashes
# with separately pinned hosted read-only fingerprints. Do not waive genuine drift.
[CmdletBinding()]
param(
  [string]$ContainerName = 'swiftpress-three-corrections-qa-20261110',
  [string]$SourceDatabase = 'swiftpress_reliability_qa_20261110'
)
$ErrorActionPreference = 'Stop'
$branch = 'module-package-provenance-review-20261111'
if ($ContainerName -cne 'swiftpress-three-corrections-qa-20261110' -or
    $SourceDatabase -cne 'swiftpress_reliability_qa_20261110') {
  throw 'Only the existing local Correction #2 QA container and protected source are permitted.'
}
if ($env:DOCKER_HOST -and
    $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') {
  throw 'Remote Docker endpoints are forbidden.'
}

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location $repo
try {
  $ref = @(git rev-parse --verify HEAD)
  if ($LASTEXITCODE -ne 0 -or $ref.Count -ne 1) { throw 'Git HEAD unavailable.' }
  $currentBranch = @(git rev-parse --abbrev-ref HEAD)
  if ($LASTEXITCODE -ne 0 -or $currentBranch.Count -ne 1 -or
      ($currentBranch[0] -cne 'HEAD' -and $currentBranch[0] -cne $branch)) {
    throw 'QA checkout is not the dedicated Correction #2 review.'
  }
  $expectedRef = @(git rev-parse --verify "refs/remotes/origin/$branch")
  if ($LASTEXITCODE -ne 0 -or $expectedRef.Count -ne 1 -or
      $ref[0] -cne $expectedRef[0]) {
    throw 'QA HEAD does not match local fetched review branch; run read-only audit on matching revision.'
  }
  if (@(git status --porcelain).Count -gt 0) {
    throw 'QA worktree is dirty. Preserve uncommitted changes and STOP.'
  }
} finally { Pop-Location }

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$baseline = Get-Content -LiteralPath (Join-Path $root 'supabase\drafts\correction02_production_baseline_evidence_REVIEW_ONLY.json') -Raw | ConvertFrom-Json
$hosted = Get-Content -LiteralPath (Join-Path $root 'supabase\drafts\correction02_hosted_line_endings_evidence_REVIEW_ONLY.json') -Raw | ConvertFrom-Json
$statements = Get-Content -LiteralPath (Join-Path $root 'supabase\drafts\correction02_hosted_statement_hashes_REVIEW_ONLY.json') -Raw | ConvertFrom-Json
if ($baseline.history.Count -ne 308 -or $hosted.records.Count -ne 308 -or
    $statements.records.Count -ne 284 -or $baseline.sourceCount -ne 284) {
  throw 'Pinned independent hosted baseline has wrong shape.'
}
$expectedByName = @{}
$hostedByVersion = @{}
$statementsByVersion = @{}
foreach ($entry in $baseline.history) {
  $name = [string]$entry.name
  if ($expectedByName.ContainsKey($name)) { throw 'Duplicate canonical hosted migration name.' }
  $expectedByName[$name] = $entry
}
foreach ($entry in $hosted.records) {
  $key = [string]$entry.version
  if ($hostedByVersion.ContainsKey($key) -or
      -not $expectedByName.ContainsKey([string]$entry.name) -or
      $expectedByName[[string]$entry.name].version -cne $key -or
      $expectedByName[[string]$entry.name].sql_md5 -cne [string]$entry.raw_md5) {
    throw 'Pinned normalized hosted evidence disagrees with canonical baseline.'
  }
  $hostedByVersion[$key] = $entry
}
foreach ($entry in $statements.records) {
  $key = [string]$entry.version
  if ($statementsByVersion.ContainsKey($key) -or
      -not $hostedByVersion.ContainsKey($key) -or
      [string]$entry.name -cne [string]$hostedByVersion[$key].name) {
    throw 'Pinned statement evidence is inconsistent.'
  }
  $statementsByVersion[$key] = $entry
}
$localVersionToCanonical = @{}
foreach ($entry in $baseline.history) {
  if ([string]$entry.version -cle '20261201162000') {
    $localVersionToCanonical[[string]$entry.version] = [string]$entry.version
  }
}
foreach ($p in $baseline.aliases.PSObject.Properties) {
  $name = [string]$p.Name; $qaVersion = [string]$p.Value
  if (-not $expectedByName.ContainsKey($name) -or
      $localVersionToCanonical.ContainsKey($qaVersion)) {
    throw 'Invalid or overlapping QA-only timestamp alias.'
  }
  $localVersionToCanonical[$qaVersion] = [string]$expectedByName[$name].version
}
if ($localVersionToCanonical.Count -ne 291) { throw 'Unexpected QA version mappings.' }

$running = @(docker ps --filter "name=^/$ContainerName$" --format '{{.Names}}')
if ($LASTEXITCODE -ne 0 -or $running.Count -ne 1 -or $running[0] -cne $ContainerName) {
  throw 'Expected local QA Docker container is not running.'
}
$sourceReady = @(docker exec $ContainerName psql -X -U postgres -d $SourceDatabase -A -t -q -v ON_ERROR_STOP=1 -c 'SELECT current_database();')
if ($LASTEXITCODE -ne 0 -or $sourceReady.Count -ne 1 -or $sourceReady[0] -cne $SourceDatabase) {
  throw 'Expected original QA source database is not available.'
}

# Run a SELECT only. Read migration provenance from the exact protected source,
# preserving ordinality and both original and normalized SQL per-statement MD5.
$sql = @'
SELECT coalesce(json_agg(json_build_object(
 'version', m.version, 'name', m.name,
 'raw',md5(coalesce(array_to_string(m.statements,chr(31)),'NULL')),
 'lf',md5(coalesce(array_to_string(ARRAY(
    SELECT replace(x.s,E'\r\n',E'\n')
    FROM unnest(m.statements) WITH ORDINALITY AS x(s,n) ORDER BY x.n
  ),chr(31)),'NULL')),
 'sha',(SELECT coalesce(json_agg(md5(replace(x.s,E'\r\n',E'\n')) ORDER BY x.n),'[]'::json)
        FROM unnest(m.statements) WITH ORDINALITY AS x(s,n))
) ORDER BY m.version),'[]'::json)::text
FROM supabase_migrations.schema_migrations m;
'@
$lines = @(docker exec $ContainerName psql -X -U postgres -d $SourceDatabase -A -t -q -v ON_ERROR_STOP=1 -c $sql)
if ($LASTEXITCODE -ne 0 -or $lines.Count -ne 1) {
  throw 'Failed to capture one complete read-only local migration evidence JSON line.'
}
# Explicit record-by-record conversion: do not accidentally place all 284
# records inside one PowerShell array element (observed in Windows PowerShell).
. (Join-Path $PSScriptRoot 'correction02-qa-json.ps1')
$local = @(ConvertFrom-Correction02ForensicRows -OutputLines $lines -ExpectedCount 284 -Context $SourceDatabase)
if ($local.Count -ne 284 -or $null -eq $local[0].version -or $null -eq $local[283].version) {
  throw 'Forensic migration evidence was not expanded to 284 distinct records. STOP.'
}

$issues = @()
$reportRows = @()
$seenCanonical = @{}
$seenLocalVersion = @{}
foreach ($row in $local) {
  $version = [string]$row.version
  $actualName = [string]$row.name
  if (-not $localVersionToCanonical.ContainsKey($version) -or
      $seenLocalVersion.ContainsKey($version)) {
    $issues += "Unknown or repeated local version: $version"
    continue
  }
  $seenLocalVersion[$version] = $true
  $canonicalVersion = $localVersionToCanonical[$version]
  $entry = $hostedByVersion[$canonicalVersion]
  $expectedName = [string]$entry.name
  if ($seenCanonical.ContainsKey($canonicalVersion) -or
      (-not [string]::IsNullOrWhiteSpace($actualName) -and $actualName -cne $expectedName)) {
    $issues += "Duplicate or mismatched migration identity: $version ($actualName) vs $expectedName"
    continue
  }
  $seenCanonical[$canonicalVersion] = $true
  $status = 'SQL_DRIFT'
  if ([string]$row.raw -ceq [string]$entry.raw_md5) {
    $status = 'RAW_EXACT'
  } elseif ([string]$row.lf -ceq [string]$entry.lf_md5) {
    $status = 'CRLF_ONLY'
  }
  # Enumerate the nested SHA arrays explicitly across PS 5.1 and 7.
  # A singleton nested array must never count as one hash for every statement.
  $hostStatements = @($statementsByVersion[$canonicalVersion].sha | ForEach-Object { $_ })
  $localStatements = @($row.sha | ForEach-Object { $_ })
  $differences = @()
  $max = [Math]::Max($hostStatements.Count,$localStatements.Count)
  for ($i=0; $i -lt $max; $i++) {
    if ($i -ge $hostStatements.Count -or $i -ge $localStatements.Count -or
        [string]$hostStatements[$i] -cne [string]$localStatements[$i]) {
      $differences += ($i+1)
    }
  }
  if ($status -cne 'SQL_DRIFT' -and $differences.Count -gt 0) {
    $issues += "Inconsistent hosted statement evidence for $version"
    $status = 'EVIDENCE_ERROR'
  }
  $reportRows += [pscustomobject]@{
    Version=$version; CanonicalVersion=$canonicalVersion; Name=$expectedName
    Status=$status
    LocalRaw=[string]$row.raw; LocalNormalized=[string]$row.lf
    HostedRaw=[string]$entry.raw_md5; HostedNormalized=[string]$entry.lf_md5
    LocalStatementCount=$localStatements.Count
    HostedStatementCount=$hostStatements.Count
    ChangedStatementCount=$differences.Count
    ChangedStatementIndices=($differences -join ',')
  }
}

if ($local.Count -ne 284 -or $seenCanonical.Count -ne 284) {
  $issues += "Local migration identities: rows=$($local.Count), unique=$($seenCanonical.Count), expected=284"
}
$stats = @{}
foreach ($type in @('RAW_EXACT','CRLF_ONLY','SQL_DRIFT','EVIDENCE_ERROR')) {
  $stats[$type] = @($reportRows | Where-Object {$_.Status -ceq $type}).Count
}
$notMatching = @($reportRows | Where-Object {$_.Status -eq 'SQL_DRIFT' -or $_.Status -eq 'EVIDENCE_ERROR'})
$reportDir = Join-Path $env:TEMP 'swiftpress-c02-one-shot-source-diagnosis'
New-Item -Path $reportDir -ItemType Directory -Force | Out-Null
$csvPath = Join-Path $reportDir 'all-284-migrations.csv'
$jsonPath = Join-Path $reportDir 'summary.json'
$reportRows | Sort-Object Version | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8

$summary = [pscustomobject]@{
  qa_commit = $ref[0]
  qa_container = $ContainerName
  source_database = $SourceDatabase
  expected = 284
  rows_found = $local.Count
  raw_exact = $stats.RAW_EXACT
  crlf_only = $stats.CRLF_ONLY
  unaccounted_sql_drift = $stats.SQL_DRIFT
  evidence_errors = $stats.EVIDENCE_ERROR
  identity_issues = @($issues)
  mismatches = @($notMatching)
}
$summary | ConvertTo-Json -Depth 8 | Out-File -LiteralPath $jsonPath -Encoding UTF8

Write-Host 'READ-ONLY QA SOURCE AUDIT' -ForegroundColor Cyan
Write-Host "  Source database: $SourceDatabase"
Write-Host "  Git revision: $($ref[0])"
Write-Host "  Exact raw hashes: $($stats.RAW_EXACT)"
Write-Host "  Verified CRLF-only equivalence: $($stats.CRLF_ONLY)"
Write-Host "  Unaccounted SQL differences: $($stats.SQL_DRIFT)"
Write-Host "  Evidence errors: $($stats.EVIDENCE_ERROR)"
if ($issues.Count -gt 0) {
  $issues | ForEach-Object { Write-Host "IDENTITY/EVIDENCE: $_" -ForegroundColor Red }
}
if ($notMatching.Count -gt 0) {
  $notMatching | Select-Object Version,Name,Status,LocalStatementCount,HostedStatementCount,ChangedStatementCount,ChangedStatementIndices | Format-Table -Wrap -AutoSize
}
Write-Host "Full migration report: $csvPath"
Write-Host "Focused summary report: $jsonPath"
Write-Host 'No SQL changes, Git writes, or database clones were performed.' -ForegroundColor Yellow
if ($issues.Count -gt 0 -or $stats.SQL_DRIFT -gt 0 -or $stats.EVIDENCE_ERROR -gt 0) {
  Write-Warning 'QA source has genuine or unexplained differences. Release and existing guarded clone remain HOLD.'
} else {
  Write-Host 'QA migration history matches hosted production after CRLF-only normalization.' -ForegroundColor Green
}
