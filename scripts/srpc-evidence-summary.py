"""Read saved evidence without rerunning tests; emit exact local failure manifest."""
import hashlib
import json
import re
import subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'qa-local-evidence/srpc'
def read(name):
    raw=(OUT/name).read_bytes()
    text=raw.decode('utf-16') if raw[:2] in (b'\xff\xfe',b'\xfe\xff') else raw.decode('utf-8-sig')
    return text.replace('\r\n','\n')
baseline={r['file']:r for r in json.loads(read('database/results.json'))}
baseline.update({r['file']:r for r in json.loads(read('database-optin-baseline/results.json'))})
if (OUT/'database-installer-baseline/catalog-preservation.json').exists():
    baseline.update({r['file']:r for r in json.loads(read('database-installer-baseline/results.json'))})
candidate={r['file']:r for r in json.loads(read('database-final/results.json'))}
for phase in ('database-snapshot-final','database-test042-complete','database-optin-candidate'):
    candidate.update({r['file']:r for r in json.loads(read(phase+'/results.json'))})
if (OUT/'database-installer-candidate/catalog-preservation.json').exists():
    candidate.update({r['file']:r for r in json.loads(read('database-installer-candidate/results.json'))})
def sql_error(row):
    return re.findall(r'ERROR:\s*([^\n]+)',row.get('error',''))
error_differences=[{'file':name,'baseline':sql_error(baseline[name]),'candidate':sql_error(row),
                   'baseline_exit':baseline[name].get('exit_code'),'candidate_exit':row.get('exit_code')}
                  for name,row in candidate.items() if sql_error(row)!=sql_error(baseline[name])
                  or row.get('exit_code')!=baseline[name].get('exit_code')]
new_assertions=[{'file':name,'failures':sorted(set(row.get('failures',[]))-set(baseline[name].get('failures',[])))}
                for name,row in candidate.items() if set(row.get('failures',[]))-set(baseline[name].get('failures',[]))]
new_files=[name for name,row in candidate.items() if not row['passed'] and baseline[name]['passed']]
resolved_assertions=[{'file':name,'assertions':sorted(set(baseline[name].get('failures',[]))-set(row.get('failures',[])))}
                     for name,row in candidate.items() if set(baseline[name].get('failures',[]))-set(row.get('failures',[]))]
assertion_details=[]
for name,row in candidate.items():
    if not row.get('failures'): continue
    phases=('database-installer-candidate','database-optin-candidate','database-test042-complete','database-snapshot-final','database-final')
    for phase in phases:
        phase_rows=json.loads(read(phase+'/results.json'))
        if any(r['file']==name for r in phase_rows):
            text=read(phase+'/'+Path(name).stem+'.txt')
            break
    lines=text.splitlines()
    for index,line in enumerate(lines):
        if not line.startswith('not ok '): continue
        diagnostic=[]
        for following in lines[index+1:]:
            if re.match(r'^(?:not )?ok \d+',following): break
            if following.startswith('#'): diagnostic.append(following)
        assertion_details.append({'file':name,'case':line,'diagnostics':diagnostic,'phase':phase})
node=read('application-final.txt')
failure_lines=list(dict.fromkeys(re.findall(r'^\u2716 .+ \([\d.]+ms\)$',node,re.M)))
failure_details=[]
for block in re.split(r'(?=^test at )',node,flags=re.M)[1:]:
    lines=block.splitlines()
    failure_details.append({'location':lines[0][len('test at '):],
      'case':lines[1][2:],'cause':next((line.strip() for line in lines[2:] if line.strip()),'see full log')})
counts={name:int(value) for name,value in re.findall(r'^\u2139 (tests|pass|fail|skipped) (\d+)$',node,re.M)}
assert len(failure_lines)==counts['fail']
assert len(failure_details)==counts['fail']
tracked=subprocess.check_output(['git','diff','--name-only'],cwd=ROOT,text=True).splitlines()
untracked=subprocess.check_output(['git','ls-files','--others','--exclude-standard'],cwd=ROOT,text=True).splitlines()
manifest=[]
runtime_purpose={
 'app/guest/order/draft/[submissionId]/analysis-actions.ts':'Fresh Guest admission/reconciliation; dependency failure versus expired authority',
 'app/guest/order/draft/[submissionId]/guest-file-upload.tsx':'Recover missing admission and reset completion marker for changed file sets',
 'app/order/draft/[submissionId]/analysis-actions.ts':'Admit missing Registered identities before stale reconciliation; preserve readiness and authorized client freshness',
 'app/order/draft/[submissionId]/registered-customer-file-upload.tsx':'Bound missing-admission recovery and changed-file-set completion markers',
 'app/staff/orders/create-manual/operational-actions.ts':'Return the protected Manual admission outcome to the recovery hook',
 'components/staff/manual-operational-workspace.tsx':'Enable recovery only for valid unlocked document work; refresh only after admission',
 'lib/auth/registered-customer.ts':'Fail closed with temporary unavailability instead of false session/role redirects',
 'lib/auth/super-admin.ts':'Correct independently reproduced temporary-outage redirects without changing permanent denials',
 'lib/backend/read-recovery.ts':'Explicit read-only two-attempt allowlist with bounded jitter',
 'lib/backend/rpc-failure.ts':'Safe precise failure categories; no payload or credential logging',
 'lib/order/analysis-admission.ts':'Service-only sequential durable admission of freshly authorized file identities; no uncertain mutation retry',
 'lib/order/use-analysis-dispatch-recovery.ts':'Serialize finite recovery attempts by submission/file-set/cycle and refresh only confirmed admission',
 'lib/staff/manual-operations.ts':'Narrow Manual read recovery and fresh protected missing-admission recovery',
 'services/file-analyzer/app/orchestrator.py':'Retry the same cached completion once only after proven transaction abort and worker checkpoint',
 'services/file-analyzer/app/supabase_gateway.py':'Two safe state-read attempts, precise failure classification and sanitized correlation',
}
script_purpose={
 'srpc-analysis-concurrency.py':'Guarded real SQL worker concurrency/fault proof; no broker or document throughput claim',
 'srpc-analyzer-test.Dockerfile':'QA-only cached pinned cross-service dependencies; application package/image unchanged',
 'srpc-closure-runtime.py':'Separate qualified local copy and cached synthetic-credential HTTP services; retained originals untouched',
 'srpc-committed-install.py':'Actual local atomic commit, failure rollback, observer assertions and CLI ledger compatibility',
 'srpc-database-tests.py':'Guarded serial rollback tests, exact baseline fixture and narrowly qualified fixture variants',
 'srpc-dispatch-comparison.py':'Bounded original/candidate dispatch SQL comparison with catalog preservation',
 'srpc-evidence-summary.py':'Reuse logs, exact failure identities/disposition, final hashes and per-path purpose; no tests rerun',
 'srpc-focused-closure.py':'Uncovered real stale/worker/quote/snapshot fences and low-load reporting attribution',
 'srpc-local-baseline.py':'Advance only the owned qualified clone with five immutable canonical tails and local ledger',
 'srpc-policy-bundle.py':'Prepare atomic immutable migration bundle and rollback verification; deterministic LF artifact',
 'srpc-qualify-restore.py':'Independent normalized security-catalog equality; importable without rerunning qualification',
 'srpc-request-comparison.mjs':'Pinned-source request counts and equivalent persisted outcomes; no network latency claim',
 'srpc-restore-local-qa.py':'Read-only source snapshot into new guarded disconnected target; no retained DB/volume replacement',
 'srpc-runtime-qa.mjs':'Retained historical browser harness; owner defers all future Browser QA until production deployment',
 'srpc-reporting-closure.py':'Single-policy measured report equivalence, guarded committed install, statement revocation and focused SQL worker/report overlap; no browser',
 'srpc-status-comparison.py':'Bounded original/candidate status SQL comparison; no hosted capacity claim',
}
def purpose(name):
    if name in runtime_purpose: return runtime_purpose[name]
    if name.startswith('scripts/'): return script_purpose[Path(name).name]
    if name.endswith('042_registered_customer_upload_context_read.test.sql'):
        return 'Retain all eight original semantic checks while inspecting the exact private predicate boundary'
    if name.endswith('302_srpc_analysis_admission_recovery.test.sql'):
        return 'Permanent real SQL admission, worker and independently frozen ten-predicate equivalence regression'
    if name.endswith('303_srpc_reporting_statement_authorization.test.sql'):
        return 'Permanent original/corrected nested reporting RLS and caller/claim/error equivalence; protected function and access metadata'
    if name.endswith(('.test.mjs','test_srpc_recovery.py')):
        return 'Focused executable regression for the associated recovery/auth/worker contract; permanent denials and original assertions retained'
    if name.startswith('supabase/migrations/'):
        if name.endswith('bound_super_admin_inventory_report_authorization.sql'):
            return 'One measured reporting inventory SELECT policy uses its existing STABLE role helper as a statement-local InitPlan; standalone after original atomic three'
        return 'Immutable local additive exact-predicate performance boundary; atomic bundle finalizes all ten as private STABLE invokers'
    assert name=='docs/architecture/system-wide-reliability-review.md',name
    return 'Single consolidated Architecture handoff with evidence, limits, gates and release dependencies'
for name in sorted(set(tracked+untracked)):
    path=ROOT/name
    if path.is_file():
        manifest.append({'file':name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
                         'scope_purpose':purpose(name),'scope_disposition':'Necessary local correction or verification; Architecture acceptance remains separate'})
record={'baseline':'8754d8ab181937ca14539afc7056ea3baabfd421',
 'database':{'files':len(candidate),'passing_files':sum(r['passed'] for r in candidate.values()),
  'assertions':sum(r.get('assertions',0) for r in candidate.values()),
  'passing_assertions':sum(r.get('passing',0) for r in candidate.values()),
  'failed_assertions':sum(len(r.get('failures',[])) for r in candidate.values()),
  'sql_error_files':sum(bool(r.get('exit_code')) for r in candidate.values()),
  'new_failure_files':new_files,'new_assertion_failures':new_assertions,
  'sql_error_differences':error_differences,
  'resolved_assertions':resolved_assertions,'failed_assertion_details':assertion_details,
  'failures':[r for r in candidate.values() if not r['passed']],
  'phase_rule':'final broad run, overridden only by affected post-STABLE, Test 042, previously guard-blocked opt-in and required-installer reruns'},
 'node':{'broad_counts':counts,'exact_failed_cases':failure_details,
  'baseline_subset_comparison':json.loads(read('application-baseline-comparison.json')),
  'additional_baseline_proof':['baseline-analysis-observation.txt','baseline-rpc-diagnostics.txt'],
  'latest_ui_recovery':'recovery-ui-final.txt: 75 passed, 0 failed'},
 'python':{'passed':568,'failed':2,'skipped':10,'baseline_failed_cases':[
  'tests/test_static_boundaries.py::test_gateway_rpc_allowlist_is_exact',
  'tests/test_static_boundaries.py::test_customer_frontend_never_renders_internal_uncertain_state']},
 'change_manifest':manifest}
worker_baseline={r['file']:r for r in json.loads(read('database-worker-qualified-baseline/results.json'))}
worker_candidate={r['file']:r for r in json.loads(read('database-worker-qualified-candidate/results.json'))}
worker_baseline.update({r['file']:r for r in json.loads(read('database-worker-complete-baseline/results.json'))})
worker_candidate.update({r['file']:r for r in json.loads(read('database-worker-complete-candidate/results.json'))})
record['qualified_worker_variants']={name:{'baseline':worker_baseline[name],'candidate':row}
                                    for name,row in worker_candidate.items()}
record['qualified_worker_variants']['evidence_rule']='Separate fixture variants; never replace original-test failures in broad totals'
dispatch_baseline={r['file']:r for r in json.loads(read('database-dispatch-removal-baseline/results.json'))}
dispatch_candidate={r['file']:r for r in json.loads(read('database-dispatch-removal-candidate/results.json'))}
record['qualified_dispatch_removal_variants']={name:{'baseline':dispatch_baseline[name],'candidate':row}
                                            for name,row in dispatch_candidate.items()}
# Disposition does not convert a baseline failure into a pass. Related failures
# remain explicit even when newer focused contracts supply overlapping proof.
qualified={43:'43-assertion qualified non-operator staging-security variant',270:'24-assertion qualified worker variant',271:'3-assertion qualified worker variant',
           273:'82-assertion qualified dispatch variant',301:'15-assertion qualified removal variant'}
related={38,42,43,45,47,48,58,59,61,64,66,67,71,162,163,166,169,172,174,186,205,209,211,212,213,217,226,227,231,246,266}
dispositions=[]
for name,row in candidate.items():
    if row['passed']: continue
    number=int(name.split('_',1)[0])
    if number in qualified:
        gate='Qualified variant passes; original fixture remains failed in broad totals'
        evidence=qualified[number]
    elif number in {185,222}:
        gate='Direct reporting contract reviewed: frozen historical metadata/fixture expectations retained; current result and authorization proof passes separately'
        evidence='Full report equality across three populated scopes, exact unchanged report/helper and catalog metadata, Test 303 58/58, real concurrent revocation; original assertions not relabeled'
    elif number in {58,66,67,174}:
        gate='Related catalog/prior-contract assertion; current catalog/security evidence covers changed RLS boundary'
        evidence='Exact baseline diagnostics plus ten-policy equivalence, private ACL and 43-table catalog proof'
    elif number in related or any(word in name for word in ('analysis','dispatch','worker','lease','security','rls','privilege','removal','retention','auth')):
        gate='Related historical contract: unresolved fixture/assertion disposition; not independently cleared by baseline equality'
        evidence='Exact baseline comparison; newer worker/removal/admission tests overlap but do not replace every assertion'
    else:
        gate='Outside modified execution contracts: retained baseline failure for Architecture disposition'
        evidence='Exact baseline failure/cause comparison; unchanged module source; no historical cleanup'
    dispositions.append({'file':name,'disposition':gate,'evidence':evidence,
                         'original_failures':row.get('failures',[]),'original_error':row.get('error')})
record['baseline_failure_dispositions']=dispositions
staging_baseline=json.loads(read('database-staging-final-baseline/results.json'))[0]
staging_candidate=json.loads(read('database-staging-final-candidate/results.json'))[0]
record['qualified_staging_variant']={'baseline':staging_baseline,'candidate':staging_candidate,
    'original_43_assertions_preserved':True,'original_inactive_second_branch_preserved':True}
record['focused_closure']={name:json.loads(read('closure/'+name+'.json')) for name in
                          ('committed-install','statement-snapshot','recovery-fences','reporting-probes','reporting-plan',
                           'reporting-function-profile','exact-ledger-version-set','resume-catalog','tool-checks',
                           'build-runtime','service-bus-read-only','azure-artifacts-read-only',
                           'vercel-artifact-read-only','baseline-runtime-capabilities')}
record['focused_closure']['browser']=json.loads(read('closure/browser/results.json'))
record['focused_closure']['browser_evidence_limits']={
    'earlier_actual_render':'closure/browser/results-managed-readiness-disabled.json',
    'managed_upload':'Correctly rejected while copied coordinator readiness flags remain false',
    'invalidated_stale_document':'closure/browser/results-legacy-invalid-stale-document.json',
    'final_attempt':'Actual Auth passed; local production server readiness failed before browser interaction',
    'broker_verified':False,'two_sequential_validated_files_verified':False,
    'preserved_successful_benchmarks_and_regressions':True}
record['owner_revised_acceptance_policy']={
    'human_and_browser_qa':'Deferred until after authorized production deployment; not passed',
    'deferred_browser_qa_independently_blocks_release':False,
    'local_next_browser_readiness_investigation':'Discontinued',
    'git_or_hosted_mutations_authorized':False}
record['reporting_correction']={name:json.loads(read('closure/reporting-correction/'+name+'.json'))
    for name in ('comparison','installation','revocation','mixed','single-profile','ledger-final','final-catalog-equivalence','final-state')}
test303=read('closure/reporting-correction/test303-final.txt')
assert not re.search(r'^not ok ',test303,re.M)
assert len(re.findall(r'^ok \d+',test303,re.M))==58 and '1..58' in test303
record['reporting_correction']['permanent_test303']={'assertions':58,'passed':58,
    'log':'closure/reporting-correction/test303-final.txt','separate_from_retained_broad_totals':True}
record['backend_validation']=json.loads(read('closure/backend-validation.json'))
record['active_artifact_source_verification']={name:json.loads(read('closure/'+name+'.json')) for name in
    ('azure-active-source-verification','azure-validator-source-verification','azure-api-active-revisions-read-only',
     'ca-swiftpress-afa-gen-wp-stg-active-read-only','ca-swiftpress-validator-stg-active-read-only',
     'ca-swiftpress-afa-int-stg-active-read-only','ca-swiftpress-afa-gen-stg-active-read-only',
     'azure-protected-runtime-contract-read-only')}
(OUT/'verification-manifest.json').write_text(json.dumps(record,indent=2),encoding='utf-8')
print(json.dumps({'database':{k:v for k,v in record['database'].items() if k not in ('failures','failed_assertion_details')},
                  'node':counts,'changed_files':len(manifest),
                  'qualified_worker_assertions':sum(r['assertions'] for r in worker_candidate.values()),
                  'qualified_worker_all_pass':all(r['passed'] for r in worker_candidate.values())},indent=2))
