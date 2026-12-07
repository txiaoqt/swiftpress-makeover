import assert from 'node:assert/strict'
import test from 'node:test'
import vm from 'node:vm'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
const sid='00000000-0000-4000-8000-000000311101',pid='00000000-0000-4000-8000-000000311201',cid='00000000-0000-4000-8000-000000311301'
const origin='https://swiftpress.example.invalid'
function fixture(patch={}) {return {protocol:1,submission_id:sid,claim_id:cid,payments:[{payment_id:pid,state:'unknown',checkout_id:null,uncertain:true,recovery_before:new Date(Date.now()+60000).toISOString(),request:{paymentId:pid,submissionId:sid,idempotencyKey:'same-original-request',amountCentavos:10000,serviceDisplayName:'Book Binding',successUrl:origin+'/success',cancelUrl:origin+'/cancel'},...patch}]}}
function harness({value=fixture(),claimError=null,recovered=true,finish=true,provider='noncollectible',createError=false}={}) {
 const calls=[],exports={}
 vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./unsubmitted-cancellation-server.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{
  exports,URL,Date,AbortSignal,require:name=>{
   if(name==='server-only')return {}
   if(name==='../supabase/config')return {getSiteUrl:()=>origin}
   if(name==='../payments/paymongo')return {createPayMongoCheckout:async(request,signal)=>{calls.push(['create',request,signal]);if(createError)throw Error('unknown');return {id:'cs_recovered',checkoutUrl:'https://checkout.paymongo.com/recovered'}},closePayMongoCheckout:async(id,signal)=>{calls.push(['expire',id,signal]);return provider}}
   if(name==='../supabase/admin')return {createAdminClient:()=>({rpc:(name,args)=>({abortSignal:async signal=>{calls.push([name,args,signal]);return name==='claim_customer_order_cancellation'?{data:value,error:claimError}:name==='record_customer_checkout_recovery'?{data:recovered,error:null}:{data:finish,error:null}}})})}
   throw Error('Unexpected dependency '+name)
  },
 })
 return {calls,...exports}
}
test('cancellation claim parser rejects cross-order, cross-origin and oversized payment work',()=>{
 const h=harness();assert.ok(h.parseCustomerCancellationWork(fixture(),origin))
 for(const mutate of [v=>v.payments[0].request.submissionId=pid,v=>v.payments[0].request.successUrl='https://other.invalid/',v=>v.payments.push(v.payments[0]),v=>v.payments=Array(11).fill(v.payments[0]),v=>v.payments[0].uncertain='false',v=>v.payments[0].recovery_before='bad']){
  const v=fixture();mutate(v);assert.equal(h.parseCustomerCancellationWork(v,origin),null)
 }
})
test('unknown original dispatch is replayed with exact original key, attached, expired and recorded',async()=>{
 const h=harness(),signal=new AbortController().signal
 assert.equal((await h.reconcileCustomerOrderCancellation(signal,signal)).status,'reconciled')
 assert.deepEqual(h.calls.map(c=>c[0]),['claim_customer_order_cancellation','create','record_customer_checkout_recovery','record_customer_checkout_recovery','expire','finish_customer_order_cancellation'])
 assert.equal(h.calls[1][1].idempotencyKey,'same-original-request')
 assert.equal(h.calls.at(-1)[1].p_observations[0].state,'noncollectible')
})
for(const recovery_before of [null,new Date(Date.now()-1000).toISOString()])test('old or reconstructed lost checkout is never recreated: '+recovery_before,async()=>{
 const h=harness({value:fixture({recovery_before})}),signal=new AbortController().signal
 await h.reconcileCustomerOrderCancellation(signal,signal)
 assert.deepEqual(h.calls.map(c=>c[0]),['claim_customer_order_cancellation','finish_customer_order_cancellation'])
 assert.equal(h.calls.at(-1)[1].p_observations[0].state,'unknown')
})
test('known checkout identity is durably attached before checking expiry',async()=>{
 const h=harness({value:fixture({checkout_id:'cs_known',recovery_before:null})}),signal=new AbortController().signal
 await h.reconcileCustomerOrderCancellation(signal,signal)
 assert.deepEqual(h.calls.map(c=>c[0]),['claim_customer_order_cancellation','record_customer_checkout_recovery','expire','finish_customer_order_cancellation'])
})
for(const patch of [{recovered:false},{createError:true},{provider:'paid'},{provider:'unknown'}])test('provider uncertainty or paid result cannot manufacture deletion authority: '+JSON.stringify(patch),async()=>{
 const h=harness(patch),signal=new AbortController().signal;await h.reconcileCustomerOrderCancellation(signal,signal)
 assert.equal(h.calls.at(-1)[1].p_observations[0].state,patch.provider==='paid'?'paid':'unknown')
})
test('definitive rejection cancels without any provider request',async()=>{
 const h=harness({value:fixture({state:'rejected',uncertain:false})}),signal=new AbortController().signal
 await h.reconcileCustomerOrderCancellation(signal,signal)
 assert.deepEqual(h.calls.map(c=>c[0]),['claim_customer_order_cancellation','finish_customer_order_cancellation'])
 assert.equal(h.calls.at(-1)[1].p_observations[0].state,'noncollectible')
})
for(const claimError of [{code:'PGRST202'},{code:'42501'}])test('missing additive contract alone falls back to idle: '+claimError.code,async()=>{
 const h=harness({claimError,value:null}),signal=new AbortController().signal
 assert.equal((await h.reconcileCustomerOrderCancellation(signal,signal)).status,claimError.code==='PGRST202'?'idle':'unavailable')
 assert.equal(h.calls.length,1)
})
