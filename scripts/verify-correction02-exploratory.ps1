# Local functional QA only. Never substitutes for the strict release-baseline runner.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$container='swiftpress-three-corrections-qa-20261110'
$source='swiftpress_reliability_qa_20261110'
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$branch=(& git -C $root branch --show-current).Trim()
if ($branch -cne 'module-package-provenance-review-20261111') { throw 'Authorized correction branch required.' }
$run=(Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N').Substring(0,6)
$target='swiftpress_pkg_c02_disposable_exp_'+$run
$empty=$target+'_250'
if ($empty.Length -gt 63) { throw 'Database identifier too long.' }
$logRoot=Join-Path $root 'qa-local-evidence'
New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
$logs=Join-Path $logRoot ('swiftpress-c02-exploratory-'+$run)
New-Item -ItemType Directory -Path $logs | Out-Null
Write-Host "Exploratory QA only; release HOLD. Logs: $logs"
$utf8=[System.Text.UTF8Encoding]::new($false)
$script:sequence=0
$script:results=@()
$script:summary=[ordered]@{ Head=(& git -C $root rev-parse HEAD); Container=$container; Source=$source; Target=$target; EmptyTarget=$empty; Logs=$logs; Functional='BLOCKED'; Release='HOLD' }

# ProcessStartInfo captures native stdout/stderr separately, without PowerShell
# 5.1 turning ordinary PostgreSQL NOTICE/WARNING output into terminating errors.
function Docker {
 param([string[]]$Arguments,[string]$Label,[switch]$AllowFailure)
 $script:sequence++
 $path=Join-Path $logs ('{0:D3}-{1}' -f $script:sequence,$Label)
 $info=[System.Diagnostics.ProcessStartInfo]::new()
 $info.FileName='docker'
 $info.UseShellExecute=$false
 $info.RedirectStandardOutput=$true
 $info.RedirectStandardError=$true
 # All arguments are literal process arguments. No shell is invoked.
 $info.Arguments=($Arguments | ForEach-Object {
   if ($_ -match '["\r\n]' -or $_.EndsWith('\')) { throw 'Unsupported process argument.' }
   '"'+$_+'"'
 }) -join ' '
 $p=[System.Diagnostics.Process]::new(); $p.StartInfo=$info
 [void]$p.Start()
 $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
 $timedOut=-not $p.WaitForExit(120000)
 if($timedOut){$p.Kill();$p.WaitForExit()}
 $out=$stdout.Result; $err=$stderr.Result; $code=$p.ExitCode
 if($timedOut){$code=124;$err+="`nQA Docker client timed out after 120 seconds; target retained, no retry/reuse."}
 [IO.File]::WriteAllText($path+'.stdout.log',$out,$utf8)
 [IO.File]::WriteAllText($path+'.stderr.log',$err,$utf8)
 [IO.File]::WriteAllText($path+'.exit.txt',[string]$code,$utf8)
 if ($code -ne 0 -and -not $AllowFailure) { throw "Docker/SQL exit $code ($Label): $err; logs $path" }
 [pscustomobject]@{ Out=$out; Err=$err; Exit=$code; Log=$path }
}
function Query {
 param([string]$Db,[string]$Sql,[string]$Label,[string]$User='postgres')
 # Stage SQL rather than escaping SQL quotes through Windows native arguments.
 $file=Join-Path $logs ($Label+'.sql')
 [IO.File]::WriteAllText($file,$Sql,$utf8)
 Run-Sql $Db $file $Label $User
}
function Run-Sql {
 param([string]$Db,[string]$File,[string]$Label,[string]$User='postgres',[switch]$AllowFailure)
 if ($Db -notin @($source,$target,$empty,'postgres')) { throw 'Unexpected database.' }
 $remote='/tmp/c02_'+$run+'_'+$Label+'.sql'
 $null=Docker @('cp',$File,($container+':'+$remote)) ($Label+'-copy')
 Docker @('exec',$container,'psql','-X','-U',$User,'-d',$Db,'-At','-v','ON_ERROR_STOP=1','-v','VERBOSITY=verbose','-f',$remote) $Label -AllowFailure:$AllowFailure
}
function Snapshot {
 param([string]$Label)
 # No row values are emitted: only sorted per-table content digests, schema,
 # function/ACL and membership fingerprints. Includes the original ledger.
 $sql=@'
BEGIN READ ONLY;
SET LOCAL statement_timeout='60s';
SELECT 'data',md5(jsonb_agg(jsonb_build_array(n.nspname,c.relname,
 query_to_xml(format('SELECT count(*) AS rows,md5(coalesce(string_agg(h,'''' ORDER BY h),'''')) AS digest FROM (SELECT md5(to_jsonb(t)::text) h FROM %I.%I t) q',n.nspname,c.relname),false,true,'')::text)
 ORDER BY n.nspname,c.relname)::text)
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE c.relkind IN ('r','p') AND (n.nspname IN ('public','auth','supabase_migrations') OR n.nspname LIKE 'swiftpress%');
SELECT 'functions',md5(jsonb_agg(jsonb_build_array(p.oid::regprocedure::text,pg_get_functiondef(p.oid),p.proowner,p.proacl) ORDER BY p.oid)::text)
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE p.prokind IN ('f','p') AND (n.nspname='public' OR n.nspname LIKE 'swiftpress%');
SELECT 'catalog',md5(jsonb_agg(to_jsonb(c) ORDER BY c.oid)::text) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' OR n.nspname LIKE 'swiftpress%';
SELECT 'policies',md5(jsonb_agg(to_jsonb(p) ORDER BY p.oid)::text) FROM pg_policy p;
SELECT 'triggers',md5(jsonb_agg(to_jsonb(t) ORDER BY t.oid)::text) FROM pg_trigger t;
SELECT 'memberships',md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m;
SELECT 'roles',md5(jsonb_agg(to_jsonb(r) ORDER BY oid)::text) FROM pg_roles r;
ROLLBACK;
'@
 (Query $source $sql $Label 'supabase_admin').Out
}
function Test-Tap {
 param([int]$Number,[string]$Db=$target,[string]$File,[string]$User='postgres')
 if (-not $File) {
   $matches=@(Get-ChildItem (Join-Path $root 'supabase/tests/database') -Filter ($Number.ToString()+'_*.test.sql'))
   if ($matches.Count -ne 1) { throw 'Ambiguous test file.' }; $File=$matches[0].FullName
 }
 $r=Run-Sql $Db $File ('test-'+$Number) $User -AllowFailure
 $oks=[regex]::Matches($r.Out,'(?m)^ok (\d+)(?:\s|$)')
 $plans=[regex]::Matches($r.Out,'(?m)^1\.\.(\d+)\r?$')
 $bad=[regex]::IsMatch($r.Out+$r.Err,'(?m)^not ok\s|Looks like you failed|Looks like you planned|Bail out!|ERROR:|FATAL:')
 $planned=if($plans.Count -eq 1){[int]$plans[0].Groups[1].Value}else{-1}
 # ROLLBACK TO SAVEPOINT has the same command tag; Test 250 uses several.
 # The final command tag must confirm the outer transaction rollback.
 $rollback=($r.Out.TrimEnd() -split "`n")[-1].TrimEnd("`r") -ceq 'ROLLBACK'
 $expectedPlans=@{283=19;292=64;240=88;278=37;282=20;250=82}
 $ordered=$true
 for($i=0;$i -lt $oks.Count;$i++){ if([int]$oks[$i].Groups[1].Value -ne $i+1){$ordered=$false} }
 $pass=$r.Exit -eq 0 -and -not $bad -and $planned -eq $expectedPlans[$Number] -and $planned -eq $oks.Count -and $ordered -and $rollback
 $row=[pscustomobject]@{ Test=$Number; Database=$Db; Passed=$oks.Count; Plan=$planned; Exit=$r.Exit; Rollback=$rollback; Status=$(if($pass){'PASS'}else{'FAIL'}); Log=$r.Log }
 $script:results+=$row
 Write-Host ($row | ConvertTo-Json -Compress)
 if(-not $pass){ throw "Test $Number failed; $($r.Log)" }
}

try {
 if ($env:DOCKER_HOST -and $env:DOCKER_HOST -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)') { throw 'Remote Docker forbidden.' }
 $endpoint=(Docker @('context','inspect','--format','{{json .Endpoints.docker.Host}}') 'docker-endpoint').Out.Trim().Trim('"')
 if($endpoint -notmatch '^(npipe:|unix:|tcp://localhost:|tcp://127\.0\.0\.1:)'){ throw 'Docker context is remote.' }
 $names=(Docker @('ps','--filter',('name=^/'+$container+'$'),'--format','{{.Names}}') 'container').Out.Trim()
 if($names -cne $container){throw 'Exact existing local container required.'}
 $null=Docker @('exec',$container,'pg_isready','-U','postgres') 'readiness'
 $guard=@'
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_database WHERE datname='__SOURCE__')
 OR EXISTS(SELECT FROM pg_database WHERE datname IN ('__TARGET__','__EMPTY__'))
 OR EXISTS(SELECT FROM pg_stat_activity WHERE datname='__SOURCE__' AND backend_type='client backend')
 THEN RAISE EXCEPTION 'Source active/missing or disposable target exists'; END IF;
END $guard$;
'@
 $guard=$guard.Replace('__SOURCE__',$source).Replace('__TARGET__',$target).Replace('__EMPTY__',$empty)
 $null=Query 'postgres' $guard 'clone-guard'
 $candidate=Join-Path $root 'supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql'
 $draft=Join-Path $root 'supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql'
 $a=[IO.File]::ReadAllText($candidate).Replace("`r`n","`n"); $b=[IO.File]::ReadAllText($draft).Replace("`r`n","`n")
 $ai=$a.IndexOf("BEGIN;`n"); $bi=$b.IndexOf("BEGIN;`n")
 if($ai -lt 0 -or $bi -lt 0 -or $a.Substring($ai) -cne $b.Substring($bi)){throw 'Candidate/draft SQL mismatch.'}
 $script:summary.CandidateSHA256=(Get-FileHash $candidate -Algorithm SHA256).Hash
 $before=Snapshot 'source-before'; $script:summary.SourceSnapshot=$before.Trim()
 $null=Docker @('exec',$container,'createdb','-U','postgres','-T',$source,$target) 'clone'

 # This source may already contain the late schema while its ledger stops at
 # 284. Never blindly reapply CREATE-only historical migrations or stamp them.
 $late=(Query $target "SELECT to_regprocedure('public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)') IS NOT NULL;" 'late-state').Out.Trim()
 if($late -ceq 'f'){
   $pending=@(Get-ChildItem (Join-Path $root 'supabase/migrations') -Filter '*.sql' | Where-Object {$_.Name -gt '20261201162000z' -and $_.Name -lt '20261201182000'} | Sort-Object Name)
   if($pending.Count -ne 24){throw 'Unexpected replay split.'}
   foreach($m in $pending){$null=Run-Sql $target $m.FullName ('baseline-'+$m.BaseName)}
   $script:summary.Baseline='24 canonical migrations replayed on clone; no ledger stamps fabricated'
 } elseif($late -ceq 't') {
   $script:summary.Baseline='Existing effective pre-candidate schema; historical ledger remains 284. No 308-history/parity claim.'
 } else {throw 'Malformed late-state response.'}

 $preflight=@'
DO $guard$
BEGIN
 IF current_user<>'postgres' OR (SELECT rolsuper FROM pg_roles WHERE rolname=current_user)
 OR to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL
 OR to_regclass('swiftpress_inventory_packages.transfer_decision_authority') IS NOT NULL
 OR to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)') IS NOT NULL
 OR to_regprocedure('public.get_interbranch_stock_request_availability(uuid)') IS NULL
 OR to_regprocedure('swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid)') IS NULL
 OR NOT has_column_privilege('swiftpress_transfer_owner','public.branch_inventory','minimum_threshold','SELECT')
 OR NOT EXISTS(SELECT FROM pg_policies WHERE schemaname='public' AND tablename='branch_inventory' AND policyname='branch_inventory_request_candidate_read')
 OR NOT has_function_privilege('swiftpress_super_admin_inventory_owner','public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)','EXECUTE')
 OR NOT EXISTS(SELECT FROM public.inventory_items WHERE code='a4_bond_paper' AND is_active AND base_unit='sheet' AND reporting_unit='ream' AND units_per_reporting_unit=500)
 THEN RAISE EXCEPTION 'Effective pre-candidate schema/ACL incompatible'; END IF;
END $guard$;
SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'body',replace(p.prosrc,E'\r\n',E'\n'),'hash_lf',md5(replace(pg_get_functiondef(p.oid),E'\r\n',E'\n')),'hash_body_crlf',md5(replace(pg_get_functiondef(p.oid),p.prosrc,replace(replace(p.prosrc,E'\r\n',E'\n'),E'\n',E'\r\n'))),'hash_raw',md5(pg_get_functiondef(p.oid)),'owner',pg_get_userbyid(p.proowner),'definer',p.prosecdef,'config',p.proconfig,'acl',p.proacl) ORDER BY p.oid::regprocedure::text)
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE
 (n.nspname='public' AND p.proname IN ('current_profile_id','is_branch_admin_for','decide_interbranch_stock','request_interbranch_stock','reconcile_inventory_packages','adjust_inventory_with_package_evidence','adjust_physical_inventory_unit','settle_interbranch_stock_exception','swiftpress_emit_interbranch_transfer_notification','swiftpress_transfer_lock_item'))
 OR (n.nspname='swiftpress_inventory_packages' AND p.proname IN ('supports','photo_supports','observe_ledger'))
 OR (n.nspname='swiftpress_transfer_batches' AND p.proname='enforce_minimum');
'@
 $r=Query $target $preflight 'runtime-preflight'
 $json=($r.Out -split "`n" | Where-Object {$_.StartsWith('[')}) -join "`n"
 $functions=ConvertFrom-Json -InputObject $json
 if($functions.Count -lt 14){throw 'Incomplete runtime function evidence.'}
 # Compare SQL bodies to their latest committed direct definitions. This is
 # runtime compatibility evidence, deliberately independent of ledger hashes.
 $definitions=@{}
 foreach($m in (Get-ChildItem (Join-Path $root 'supabase/migrations') -Filter '*.sql' | Where-Object {$_.Name -lt '20261201182000'} | Sort-Object Name)){
   $text=[IO.File]::ReadAllText($m.FullName).Replace("`r`n","`n")
   foreach($f in [regex]::Matches($text,'(?is)CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?<name>[a-z_]+\.[a-z_]+)\s*\((?<args>.*?)\)\s*RETURNS\b.*?\bAS\s*(?<tag>\$[a-z_0-9]*\$)(?<body>.*?)\k<tag>')){
     $name=$f.Groups['name'].Value
     # Match overload by argument count as well as function name.
     $count=if($f.Groups['args'].Value.Trim()) {($f.Groups['args'].Value -split ',').Count}else{0}
     $definitions[$name+'#'+$count]=$f.Groups['body'].Value
   }
 }
 $pinned=(Get-Content (Join-Path $root 'supabase/drafts/correction02_production_baseline_evidence_REVIEW_ONLY.json') -Raw | ConvertFrom-Json).criticalFunctions
 $pinnedVerified=0
 # MR03 changes this one authorization anchor dynamically, after its CREATE.
 # Reproduce only the committed textual expectation, never execute or patch it.
 $physicalKey='public.adjust_physical_inventory_unit#7'
 $definitions[$physicalKey]=$definitions[$physicalKey].Replace('IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(p_branch_id) THEN','IF NOT public.is_super_admin() THEN')
 foreach($f in $functions){
   $name=($f.signature -split '\(')[0]; if(-not $name.Contains('.')){$name='public.'+$name}
   $signatureArgs=($f.signature -split '\(',2)[1].TrimEnd(')'); $count=if($signatureArgs){($signatureArgs -split ',').Count}else{0}
   $key=$name+'#'+$count
   $canonicalSignature=$name+'('+$signatureArgs+')'
   $pin=@($pinned | Where-Object { $_.signature -ceq $canonicalSignature })
   if($pin.Count -eq 1){
     if($pin[0].md5 -cnotin @($f.hash_raw,$f.hash_lf,$f.hash_body_crlf) -or $f.owner -cne $pin[0].owner -or $f.definer -ne $pin[0].security_definer){throw "Pinned runtime function/owner mismatch: $($f.signature)"}
     $pinnedVerified++
   } elseif(-not $definitions.ContainsKey($key) -or $definitions[$key] -cne $f.body){ throw "Runtime SQL body differs from committed definition and explicit MR03 adjustment patch: $($f.signature). Stop; do not reconstruct authority." }
   if($f.owner -notlike 'swiftpress*owner' -or ($f.config -join ',') -cne 'search_path=pg_catalog'){throw 'Unexpected function owner/search path.'}
 }
 if($pinnedVerified -ne 10){throw 'Incomplete pinned function coverage.'}
 $script:summary.PinnedRuntimeFunctionsVerified=$pinnedVerified
 $script:summary.RuntimeBodiesVerified=$functions.Count
 $script:summary.Functional='FAIL'
 $apply=Run-Sql $target $candidate 'candidate' -AllowFailure
 $script:summary.CandidateExit=$apply.Exit
 $script:summary.CandidateCommit=[regex]::IsMatch($apply.Out,'(?m)^COMMIT\r?$')
 if($apply.Exit -ne 0 -or -not $script:summary.CandidateCommit){throw "Candidate failed: $($apply.Err)"}
 # No membership or owner changes outside the candidate's exact transaction.
 $partition=@'
DO $qa$
BEGIN
 IF current_user<>'supabase_admin' OR NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user)
 OR current_database() NOT LIKE 'swiftpress_pkg_c02_disposable_exp_%'
 OR to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL
 THEN RAISE EXCEPTION 'Disposable Realtime guard failed'; END IF;
 IF NOT EXISTS(SELECT FROM pg_inherits i JOIN pg_class c ON c.oid=i.inhrelid WHERE i.inhparent='realtime.messages'::regclass AND pg_get_expr(c.relpartbound,c.oid)='DEFAULT') THEN
   SET LOCAL ROLE supabase_realtime_admin;
   CREATE TABLE realtime.c02_exploratory_messages_fallback PARTITION OF realtime.messages DEFAULT;
   RESET ROLE;
 END IF;
END $qa$;
'@
 $null=Query $target $partition 'realtime-owner-fixture' 'supabase_admin'
 # Fixture-only direct writes to private package state require the existing
 # local administrator; protected behavioral calls still SET ROLE authenticated
 # inside each permanent test. No grants or ownership are changed for fixtures.
 foreach($n in @(283,292,240,278,282)){Test-Tap $n $target '' 'supabase_admin'}
 $null=Docker @('exec',$container,'createdb','-U','postgres','-T',$target,$empty) 'clone-empty-250'
 $test250=@(Get-ChildItem (Join-Path $root 'supabase/tests/database') -Filter '250_*.test.sql')[0]
 $remote='/tmp/c02_'+$run+'_permanent250.sql'
 $null=Docker @('cp',$test250.FullName,($container+':'+$remote)) 'copy-permanent250'
 $wrapper=@'
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
DO $guard$ BEGIN
 IF current_database() <> '__EMPTY__' OR current_user<>'supabase_admin'
 OR NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user)
 THEN RAISE EXCEPTION 'Empty disposable fixture guard failed'; END IF;
END $guard$;
TRUNCATE TABLE public.profiles,public.branches CASCADE;
UPDATE public.inventory_items SET is_active=false WHERE code IN
 ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active;
\i __REMOTE__
'@
 $wrapper=$wrapper.Replace('__EMPTY__',$empty).Replace('__REMOTE__',$remote)
 $wrapperPath=Join-Path $logs 'test250-empty-wrapper.sql'; [IO.File]::WriteAllText($wrapperPath,$wrapper,$utf8)
 Test-Tap 250 $empty $wrapperPath 'supabase_admin'
 $script:summary.Functional='PASS'
} catch {
 $script:summary.Failure=$_.Exception.Message
 Write-Host $script:summary.Failure -ForegroundColor Red
} finally {
 if($before){
   try {
     $after=Snapshot 'source-after'
     $script:summary.SourceUnchanged=$before -ceq $after
     if(-not $script:summary.SourceUnchanged){$script:summary.Functional='BLOCKED';$script:summary.Failure='Original source fingerprint changed.'}
   } catch {$script:summary.Functional='BLOCKED';$script:summary.Failure='Source recheck failed: '+$_.Exception.Message}
 }
 $script:summary.Tests=$script:results
 [IO.File]::WriteAllText((Join-Path $logs 'summary.json'),($script:summary | ConvertTo-Json -Depth 8),$utf8)
 Write-Host ($script:summary | ConvertTo-Json -Depth 8)
}
if($script:summary.Functional -cne 'PASS'){exit 1}
