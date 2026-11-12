# Read-only helpers for structured PostgreSQL evidence.
function ConvertFrom-Correction02EvidenceJson {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][object[]]$OutputLines,
    [Parameter(Mandatory=$true)][ValidateSet('Migration','Function')][string]$Kind,
    [Parameter(Mandatory=$true)][string]$Context
  )
  if ($OutputLines.Count -ne 1) {
    throw "$($Context): expected one JSON output line, received $($OutputLines.Count). STOP."
  }
  $line=[string]$OutputLines[0]
  if ([string]::IsNullOrWhiteSpace($line) -or -not $line.Trim().StartsWith('[')) {
    throw "$($Context): expected a JSON array. STOP."
  }
  try {
    $json=ConvertFrom-Json -InputObject $line -ErrorAction Stop
    $rows=@()
    foreach ($record in $json) { $rows += $record }
  } catch {
    throw "$($Context): invalid JSON evidence. STOP."
  }
  if ($rows.Count -eq 0) { throw "$($Context): empty $Kind evidence. STOP." }
  $i=0
  foreach ($row in $rows) {
    $i++
    if ($Kind -eq 'Migration') {
      if ([string]$row.version -cnotmatch '^[0-9]{14}$' -or
          (-not [string]::IsNullOrWhiteSpace([string]$row.name) -and
           [string]$row.name -cnotmatch '^[a-z0-9_]+$') -or
          [string]$row.hash -cnotmatch '^[0-9a-f]{32}$') {
        throw "$($Context): invalid migration record $i version=$($row.version) name=$($row.name). STOP."
      }
    } elseif ([string]::IsNullOrWhiteSpace([string]$row.signature) -or
              [string]$row.hash -cnotmatch '^[0-9a-f]{32}$' -or
              [string]::IsNullOrWhiteSpace([string]$row.owner) -or
              $row.definer -isnot [bool]) {
      throw "$($Context): invalid function record $i. STOP."
    }
  }
  return $rows
}

function Test-Correction02SourceHistory {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][object[]]$Rows,
    [Parameter(Mandatory=$true)][object]$Baseline,
    [Parameter(Mandatory=$true)][string]$SourceLatest
  )
  $byVersion=@{}
  $byName=@{}
  foreach ($row in $Baseline.history) {
    $version=[string]$row.version; $name=[string]$row.name
    if ($version -cnotmatch '^[0-9]{14}$' -or
        [string]::IsNullOrWhiteSpace($name) -or
        $byVersion.ContainsKey($version) -or $byName.ContainsKey($name)) {
      throw 'Pinned production migration manifest is not unique. STOP.'
    }
    $byVersion[$version]=$name
    $byName[$name]=$row
  }
  $aliases=@{}
  foreach ($property in $Baseline.aliases.PSObject.Properties) {
    $name=[string]$property.Name; $version=[string]$property.Value
    if (-not $byName.ContainsKey($name) -or
        $version -cnotmatch '^[0-9]{14}$' -or
        $byVersion.ContainsKey($version) -or $aliases.ContainsKey($version)) {
      throw 'Invalid or overlapping QA timestamp alias in pinned evidence. STOP.'
    }
    $aliases[$version]=$name
  }
  if ($byName.Count -ne 308 -or $aliases.Count -ne 7) {
    throw 'Unexpected pinned migration history or alias count. STOP.'
  }
  $issues=@()
  $seenVersions=@{}
  $seenNames=@{}
  $blankNames=0
  $aliasCount=0
  $expectedCount=0
  foreach ($row in $Baseline.history) {
    if ([string]$row.version -cle $SourceLatest) { $expectedCount++ }
  }
  if ($Rows.Count -ne $expectedCount) {
    $issues += "COUNT source=$($Rows.Count) expected=$expectedCount"
  }
  foreach ($row in $Rows) {
    $version=[string]$row.version
    $actualName=[string]$row.name
    if ($seenVersions.ContainsKey($version)) {
      $issues += "DUPLICATE VERSION $version"
      continue
    }
    $seenVersions[$version]=$true
    $expectedName=$null
    if ($aliases.ContainsKey($version)) {
      $expectedName=$aliases[$version]
      $aliasCount++
    } elseif ($byVersion.ContainsKey($version)) {
      $expectedName=$byVersion[$version]
    } else {
      $issues += "UNKNOWN VERSION $version (name=$actualName)"
      continue
    }
    $expected=$byName[$expectedName]
    if ([string]$expected.version -cgt $SourceLatest) {
      $issues += "UNEXPECTED FUTURE $version ($expectedName)"
    }
    if ([string]::IsNullOrWhiteSpace($actualName)) {
      $blankNames++
    } elseif ($actualName -cne $expectedName) {
      $issues += "NAME $version actual=$actualName canonical=$expectedName"
    }
    if ([string]$row.hash -cne [string]$expected.sql_md5) {
      $issues += "SQL HASH $version ($expectedName) local=$($row.hash) hosted=$($expected.sql_md5)"
    }
    if ($seenNames.ContainsKey($expectedName)) {
      $issues += "DUPLICATE IDENTITY $expectedName"
    } else {
      $seenNames[$expectedName]=$true
    }
  }
  foreach ($entry in $Baseline.history) {
    if ([string]$entry.version -cle $SourceLatest -and
        -not $seenNames.ContainsKey([string]$entry.name)) {
      $issues += "MISSING CANONICAL $($entry.name)"
    }
  }
  return [pscustomobject]@{
    Valid=($issues.Count -eq 0)
    Errors=@($issues)
    BlankNameCount=$blankNames
    AliasCount=$aliasCount
    RecognizedCount=$seenNames.Count
  }
}


# Decode SQL statement fingerprint evidence from PostgreSQL without wrapping the
# entire top-level JSON array as ONE PowerShell object. ConvertFrom-Json emits an
# object[] for a JSON array, and @(...ConvertFrom-Json...) can nest that array in
# Windows PowerShell 5.1. Explicitly iterate and emit each record separately.
function ConvertFrom-Correction02ForensicRows {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][object[]]$OutputLines,
    [Parameter(Mandatory=$true)][int]$ExpectedCount,
    [Parameter(Mandatory=$true)][string]$Context
  )
  if ($OutputLines.Count -ne 1) {
    throw "$($Context): expected one JSON line, received $($OutputLines.Count). STOP."
  }
  $json=[string]$OutputLines[0]
  if ([string]::IsNullOrWhiteSpace($json) -or -not $json.TrimStart().StartsWith('[')) {
    throw "$($Context): expected JSON array, not an object or empty value. STOP."
  }
  try { $parsed=ConvertFrom-Json -InputObject $json -ErrorAction Stop }
  catch { throw "$($Context): malformed JSON from PostgreSQL. STOP." }
  # PowerShell 7 unwraps a one-element JSON array into one PSCustomObject.
  # The input syntax was already checked to be a JSON array above. Re-wrap
  # that one decoded record, but never accept a top-level JSON object.
  if ($parsed -isnot [array]) {
    if ($ExpectedCount -ne 1 -or $null -eq $parsed -or
        $parsed -is [string] -or $parsed -is [ValueType]) {
      throw "$($Context): decoded JSON did not contain an array of records. STOP."
    }
    $parsed = @($parsed)
  }
  $rows=New-Object 'System.Collections.Generic.List[object]'
  $seen=@{}
  foreach ($record in $parsed) {
    if ($null -eq $record -or $record -is [array] -or
        [string]$record.version -cnotmatch '^[0-9]{14}$' -or
        (-not [string]::IsNullOrWhiteSpace([string]$record.name) -and
         [string]$record.name -cnotmatch '^[a-z0-9_]+$') -or
        [string]$record.raw -cnotmatch '^[0-9a-f]{32}$' -or
        [string]$record.lf -cnotmatch '^[0-9a-f]{32}$' -or
        $record.sha -isnot [array]) {
      throw "$($Context): malformed migration fingerprint record $($rows.Count+1). STOP."
    }
    $version=[string]$record.version
    if ($seen.ContainsKey($version)) {
      throw "$($Context): duplicate migration version $version. STOP."
    }
    $seen[$version]=$true
    $statementCount=0
    foreach ($digest in $record.sha) {
      if ([string]$digest -cnotmatch '^[0-9a-f]{32}$') {
        throw "$($Context): malformed statement hash in version $version. STOP."
      }
      $statementCount++
    }
    if ($statementCount -eq 0) {
      # A local QA migration can have NULL or [] in schema_migrations.statements
      # when it was applied and logged by an earlier manual QA replay. This is
      # MISSING PROVENANCE, not permission to call it equivalent to production.
      # Permit that specific fingerprint shape ONLY so all 284 rows can be
      # audited and the missing SQL is reported as SQL_DRIFT below.
      $nullSqlHash = '6c3e226b4d4795d518ab341b0824ec29' # md5('NULL')
      $emptySqlHash = 'd41d8cd98f00b204e9800998ecf8427e' # md5('')
      # The SQL query converts NULL statements to an empty normalized array:
      # raw md5('NULL'), normalized md5('') (or both md5('') for {}).
      $validMissing = ([string]$record.raw -ceq $nullSqlHash -and
                       [string]$record.lf -ceq $emptySqlHash)
      $validEmpty = ([string]$record.raw -ceq $emptySqlHash -and
                     [string]$record.lf -ceq $emptySqlHash)
      if (-not ($validMissing -or $validEmpty)) {
        throw "$($Context): inconsistent empty statement evidence at $version. STOP."
      }
    }
    $rows.Add($record)
  }
  if ($rows.Count -ne $ExpectedCount) {
    throw "$($Context): PostgreSQL returned $($rows.Count) records, expected $ExpectedCount. STOP."
  }
  # Emit actual records to the pipeline, never a single array containing them.
  foreach ($row in $rows) { Write-Output $row }
}
