import { withRpcFailureImport } from '../helpers/rpc-failure-module.mjs'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
import test from 'node:test'
import assert from 'node:assert/strict'
import {bulkEligible,isMissingFinancialContract,parseFinancialState} from '../../lib/payments/mr08-financial-state.ts'
for (const [service,threshold] of [['bw_print',200],['colored_print',200],['book_binding',10],['tarpaulin_printing',10]]) {
 test(service+' inclusive configured-quantity threshold',()=>{
  assert.equal(bulkEligible('registered',service,threshold-1),false)
  assert.equal(bulkEligible('registered',service,threshold),true)
  assert.equal(bulkEligible('walk_in',service,threshold),false)
 })
}
test('pages do not substitute for configured copies; Photo excluded',()=>{
 assert.equal(bulkEligible('registered','bw_print',20),false)
 assert.equal(bulkEligible('registered','photo_print',200),false)
})
const id='00000000-0000-0000-0000-000000216010'
const base=()=>({contract_version:1,submission_id:id,order_id:id,order_status:'confirmed',closed_at:null,closure_approval_reference:null,
 bulk_eligible:true,arrangement:'installments',total_centavos:100001,deposit_centavos:50001,deposit_paid_centavos:50001,
 paid_centavos:50001,remaining_centavos:50000,excess_centavos:0,settled:false,balance_due:false,collection_blocked:false,
 arrangement_locked:true,unsafe_attempts:true,attempts:[{id,checkout_session_id:'cs_test',status:'successful',resolved:false}],
 receipts:[{id,kind:'deposit',method:'gcash_online',amount_centavos:50001,paid_at:'2026-10-12T01:00:00Z',collector_id:null,
 provider_payment_id:'pay_test',event_id:'evt_test',exceptional:false}]})
test('odd centavos, verified amount and balance parse exactly',()=>assert.deepEqual(parseFinancialState(base()),base()))
for (const [key,bad] of [['order_status','unexpected'],['balance_due',true],['closure_approval_reference','unpaired approval'],['contract_version',2],['remaining_centavos',50001],['total_centavos',100001.5],['deposit_centavos',50000],['bulk_eligible',false],['paid_centavos',100002],['settled',true],['unsafe_attempts',false],['collection_blocked',true],['receipts',[]],['attempts',null]]) {
 test('malformed present financial field fails closed: '+key,()=>assert.equal(parseFinancialState({...base(),[key]:bad}),null))
}
test('only missing-function errors permit compatibility fallback',()=>{
 for(const code of ['PGRST202','42883']) assert.equal(isMissingFinancialContract({code}),true)
 for(const code of ['42501','P0002','55000','PT409','XX000']) assert.equal(isMissingFinancialContract({code}),false)
})

test('pre-payment installments remain readable before canonical order creation',()=>{const state={...base(),order_id:null,order_status:null,paid_centavos:0,deposit_paid_centavos:0,remaining_centavos:100001,arrangement_locked:false,unsafe_attempts:false,attempts:[],receipts:[]};assert.deepEqual(parseFinancialState(state),state)})

// Execute the production reader with only its framework build marker removed in the harness.
const readerSource=readFileSync(new URL('../../lib/payments/mr08-financial-reader.ts',import.meta.url),'utf8')
 .replace("import 'server-only'",'')
 .replace("'./mr08-financial-state'",JSON.stringify(new URL('../../lib/payments/mr08-financial-state.ts',import.meta.url).href))
const compiledReader=ts.transpileModule(withRpcFailureImport(readerSource),{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText
const {readFinancialState}=await import('data:text/javascript;base64,'+Buffer.from(compiledReader).toString('base64'))
test('production financial reader maps submission and order RPCs exactly',async()=>{
 const calls=[];const client={rpc:async(name,args)=>{calls.push([name,args]);return {data:base(),error:null}}}
 assert.deepEqual(await readFinancialState(client,id),base());assert.deepEqual(await readFinancialState(client,id,'order'),base())
 assert.deepEqual(calls,[['get_mr08_payment_state',{p_submission_id:id}],['get_mr08_order_financial_state',{p_order_id:id}]])
})
for(const code of ['PGRST202','42883'])test('production financial reader permits missing-contract fallback: '+code,async()=>{
 assert.equal(await readFinancialState({rpc:async()=>({data:null,error:{code}})},id),null)
})
test('production financial reader rejects authorization, database and malformed present responses',async()=>{
 for(const code of ['42501','55000','PT409','XX000'])await assert.rejects(readFinancialState({rpc:async()=>({data:null,error:{code}})},id),/financial information is unavailable/)
 await assert.rejects(readFinancialState({rpc:async()=>({data:{...base(),balance_due:null},error:null})},id),/inconsistent financial information/)
})

// Evaluate the actual page placeholder expression across lifecycle/settlement states.
const pageSource=readFileSync(new URL('../../app/orders/[orderId]/page.tsx',import.meta.url),'utf8')
const pageAst=ts.createSourceFile('page.tsx',pageSource,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX)
const placeholders=[]
function findPlaceholder(node){if(ts.isJsxExpression(node)&&node.expression&&ts.isConditionalExpression(node.expression)&&node.expression.condition.getText(pageAst)==='financial?.closed_at'&&node.expression.getText(pageAst).includes('This order is Cancelled — Not Fulfilled. Claiming is unavailable.'))placeholders.push(node.expression.getText(pageAst));ts.forEachChild(node,findPlaceholder)}
findPlaceholder(pageAst)
assert.equal(placeholders.length,1)
const claimPlaceholder=new Function('order','financial','return '+placeholders[0])
for(const [label,status,financial,expected] of [
 ['unpaid Confirmed installment','confirmed',{arrangement:'installments',settled:false,closed_at:null},'Your claim credential becomes available only when this order is Ready for Claiming and fully settled.'],
 ['unpaid Ready installment','ready_for_claiming',{arrangement:'installments',settled:false,closed_at:null},'Your claim credential becomes available only when this order is Ready for Claiming and fully settled.'],
 ['settled but Processing installment','processing',{arrangement:'installments',settled:true,closed_at:null},'Your claim credential becomes available only when this order is Ready for Claiming and fully settled.'],
 ['closed Ready installment','ready_for_claiming',{arrangement:'installments',settled:true,closed_at:'2026-10-12T01:00:00Z'},'This order is Cancelled — Not Fulfilled. Claiming is unavailable.'],
 ['completed installment','completed',{arrangement:'installments',settled:true,closed_at:null},'This order has been claimed and its credential is invalid.'],
 ['legacy full-payment order','confirmed',null,'Your claim token will appear here once the order is ready for pickup.']
])test('customer claim placeholder: '+label,()=>assert.equal(claimPlaceholder({status},financial),expected))
