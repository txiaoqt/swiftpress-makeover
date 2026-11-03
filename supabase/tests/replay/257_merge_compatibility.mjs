/** Rollback-only baseline/delta tests on the complete source-replayed target. */
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync,readdirSync} from 'node:fs'
import {isAbsolute} from 'node:path'
import {verify,sql,replayPlan,evidencePath,writeEvidence} from './257_merge_environment.mjs'
verify()
if(process.argv[2]==='--guards')runGuardTests()
else if(process.argv[2]==='--guards-remaining')runGuardTests(true)
else if(process.argv[2]==='--release-tests')runReleaseTests()
else {
const selected=process.argv[2],delta=process.argv.includes('--retention')
const fixture=process.argv.includes('--current-fixture')
const files={239:'239_managed_receipt_versions_and_reconciliation_readiness.test.sql',243:'243_exclusive_legacy_writer_boundary.test.sql',256:'256_trusted_file_retention.test.sql',257:'257_manual_absolute_expiration.test.sql',manual:'../../../mr09-drafts/database/manual-operational.test.sql.draft'}
assert.ok(Object.hasOwn(files,selected))
assert.equal(replayPlan('baseline').length,281)
const strip=(s,end)=>s.replace(/^BEGIN;\s*$/m,'').replace(end==='ROLLBACK'?/^ROLLBACK;\s*$/m:/^COMMIT;\s*$/m,'')
const snapshot=()=>sql(`SELECT jsonb_build_object('profiles',(SELECT count(*) FROM public.profiles),'submissions',(SELECT count(*) FROM public.order_submissions),
 'orders',(SELECT count(*) FROM public.orders),'storage',(SELECT count(*) FROM storage.objects),'retention',to_regnamespace('swiftpress_file_retention') IS NOT NULL,
 'memberships',(SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m));`)
const before=snapshot();assert.equal(JSON.parse(before).retention,false)
const migrations=delta?['20261201160000_trusted_file_retention.sql','20261201161000_manual_absolute_deadline_authority.sql'].map(p=>strip(readFileSync(new URL('../../migrations/'+p,import.meta.url),'utf8'),'COMMIT')).join('\n'):''
let test=readFileSync(new URL('../database/'+files[selected],import.meta.url),'utf8')
if(fixture){
 assert.equal(selected,'243')
 const manual=readFileSync(new URL('../database/257_manual_absolute_expiration.test.sql',import.meta.url),'utf8')
 const onboarding=manual.slice(manual.indexOf('-- Establish a real synthetic'),manual.indexOf('CREATE TEMP TABLE manual257_ids'))
 const branchInsert="INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000243001','CP243 isolated','Synthetic',true);"
 assert.ok(test.includes(branchInsert))
 test=test.replace(branchInsert,()=>onboarding+"SELECT set_config('swiftpress_test.cp243_branch',(SELECT branch::text FROM retention257_branch),true);")
  .replaceAll("'00000000-0000-4000-8000-000000243001'","current_setting('swiftpress_test.cp243_branch')::uuid")
}
// Fixtures insert synthetic financial rows as postgres. Production mutations
// instead invoke the protected owner. These four test-only EXECUTEs roll back.
const financialFixture=['256','257'].includes(selected)?`GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
 SET LOCAL ROLE swiftpress_registered_order_owner;
 GRANT EXECUTE ON FUNCTION public.swiftpress_installment_centavos(numeric,text,text),public.swiftpress_bulk_eligible(public.order_type,text,integer),public.swiftpress_is_service_role_request(),public.swiftpress_order_financially_clear(uuid) TO postgres;
 RESET ROLE; REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;`:''
let output,error=null
try{output=sql(`BEGIN; SET LOCAL swiftpress.cp03a_isolated_tests='on'; SET LOCAL swiftpress.verification_exclusive='mr09_operational'; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
 ${migrations}\n${financialFixture}\n${strip(test,'ROLLBACK')}\nROLLBACK;`)}catch(e){error=e.message;console.error(error)}finally{assert.equal(snapshot(),before,'Rollback or role restoration failed')}
const tap=(output??'').split(/\r?\n/).filter(s=>/^(ok \d+|not ok|#|1\.\.)/.test(s))
console.log(tap.join('\n'))
const passed=tap.filter(s=>s.startsWith('ok ')).length,failed=tap.filter(s=>s.startsWith('not ok')).length
const result={selected,retentionDelta:delta,passed,failed,error,rollbackVerified:true,fixtureAdaptation:fixture?'Replace obsolete direct branch INSERT with current authoritative onboarding; same seven branch references and all assertions unchanged':null,financialFixtureOnlyInstallerExecute:!!financialFixture,completeBaselineSourceApplications:281}
writeFileSync(evidencePath(`merge-test-${selected}-${delta?'retention':'baseline'}${fixture?'-current-fixture':''}.json`),JSON.stringify(result,null,2)+'\n')
assert.equal(error,null,'SQL aborted; recorded baseline/delta evidence')
assert.ok(tap.includes(`1..${passed+failed}`),'Incomplete TAP');assert.equal(failed,0)

}

function runReleaseTests(){
 const results=[]
 const financialFixture=`GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
 SET LOCAL ROLE swiftpress_registered_order_owner;
 GRANT EXECUTE ON FUNCTION public.swiftpress_installment_centavos(numeric,text,text),public.swiftpress_bulk_eligible(public.order_type,text,integer),public.swiftpress_is_service_role_request(),public.swiftpress_order_financially_clear(uuid) TO postgres;
 RESET ROLE; REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;`
 const snapshot=()=>sql("SELECT jsonb_build_object('members',(SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m),'profiles',(SELECT count(*) FROM public.profiles),'analyses',(SELECT count(*) FROM public.file_analyses),'controls',(SELECT to_jsonb(c) FROM swiftpress_file_retention.control c));")
 assert.equal(sql('SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control;'),'t')
 for(let id=256;id<=266;id++){
  const folder=new URL('../database/',import.meta.url),file=readdirSync(folder).find(p=>p.startsWith(id+'_'))
  assert.ok(file)
  const body=readFileSync(new URL(file,folder),'utf8').replace(/^BEGIN;\s*$/m,'').replace(/^ROLLBACK;\s*$/m,'')
  const before=snapshot();let output='',error=null
  try{output=sql(`BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions; SET LOCAL search_path=extensions,public,pg_catalog;
   SET LOCAL swiftpress.cp03a_isolated_tests='on'; SET LOCAL swiftpress.verification_exclusive='mr09_operational';
   ${financialFixture}\n${body}\nROLLBACK;`)}catch(e){error=e.message}
  assert.equal(snapshot(),before,'Test rollback failed')
  const tap=output.split(/\r?\n/).filter(s=>/^(ok \d+|not ok|#|1\.\.)/.test(s))
  const passed=tap.filter(s=>s.startsWith('ok ')).length,failed=tap.filter(s=>s.startsWith('not ok')).length
  results.push({file,passed,failed,error,tap,rollbackVerified:true});writeEvidence('release-database-tests.json',results)
  console.log(id,{passed,failed,error})
  assert.equal(error,null);assert.equal(failed,0);assert.ok(tap.includes('1..'+passed),'Incomplete TAP')
 }
}
function runGuardTests(resumeOnly=false){
 const results=[]
 const fk='ALTER TABLE public.file_analyses DROP CONSTRAINT file_analyses_file_fkey; ALTER TABLE public.file_analyses ADD CONSTRAINT file_analyses_file_fkey FOREIGN KEY (file_id) REFERENCES public.order_files(id) ON DELETE RESTRICT;'
 const groups=[{id:'165100',target:'consolidated_pre165100',file:'20261201165100_retention_cancellation_worker_retirement.sql',message:'Cancellation retirement predecessor requires review',negative:[
  ['FK delete action',fk.replace('ON DELETE RESTRICT','ON DELETE CASCADE')],
  ['FK update action',fk.replace('ON DELETE RESTRICT','ON DELETE RESTRICT ON UPDATE CASCADE')],
  ['FK endpoint',fk.replace('REFERENCES public.order_files(id)','REFERENCES public.order_submissions(id)')],
  ['FK deferrability','ALTER TABLE public.file_analyses ALTER CONSTRAINT file_analyses_file_fkey DEFERRABLE INITIALLY DEFERRED;'],
  ['FK constraint name','ALTER TABLE public.file_analyses RENAME CONSTRAINT file_analyses_file_fkey TO synthetic_fk_drift;'],
  ['Internal trigger enablement',"DO $$ DECLARE n name; BEGIN SELECT tgname INTO n FROM pg_trigger WHERE tgrelid='public.file_analyses'::regclass AND tgisinternal ORDER BY tgname LIMIT 1; EXECUTE format('ALTER TABLE public.file_analyses DISABLE TRIGGER %I',n); END $$;"],
  ['User trigger name','ALTER TRIGGER cp03a_abandoned_analysis_guard ON public.file_analyses RENAME TO synthetic_user_trigger_drift;'],
  ['User trigger RI-looking name','ALTER TRIGGER cp03a_abandoned_analysis_guard ON public.file_analyses RENAME TO "RI_ConstraintTrigger_a_999999999";'],
  ['Function authorization','ALTER FUNCTION public.cp03a_guard_abandoned_submission() SECURITY INVOKER;'],
  ['Function owner','ALTER FUNCTION public.cp03a_guard_abandoned_submission() OWNER TO supabase_admin;'],
  ['Function body',"DO $$ DECLARE d text; BEGIN SELECT pg_get_functiondef('public.cp03a_guard_abandoned_submission()'::regprocedure) INTO d; EXECUTE replace(d,'DECLARE v_id uuid;','DECLARE v_id uuid; -- synthetic drift'); END $$;"],
  ['Relation owner','ALTER TABLE public.file_analyses OWNER TO supabase_admin;'],
  ['Table privilege','GRANT SELECT ON public.file_analyses TO anon;'],
  ['Role authorization','ALTER ROLE swiftpress_function_owner INHERIT;'],
  ['RLS','ALTER TABLE public.file_analyses DISABLE ROW LEVEL SECURITY;'],
  ['Public schema authority','GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;'],
  ['Cleanup gate','UPDATE swiftpress_file_retention.control SET deletion_enabled=true;'],
 ],positive:[['Equivalent regenerated internal FK names',fk]]},
 {id:'165200',target:'consolidated_pre165200',file:'20261201165200_retention_legacy_removal_quarantine.sql',message:'Legacy removal predecessor requires review',negative:[
  ...['SELECT','INSERT','UPDATE','DELETE'].map(p=>['Guest sessions extra '+p,`GRANT ${p} ON public.guest_sessions TO service_role;`]),
  ['Guest sessions lost Dxtm privilege','REVOKE TRUNCATE ON public.guest_sessions FROM service_role;'],
  ['Guest sessions grant option','GRANT TRUNCATE ON public.guest_sessions TO service_role WITH GRANT OPTION;'],
  ['Guest sessions owner','ALTER TABLE public.guest_sessions OWNER TO supabase_admin;'],
  ['Guest sessions RLS',`ALTER TABLE public.guest_sessions ENABLE ROW LEVEL SECURITY;
    DO $$ BEGIN
      IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.guest_sessions'::regclass) THEN
        RAISE EXCEPTION 'Guest sessions RLS drift mutation did not enable RLS';
      END IF;
    END $$;`],
  ['Column privilege','GRANT UPDATE(created_at) ON public.order_submissions TO anon;'],
  ['Policy',"DO $$ DECLARE n name; BEGIN SELECT polname INTO n FROM pg_policy WHERE polrelid='public.guest_sessions'::regclass ORDER BY polname LIMIT 1; EXECUTE format('DROP POLICY %I ON public.guest_sessions',n); END $$;"],
  ['Function grant','GRANT EXECUTE ON FUNCTION public.claim_guest_abandoned_file_cleanup(integer) TO anon;'],
  ['Function owner','ALTER FUNCTION public.claim_guest_abandoned_file_cleanup(integer) OWNER TO supabase_admin;'],
  ['Function authorization','ALTER FUNCTION public.claim_guest_abandoned_file_cleanup(integer) SECURITY INVOKER;'],
  ['Role authorization','ALTER ROLE swiftpress_file_removal_owner INHERIT;'],
  ['Public schema authority','GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;'],
  ['Cleanup gate','UPDATE swiftpress_file_retention.control SET deletion_enabled=true;'],
 ],positive:[]}]
 // A narrowly scoped continuation of the previously verified 26 checks.
 // Require exact preserved evidence: a flag alone must never silently skip tests.
 let completed=[]
 if(resumeOnly){
  const checkpoint=process.env.SWIFTPRESS_GUARD_COMPLETED_EVIDENCE
  assert.ok(checkpoint && isAbsolute(checkpoint),'Absolute path to preserved 26-check evidence required')
  const expected=[
   ...groups[0].negative.map(([name])=>({migration:'165100',name,rejected:true,rollbackVerified:true})),
   ...groups[0].positive.map(([name])=>({migration:'165100',name,acceptedEquivalent:true,rollbackVerified:true})),
   {migration:'165100',name:'Installed migration reapplication',rejected:true},
   ...groups[1].negative.slice(0,7).map(([name])=>({migration:'165200',name,rejected:true,rollbackVerified:true}))
  ]
  assert.equal(expected.length,26,'Unexpected prior security case inventory')
  const saved=JSON.parse(readFileSync(checkpoint,'utf8'))
  assert.deepEqual(saved,expected,'Security checkpoint does not match the 26 recorded completed tests')
  completed=saved
 }
 const evidenceName=resumeOnly?'strict-guard-tests-remaining.json':'strict-guard-tests.json'
 for(const g of groups){
  if(resumeOnly && g.id!=='165200')continue
  const source=readFileSync(new URL('../../migrations/'+g.file,import.meta.url),'utf8')
  const prefix=source.slice(0,source.indexOf('END $g$;')+'END $g$;'.length).replace(/^BEGIN;/m,'')
  assert.ok(prefix.includes(g.message))
  const digest=source.split('OR md5(')[1].split("<>'")[0]
  const expected=source.match(/::text\)<>'([a-f0-9]{32})'/)[1]
  const fingerprint=()=>sql('SET search_path=pg_catalog; SELECT md5('+digest+';','postgres',g.target)
  const before=fingerprint()
  assert.equal(before,expected,'Wrong predecessor fixture stage')
  assert.equal(sql('SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control;','postgres',g.target),'t')
  if(g.id==='165200'){
   assert.equal(sql("SELECT relrowsecurity FROM pg_class WHERE oid='public.guest_sessions'::regclass;",'postgres',g.target),'f','Trusted guest_sessions RLS baseline changed')
  }
  const negativeCases=resumeOnly?g.negative.slice(7):g.negative
  for(const [name,mutation] of negativeCases){
   let error=''
   try{sql('BEGIN;'+mutation+'SET LOCAL ROLE postgres;'+prefix+'ROLLBACK;','supabase_admin',g.target)}catch(e){error=e.message}
   assert.ok(error.includes(g.message),name+': must reject at predecessor guard; '+error)
   assert.equal(fingerprint(),before,'Mutation rollback failed')
   results.push({migration:g.id,name,rejected:true,rollbackVerified:true});writeEvidence(evidenceName,results)
  }
  for(const [name,mutation] of g.positive){
   sql('BEGIN;'+mutation+'SET LOCAL ROLE postgres;'+prefix+'ROLLBACK;','supabase_admin',g.target)
   assert.equal(fingerprint(),before);results.push({migration:g.id,name,acceptedEquivalent:true,rollbackVerified:true});writeEvidence(evidenceName,results)
  }
  assert.throws(()=>sql(source),new RegExp(g.message),'Already installed migration must reject reapplication')
  results.push({migration:g.id,name:'Installed migration reapplication',rejected:true});writeEvidence(evidenceName,results)
 }
 if(resumeOnly){
  assert.equal(results.length,10,'Expected exactly ten remaining security checks')
  writeEvidence('strict-guard-tests-verified-combined.json',[...completed,...results])
 }
 console.log('Strict predecessor tests:',results.length,'passed',resumeOnly?'(remaining only)':'(complete)')
}
