/** Real SQL -> production executor -> pinned local Storage -> backend proof.
 * Commits ONLY in the owned disposable canonical-prefix database. Synthetic
 * writer-model acceptance is a local fixture, never a production attestation.
 * Preserves final ambiguous evidence; never clears it or SQL-deletes Storage.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { readFileSync,writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
import { createClient } from '@supabase/supabase-js'
import { verify,sql,docker,storage,storageRequest as api } from './256_local_environment.mjs'
verify()
const resuming=process.argv[2]==='--resume'
assert.ok(process.argv.length===2 || resuming && process.argv.length===3)
if(!resuming)assert.equal(sql("SELECT to_regnamespace('swiftpress_file_retention') IS NULL;"),'t','Requires the pre-retention canonical-prefix fixture')
if(!resuming)assert.equal(sql('SELECT count(*) FROM public.orders;'),'0')
const quote=v=>"'"+String(v).replaceAll("'","''")+"'"
const service=s=>sql(`SET request.jwt.claims='{"role":"service_role"}'; ${s}`)
const owner=s=>service(`BEGIN; GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
 SET LOCAL ROLE swiftpress_function_owner; ${s} RESET ROLE; REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres; COMMIT;`)
// A harmless, inactive local job verifies cadence and command/active preservation.
sql('CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;')
sql(`BEGIN; DO $j$ DECLARE id bigint; BEGIN
 SELECT jobid INTO id FROM cron.job WHERE jobname='swiftpress-cp03a-coordinator';
 IF id IS NULL THEN id:=cron.schedule('swiftpress-cp03a-coordinator','*/15 * * * *','SELECT 1'); PERFORM cron.alter_job(id,active:=false); END IF;
 END $j$; COMMIT;`)
const jobBefore=JSON.parse(sql("SELECT jsonb_build_object('active',active,'command_hash',md5(command),'schedule',schedule) FROM cron.job WHERE jobname='swiftpress-cp03a-coordinator';"))
if(!resuming)sql(readFileSync(new URL('../../migrations/20261201160000_trusted_file_retention.sql',import.meta.url),'utf8'))
const jobAfter=JSON.parse(sql("SELECT jsonb_build_object('active',active,'command_hash',md5(command),'schedule',schedule) FROM cron.job WHERE jobname='swiftpress-cp03a-coordinator';"))
assert.equal(jobAfter.active,jobBefore.active);assert.equal(jobAfter.command_hash,jobBefore.command_hash);assert.equal(jobAfter.schedule,jobBefore.schedule)
assert.equal(jobAfter.active,false,'Physical proof must not activate the scheduler')
const ts=createRequire(import.meta.url)('typescript')
function load(name,deps={}){
 const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../../../lib/files/'+name,import.meta.url),'utf8'),
 {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,
 {exports,URL,TextDecoder,Uint8Array,Date,require:n=>{assert.ok(Object.hasOwn(deps,n));return deps[n]}});return exports
}
const discovery=load('abandoned-draft-storage-discovery.ts')
const {executeFileRetentionCleanup:execute}=load('file-retention-cleanup.ts',{'./abandoned-draft-storage-discovery':discovery})
const request=async(url,init={})=>{
 const prefix='https://retention.local.invalid/storage/v1';assert.ok(String(url).startsWith(prefix+'/'))
 let body=init.body
 if(typeof body==='string' && init.method==='DELETE')body=JSON.parse(body)
 const r=api(init.method??'GET',String(url).slice(prefix.length),body)
 return new Response(r.body,{status:r.status,headers:r.headers})
}
const removal=load('abandoned-draft-versioned-storage.ts').versionedStorageRemoval('https://retention.local.invalid','local-fixture',request)
const sdk=createClient('https://retention.local.invalid','local-fixture',{global:{fetch:request},auth:{persistSession:false,autoRefreshToken:false}})
const prior=resuming?JSON.parse(service("SELECT jsonb_build_object('branch',(SELECT id FROM public.branches WHERE name='Retention physical fixture'),'customer',(SELECT id FROM public.profiles WHERE full_name='Synthetic physical test'));")):null
const branch=prior?.branch??randomUUID(),customer=prior?.customer??randomUUID(),content='%PDF-1.4\nSynthetic SQL retention local test\n'
if(!resuming)service(`INSERT INTO public.branches(id,name,address,is_active) VALUES(${quote(branch)},'Retention physical fixture','Synthetic',true);
 UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day) WHERE id=${quote(branch)};
 INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data) VALUES(${quote(customer)},'authenticated','authenticated',${quote(customer+'@example.invalid')},'','{}','{}');
 INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${quote(customer)},'Synthetic physical test','customer',true);`)
if(!resuming)owner(`UPDATE swiftpress_abandoned_drafts.coordinator SET identity_mapping_ready=true,writer_model_accepted=true,
 writer_model_image_digest='sha256:'||repeat('b',64),writer_model_reference='SYNTHETIC-RETENTION-PHYSICAL-ONLY';
 UPDATE swiftpress_file_retention.control SET maintenance_enabled=true,deletion_enabled=true WHERE singleton;`)
function info(path){const r=api('GET','/object/info/authenticated/order-files/'+path);assert.equal(r.status,200);return JSON.parse(r.body)}
function backend(c){return docker(['exec','-i',storage,'node','-e',"const c=JSON.parse(require('fs').readFileSync(0,'utf8'));console.log(require('fs').existsSync('/var/lib/storage/retention-p1-local/retention-p1-local/order-files/'+c.path+'/'+c.storage_version))"],JSON.stringify(c))==='true'}
function observe(path,attempt=null){const o=info(path);owner(`INSERT INTO swiftpress_abandoned_draft_discovery.discovered_objects(path,object_id,storage_version,bytes,last_run,classification,attempt_id)
 VALUES(${quote(path)},${quote(o.id)},${quote(o.version)},${o.size},gen_random_uuid(),'registered',${attempt?quote(attempt):'NULL'});`);return {path,object_id:o.id,storage_version:o.version,bytes:o.size}}
function fixture(label,{status='completed',shared=false,unresolved=false,tarp=false}={}){
 const sid=randomUUID(),attempt=randomUUID(),fid=randomUUID(),oid=randomUUID(),path=`registered/${customer}/${sid}/1/${attempt}`,serviceCode=tarp?'tarpaulin_printing':'photo_print'
 service(`INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type) VALUES(${quote(sid)},${quote(branch)},${quote(customer)},${quote(serviceCode)},'registered');`)
 assert.equal(api('POST','/object/order-files/'+path,content,{'x-upsert':'false'}).status,200)
 const c=observe(path,attempt)
 owner(`INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,slot_generation,
 writer_generation,writer_phase,state,admission_closed_at,capability_resolved_at,storage_accepted_at,writer_closed_at,storage_object_id,storage_version,storage_model_digest,finality_verified_at,finality_reference)
 VALUES(${quote(attempt)},${quote(sid)},${quote(fid)},1,'order-files',${quote(path)},'registered_direct',true,sha256('synthetic'),gen_random_uuid(),gen_random_uuid(),
 'storage_accepted',${quote(unresolved?'uncertain':'resolved')},now()-interval '3 minutes',now()-interval '3 minutes',now()-interval '2 minutes',${unresolved?'NULL':"now()-interval '1 minute'"},
 ${quote(c.object_id)},${quote(c.storage_version)},'sha256:'||repeat('b',64),${unresolved?'NULL':'now()'},${unresolved?'NULL':"'exclusive-writer:sha256:'||repeat('b',64)||':SYNTHETIC-RETENTION-PHYSICAL-ONLY'"});`)
 service(`INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count)
 VALUES(${quote(fid)},${quote(sid)},1,'registered','physical.pdf','application/pdf','pdf',${c.bytes},'order-files',${quote(path)},'valid',1);`)
 if(status!==null)service(`INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,
 created_at,confirmed_at,processing_started_at,ready_at,completed_at) VALUES(${quote(oid)},${quote('SYNTHETIC-PHYSICAL-'+oid)},${quote(sid)},${quote(branch)},${quote(customer)},${quote(serviceCode)},'registered',${quote(status)},
 ${quote(tarp?'tarpaulin':'standard')},1,${quote(tarp?'{"tarpaulin_configuration":{"layout_design":true}}':'{}')}::jsonb,'Synthetic',now()-interval '4 hours',now()-interval '3 hours',
 ${status==='completed'?"now()-interval '160 minutes'":'NULL'},${status==='completed'?"now()-interval '140 minutes'":'NULL'},${status==='completed'?"now()-interval '2 hours'":'NULL'});`)
 if(shared){
  const other=randomUUID();service(`INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type) VALUES(${quote(other)},${quote(branch)},${quote(customer)},'photo_print','registered');
   INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,preview_bucket,preview_object_path)
   VALUES(${quote(other)},1,'registered','shared.pdf','application/pdf','pdf',${c.bytes},'order-files',${quote('registered/'+customer+'/'+other+'/1')},'order-files',${quote(path)});`)
 }
 return {...c,sid,oid,label}
}
function coordinate(){for(let n=0;n<4;n++)service('SELECT public.coordinate_file_retention(10);')}
function rpc(name,args=[]){const x=service(`SELECT public.${name}(${args.map(v=>v===null?'NULL':quote(typeof v==='object'?JSON.stringify(v):v)+(typeof v==='object'?'::jsonb':'')).join(',')});`);return x===''?null:x==='t'?true:x==='f'?false:JSON.parse(x)}
let deletes=0
const port={available:removal.available,claim:async()=>rpc('claim_file_retention_cleanup'),info:p=>sdk.storage.from('order-files').info(p),
 dispatch:async c=>rpc('dispatch_file_retention_cleanup',[c.claim_id]),remove:async c=>{deletes++;return removal.remove(c)},absent:removal.absent,
 record:async(c,o,e)=>rpc('record_file_retention_cleanup',[c.claim_id,o,e])}
const results=[]
async function check(name,fn){await fn();results.push({name,passed:true});console.log('PASS '+name)}
let recovered=[]
if(resuming){
 assert.equal(owner('SELECT count(*) FROM swiftpress_file_retention.objects WHERE claim_id IS NOT NULL;'),'0','Never resume a dispatched or ambiguous request')
 recovered=JSON.parse(owner(`SELECT jsonb_agg(jsonb_build_object('sid',w.submission_id,'oid',o.id,'path',w.object_path,'object_id',w.storage_object_id,
 'storage_version',w.storage_version,'bytes',(so.metadata->>'size')::bigint,'label',CASE WHEN o.status='confirmed' THEN 'active'
 WHEN o.id IS NULL THEN 'young' WHEN w.state='uncertain' THEN 'writer' WHEN w.storage_version<>so.version THEN 'changed' ELSE 'shared' END))
 FROM swiftpress_abandoned_drafts.writes w LEFT JOIN public.orders o ON o.submission_id=w.submission_id
 LEFT JOIN storage.objects so ON so.bucket_id=w.bucket AND so.name=w.object_path
 WHERE w.finality_reference LIKE '%SYNTHETIC-RETENTION-PHYSICAL-ONLY' OR w.submission_id IN (
 SELECT id FROM public.order_submissions WHERE customer_id=${quote(customer)});`))
 assert.equal(recovered.length,5)
 assert.deepEqual(recovered.map(c=>c.label).sort(),['active','changed','shared','writer','young'])
}
const restore=(label,options)=>resuming?recovered.find(c=>c.label===label):fixture(label,options)
const active=restore('active',{status:'confirmed'}),young=restore('young',{status:null}),shared=restore('shared',{shared:true}),writer=restore('writer',{unresolved:true}),changed=restore('changed')
if(!resuming)assert.equal(api('POST','/object/order-files/'+changed.path,content+'replacement',{'x-upsert':'true'}).status,200)
const replacement=info(changed.path);assert.notEqual(replacement.version,changed.storage_version)
coordinate()
await check('active order, young draft, shared reference, unresolved writer and replacement preserve real objects',async()=>{
 assert.equal((await execute(port,new AbortController().signal)).status,'idle');assert.equal(deletes,0)
 for(const c of [active,young,shared,writer])assert.equal(backend(c),true)
 assert.equal(info(changed.path).version,replacement.version)
})
const eligible=fixture('eligible',{tarp:true}),revisionPath=`tarpaulin-revisions/${eligible.oid}/${randomUUID()}.pdf`
assert.equal(api('POST','/object/order-files/'+revisionPath,content).status,200)
const revision=observe(revisionPath)
coordinate()
await check('real SQL-qualified original deletes once; unproven historical revision survives',async()=>{
 const dispatch=port.dispatch
 port.dispatch=async c=>{assert.equal(c.path,eligible.path);assert.equal(await dispatch(c),true);assert.equal(await dispatch(c),false);return true}
 assert.equal((await execute(port,new AbortController().signal)).status,'operationally_absent')
 port.dispatch=dispatch
 assert.equal(deletes,1);assert.equal(backend(eligible),false);assert.equal(backend(revision),true)
 assert.equal((await execute(port,new AbortController().signal)).status,'idle');assert.equal(deletes,1)
})
const ambiguous=fixture('ambiguous');coordinate()
await check('lost successful provider response remains durable review and cannot redispatch',async()=>{
 port.remove=async c=>{deletes++;assert.equal((await removal.remove(c)).outcome,'acknowledged');throw Error('Synthetic lost acknowledgement')}
 assert.equal((await execute(port,new AbortController().signal)).status,'review')
 assert.equal(backend(ambiguous),false)
 assert.equal((await execute(port,new AbortController().signal)).status,'idle');assert.equal(deletes,2)
 const review=rpc('inspect_file_retention_reviews',[null,null,20])
 assert.ok(review.objects.some(o=>o.path===ambiguous.path && o.physical_erasure===false))
})
owner(`UPDATE swiftpress_file_retention.control SET maintenance_enabled=false,deletion_enabled=false WHERE singleton;
 UPDATE swiftpress_abandoned_drafts.coordinator SET identity_mapping_ready=false,writer_model_accepted=false;`)
writeFileSync(new URL('../../operations/file-retention-package1/storage-retention-result.json',import.meta.url),JSON.stringify({
 databaseEligibilityIntegrated:true,canonicalPrefix:263,fullCurrentTailReplay:false,provider:'v1.80.2',backend:'file',
 writerAcceptance:'SYNTHETIC LOCAL FIXTURE ONLY',scheduler:{before:jobBefore,after:jobAfter},deletes,results,
 physicalErasureClaimForProduction:false,ambiguousEvidencePreserved:true,localDestructiveControlsDisabled:true},null,2)+'\n')
