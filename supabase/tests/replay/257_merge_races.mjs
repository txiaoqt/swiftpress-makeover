/** Real parent-lock races against the final coordinator and Manual authority.
 * Owned isolated baseline only; synthetic rows, no provider or Storage requests.
 * One-shot fixture, preserves every previous proof database.
 */
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync} from 'node:fs'
import {randomUUID} from 'node:crypto'
import {spawn} from 'node:child_process'
import {verify,sql,db} from './257_merge_environment.mjs'
verify()
assert.equal(sql("SELECT to_regnamespace('swiftpress_file_retention') IS NULL;"),'t')
for(const name of ['20261201160000_trusted_file_retention.sql','20261201161000_manual_absolute_deadline_authority.sql'])
 sql(readFileSync(new URL('../../migrations/'+name,import.meta.url),'utf8'))
const manual=readFileSync(new URL('../database/257_manual_absolute_expiration.test.sql',import.meta.url),'utf8')
sql('BEGIN;'+manual.slice(manual.indexOf('-- Establish a real synthetic'),manual.indexOf('CREATE TEMP TABLE manual257_ids'))+'COMMIT;')
const branch=sql("SELECT id FROM public.branches WHERE name='Retention 257 synthetic';")
assert.match(branch,/^[a-f0-9-]{36}$/)
const q=s=>"'"+String(s).replaceAll("'","''")+"'"
const service=s=>sql(`SET request.jwt.claims='{"role":"service_role"}'; ${s}`)
const owner=s=>service(`BEGIN; GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
 SET LOCAL ROLE swiftpress_function_owner; ${s} RESET ROLE; REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres; COMMIT;`)
const claims=JSON.stringify({role:'authenticated',sub:'00000000-0000-4000-8000-000000257013',session_id:'00000000-0000-4000-8000-000000257212',app_metadata:{swiftpress_staff_invitation_generation:'00000000-0000-4000-8000-000000257112'}})
function session(input,onOutput=()=>{}){
 const child=spawn('docker',['exec','-i',db,'psql','-U','postgres','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-v','VERBOSITY=verbose','-f','-'],{stdio:['pipe','pipe','pipe']})
 let stdout='',stderr='';child.stdout.on('data',b=>{stdout+=b;onOutput(stdout)});child.stderr.on('data',b=>stderr+=b);child.stdin.end(input)
 return new Promise((resolve,reject)=>{child.on('error',reject);child.on('close',code=>resolve({code,stdout,stderr}))})
}
const results=[]
try{
 owner('UPDATE swiftpress_file_retention.control SET maintenance_enabled=true; UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true;')
 for(const kind of ['manual_writer','manual_order','registered_writer','registered_order']){
  const sid=randomUUID(),attempt=randomUUID(),generation=randomUUID(),slot=randomUUID(),isManual=kind.startsWith('manual')
  if(isManual)sql(`BEGIN; SET LOCAL request.jwt.claims=${q(claims)};
   GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
   GRANT INSERT(created_at) ON public.order_submissions TO swiftpress_registered_order_owner; SET LOCAL ROLE swiftpress_registered_order_owner;
   INSERT INTO public.order_submissions(id,branch_id,service_code,order_type,origin,initiating_branch_admin_id,creation_request_id,branch_locked_at,created_at)
   VALUES(${q(sid)},${q(branch)},'photo_print','walk_in','staff_initiated','00000000-0000-4000-8000-000000257013',gen_random_uuid(),clock_timestamp(),clock_timestamp()-interval '24 hours'+interval '12 seconds');
   RESET ROLE; REVOKE INSERT(created_at) ON public.order_submissions FROM swiftpress_registered_order_owner; REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres; COMMIT;`)
  else service(`INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,created_at)
   VALUES(${q(sid)},${q(branch)},'00000000-0000-4000-8000-000000257010','photo_print','registered',clock_timestamp()-interval '24 hours'+interval '12 seconds');`)
  if(kind.endsWith('writer'))owner(`INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,slot_generation,writer_generation,writer_phase)
   VALUES(${q(attempt)},${q(sid)},1,'order-files',${q(`${isManual?'manual/'+branch:'registered/00000000-0000-4000-8000-000000257010'}/${sid}/1/${attempt}`)},'registered_direct',true,sha256('synthetic'),${q(slot)},${q(generation)},'receiving');
   INSERT INTO swiftpress_abandoned_drafts.slots(submission_id,file_sequence,generation) VALUES(${q(sid)},1,${q(slot)});`)
  const admission=kind.endsWith('writer')?`SELECT public.start_managed_draft_storage_write(${q(attempt)},${q(generation)});`:
   `INSERT INTO public.orders(order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,confirmed_at)
    VALUES(${q('SYNTHETIC-MERGE-RACE-'+sid)},${q(sid)},${q(branch)},${isManual?'NULL':"'00000000-0000-4000-8000-000000257010'"},'photo_print',${q(isManual?'walk_in':'registered')},'confirmed','standard',1,'{}','Synthetic',clock_timestamp());`
  const prefix="SET request.jwt.claims='{\"role\":\"service_role\"}'; SET lock_timeout='2s'; "
  let started=false,contender
  const holder=session(`${prefix}BEGIN; SELECT id FROM public.order_submissions WHERE id=${q(sid)} FOR UPDATE;\n\\echo LOCKED\nSELECT pg_sleep(15); SELECT public.coordinate_file_retention(10); COMMIT;`,out=>{
   if(!started&&out.includes('LOCKED')){started=true;contender=session(prefix+admission)}
  })
  const held=await holder;assert.equal(held.code,0,held.stderr);assert.ok(started)
  const other=await contender;assert.notEqual(other.code,0);assert.match(other.stderr,/55P03/)
  assert.equal(service(`SELECT status FROM public.order_submissions WHERE id=${q(sid)};`),'expired')
  const retry=await session(prefix+admission);assert.notEqual(retry.code,0);assert.match(retry.stderr,/55000/)
  if(kind.endsWith('writer'))assert.equal(owner(`SELECT writer_phase FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=${q(attempt)};`),isManual?'no_write':'receiving')
  else assert.equal(service(`SELECT count(*) FROM public.orders WHERE submission_id=${q(sid)};`),'0')
  results.push({kind,heldLockRefusal:'55P03',postExpiryRefusal:'55000',passed:true});console.log(kind+' passed')
 }
}finally{
 owner('UPDATE swiftpress_file_retention.control SET maintenance_enabled=false,deletion_enabled=false; UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=false,identity_mapping_ready=false,writer_boundary_enabled=false;')
}
writeFileSync(new URL('../../operations/file-retention-package1/merge-concurrency-result.json',import.meta.url),JSON.stringify({baselineSourceApplications:281,retentionMigrations:2,realSessions:true,storageRequests:0,finalControlsDisabled:true,results},null,2)+'\n')
