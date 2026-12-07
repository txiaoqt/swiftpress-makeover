import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'
import ts from 'typescript'
function load(path,deps,logs=[]){const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,AbortSignal,process,console:{error:(...x)=>logs.push(x)},require:n=>n==='server-only'?{}:deps[n]??{}});return exports}
test('legacy retention captures match their recorded original Git sources',()=>{
 const captures=JSON.parse(readFileSync(new URL('../../tests/fixtures/retention-legacy/provenance.json',import.meta.url),'utf8'));
 assert.equal(captures.length,2);
 for(const capture of captures){assert.equal(capture.gitBaseline,'59791fc8cad3000d087b81c273f60371c7f632fb');const source=readFileSync(new URL('../../tests/fixtures/retention-legacy/'+capture.fixture,import.meta.url),'utf8').replaceAll('\r\n','\n');assert.equal(createHash('sha256').update(source).digest('hex'),capture.normalizedSourceSha256)}
});
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`
const closure={protocol:1,logical_closed:true,cleanup_pending:true,physical_deleted:false,cleanup_ready:false,objects:[]}
for(const flags of ['false','true'])test(`cancellation never deletes or falls back with legacy flags ${flags}`,async()=>{
 const names=['SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED','SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED','SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED'];const old=names.map(n=>process.env[n]);for(const n of names)process.env[n]=flags;
 try{for(const response of [{data:closure,error:null},{data:null,error:{code:'PGRST202'}},{data:{cleanup_ready:true,objects:[{bucket:'order-files',path:'unsafe'}]},error:null}]){
 const calls=[],logs=[];const admin={rpc:async(n)=>{calls.push(n);return response},get storage(){assert.fail('Storage must never be accessed')}};
 const api=load('./registered-customer-active-order-cancellation.ts',{'../supabase/admin':{createAdminClient:()=>admin},'./registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:x=>x===id(1)?x:null}},logs);
 const caller={rpc:(n)=>{if(n==='request_customer_order_cancellation')return {abortSignal:async()=>({data:null,error:{code:'PGRST202'}})};calls.push(n);return Promise.resolve({data:'accepted',error:null})}};assert.equal(await api.requestRegisteredCustomerActiveOrderCancellation(caller,id(1)),'accepted');assert.deepEqual(calls,['cancel_registered_draft_for_exit','finalize_registered_customer_cancellation_retention']);assert.ok(!JSON.stringify(logs).includes('unsafe'));
 }}finally{names.forEach((n,i)=>old[i]===undefined?delete process.env[n]:process.env[n]=old[i])}
})
for(const data of ['protected',null,{},'successful'])test(`invalid/protected acceptance cannot finalize: ${JSON.stringify(data)}`,async()=>{
 let finalized=false;const api=load('./registered-customer-active-order-cancellation.ts',{'../supabase/admin':{createAdminClient:()=>{finalized=true;assert.fail()}},'./registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:x=>x}});assert.equal(await api.requestRegisteredCustomerActiveOrderCancellation({rpc:()=>({abortSignal:async()=>({data,error:null})})},id(1)),data==='protected'?'protected':'unavailable');assert.equal(finalized,false)
})
test('lost cancellation response does not replay mutation or claim success',async()=>{let calls=0;const api=load('./registered-customer-active-order-cancellation.ts',{'./registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:x=>x}});assert.equal(await api.requestRegisteredCustomerActiveOrderCancellation({rpc:()=>({abortSignal:async()=>{calls++;throw Error('network')}})},id(1)),'unavailable');assert.equal(calls,1)})
for(const kind of ['registered','guest'])test(`individual ${kind} removal preserves metadata without Storage/finalizer`,async()=>{
 const identity=load('../files/draft-object-identity.ts',{}),calls=[];const customer=id(1),submission=id(2),file=id(3),session=id(4);const actor=kind==='registered'?{kind,customerId:customer}:{kind,sessionId:session,token:'synthetic'};
 const data={status:'prepared',file_id:file,submission_id:submission,file_sequence:1,storage_scope:kind==='registered'?'registered':'walk_in_temporary',original_bucket:'order-files',original_object_path:`${kind==='registered'?'registered/'+customer:'walk-in/'+session}/${submission}/1`,preview_bucket:null,preview_object_path:null};
 const api=load('./customer-draft-file-removal.ts',{'../files/draft-object-identity':identity,'../files/draft-write-safety':{retainDraftFileForUnresolvedWrites:async()=>false},'../supabase/admin':{createAdminClient:()=>({rpc:async n=>{calls.push(n);return {data,error:null}},get storage(){assert.fail('path-only deletion')}})}});assert.equal(await api.removeCustomerDraftFile(actor,submission,file),'removed');assert.equal(calls.length,1);assert.match(calls[0],/^prepare_/)
})
test('legacy Guest cleanup never claims, erases metadata or accesses Storage',async()=>{const api=load('../guest/abandoned-resource-cleanup.ts',{'../supabase/admin':{createAdminClient:()=>assert.fail('legacy service access')}});const r=await api.cleanupGuestAbandonedResources();assert.equal(r.claimed,0);assert.equal(r.finalized,0);await assert.rejects(()=>api.cleanupGuestAbandonedResources(0))})
test('corrected cancellation/removal transports contain no Storage deletion fallback',()=>{for(const path of ['./registered-customer-active-order-cancellation.ts','./customer-draft-file-removal.ts','../guest/abandoned-resource-cleanup.ts'])assert.doesNotMatch(readFileSync(new URL(path,import.meta.url),'utf8'),/\.storage\s*\.from\([^)]*\)\s*\.remove\(/)})

test('Package 1 legacy coordinator remains unconditionally unavailable',()=>{assert.match(readFileSync(new URL('../files/abandoned-draft-server.ts',import.meta.url),'utf8'),/async verificationAvailable\(\) \{ return false \}/)})

test('version 2 logical removal accepts no paths and rejects physical-success claims',async()=>{
 const actor={kind:'registered',customerId:id(1)},sid=id(2),fid=id(3);let response={protocol:2,status:'logical_removed',logical_removed:true,file_id:fid,submission_id:sid,cleanup_pending:true,physical_deleted:false};
 const api=load('./customer-draft-file-removal.ts',{'../supabase/admin':{createAdminClient:()=>({rpc:async()=>({data:response,error:null}),get storage(){assert.fail('no physical authority')}})}});
 assert.equal(await api.removeCustomerDraftFile(actor,sid,fid),'removed');response={...response,physical_deleted:true};assert.equal(await api.removeCustomerDraftFile(actor,sid,fid),'retryable');
 response={...response,physical_deleted:false,original_object_path:'unrequested/path'};assert.equal(await api.removeCustomerDraftFile(actor,sid,fid),'retryable')
})
for(const enabled of ['true','false'])test(`actual server action has no destructive flag fallback (${enabled})`,async()=>{
 const old=process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED;process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED=enabled;
 try{const calls=[];const client={rpc:n=>{calls.push(n);const p=Promise.resolve(n==='request_customer_order_cancellation'?{data:null,error:{code:'PGRST202'}}:{data:'accepted',error:null});p.abortSignal=()=>p;return p}};
 const helper=load('./registered-customer-active-order-cancellation.ts',{'../supabase/admin':{createAdminClient:()=>({rpc:async()=>({data:closure,error:null}),get storage(){assert.fail('no Storage')}})},'./registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:x=>x}});
 const action=load('../../app/order/draft/[submissionId]/cancel-actions.ts',{'../../../../lib/auth/registered-customer':{requireRegisteredCustomer:async()=>({supabase:client})},'../../../../lib/order/registered-customer-active-order-cancellation':helper});
 assert.equal((await action.cancelRegisteredCustomerActiveOrderAction('00000000-0000-4000-8000-000000000001')).status,'accepted');assert.deepEqual(calls,enabled==='true'?['cancel_registered_draft_for_exit']:['request_customer_order_cancellation','cancel_registered_draft_for_exit']);
 }finally{if(old===undefined)delete process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED;else process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED=old}
})

for(const flag of ['false','true'])test(`captured old clients cannot dispatch deletion with corrected contracts (${flag})`,async()=>{
 const names=['SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED','SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED','SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED','SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED'];const old=names.map(n=>process.env[n]);names.forEach(n=>process.env[n]=flag);
 try{
 const response={protocol:2,status:'logical_removed',logical_removed:true,file_id:id(3),submission_id:id(2),cleanup_pending:true,physical_deleted:false};let calls=0;
 const legacy=load('../../tests/fixtures/retention-legacy/customer-draft-file-removal.ts.source',{'../supabase/admin':{createAdminClient:()=>({rpc:async()=>{calls++;return {data:response,error:null}},get storage(){assert.fail('old client received deletion authority')}})}});
 assert.equal(await legacy.removeCustomerDraftFile({kind:'registered',customerId:id(1)},id(2),id(3)),'retryable');assert.equal(calls,1);
 const queues=load('../../tests/fixtures/retention-legacy/abandoned-resource-cleanup.ts.source',{'../supabase/admin':{createAdminClient:()=>({rpc:async n=>{assert.match(n,/^claim_guest_/);return {data:[],error:null}},get storage(){assert.fail('legacy Guest dispatch')}})}});
 assert.equal((await queues.cleanupGuestAbandonedResources()).finalized,0);
 }finally{names.forEach((n,i)=>old[i]===undefined?delete process.env[n]:process.env[n]=old[i])}
})

for (const lifecycleEnabled of [false,true]) test(`Registered upload reconciliation never deletes ambiguous bytes, lifecycle flag ${lifecycleEnabled}`,async()=>{
 const path='../../app/order/draft/[submissionId]/registered-customer-file-upload.tsx';const source=readFileSync(new URL(path,import.meta.url),'utf8');
 const begin=source.indexOf('  async function reconcileUpload('),end=source.indexOf('  async function processFile(',begin);assert.ok(begin>=0&&end>begin);
 assert.doesNotMatch(source,/\.remove\s*\(/);const code=ts.transpileModule(source.slice(begin,end)+'\nexports.reconcile = reconcileUpload;', {compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 let context={files:[]},reads=0;const exports={};vm.runInNewContext(code,{exports,lifecycleEnabled,setOperationState:()=>{},readAuthoritativeContext:async()=>{reads++;return context},createClient:()=>assert.fail('Storage client forbidden during ambiguity')});
 assert.equal(await exports.reconcile(1),'unresolved');assert.equal(reads,1);
 context={files:[{file_sequence:1,id:id(9)}]};assert.equal((await exports.reconcile(1)).fileId,id(9));
 context=null;assert.equal(await exports.reconcile(1),'unresolved');
})
