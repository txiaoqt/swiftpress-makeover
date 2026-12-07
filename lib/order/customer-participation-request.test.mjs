import test from 'node:test'
import assert from 'node:assert/strict'
import vm from 'node:vm'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
function load(path,deps={}){const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,Request,Response,AbortSignal,TextDecoder,URL,require:name=>{assert.ok(Object.hasOwn(deps,name),name);return deps[name]}});return exports}
const helper=load('./customer-participation-request.ts'),sid='00000000-0000-4000-8000-000000311101',gid='00000000-0000-4000-8000-000000311201'
const body={submissionId:sid,participantId:sid,generation:null,action:'join'}
const request=(value=body,origin='https://swiftpress.example.invalid')=>new Request('https://swiftpress.example.invalid/guest/api/order/draft-participation',{method:'POST',headers:{origin,'content-type':'application/json'},body:typeof value==='string'?value:JSON.stringify(value)})
for(const value of [JSON.stringify(body)+'x','x'.repeat(2049),{...body,guestSessionId:gid},{...body,action:'renew'},{...body,submissionId:'invalid'}])test('participation rejects unbounded or authority-bearing input: '+JSON.stringify(value).slice(0,80),async()=>{assert.equal(await helper.readCustomerParticipation(request(value)),null)})
test('participation rejects a cross-origin caller before authentication',async()=>{assert.equal(await helper.readCustomerParticipation(request(body,'https://other.invalid')),null)})
for(const guest of [false,true])test((guest?'Guest':'Registered')+' participation uses only server-verified identity',async()=>{
 const calls=[],client={auth:{getClaims:async()=>({data:{claims:{sub:sid}},error:null})},rpc:(name,args)=>({abortSignal:async()=>{calls.push({name,args});return {data:{protocol:1,generation:gid},error:null}}})}
 const root=guest?'../../../../../':'../../../../',deps={}
 deps[root+'lib/order/customer-participation-request']=helper
 if(guest){deps[root+'lib/auth/guest-session']={getGuestSession:async()=>({sessionId:gid})};deps[root+'lib/supabase/admin']={createAdminClient:()=>client}}
 else deps[root+'lib/supabase/server']={createClient:async()=>client}
 const route=load(guest?'../../app/guest/api/order/draft-participation/route.ts':'../../app/api/order/customer-participation/route.ts',deps)
 assert.equal((await route.POST(request())).status,200);assert.equal(calls[0].name,'customer_order_participation')
 assert.equal(calls[0].args.p_guest_session_id,guest?gid:undefined)
 assert.equal(calls[0].args.p_submission_id,sid)
})
for(const [code,status] of [['42501',403],['PT409',409],['55000',409],['PGRST202',503]])test('participation errors fail closed: '+code,()=>{assert.equal(helper.customerParticipationResponse({data:null,error:{code}}).status,status)})
test('malformed present response never becomes a new session',()=>{assert.equal(helper.customerParticipationResponse({data:{protocol:1,generation:'invented'},error:null}).status,503)})
