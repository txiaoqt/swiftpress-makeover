// Exactly the four authorized worker cases. Real LOCAL PostgreSQL authority;
// a deterministic Storage double reuses the prior qualified provider contract.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { randomUUID } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
if (process.env.CP03A_FOCUSED_LOCAL !== '1') throw Error('Explicit disposable LOCAL worker-test context required')
const container=process.env.SWIFTPRESS_TEST_DISPOSABLE_CONTAINER ?? 'swiftpress-cp03a-eventual-db'
const database=process.env.SWIFTPRESS_TEST_DISPOSABLE_DATABASE ?? 'cp03a_eventual'
const current=container==='swiftpress-reliability-regression-db-20261205' && database==='reliability_regression_20261205'
assert.ok(current || (container==='swiftpress-cp03a-eventual-db' && database==='cp03a_eventual'),'Refuse unapproved test target')
const metadata=JSON.parse(execFileSync('docker',['inspect',container],{encoding:'utf8'}))[0]
assert.equal(metadata.State.Running,true)
assert.equal(Object.keys(metadata.NetworkSettings.Ports ?? {}).filter(k=>metadata.NetworkSettings.Ports[k]).length,0,'No published test database port')
if(current)assert.equal(metadata.Config.Labels['swiftpress.task'],'reliability-correction')
const quote=v=>"'"+String(v).replaceAll("'","''")+"'"
function sql(query, service=false) {
 const prefix="SET client_min_messages='error'; SET request.jwt.claims='{"+'"role":"service_role"'+"}'; "+(service?'SET ROLE service_role; ':'')
 const value=execFileSync('docker',['exec','-i',container,'psql','-U','supabase_admin','-d',database,'-v','ON_ERROR_STOP=1','-qAt'],{
  input:prefix+query,encoding:'utf8',stdio:['pipe','pipe','pipe']}).trim()
 if(value==='t') return true
 if(value==='f') return false
 return value ? JSON.parse(value.split('\n').at(-1)) : null
}
const rpc=(name,args=[])=>sql(`SELECT public.${name}(${args.map(v=>typeof v==='boolean'?String(v):quote(v)).join(',')});`,true)
const ts=createRequire(import.meta.url)('typescript')
function load(file,deps={}) {
 const exports={}
 vm.runInNewContext(ts.transpileModule(readFileSync(new URL(file,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,
 {exports,require:n=>{assert.ok(Object.hasOwn(deps,n));return deps[n]}})
 return exports
}
const discovery=load('./abandoned-draft-storage-discovery.ts')
const old=load('./abandoned-draft-eventual-cleanup.ts',{'./abandoned-draft-storage-discovery':discovery})
const {executeEventualRetry}=load('./abandoned-draft-eventual-retry.ts',{'./abandoned-draft-storage-discovery':discovery,'./abandoned-draft-eventual-cleanup':old})
function fixture({participant=false,linked=false}={}) {
 const root=randomUUID(),sub=randomUUID(),customer=randomUUID(),branch=randomUUID(),object=randomUUID(),generation=randomUUID()
 const path=`registered/${customer}/${sub}/1/${root}`
 sql(`BEGIN;
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()+interval '1 day';
 INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
 UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true,
 writer_model_image_digest='sha256:'||repeat('b',64),writer_model_reference='SYNTHETIC-LOCAL-RETRY-TEST',writer_model_accepted=true,eligibility_enabled=true,deletion_enabled=true;
 INSERT INTO public.branches(id,name,address,is_active) VALUES(${quote(branch)},${quote('Synthetic focused '+root)},'Synthetic',true);
 INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES(${quote(customer)},'authenticated','authenticated',${quote(root+'@example.invalid')},'','{}','{}',now(),now());
 INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${quote(customer)},'Synthetic retry test','customer',true);
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES(${quote(sub)},${quote(branch)},${quote(customer)},'bw_print','registered','draft');
 INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,
 slot_generation,writer_generation,writer_phase,admission_closed_at,capability_resolved_at,storage_accepted_at,writer_closed_at,storage_object_id,storage_version,storage_model_digest)
 VALUES(${quote(root)},${quote(sub)},1,'order-files',${quote(path)},'registered_direct',true,sha256('synthetic'),${quote(generation)},gen_random_uuid(),
 'storage_accepted',now()-interval '3 minutes',now()-interval '3 minutes',now()-interval '2 minutes',now()-interval '1 minute',${quote(object)},'version-1','sha256:'||repeat('b',64));
 INSERT INTO storage.objects(id,bucket_id,name,version,metadata) VALUES(${quote(object)},'order-files',${quote(path)},'version-1','{"size":7,"mimetype":"application/pdf"}');
 ${participant?`INSERT INTO swiftpress_abandoned_drafts.participants(submission_id,participant_id,expires_at) VALUES(${quote(sub)},gen_random_uuid(),now()+interval '1 hour');`:''}
 ${linked?`INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 VALUES(${quote(root)},${quote(sub)},1,'registered','synthetic.pdf','application/pdf','pdf',7,'order-files',${quote(path)});`:''}
 -- Age only synthetic fixture metadata; never disable a dispatch/deletion guard.
 -- Restore the exact expiry trigger before the transaction commits or any RPC runs.
 ALTER TABLE public.order_submissions DISABLE TRIGGER retention_absolute_submission;
 UPDATE public.order_submissions SET created_at=now()-interval '25 hours',expires_at=now()-interval '1 hour' WHERE id=${quote(sub)};
 ALTER TABLE public.order_submissions ENABLE TRIGGER retention_absolute_submission;
 UPDATE swiftpress_abandoned_drafts.sessions SET disconnect_after=now()-interval '1 hour',abandoned_at=now()-interval '1 hour',cause='leave' WHERE submission_id=${quote(sub)};
 UPDATE public.order_submissions SET status='expired' WHERE id=${quote(sub)};

 COMMIT;`)
 const state=()=>sql(`SELECT jsonb_build_object('id',id,'version',version,'name',name,'bucketId',bucket_id,'size',(metadata->>'size')::int) FROM storage.objects WHERE bucket_id='order-files' AND name=${quote(path)};`)
 const due=()=>sql(`UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE file_id=${quote(root)};`)
 const history=()=>sql(`SELECT coalesce(jsonb_agg(jsonb_build_object('generation',generation,'outcome',outcome,'object_id',manifest->>'object_id','version',manifest->>'storage_version') ORDER BY generation),'[]') FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE attempt_id=${quote(root)};`)
 const discover=()=>{
  // Advance only the local fixture's scan clock. The real scan claim/commit
  // RPCs authorize the observed tuple and preserve prior first/history rows.
  sql("UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET phase='idle',next_start_at=clock_timestamp()-interval '1 second',retry_at=clock_timestamp()-interval '1 second',api_lease=NULL,api_lease_until=NULL;")
  const lease=rpc('claim_abandoned_storage_scan'),current=state()
  assert.equal(lease.state,'inventory')
  const objects=current?[{path,object_id:current.id,storage_version:current.version,bytes:current.size}]:[]
  assert.equal(sql(`SELECT public.commit_abandoned_storage_page(${quote(lease.run_id)},${quote(lease.lease_id)},NULL,NULL,${quote(path)},${quote(JSON.stringify(objects))}::jsonb);`,true),true)
 }
 let deletes=0
 const port={
  available:async()=>true,
  claim:async()=>rpc('claim_abandoned_operational_retry'),
  info:async()=>({data:state(),error:state()?null:{code:'NoSuchKey'}}),
  dispatch:async(c,deleting)=>rpc('dispatch_abandoned_operational_retry',[c.execution_id,c.claim_id,deleting]),
  remove:async c=>{
   deletes++
   const result=sql(`SET storage.allow_delete_query='true'; WITH removed AS(DELETE FROM storage.objects WHERE id=${quote(c.object_id)} AND version=${quote(c.storage_version)} AND bucket_id='order-files' AND name=${quote(path)} RETURNING *) SELECT coalesce(jsonb_agg(to_jsonb(removed)),'[]') FROM removed;`)
   return {outcome:result.length?'acknowledged':'identity_mismatch',response:{status:200,objects:result}}
  },
  absent:async()=>state()?null:{http_status:400,status:404,code:'NoSuchKey'},
  observe:async(c,outcome,evidence)=>{
   const result=sql(`SELECT public.finish_abandoned_operational_retry(${quote(c.execution_id)},${quote(c.claim_id)},${quote(outcome)},${quote(JSON.stringify(evidence))}::jsonb);`,true)
   return result.recorded && (!evidence.absent||result.completed)
  },
 }
 const run=()=>{assert.equal(sql("SELECT bool_and(tgenabled='O') FROM pg_trigger WHERE tgrelid='public.order_submissions'::regclass AND tgname='retention_absolute_submission';"),true);return executeEventualRetry(port,new AbortController().signal)}
 discover()
 return {root,sub,path,state,due,history,discover,port,run,deletes:()=>deletes}
}

test('lost DELETE response consumes authority and requires review without destructive replay',async()=>{
 for (const succeeded of [false,true]) {
  const f=fixture(),remove=f.port.remove
  f.port.remove=async c=>{if(succeeded)await remove(c);throw Error('DELETE acknowledgement lost')}
  assert.equal((await f.run()).status,'review')
  assert.equal(f.history()[0].outcome,'uncertain')
  assert.equal((await f.run()).status,'idle','same invocation period cannot retry early')
  f.due();f.port.remove=remove
  assert.equal((await f.run()).status,'idle','a consumed uncertain permit cannot be reissued by backoff')
  assert.equal(f.state()===null,succeeded)
  assert.deepEqual(f.history().map(x=>x.outcome),['uncertain'])
  assert.equal(f.deletes(),succeeded?1:0,'no second DELETE is sent')
 }
})
test('reappeared object cannot reuse an already dispatched writer deletion authority',async()=>{
 const f=fixture();assert.equal((await f.run()).status,'operationally_absent')
 const original=sql(`SELECT manifest FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=${quote(f.root)};`)
 const replacement=randomUUID()
 sql(`INSERT INTO storage.objects(id,bucket_id,name,version,metadata) VALUES(${quote(replacement)},'order-files',${quote(f.path)},'version-2','{"size":7,"mimetype":"application/pdf"}');`)
 f.discover();f.due()
 assert.equal((await f.run()).status,'idle')
 assert.deepEqual(f.history().map(x=>x.version),['version-1'])
 assert.equal(f.state().id,replacement)
 assert.deepEqual(sql(`SELECT manifest FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=${quote(f.root)};`),original)
 assert.equal(f.deletes(),1)
})
test('active participants and linked customer files are never deleted',async()=>{
 for(const options of [{participant:true},{linked:true}]) {
  const f=fixture(options)
  assert.equal((await f.run()).status,'idle')
  assert.ok(f.state());assert.equal(f.deletes(),0);assert.equal(f.history().length,0)
 }
})
test('concurrent execution and duplicate dispatch cannot issue uncontrolled DELETE requests',{timeout:30000},async()=>{
 const f=fixture(),remove=f.port.remove
 let release,entered,rejectEntered
 const waiting=new Promise((resolve,reject)=>{entered=resolve;rejectEntered=reject})
 f.port.remove=async c=>{
  assert.equal(await f.port.dispatch(c,true),false,'one permit cannot dispatch twice')
  entered();await new Promise(resolve=>{release=resolve});return remove(c)
 }
 const first=f.run();first.catch(rejectEntered);await waiting
 assert.equal((await f.run()).status,'idle')
 release();assert.equal((await first).status,'operationally_absent')
 assert.equal(f.deletes(),1);assert.equal(f.history().length,1)
})
