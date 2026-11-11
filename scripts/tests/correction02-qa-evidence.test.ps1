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
