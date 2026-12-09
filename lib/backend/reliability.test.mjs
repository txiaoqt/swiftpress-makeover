import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
import vm from 'node:vm'

function load(path, dependencies={}, logs=[]) {
 const exports={}
 vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path,import.meta.url),'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX},
 }).outputText,{exports,console:{error:(...args)=>logs.push(args)},require:name=>{
  if(name==='server-only')return {}
  if(name==='react/jsx-runtime')return {jsx:()=>({}),jsxs:()=>({})}
  return dependencies[name]??{}
 }})
 return exports
}
const diagnostic=load('./rpc-failure.ts')
test('failure categories exclude raw backend messages and arguments',()=>{
 for(const [code,expected] of [['57014','statement_timeout'],['PGRST202','missing_contract'],['42501','authorization'],['PT409','business_state'],['PGRST000','temporary_unavailability'],['unsafe secret','unknown_failure']]) {
  assert.equal(diagnostic.classifyRpcFailure({code,message:'private document'}),expected)
 }
 const logs=[]
 load('./rpc-failure.ts',{},logs).reportRpcFailure('test_read',{code:'57014',details:'sensitive',message:'secret'})
 assert.equal(JSON.stringify(logs).includes('secret'),false)
 assert.equal(JSON.stringify(logs).includes('sensitive'),false)
})
test('financial reader never retries, caches, or guesses a failed financial response',async()=>{
 for(const result of [{data:null,error:{code:'57014'}},{data:{bad:true},error:null},new TypeError('private network details')]) {
  let calls=0
  const logs=[]
  const api=load('../payments/mr08-financial-reader.ts',{
   './mr08-financial-state':{isMissingFinancialContract:()=>false,parseFinancialState:()=>null},
   '../backend/rpc-failure':{reportRpcFailure:diagnostic.reportRpcFailure},
  },logs)
  const client={rpc:async()=>{calls++;if(result instanceof Error)throw result;return result}}
  await assert.rejects(()=>api.readFinancialState(client,'synthetic','order'),/Refresh/)
  assert.equal(calls,1)
 }
})
test('financial reads observe new authoritative values on the same client after a state change',async()=>{
 let current={paid:0},calls=0
 const api=load('../payments/mr08-financial-reader.ts',{
  './mr08-financial-state':{isMissingFinancialContract:()=>false,parseFinancialState:d=>d},
  '../backend/rpc-failure':diagnostic,
 })
 const client={rpc:async()=>{calls++;return {data:current,error:null}}}
 assert.equal((await api.readFinancialState(client,'same')).paid,0)
 current={paid:100}
 assert.equal((await api.readFinancialState(client,'same')).paid,100)
 assert.equal(calls,2)
})
test('independent customer order reads start together only after authorization and detail validation',async()=>{
 const calls=[]
 let fail
 const financial=new Promise((_,reject)=>{fail=reject})
 const order={files:[{id:'synthetic-file'}]}
 const api=load('../../app/orders/[orderId]/page.tsx',{
  '../../../lib/auth/registered-customer':{requireRegisteredCustomer:async()=>{calls.push('auth');return {supabase:{rpc:async()=>{calls.push('detail');return {data:order}}}}}},
  '../../../lib/order/registered-customer-orders':{parseCustomerOrderDetail:()=>order},
  '../../../lib/files/availability':{getFileAvailability:async()=>{calls.push('availability');return new Map()}},
  '../../../lib/payments/mr08-financial-reader':{readFinancialState:()=>{calls.push('financial');return financial}},
 })
 const pending=api.default({params:Promise.resolve({orderId:'00000000-0000-4000-8000-000000258001'}),searchParams:Promise.resolve({})})
 await new Promise(resolve=>setImmediate(resolve))
 assert.deepEqual(calls,['auth','detail','availability','financial'])
 fail(new Error('synthetic financial outage'))
 await assert.rejects(pending,/synthetic financial outage/)
})

test('legacy document configuration uses the authenticated service then opens the unified preferences workspace',async()=>{
 const id='00000000-0000-4000-8000-000000258001',calls=[]
 const api=load('../../app/order/draft/[submissionId]/configuration/page.tsx',{
  'next/navigation':{redirect:path=>{throw new Error('REDIRECT:'+path)}},
  '../../../../../lib/auth/registered-customer':{requireRegisteredCustomer:async()=>({supabase:{rpc:async name=>{calls.push(name);return {data:'bw_print',error:null}}}})},
  '../../../../../lib/order/registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:v=>v,registeredCustomerDraftPath:()=>'/draft'},
 })
 await assert.rejects(api.default({params:Promise.resolve({submissionId:id})}),/REDIRECT:\/draft/)
 assert.deepEqual(calls,['get_registered_customer_review_service'])
})

test('invalid authoritative service never falls back to an unrelated configuration read',async()=>{
 const calls=[]
 const api=load('../../app/order/draft/[submissionId]/configuration/page.tsx',{
  '../../../../../lib/auth/registered-customer':{requireRegisteredCustomer:async()=>({supabase:{rpc:async name=>{calls.push(name);return {data:{malformed:true},error:null}}}})},
  '../../../../../lib/order/registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:v=>v},
 })
 await assert.rejects(()=>api.default({params:Promise.resolve({submissionId:'synthetic'})}),/could not load/)
 assert.deepEqual(calls,['get_registered_customer_review_service'])
})

test('missing authoritative review quote returns to configuration without inventing financial data',async()=>{
 const calls=[]
 const api=load('../../app/order/draft/[submissionId]/review/page.tsx',{
  'next/navigation':{redirect:path=>{throw new Error('REDIRECT:'+path)}},
  '../../../../../lib/auth/registered-customer':{requireRegisteredCustomer:async()=>({supabase:{rpc:async name=>{calls.push(name);return name==='get_registered_customer_review_service'?{data:'bw_print',error:null}:{data:null,error:{code:'P0002'}}}}})},
  '../../../../../lib/order/registered-customer-submission':{normalizeRegisteredCustomerSubmissionId:v=>v,registeredCustomerConfigurationPath:()=>'/preferences'},
 })
 await assert.rejects(api.default({params:Promise.resolve({submissionId:'synthetic'})}),/REDIRECT:\/preferences/)
 assert.deepEqual(calls,['get_registered_customer_review_service','get_registered_customer_bw_print_cost_preview'])
})
