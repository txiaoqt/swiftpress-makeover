import test from 'node:test'
import assert from 'node:assert/strict'
import vm from 'node:vm'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
const request={amountCentavos:10000,paymentId:'payment',submissionId:'submission',idempotencyKey:'original-key',successUrl:'https://example.invalid/success',cancelUrl:'https://example.invalid/cancel',serviceDisplayName:'Book Binding'}
function harness({begin={data:'started',error:null},observation={data:true,error:null},failure=null,open={data:true,error:null}}={}){
 const calls=[],logs=[],exports={};class PayMongoCheckoutError extends Error{constructor(category){super('safe error');this.category=category}}
 vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./customer-checkout.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,AbortSignal,console:{error:(...x)=>logs.push(x)},require:name=>{
  if(name==='server-only')return {}
  if(name==='../supabase/admin')return {createAdminClient:()=>({rpc:(name,args)=>({abortSignal:async()=>{calls.push({name,args});return name==='begin_customer_checkout'?begin:name==='customer_checkout_open'?open:observation}})})}
  if(name==='./paymongo')return {PayMongoCheckoutError,createPayMongoCheckout:async input=>{calls.push({name:'provider',input});if(failure)throw failure==='network'?Error('untrusted provider payload'):new PayMongoCheckoutError(failure);return {id:'cs_synthetic',checkoutUrl:'https://checkout.paymongo.com/synthetic',livemode:false}}}
  throw Error(name)
 }})
 return {...exports,calls,logs}
}
test('journal records the exact immutable checkout request before provider dispatch',async()=>{const h=harness();await h.createCustomerCheckout(request);assert.deepEqual(h.calls.map(c=>c.name),['begin_customer_checkout','provider','record_customer_checkout']);assert.equal(h.calls[0].args.p_request,request);assert.equal(h.calls[2].args.p_checkout_id,'cs_synthetic')})
for(const code of ['PGRST202','42883'])test('absent additive journal preserves baseline checkout: '+code,async()=>{const h=harness({begin:{data:null,error:{code}}});await h.createCustomerCheckout(request);assert.deepEqual(h.calls.map(c=>c.name),['begin_customer_checkout','provider'])})
for(const begin of [{data:'closed',error:null},{data:{state:'started'},error:null},{data:null,error:{code:'42501'}}])test('closed, denied and malformed journal prevent provider dispatch: '+JSON.stringify(begin),async()=>{const h=harness({begin});await assert.rejects(h.createCustomerCheckout(request));assert.equal(h.calls.length,1)})
for(const failure of ['configuration','rejected','unknown','invalid_response','network'])test('creation failures retain definitive versus uncertain evidence: '+failure,async()=>{const h=harness({failure});await assert.rejects(h.createCustomerCheckout(request));assert.equal(h.calls.at(-1).args.p_state,['configuration','rejected'].includes(failure)?'rejected':'unknown');assert.ok(!JSON.stringify(h.logs).includes('untrusted provider payload'))})
test('lost journal attachment is uncertainty, never assumed noncollectibility',async()=>{const h=harness({observation:{data:false,error:null}});await assert.rejects(h.createCustomerCheckout(request));assert.equal(h.calls.at(-1).args.p_state,'unknown')})
for(const [open,expected] of [[{data:null,error:{code:'PGRST202'}},true],[{data:false,error:null},false],[{data:{open:true},error:null},false],[{data:null,error:{code:'42501'}},false]])test('only absent contract preserves checkout admission: '+JSON.stringify(open),async()=>{const h=harness({open});assert.equal(await h.customerCheckoutOpen('submission'),expected)})
