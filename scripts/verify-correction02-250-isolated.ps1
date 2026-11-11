# Correction #2: run legacy Test 250 on its required EMPTY logical fixture
# in a NEW isolated clone of the already proven local QA database.
# Source/original QA are READ ONLY. Transactional fixture sanitization is
# rolled back, including all TRUNCATE CASCADE and inventory_item updates.
# DO NOT run against hosted Supabase or any other Docker container.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$container='swiftpress-three-corrections-qa-20261110'
$source='swiftpress_pkg_c02_disposable_fast1'
$target='swiftpress_pkg_c02_disposable_test250_v1'
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$file=Join-Path $root 'supabase\tests\database\250_seven_corrections_packages.test.sql'
if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Permanent Test 250 missing.' }
if ($env:DOCKER_HOST -and $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') { throw 'Remote Docker forbidden.' }
$running=@(docker ps --filter 'name=^/swiftpress-three-corrections-qa-20261110$' --format '{{.Names}}')
if ($LASTEXITCODE -ne 0 -or $running.Count -ne 1 -or $running[0] -cne $container) { throw 'Expected local QA container not running.' }
$guard=@'
SELECT CASE WHEN current_database()='swiftpress_pkg_c02_disposable_fast1'
 AND to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL
 AND to_regclass('realtime.qa292_messages_fallback') IS NOT NULL
 AND (SELECT COUNT(*) FROM pg_database WHERE datname='swiftpress_reliability_qa_20261110')=1
THEN 'READY' ELSE 'STOP' END;
'@
$ready=@(docker exec $container psql -X -U postgres -d $source -Atq -v ON_ERROR_STOP=1 -c $guard)
if ($LASTEXITCODE -ne 0 -or $ready.Count -ne 1 -or $ready[0] -cne 'READY') { throw 'Proven Correction #2 source clone not ready.' }
$exists=@(docker exec $container psql -X -U postgres -d postgres -Atq -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM pg_database WHERE datname='$target';")
if ($LASTEXITCODE -ne 0 -or $exists.Count -ne 1 -or $exists[0] -cne '0') {
  throw 'Dedicated Test 250 database already exists or cannot be verified. No overwrite attempted.'
}
Write-Host 'Creating a NEW disposable Test 250 clone, leaving both existing QA databases untouched.' -ForegroundColor Cyan
docker exec $container createdb -U postgres -T $source $target
if ($LASTEXITCODE -ne 0) { throw 'Isolated createdb failed. Existing databases unchanged.' }
$remote='/tmp/c02_permanent_250.sql'
docker cp $file ($container+':'+$remote) | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Unable to copy Test 250. New clone remains isolated.' }

# The copy is at the same fully verified physical schema, but contains seeded
# branches/profiles. Test 250 predates those fixtures. Remove only data, never
# schema, under a single test-only transaction. supabase_admin provides local
# database superuser TRUNCATE rights; the Test itself executes as postgres.
$wrapper=@'
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
DO $assert$
BEGIN
 IF current_database()<>'swiftpress_pkg_c02_disposable_test250_v1'
 OR current_user<>'supabase_admin'
 OR NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user)
 OR to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL
 OR to_regclass('realtime.qa292_messages_fallback') IS NULL
 THEN RAISE EXCEPTION 'Test 250 disposable-only guard failed'; END IF;
END $assert$;
TRUNCATE TABLE public.profiles, public.branches CASCADE;
UPDATE public.inventory_items SET is_active=false
 WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink',
 'tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
 AND is_active;
DO $empty250$
BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles)
 OR EXISTS(SELECT 1 FROM public.branches)
 OR EXISTS(SELECT 1 FROM public.inventory_items
  WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink',
   'tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active)
 THEN RAISE EXCEPTION 'Test 250 pristine-fixture check failed'; END IF;
END $empty250$;
-- All privileged fixture clearing is complete. The permanent Test runs with
-- ordinary local postgres ownership and its normal RESET ROLE semantics.
SET SESSION AUTHORIZATION postgres;
\i /tmp/c02_permanent_250.sql
'@
$wrapperRemote='/tmp/c02_test250_transactional_wrapper.sql'
$tmp=Join-Path $env:TEMP 'swiftpress_c02_test250_transactional_wrapper.sql'
[System.IO.File]::WriteAllText($tmp,$wrapper,[System.Text.UTF8Encoding]::new($false))
try {
 docker cp $tmp ($container+':'+$wrapperRemote) | Out-Null
 if ($LASTEXITCODE -ne 0) { throw 'Unable to stage isolated rollback-only wrapper.' }
 $log=Join-Path $env:TEMP ('swiftpress-c02-test250-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.log')
 Write-Host "Running unmodified Test 250 in isolated clone. Full log: $log" -ForegroundColor Cyan
 $old=$ErrorActionPreference
 try {
   $ErrorActionPreference='Continue'
   $lines=@(docker exec $container psql -X -U supabase_admin -d $target -At -v ON_ERROR_STOP=1 -f $wrapperRemote 2>&1)
   $exitCode=$LASTEXITCODE
 } finally {
   $ErrorActionPreference=$old
 }
 $output=@($lines | ForEach-Object { [string]$_ })
 $output | Out-File -LiteralPath $log -Encoding utf8
 $ok=@($output | Where-Object { $_ -match '^\s*ok\s+\d+(\s|$)' }).Count
 $bad=@($output | Where-Object { $_ -match '^\s*not ok\s+\d+(\s|$)' -or $_ -match 'Looks like you failed' })
 $plans=@($output | Where-Object { $_ -match '^\s*1\.\.(\d+)\s*$' })
 $plan=-1
 if ($plans.Count -eq 1 -and $plans[0] -match '1\.\.(\d+)') { $plan=[int]$Matches[1] }
 $rollback=@($output | Where-Object { $_ -match '^ROLLBACK\s*$' }).Count -gt 0
 $pass=$exitCode -eq 0 -and $bad.Count -eq 0 -and $plan -gt 0 -and $ok -eq $plan -and $rollback
 if ($pass) {
   Write-Host "PASS Test 250: $ok/$plan pgTAP assertions; ROLLBACK confirmed." -ForegroundColor Green
 } else {
   Write-Host "FAIL/INCOMPLETE Test 250: $ok/$plan assertions; exit=$exitCode; rollback=$rollback." -ForegroundColor Red
   $output | Where-Object { $_ -match '^\s*not ok|Looks like you failed|ERROR:|CONTEXT:|^psql:|^WARNING:.*no transaction' } |
     Select-Object -First 35 | ForEach-Object { Write-Host $_ }
   Write-Host "Complete local evidence: $log" -ForegroundColor Yellow
   throw 'Test 250 failed or did not finish. Only the new disposable clone was involved.'
 }
} finally {
 Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
}
Write-Host 'Existing QA source and C02 fast1 remain unchanged. No hosted or deployment operations.' -ForegroundColor Green
