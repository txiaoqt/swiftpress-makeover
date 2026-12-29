import { withRpcFailureImport } from '../helpers/rpc-failure-module.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
import { parseFinancialState } from '../../lib/payments/mr08-financial-state.ts'
const source=readFileSync(new URL('../../lib/payments/financial-display.ts',import.meta.url),'utf8')
const compiled=ts.transpileModule(withRpcFailureImport(source),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText
const {formatFinancialTime,settlementRefreshMessage}=await import('data:text/javascript;base64,'+Buffer.from(compiled).toString('base64'))
const id='00000000-0000-0000-0000-000000224010'
const base=()=>({contract_version:2,submission_id:id,order_id:id,order_status:'ready_for_claiming',closed_at:null,closure_approval_reference:null,closure_reason:null,
 bulk_eligible:true,arrangement:'installments',total_centavos:100001,deposit_centavos:50001,deposit_paid_centavos:50001,paid_centavos:50001,
 remaining_centavos:50000,excess_centavos:0,settled:false,balance_due:true,collection_blocked:false,arrangement_locked:true,unsafe_attempts:true,
 attempts:[{id,checkout_session_id:'cs_deposit',status:'successful',resolved:false}],
 receipts:[{id,kind:'deposit',method:'gcash_online',amount_centavos:50001,paid_at:'2026-10-12T01:00:00Z',collector_id:null,provider_payment_id:'pay_deposit',event_id:'evt_deposit',exceptional:false}]})
test('new open contract parses without closure evidence',()=>assert.deepEqual(parseFinancialState(base()),base()))
test('new independently closed contract needs reason, not external approval',()=>{
 const s={...base(),closed_at:'2026-10-13T16:30:00Z',closure_reason:'Customer abandoned collection',balance_due:false,collection_blocked:true}
 assert.deepEqual(parseFinancialState(s),s)
 for(const reason of [null,'',' '.repeat(5),'x'.repeat(501),42])assert.equal(parseFinancialState({...s,closure_reason:reason}),null)
 assert.equal(parseFinancialState({...s,order_status:'completed'}),null)
})
test('legacy closure evidence survives both supported projections',()=>{
 const s={...base(),closed_at:'2026-10-12T01:00:00Z',closure_approval_reference:'Historical approval 17',balance_due:false,collection_blocked:true}
 assert.deepEqual(parseFinancialState(s),s)
 const v1={...s};delete v1.closure_reason
 assert.deepEqual(parseFinancialState({...v1,contract_version:1}),{...v1,contract_version:1})
})
test('a malformed versioned reason fails closed',()=>{
 const missing={...base()};delete missing.closure_reason
 assert.equal(parseFinancialState(missing),null)
 assert.equal(parseFinancialState({...base(),closure_reason:'Unpaired reason'}),null)
})
test('Ready-only presentation cannot be forged by balance_due',()=>{
 for(const status of ['confirmed','processing','completed'])assert.equal(parseFinancialState({...base(),order_status:status}),null)
})
test('Philippine time converts UTC and rolls over midnight independently of host timezone',()=>{
 assert.match(formatFinancialTime('2026-10-13T16:30:00Z'),/Oct 14, 2026.*12:30 AM/)
 assert.match(formatFinancialTime('2026-10-13T05:00:00Z'),/Oct 13, 2026.*1:00 PM/)
 assert.equal(formatFinancialTime('2026-10-13T13:00:00+08:00'),formatFinancialTime('2026-10-13T05:00:00Z'))
 assert.match(formatFinancialTime('2020-12-31T16:00:00Z'),/Jan 1, 2021.*12:00 AM/)
})
test('settlement refresh distinguishes unchanged, newly verified, already settled and closed',()=>{
 const s=base()
 assert.match(settlementRefreshMessage(s,s),/No new verified receipt/)
 assert.match(settlementRefreshMessage(s,{...s,settled:true}),/^Full settlement is now verified/)
 assert.match(settlementRefreshMessage({...s,settled:true},{...s,settled:true}),/remains fully settled/)
 assert.match(settlementRefreshMessage(s,{...s,excess_centavos:1}),/receipt information has been updated/)
 assert.match(settlementRefreshMessage(s,{...s,closed_at:'2026-10-13T16:30:00Z'}),/Cancelled — Not Fulfilled/)
})

// Execute the real refresh Server Action against an injected authenticated client, without network access.
const moduleUrl=(code)=>'data:text/javascript;base64,'+Buffer.from(code).toString('base64')
const parserUrl=new URL('../../lib/payments/mr08-financial-state.ts',import.meta.url).href
let reader=readFileSync(new URL('../../lib/payments/mr08-financial-reader.ts',import.meta.url),'utf8').replace("import 'server-only'",'').replace("'./mr08-financial-state'",JSON.stringify(parserUrl))
const readerUrl=moduleUrl(ts.transpileModule(withRpcFailureImport(reader),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText)
const clientUrl=moduleUrl('export async function createClient(){return globalThis.__correctionClient}')
const cacheUrl=moduleUrl('export function revalidatePath(path){globalThis.__correctionPaths.push(path)}')
let actions=readFileSync(new URL('../../lib/payments/mr08-actions.ts',import.meta.url),'utf8').replace("'@/web/invalidation'",JSON.stringify(cacheUrl)).replace("'../supabase/server'",JSON.stringify(clientUrl)).replace("'./mr08-financial-reader'",JSON.stringify(readerUrl)).replace("'./mr08-financial-state'",JSON.stringify(parserUrl))
const {refreshOrderSettlement,closeOrder}=await import(moduleUrl(ts.transpileModule(withRpcFailureImport(actions),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText))
test('refresh authenticates, rereads exact protected order and invalidates its routes',async()=>{
 const calls=[];globalThis.__correctionPaths=[]
 globalThis.__correctionClient={auth:{getUser:async()=>({data:{user:{id}},error:null})},rpc:async(...args)=>{calls.push(args);return {data:base(),error:null}}}
 const result=await refreshOrderSettlement(id)
 assert.equal(result.ok,true);assert.deepEqual(result.state,base())
 assert.deepEqual(calls,[['get_mr08_order_financial_state',{p_order_id:id}]])
 assert.deepEqual(globalThis.__correctionPaths,['/orders/'+id,'/staff/orders/'+id])
})
test('refresh fails closed for authentication, permission, missing contract and malformed state',async()=>{
 globalThis.__correctionPaths=[]
 globalThis.__correctionClient={auth:{getUser:async()=>({data:{user:null},error:null})},rpc:()=>{throw Error('must not call')}}
 assert.equal((await refreshOrderSettlement(id)).ok,false)
 for(const response of [{data:null,error:{code:'42501'}},{data:null,error:{code:'PGRST202'}},{data:{...base(),remaining_centavos:7},error:null},{data:{...base(),order_id:'00000000-0000-0000-0000-000000224011'},error:null}]){
  globalThis.__correctionClient={auth:{getUser:async()=>({data:{user:{id}},error:null})},rpc:async()=>response}
  assert.equal((await refreshOrderSettlement(id)).ok,false)
 }
 assert.deepEqual(globalThis.__correctionPaths,[])
})
test('closure sends a reason through the new RPC and rejects invalid input before a call',async()=>{
 const calls=[];globalThis.__correctionPaths=[]
 globalThis.__correctionClient={rpc:async(...args)=>{calls.push(args);return {error:null}}}
 assert.equal((await closeOrder(id,' ',false)).ok,false)
 assert.equal((await closeOrder(id,' Business reason ',true)).ok,true)
 assert.deepEqual(calls,[['close_mr08_order_with_reason',{p_order_id:id,p_reason:'Business reason',p_confirm_physical_safe_stop:true}]])
})

// Actual React SSR of the changed components; only router/server transport is injected.
const {createRequire}=await import('node:module')
const {pathToFileURL}=await import('node:url')
const require=createRequire(import.meta.url)
const {createElement}=await import('react')
const {renderToStaticMarkup}=await import('react-dom/server')
const compileView=(path,replacements={})=>{
 let input=readFileSync(new URL(path,import.meta.url),'utf8')
 for(const [key,url] of Object.entries(replacements))input=input.replaceAll("'"+key+"'",JSON.stringify(url))
 let js=ts.transpileModule(withRpcFailureImport(input),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
 js=js.replaceAll('"react/jsx-runtime"',JSON.stringify(pathToFileURL(require.resolve('react/jsx-runtime')).href)).replaceAll("'react'",JSON.stringify(pathToFileURL(require.resolve('react')).href))
 return moduleUrl(js)
}
const moneyUrl=compileView('../../lib/order/registered-customer-book-binding-cost.ts')
const noticeUrl=compileView('../../components/ui/status-notice.tsx')
const badgeUrl=compileView('../../components/order/bulk-order-badge.tsx',{'../../lib/payments/mr08-financial-state':parserUrl})
const displayUrl=moduleUrl(compiled)
const transportUrl=moduleUrl('export async function closeOrder(){throw Error("SSR must not mutate")} export async function collectCounterBalance(){throw Error("SSR must not mutate")} export async function resolveProviderAttempt(){throw Error("SSR must not mutate")} export async function refreshOrderSettlement(){throw Error("SSR must not read")} export async function readSuperAdminOrderFinancialState(){throw Error("SSR must not read")}')
const navigationUrl=moduleUrl('export function useRouter(){return {refresh(){}}}')
const checkoutUrl=moduleUrl('export async function startPayMongoCheckout(){throw Error("SSR must not start checkout")}')
const {FinancialActions}=await import(compileView('../../components/order/financial-actions.tsx',{'@/web/nav':navigationUrl,'../../lib/payments/mr08-actions':transportUrl,'../../app/order/draft/[submissionId]/payment/actions':checkoutUrl,'../ui/status-notice':noticeUrl,'../../lib/payments/financial-display':displayUrl,'../../lib/order/registered-customer-book-binding-cost':moneyUrl}))
const {FinancialSummary}=await import(compileView('../../components/order/financial-summary.tsx',{'../../lib/order/registered-customer-book-binding-cost':moneyUrl,'./bulk-order-badge':badgeUrl,'../../lib/payments/financial-display':displayUrl}))
const view=(component,props)=>renderToStaticMarkup(createElement(component,props))
test('rendered customer and staff collection actions appear only when Ready and collectible',()=>{
 for(const role of ['customer','branch_admin']){
  for(const status of ['confirmed','processing','completed']){
   const html=view(FinancialActions,{state:{...base(),order_status:status,balance_due:false},role})
   assert.doesNotMatch(html,/Pay remaining balance with online GCash|Record Received Balance/)
  }
  const ready=view(FinancialActions,{state:base(),role})
  assert.match(ready,role==='customer'?/Pay remaining balance with online GCash/:/Record Received Balance/)
  assert.doesNotMatch(view(FinancialActions,{state:{...base(),collection_blocked:true},role}),/Pay remaining balance with online GCash|Record Received Balance/)
 }
})
test('rendered closure requests a reason and deliberate confirmation without external approval',()=>{
 const html=view(FinancialActions,{state:{...base(),order_status:'processing',balance_due:false},role:'branch_admin'})
 assert.match(html,/Cancellation Reason/);assert.match(html,/physically stopped production safely/)
 assert.match(html,/I confirm irreversible cancellation/);assert.doesNotMatch(html,/External approval reference|externally approved refund|Obtain external approval/)
 assert.doesNotMatch(view(FinancialActions,{state:base(),role:'customer'}),/Cancellation Reason/)
})
test('actual summary renders new and legacy closure evidence and Philippine receipt time',()=>{
 const state={...base(),closed_at:'2026-10-13T16:30:00Z',closure_reason:'Customer abandoned order',balance_due:false,collection_blocked:true}
 const html=view(FinancialSummary,{state})
 assert.match(html,/Cancellation Reason: Customer abandoned order/);assert.match(html,/Oct 14, 2026.*12:30 AM/)
 const old=view(FinancialSummary,{state:{...state,closure_reason:null,closure_approval_reference:'Historical-17'}})
 assert.match(old,/Legacy approval reference: Historical-17/)
})

test('valid PostgreSQL character limits preserve historical Unicode closure evidence',()=>{
 const reason=String.fromCodePoint(0x1f4dd).repeat(500)
 const closed={...base(),closed_at:'2026-10-13T16:30:00Z',closure_reason:reason,balance_due:false,collection_blocked:true}
 assert.deepEqual(parseFinancialState(closed),closed)
 const legacy={...closed,closure_reason:null,closure_approval_reference:reason}
 assert.deepEqual(parseFinancialState(legacy),legacy)
 assert.equal(parseFinancialState({...closed,closure_reason:reason+'x'}),null)
})


test('both administrators offer cancellation only for Confirmed and Processing, with safe stop only during Processing',()=>{
 for(const role of ['branch_admin','super_admin'])for(const status of ['pending','confirmed','processing','ready_for_claiming','completed']){
  const html=view(FinancialActions,{state:{...base(),order_status:status,balance_due:false},role})
  if(['confirmed','processing'].includes(status)){
   assert.match(html,/Cancel Order/);assert.match(html,/Confirm Order Cancellation/);assert.match(html,/I confirm irreversible cancellation/)
   assert.match(html,/Cancellation does not automatically issue a refund/)
  }else assert.doesNotMatch(html,/Cancel Order|Confirm Order Cancellation/)
  assert.equal(html.includes('physically stopped production safely'),status==='processing')
 }
 for(const role of ['branch_admin','super_admin'])assert.doesNotMatch(view(FinancialActions,{state:{...base(),order_status:'confirmed',closed_at:'2026-10-14T00:00:00Z'},role}),/Cancel Order/)
})
test('cancelled summary labels unpaid history as noncollectible and never waits for normal payment',()=>{
 const html=view(FinancialSummary,{state:{...base(),closed_at:'2026-10-14T00:00:00Z',closure_reason:'Customer demand',collection_blocked:true,balance_due:false}})
 assert.match(html,/Unpaid at Cancellation/);assert.match(html,/Not Collectible Through This Order/)
 assert.match(html,/Cancelled.*Not Fulfilled/);assert.doesNotMatch(html,/Awaiting payment|The complete remaining balance is due/)
})
