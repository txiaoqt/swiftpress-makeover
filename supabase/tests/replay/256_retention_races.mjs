/** Two real PostgreSQL sessions. No Storage request and no deletion activation.
 * Holds the existing submission lock across a real synthetic draft deadline;
 * proves writer/order admission waits, then refuses after expiration.
 * Existing physical-test ambiguity and claim evidence must remain unchanged.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { spawn } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { verify,sql,db } from './256_local_environment.mjs'
verify()
const q=v=>"'"+String(v).replaceAll("'","''")+"'"
const service=s=>sql(`SET request.jwt.claims='{"role":"service_role"}'; ${s}`)
const owner=s=>service(`BEGIN; GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
 SET LOCAL ROLE swiftpress_function_owner; ${s} RESET ROLE; REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres; COMMIT;`)
const identities=JSON.parse(service("SELECT jsonb_build_object('branch',(SELECT id FROM public.branches WHERE name='Retention physical fixture'),'customer',(SELECT id FROM public.profiles WHERE full_name='Synthetic physical test'));"))
assert.ok(identities.branch && identities.customer)
const digest=()=>owner(`SELECT jsonb_build_object('claims',(SELECT md5(jsonb_agg(to_jsonb(o) ORDER BY path)::text) FROM swiftpress_file_retention.objects o WHERE claim_id IS NOT NULL),
 'executions',(SELECT md5(jsonb_agg(to_jsonb(e) ORDER BY id)::text) FROM swiftpress_abandoned_drafts.executions e));`)
const before=digest()
assert.equal(owner('SELECT deletion_enabled FROM swiftpress_file_retention.control;'),'f')
function session(input,onOutput=()=>{}){
 const child=spawn('docker',['exec','-i',db,'psql','-U','postgres','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-v','VERBOSITY=verbose','-f','-'],{stdio:['pipe','pipe','pipe']})
 let stdout='',stderr=''
 child.stdout.on('data',b=>{stdout+=b;onOutput(stdout)})
 child.stderr.on('data',b=>{stderr+=b})
 child.stdin.end(input)
 return new Promise((resolve,reject)=>{child.on('error',reject);child.on('close',code=>resolve({code,stdout,stderr}))})
}
const prefix="SET request.jwt.claims='{\"role\":\"service_role\"}'; SET lock_timeout='2s'; "
const results=[]
try{
 owner(`UPDATE swiftpress_file_retention.control SET maintenance_enabled=true WHERE singleton;
 UPDATE swiftpress_abandoned_drafts.coordinator SET writer_boundary_enabled=true,identity_mapping_ready=true,lifecycle_enabled=true;`)
 for(const kind of ['writer','order']){
  const sid=randomUUID(),attempt=randomUUID(),generation=randomUUID(),slot=randomUUID()
  service(`INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,created_at)
   VALUES(${q(sid)},${q(identities.branch)},${q(identities.customer)},'photo_print','registered',clock_timestamp()-interval '24 hours'+interval '12 seconds');`)
  if(kind==='writer')owner(`INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,slot_generation,writer_generation,writer_phase)
   VALUES(${q(attempt)},${q(sid)},1,'order-files',${q(`registered/${identities.customer}/${sid}/1/${attempt}`)},'registered_direct',true,sha256('synthetic'),${q(slot)},${q(generation)},'receiving');
   INSERT INTO swiftpress_abandoned_drafts.slots(submission_id,file_sequence,generation) VALUES(${q(sid)},1,${q(slot)});`)
  const admission=kind==='writer'?`SELECT public.start_managed_draft_storage_write(${q(attempt)},${q(generation)});`:
   `INSERT INTO public.orders(order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,confirmed_at)
    VALUES(${q('SYNTHETIC-RACE-'+sid)},${q(sid)},${q(identities.branch)},${q(identities.customer)},'photo_print','registered','confirmed','standard',1,'{}','Synthetic',clock_timestamp());`
  let contender,started=false
  const holder=session(`${prefix} BEGIN; SELECT id FROM public.order_submissions WHERE id=${q(sid)} FOR UPDATE;\n\\echo RETENTION_LOCKED\nSELECT pg_sleep(15); SELECT public.coordinate_file_retention(10); COMMIT;`,out=>{
   if(!started && out.includes('RETENTION_LOCKED')){started=true;contender=session(prefix+admission)}
  })
  const held=await holder
  assert.equal(held.code,0,held.stderr);assert.equal(started,true)
  const waiting=await contender
  assert.notEqual(waiting.code,0,'Concurrent admission must not pass the held submission lock')
  assert.match(waiting.stderr,/55P03/,'Expected the real database lock timeout')
  assert.equal(service(`SELECT status FROM public.order_submissions WHERE id=${q(sid)};`),'expired')
  const retried=await session(prefix+admission)
  assert.notEqual(retried.code,0)
  assert.match(retried.stderr,/55000/)
  assert.match(retried.stderr,/This order setup has expired/)
  if(kind==='writer')assert.equal(owner(`SELECT writer_phase FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=${q(attempt)};`),'receiving')
  else assert.equal(service(`SELECT count(*) FROM public.orders WHERE submission_id=${q(sid)};`),'0')
  results.push({kind,heldLockRefusal:'55P03',postExpiryRefusal:'55000',passed:true});console.log('PASS concurrent '+kind+' admission versus expiration')
 }
 assert.equal(digest(),before,'Prior deletion/ambiguity evidence changed')
}finally{
 owner(`UPDATE swiftpress_file_retention.control SET maintenance_enabled=false,deletion_enabled=false WHERE singleton;
 UPDATE swiftpress_abandoned_drafts.coordinator SET writer_boundary_enabled=false,identity_mapping_ready=false,lifecycle_enabled=false;`)
}
writeFileSync(new URL('../../operations/file-retention-package1/concurrency-result.json',import.meta.url),JSON.stringify({realSessions:true,
 noStorageRequests:true,priorAmbiguityPreserved:true,localDestructiveControlsDisabled:true,results},null,2)+'\n')
