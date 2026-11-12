# Executed on both PowerShell 7 and Windows PowerShell 5.1.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '..\correction02-qa-json.ps1')

$goodMigration='[{"version":"20261201162000","name":"backend_performance_reliability","hash":"0123456789abcdef0123456789abcdef"},{"version":"20261201163000","name":"retention_registered_payment_parent_lock","hash":"fedcba9876543210fedcba9876543210"}]'
$rows=@(ConvertFrom-Correction02EvidenceJson -OutputLines @($goodMigration) -Kind Migration -Context 'test fixture')
if ($rows.Count -ne 2 -or $rows[0].version -cne '20261201162000' -or $rows[1].name -cne 'retention_registered_payment_parent_lock') {
  throw 'Valid two-row migration JSON was not parsed correctly.'
}
$goodFunctions='[{"signature":"decide_interbranch_stock(uuid,text,numeric,uuid,text)","hash":"0123456789abcdef0123456789abcdef","owner":"swiftpress_transfer_owner","definer":true},{"signature":"is_branch_admin_for(uuid)","hash":"fedcba9876543210fedcba9876543210","owner":"swiftpress_function_owner","definer":false}]'
$functions=@(ConvertFrom-Correction02EvidenceJson -OutputLines @($goodFunctions) -Kind Function -Context 'test fixture')
if ($functions.Count -ne 2 -or $functions[0].definer -ne $true -or $functions[1].definer -ne $false) {
  throw 'Valid protected function JSON was not parsed correctly.'
}
$invalidInputs=@(
  @('not JSON'),
  @('[{"version":"20261201162000","name":"foo","hash":"not a hash"}]'),
  @('[]'),
  @('[{"version":"20261201162000","name":"good","hash":"0123456789abcdef0123456789abcdef"}]', 'trailing'),
  @(''),
  @('{"version":"20261201162000","name":"foo","hash":"0123456789abcdef0123456789abcdef"}')
)
foreach ($candidate in $invalidInputs) {
  $rejected=$false
  try {
    ConvertFrom-Correction02EvidenceJson -OutputLines @($candidate) -Kind Migration -Context 'negative test' | Out-Null
  } catch {
    $rejected=$true
  }
  if (-not $rejected) { throw 'Malformed migration evidence unexpectedly accepted.' }
}
$notBoolean='[{"signature":"x()","hash":"0123456789abcdef0123456789abcdef","owner":"postgres","definer":"true"}]'
$rejected=$false
try {
  ConvertFrom-Correction02EvidenceJson -OutputLines @($notBoolean) -Kind Function -Context 'negative function test' | Out-Null
} catch { $rejected=$true }
if (-not $rejected) { throw 'String security_definer unexpectedly accepted.' }
Write-Host 'PASS: JSON parser real execution, two valid record types and negative cases.'


# Realistic 284-row QA fixture, including the seven approved timestamp aliases.
# The name at position 276 is NULL, exactly as the local database reported.
$manifestPath=Join-Path $PSScriptRoot '..\..\supabase\drafts\correction02_production_baseline_evidence_REVIEW_ONLY.json'
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$sample=@()
foreach ($entry in $manifest.history) {
  if ([string]$entry.version -cgt '20261201162000') { continue }
  $version=[string]$entry.version
  $alias=$manifest.aliases.PSObject.Properties[[string]$entry.name]
  if ($null -ne $alias) { $version=[string]$alias.Value }
  $sample += [pscustomobject]@{
    version=$version
    name=[string]$entry.name
    hash=[string]$entry.sql_md5
  }
}
if ($sample.Count -ne 284) { throw '284-record fixture not constructed.' }
$sample[275].name=$null
$encoded=ConvertTo-Json -InputObject @($sample) -Compress -Depth 6
$decoded=@(ConvertFrom-Correction02EvidenceJson -OutputLines @($encoded) -Kind Migration -Context '284-row QA fixture')
if ($decoded.Count -ne 284 -or $null -ne $decoded[275].name) {
  throw 'Realistic 284-record null-name source could not be parsed.'
}
$ok=Test-Correction02SourceHistory -Rows $decoded -Baseline $manifest -SourceLatest '20261201162000'
if (-not $ok.Valid -or $ok.RecognizedCount -ne 284 -or
    $ok.AliasCount -ne 7 -or $ok.BlankNameCount -ne 1) {
  throw "Valid QA evidence rejected: $($ok.Errors -join '; ')"
}
$decoded[275].hash='00000000000000000000000000000000'
$bad=Test-Correction02SourceHistory -Rows $decoded -Baseline $manifest -SourceLatest '20261201162000'
if ($bad.Valid -or @($bad.Errors | Where-Object { $_ -match '^SQL HASH' }).Count -ne 1) {
  throw 'A changed SQL hash for a null-name migration must be rejected.'
}
$decoded[275].hash=[string]$sample[275].hash
$decoded[275].name='wrong_name'
$bad=Test-Correction02SourceHistory -Rows $decoded -Baseline $manifest -SourceLatest '20261201162000'
if ($bad.Valid -or @($bad.Errors | Where-Object { $_ -match '^NAME' }).Count -ne 1) {
  throw 'A nonblank incorrect name must be rejected.'
}
$decoded[275].name=$null
$decoded[275].version='20261201999999'
$bad=Test-Correction02SourceHistory -Rows $decoded -Baseline $manifest -SourceLatest '20261201162000'
if ($bad.Valid -or @($bad.Errors | Where-Object { $_ -match '^UNKNOWN VERSION' }).Count -ne 1) {
  throw 'Unknown migration version must be rejected.'
}
Write-Host 'PASS: real 284-record QA shape, nullable name, timestamp aliases, hash/name/version drift.'


# Reproduce the real forensic failure from the operator's first QA upload:
# one JSON line representing many records must EXPAND into actual records.
$sha1='0123456789abcdef0123456789abcdef'
$sha2='fedcba9876543210fedcba9876543210'
$forensicRows=@()
for ($i=1; $i -le 284; $i++) {
  $v = '2026120' + ('{0:D7}' -f $i)
  $forensicRows += [pscustomobject]@{
    version=$v; name="fixture_$i"; raw=$sha1; lf=$sha2; sha=@($sha1,$sha2)
  }
}
$json=(ConvertTo-Json -InputObject @($forensicRows) -Depth 8 -Compress)
$decoded=@(ConvertFrom-Correction02ForensicRows -OutputLines @($json) -ExpectedCount 284 -Context 'synthetic 284 records')
if ($decoded.Count -ne 284 -or $decoded[0].version -cne '20261200000001' -or
    $decoded[283].version -cne '20261200000284' -or
    $decoded[283].sha.Count -ne 2) {
  throw "Forensic 284-item JSON array decoded incorrectly: count=$($decoded.Count)"
}
$singleJson='['+(ConvertTo-Json -InputObject $forensicRows[0] -Depth 8 -Compress)+']'
$one=@(ConvertFrom-Correction02ForensicRows -OutputLines @($singleJson) -ExpectedCount 1 -Context 'single-row fixture')
if ($one.Count -ne 1 -or $one[0].version -cne '20261200000001') {
  throw 'One-row forensic fixture decoded incorrectly.'
}
$forensicInvalid=@(
  @('[]'),
  @('{"version":"20261200000001","raw":"'+$sha1+'","lf":"'+$sha2+'","sha":["'+$sha1+'"]}'),
  @('[{"version":"20261200000001","name":"ok","raw":"'+$sha1+'","lf":"'+$sha2+'","sha":["bad"]}]'),
  @('[{"version":"20261200000001","name":"ok","raw":"'+$sha1+'","lf":"'+$sha2+'","sha":["'+$sha1+'"]}]', 'extra')
)
foreach ($input in $forensicInvalid) {
  $failed=$false
  try {
    ConvertFrom-Correction02ForensicRows -OutputLines $input -ExpectedCount 1 -Context 'negative forensic' | Out-Null
  } catch { $failed=$true }
  if (-not $failed) { throw 'Malformed forensic evidence was not rejected.' }
}
Write-Host 'PASS: strict forensic 284-item JSON parser, single row, and negative cases.'


# A migration history row with NULL statements is valid JSON evidence of
# missing provenance but is NOT trusted as equivalent to production SQL.
$emptyHash='d41d8cd98f00b204e9800998ecf8427e'
$nullHash='6c3e226b4d4795d518ab341b0824ec29'
$missingFixture=ConvertTo-Json -InputObject @([pscustomobject]@{
  version='20261201130000';name='seven_corrections_package_tracking'
  raw=$nullHash;lf=$emptyHash;sha=@()
}) -Depth 8 -Compress
if (-not $missingFixture.StartsWith('[')) { $missingFixture='['+$missingFixture+']' }
$missing=@(ConvertFrom-Correction02ForensicRows -OutputLines @($missingFixture) -ExpectedCount 1 -Context 'missing SQL history')
if ($missing.Count -ne 1 -or @($missing[0].sha).Count -ne 0 -or
    $missing[0].raw -cne $nullHash) {
  throw 'Missing SQL statements must be reported rather than incorrectly accepted as physical SQL.'
}
$emptyFixture=ConvertTo-Json -InputObject @([pscustomobject]@{
  version='20261201130000';name='seven_corrections_package_tracking'
  raw=$emptyHash;lf=$emptyHash;sha=@()
}) -Depth 8 -Compress
if (-not $emptyFixture.StartsWith('[')) { $emptyFixture='['+$emptyFixture+']' }
$empty=@(ConvertFrom-Correction02ForensicRows -OutputLines @($emptyFixture) -ExpectedCount 1 -Context 'empty SQL history')
if ($empty.Count -ne 1 -or @($empty[0].sha).Count -ne 0) {
  throw 'Empty SQL statement array should remain visible for subsequent SQL_DRIFT classification.'
}
$invalidEmpty=ConvertTo-Json -InputObject @([pscustomobject]@{
  version='20261201130000';name='seven_corrections_package_tracking'
  raw=$sha1;lf=$sha1;sha=@()
}) -Depth 8 -Compress
if (-not $invalidEmpty.StartsWith('[')) { $invalidEmpty='['+$invalidEmpty+']' }
$rejected=$false
try {
  ConvertFrom-Correction02ForensicRows -OutputLines @($invalidEmpty) -ExpectedCount 1 -Context 'inconsistent empty hash' | Out-Null
} catch { $rejected=$true }
if (-not $rejected) { throw 'An empty statement array with nonempty SQL hash must be rejected.' }
# Mixed 284-row dataset: reproduce an actual null-history migration in the
# middle of otherwise fully fingerprinted rows, retaining all 284 identities.
$forensicRows[199].raw=$nullHash
$forensicRows[199].lf=$emptyHash
$forensicRows[199].sha=@()
$mixedJson=ConvertTo-Json -InputObject @($forensicRows) -Depth 8 -Compress
$mixed=@(ConvertFrom-Correction02ForensicRows -OutputLines @($mixedJson) -ExpectedCount 284 -Context 'mixed 284-row real-world fixture')
if ($mixed.Count -ne 284 -or @($mixed[199].sha).Count -ne 0 -or
    $mixed[198].sha.Count -ne 2 -or $mixed[200].sha.Count -ne 2) {
  throw 'Mixed 284-row forensic dataset lost the NULL-statement migration identity.'
}
Write-Host 'PASS: missing/empty SQL provenance is diagnosed, never silently deemed equivalent.'
