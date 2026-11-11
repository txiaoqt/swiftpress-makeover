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
