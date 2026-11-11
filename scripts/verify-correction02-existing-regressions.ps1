# Correction #2 — local, disposable, rollback-only regression suite.
[CmdletBinding()]
param(
  [string]$ContainerName = 'swiftpress-three-corrections-qa-20261110',
  [string]$DatabaseName = 'swiftpress_pkg_c02_disposable_fast1'
)
$ErrorActionPreference='Stop'
if ($ContainerName -cne 'swiftpress-three-corrections-qa-20261110' -or
    $DatabaseName -cne 'swiftpress_pkg_c02_disposable_fast1') {
  throw 'Only the already-authorized Correction #2 disposable QA database is allowed.'
}
if ($env:DOCKER_HOST -and $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') {
  throw 'Remote Docker endpoints are prohibited.'
}
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$names=@(
 '240_interbranch_stock_requests_and_transfers.test.sql',
 '278_three_controlled_corrections.test.sql',
 '282_branch_aware_safe_stock_requests.test.sql',
 '283_evidence_backed_package_adjustments.test.sql',
 '292_interbranch_package_provenance.test.sql'
)
$files=@(
 foreach ($name in $names) {
   $file=Join-Path $root ('supabase\tests\database\'+$name)
   if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing required test: $file" }
   $file
 }
)
$running=@(docker ps --filter 'name=^/swiftpress-three-corrections-qa-20261110$' --format '{{.Names}}')
if ($LASTEXITCODE -ne 0 -or $running.Count -ne 1 -or $running[0] -cne $ContainerName) {
 throw 'Expected local Docker container is not running.'
}
$sql=@'
SELECT CASE WHEN current_database()='swiftpress_pkg_c02_disposable_fast1'
 AND to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL
 AND to_regclass('realtime.qa292_messages_fallback') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_inherits
  WHERE inhparent='realtime.messages'::regclass
  AND inhrelid='realtime.qa292_messages_fallback'::regclass)
 THEN 'READY' ELSE 'STOP' END;
'@
$check=@(docker exec $ContainerName psql -X -U postgres -d $DatabaseName -Atq -v ON_ERROR_STOP=1 -c $sql)
if ($LASTEXITCODE -ne 0 -or $check.Count -ne 1 -or $check[0] -cne 'READY') {
 throw 'Disposable database not ready or no protected Realtime partition. Nothing executed.'
}
$logDir=Join-Path $env:TEMP ('swiftpress-c02-regressions-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
Write-Host "Target: $DatabaseName; logs: $logDir" -ForegroundColor Cyan
$results=@()
foreach ($file in $files) {
 $name=Split-Path $file -Leaf
 $remote='/tmp/c02_regression_'+$name
 docker cp $file ($ContainerName+':'+$remote) | Out-Null
 if ($LASTEXITCODE -ne 0) { throw "Copy failed for $name." }
 Write-Host "Testing $name" -ForegroundColor Cyan
 # Windows PowerShell 5.1 wraps native stderr warnings as ErrorRecords.
 # Capture them without treating routine Realtime WARNING output as a
 # PowerShell terminating exception. Native process exit still gates success.
 $oldPreference=$ErrorActionPreference
 try {
   $ErrorActionPreference='Continue'
   $lines=@(docker exec $ContainerName psql -X -U postgres -d $DatabaseName -At -v ON_ERROR_STOP=1 -f $remote 2>&1)
   $code=$LASTEXITCODE
 } finally {
   $ErrorActionPreference=$oldPreference
 }
 $output=@($lines | ForEach-Object { [string]$_ })
 $logPath=Join-Path $logDir ($name+'.log')
 $output | Out-File -LiteralPath $logPath -Encoding utf8
 $oks=@($output | Where-Object { $_ -match '^\s*ok\s+\d+(\s|$)' }).Count
 $bad=@($output | Where-Object { $_ -match '^\s*not ok\s+\d+(\s|$)' -or $_ -match 'Looks like you failed' })
 $plan=@($output | Where-Object { $_ -match '^\s*1\.\.\d+\s*$' })
 $expected=-1
 if ($plan.Count -eq 1 -and $plan[0] -match '1\.\.(\d+)') { $expected=[int]$Matches[1] }
 $rollback=@($output | Where-Object { $_ -match '^ROLLBACK\s*$' }).Count -gt 0
 $pass=$code -eq 0 -and $bad.Count -eq 0 -and $expected -gt 0 -and $oks -eq $expected -and $rollback
 $status=if($pass){'PASS'}else{'FAIL'}
 $results += [pscustomobject]@{ Test=$name; Status=$status; Assertions="$oks/$expected"; Exit=$code; Rollback=$rollback }
 Write-Host "$status $name : $oks/$expected, rollback=$rollback" -ForegroundColor $(if($pass){'Green'}else{'Red'})
 if (-not $pass) {
   $output | Where-Object { $_ -match '^not ok|Looks like you failed|ERROR:|CONTEXT:|^psql:' } |
     Select-Object -First 40 | ForEach-Object { Write-Host $_ }
   $results | Format-Table -AutoSize
   throw "Regression stopped on $name. Complete output: $logPath"
 }
}
$results | Format-Table -AutoSize
Write-Host 'All five populated-database rollback-only regressions passed.' -ForegroundColor Green
Write-Host 'Test 250 requires a SEPARATE EMPTY disposable database and remains outstanding.' -ForegroundColor Yellow
Write-Host 'Do not merge/deploy based on this suite alone.' -ForegroundColor Yellow
