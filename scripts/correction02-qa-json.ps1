# Pure parser for structured psql evidence. No Docker calls or database mutations.
function ConvertFrom-Correction02EvidenceJson {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][object[]]$OutputLines,
    [Parameter(Mandatory=$true)][ValidateSet('Migration','Function')][string]$Kind,
    [Parameter(Mandatory=$true)][string]$Context
  )
  if ($OutputLines.Count -ne 1) {
    throw "${Context}: expected one JSON output line, received $($OutputLines.Count). STOP."
  }
  $line = [string]$OutputLines[0]
  if ([string]::IsNullOrWhiteSpace($line) -or -not $line.Trim().StartsWith('[')) {
    throw "${Context}: output was not a JSON array. STOP."
  }
  try {
    $parsedJson = ConvertFrom-Json -InputObject $line -ErrorAction Stop
    # Windows PowerShell 5.1 may return an array as one pipeline object.
    # Enumerate it explicitly; @(...ConvertFrom-Json) is not portable.
    $records = @()
    foreach ($item in $parsedJson) {
      $records += $item
    }
  } catch {
    throw "${Context}: invalid JSON evidence. STOP."
  }
  if ($records.Count -eq 0) {
    throw "${Context}: no $Kind evidence returned. STOP."
  }
  $index=0
  foreach ($record in $records) {
    $index++
    if ($Kind -eq 'Migration') {
      if ([string]$record.version -cnotmatch '^[0-9]{14}$' -or
          (-not [string]::IsNullOrWhiteSpace([string]$record.name) -and [string]$record.name -cnotmatch '^[a-z0-9_]+ -or
          [string]$record.hash -cnotmatch '^[0-9a-f]{32}$') {
        throw "${Context}: invalid migration record $index, version=$($record.version), name=$($record.name). STOP."
      }
    } else {
      if ([string]::IsNullOrWhiteSpace([string]$record.signature) -or
          [string]$record.hash -cnotmatch '^[0-9a-f]{32}$' -or
          [string]::IsNullOrWhiteSpace([string]$record.owner) -or
          $record.definer -isnot [bool]) {
        throw "${Context}: invalid function record $index. STOP."
      }
    }
  }
  return $records
}
) -or
          [string]$record.hash -cnotmatch '^[0-9a-f]{32}$') {
        throw "${Context}: invalid migration record $index, version=$($record.version), name=$($record.name). STOP."
      }
    } else {
      if ([string]::IsNullOrWhiteSpace([string]$record.signature) -or
          [string]$record.hash -cnotmatch '^[0-9a-f]{32}$' -or
          [string]::IsNullOrWhiteSpace([string]$record.owner) -or
          $record.definer -isnot [bool]) {
        throw "${Context}: invalid function record $index. STOP."
      }
    }
  }
  return $records
}
