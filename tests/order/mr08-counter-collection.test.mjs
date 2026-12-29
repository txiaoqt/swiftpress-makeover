import { withRpcFailureImport } from '../helpers/rpc-failure-module.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import ts from 'typescript'
import {parseFinancialState} from '../../lib/payments/mr08-financial-state.ts'
const require=createRequire(import.meta.url)
const url=code=>'data:text/javascript;base64,'+Buffer.from(code).toString('base64')
const compile=(path,replacements={})=>{
 let source=readFileSync(new URL(path,import.meta.url),'utf8')
 for(const [key,value] of Object.entries(replacements))source=source.replaceAll("'"+key+"'",JSON.stringify(value))
 let js=ts.transpileModule(withRpcFailureImport(source),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
 js=js.replaceAll('"react/jsx-runtime"',JSON.stringify(pathToFileURL(require.resolve('react/jsx-runtime')).href))
 return url(js)
}
const id='00000000-0000-4000-8000-000000228001',other='00000000-0000-4000-8000-000000228002'
const base=()=>({contract_version:2,submission_id:id,order_id:id,order_status:'ready_for_claiming',closed_at:null,closure_approval_reference:null,closure_reason:null,
 bulk_eligible:true,arrangement:'installments',total_centavos:120000,deposit_centavos:60000,deposit_paid_centavos:60000,paid_centavos:60000,remaining_centavos:60000,
 excess_centavos:0,settled:false,balance_due:true,collection_blocked:false,arrangement_locked:true,unsafe_attempts:true,
 attempts:[{id:other,checkout_session_id:'cs_pending',status:'pending',resolved:false}],
 receipts:[{id,kind:'deposit',method:'gcash_online',amount_centavos:60000,paid_at:'2026-10-13T00:00:00Z',collector_id:null,provider_payment_id:'pay_deposit',event_id:'evt_deposit',exceptional:false}]})
const paid=(method='cash')=>({...base(),paid_centavos:120000,remaining_centavos:0,settled:true,balance_due:false,collection_blocked:true,
 receipts:[...base().receipts,{id:other,kind:'balance',method,amount_centavos:60000,paid_at:'2026-10-13T01:00:00Z',collector_id:method==='gcash_online'?null:id,provider_payment_id:method==='gcash_online'?'pay_balance':null,event_id:method==='gcash_online'?'evt_balance':null,exceptional:false}]})
const parser=new URL('../../lib/payments/mr08-financial-state.ts',import.meta.url).href
const reader=compile('../../lib/payments/mr08-financial-reader.ts',{'server-only':url(''),'./mr08-financial-state':parser})
const actions=await import(compile('../../lib/payments/mr08-actions.ts',{'@/web/invalidation':url('export function revalidatePath(p){globalThis.__paths.push(p)}'),'../supabase/server':url('export async function createClient(){return globalThis.__client}'),'./mr08-financial-reader':reader,'./mr08-financial-state':parser}))
function client(responses,user={id}){
 globalThis.__paths=[];const calls=[]
 globalThis.__client={auth:{getUser:async()=>({data:{user},error:null})},rpc:async(...args)=>{calls.push(args);return responses.shift()}}
 return calls
}
test('action returns validated settlement and invalidates all financial views',async()=>{
 const calls=client([{data:paid(),error:null}]);const result=await actions.collectCounterBalance(id,'cash',other)
 assert.equal(result.ok,true);assert.deepEqual(result.state,paid());assert.equal(result.message,'Payment recorded successfully.')
 assert.deepEqual(calls,[['collect_mr08_counter_balance',{p_order_id:id,p_method:'cash',p_request_id:other}]])
 assert.deepEqual(globalThis.__paths,['/staff/orders/'+id,'/orders/'+id,'/super-admin'])
})
test('stale rejection rereads protected state and reports already paid without claiming collection',async()=>{
 const calls=client([{data:null,error:{code:'55000'}},{data:paid('gcash_online'),error:null}]);const result=await actions.collectCounterBalance(id,'cash',other)
 assert.equal(result.ok,false);assert.deepEqual(result.state,paid('gcash_online'));assert.equal(result.message,'This balance has already been paid.')
 assert.deepEqual(calls[1],['get_mr08_order_financial_state',{p_order_id:id}])
})
test('malformed, mismatched and unsettled successful responses fail closed',async()=>{
 for(const data of [null,{...paid(),remaining_centavos:1},{...paid(),order_id:other},base()]){
  client([{data,error:null}]);const result=await actions.collectCounterBalance(id,'cash',other)
  assert.equal(result.ok,false);assert.equal(result.state,null)
 }
})
test('authorization, missing contract and unpaid failures never fabricate settlement',async()=>{
 for(const code of ['42501','PGRST202','42883','PT409']){
  client([{data:null,error:{code}},{data:base(),error:null}]);const result=await actions.collectCounterBalance(id,'cash',other)
  assert.equal(result.ok,false);assert.equal(result.state,null)
 }
 const calls=client([],null);assert.equal((await actions.collectCounterBalance(id,'cash',other)).ok,false);assert.equal(calls.length,0)
})
// Run the actual component event handlers with a tiny hook host; no DOM dependencies.
const hookUrl=url('export function useRef(v){return globalThis.__hooks.ref(v)} export function useState(v){return globalThis.__hooks.state(v)}')
function host(){const slots=[];let cursor=0;return {begin(){cursor=0},ref(v){const n=cursor++;return slots[n]??=( {current:v})},state(v){const n=cursor++;if(!(n in slots))slots[n]=v;return [slots[n],value=>{slots[n]=value}]}}}
const money=compile('../../lib/order/registered-customer-book-binding-cost.ts')
const display=compile('../../lib/payments/financial-display.ts')
const notice=compile('../../components/ui/status-notice.tsx')
const badge=compile('../../components/order/bulk-order-badge.tsx',{'../../lib/payments/mr08-financial-state':parser})
const summaryUrl=compile('../../components/order/financial-summary.tsx',{'../../lib/order/registered-customer-book-binding-cost':money,'./bulk-order-badge':badge,'../../lib/payments/financial-display':display})
const transport=url('export async function collectCounterBalance(...args){return globalThis.__collect(...args)} export async function closeOrder(){throw Error("not authorized in test")} export async function resolveProviderAttempt(){throw Error("not authorized in test")} export async function refreshOrderSettlement(){throw Error("not authorized in test")}')
const actionUrl=compile('../../components/order/financial-actions.tsx',{'react':hookUrl,'@/web/nav':url('export function useRouter(){return {refresh(){globalThis.__refreshes++}}}'),'../../lib/payments/mr08-actions':transport,'../../app/order/draft/[submissionId]/payment/actions':url('export async function startPayMongoCheckout(){throw Error("not authorized in test")}'),'../ui/status-notice':notice,'../../lib/payments/financial-display':display,'../../lib/order/registered-customer-book-binding-cost':money})
const {FinancialActions}=await import(actionUrl),{FinancialSummary}=await import(summaryUrl)
const {StaffFinancialPanel}=await import(compile('../../components/order/staff-financial-panel.tsx',{'react':hookUrl,'./financial-summary':summaryUrl,'./financial-actions':actionUrl}))
function nodes(node){if(!node||typeof node!=='object')return [];return [node,...[node.props?.children].flat(Infinity).flatMap(nodes)]}
function text(node){if(node==null||typeof node==='boolean')return '';if(typeof node!=='object')return String(node);return [node.props?.children].flat(Infinity).map(text).join(' ')}
function render(state=base(),role='branch_admin',onState){globalThis.__hooks.begin();return FinancialActions({state,role,onState})}
function reset(){globalThis.__hooks=host();globalThis.__refreshes=0}
const form=node=>nodes(node).find(n=>n.type==='form'&&text(n).includes('Record Received Balance'))
const tick=()=>new Promise(resolve=>setImmediate(resolve))
test('pending checkout permits collection, technical form is absent, receipt checkbox remains required',()=>{
 reset();const tree=render();const f=form(tree);assert.ok(f);assert.equal(nodes(f).find(n=>n.type==='button').props.disabled,false)
 assert.equal(nodes(f).find(n=>n.type==='input'&&n.props.type==='checkbox').props.required,true)
 assert.doesNotMatch(text(tree),/Resolve earlier PayMongo|Resolution evidence|Payment Intent|Checkout:/)
 assert.doesNotMatch(text(FinancialSummary({state:base(),routineStaff:true})),/documented resolution|Provider receipt:/)
})
test('paid online, cash and counter GCash render bold paid state and remove collection',()=>{
 for(const method of ['cash','gcash_counter','gcash_online']){
  reset();assert.equal(form(render(paid(method))),undefined)
  const strong=nodes(FinancialSummary({state:paid(method)})).find(n=>n.type==='strong');assert.equal(text(strong),'REMAINING BALANCE FULLY PAID')
  assert.doesNotMatch(text(render(paid(method),'customer')),/Pay remaining balance with online GCash/)
  assert.deepEqual(parseFinancialState(paid(method)),paid(method))
 }
})
test('ineligible, missing deposit and blocked projections hide collection',()=>{
 for(const state of [{...base(),collection_blocked:true},{...base(),deposit_paid_centavos:0},...['confirmed','processing','completed'].map(order_status=>({...base(),order_status,balance_due:false}))]){reset();assert.equal(form(render(state)),undefined)}
})
test('double submit, processing feedback, stable retry ID and authoritative callback',async()=>{
 reset();let finish;const calls=[];globalThis.__collect=(...args)=>{calls.push(args);return new Promise(resolve=>{finish=resolve})}
 const Native=globalThis.FormData;globalThis.FormData=class{get(){return 'cash'}}
 try{
  const updates=[];const submit=form(render(base(),'branch_admin',s=>updates.push(s))).props.onSubmit
  const event={preventDefault(){},currentTarget:{}}
  submit(event);submit(event);assert.equal(calls.length,1);assert.match(text(render()),/Recording payment/)
  finish({ok:false,state:null,message:'Payment was not recorded.'});await tick();assert.equal(updates.length,0)
  form(render(base(),'branch_admin',s=>updates.push(s))).props.onSubmit(event);assert.equal(calls.length,2);assert.equal(calls[0][2],calls[1][2])
  finish({ok:true,state:paid(),message:'Payment recorded successfully.'});await tick()
  assert.deepEqual(updates,[paid()]);assert.match(text(render()),/Payment recorded successfully/);assert.equal(globalThis.__refreshes,1)
 }finally{globalThis.FormData=Native}
})
test('shared panel updates summary and actions together, then accepts a new server projection',()=>{
 reset();const initial=base();globalThis.__hooks.begin();const tree=StaffFinancialPanel({state:initial})
 const action=nodes(tree).find(n=>n.type===FinancialActions);action.props.onState(paid())
 globalThis.__hooks.begin();const next=StaffFinancialPanel({state:initial})
 assert.equal(nodes(next).find(n=>n.type===FinancialSummary).props.state.settled,true)
 assert.equal(nodes(next).find(n=>n.type===FinancialActions).props.state.settled,true)
 globalThis.__hooks.begin();const refreshed=StaffFinancialPanel({state:{...paid(),excess_centavos:60000}})
 assert.equal(nodes(refreshed).find(n=>n.type===FinancialSummary).props.state.excess_centavos,60000)
})
test('Super Admin retains authorized provider recovery; pending data parses in v1 and v2',()=>{
 reset();assert.match(text(render(base(),'super_admin')),/Resolve earlier PayMongo attempt/)
 assert.deepEqual(parseFinancialState(base()),base());const old={...base(),contract_version:1};delete old.closure_reason
 assert.deepEqual(parseFinancialState(old),old)
})
