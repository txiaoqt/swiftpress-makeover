import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import ts from 'typescript'
const require = createRequire(import.meta.url)
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const sid = '00000000-0000-0000-0000-000000700101'
const order = '00000000-0000-0000-0000-000000700501'
const pid = '00000000-0000-0000-0000-000000700401'
class PayMongoCheckoutError extends Error {
  constructor(httpStatus) {
    super('private provider diagnostic')
    this.httpStatus = httpStatus
  }
}
function harness(overrides = {}) {
  const state = { data: { submission_id:sid, submission_status:'payment_pending', total_amount:'100.00', payment_arrangement:'full', payment_id:pid, payment_status:'pending', order_id:null, order_reference:null, order_status:null }, error:null, financial:null, signedIn:true, calls:[], checkout:null, ...overrides }
  const panel = () => null
  const navigation = { redirect: value => { throw Error('REDIRECT:'+value) }, notFound: () => { throw Error('NOT_FOUND') } }
  const supabase = { rpc: async (name, args) => {
    state.calls.push({name,args})
    if(name==='gcash_simulation_mode')return {data:state.enabled??false,error:null}
    if (name === 'get_registered_customer_payment_state') return {data:state.data,error:state.error}
    if (name === 'get_or_create_registered_customer_paymongo_payment') return { data:{payment_id:pid,installment_kind:'full',idempotency_key:'unchanged-existing-request-key',amount_centavos:10000,service_display_name:'Book Binding'},error:null }
    if (name === 'attach_registered_customer_paymongo_checkout') return {data:{checkout_url:'https://checkout.paymongo.com/cs_ReturnTest'},error:null}
    throw Error('Unexpected RPC: '+name)
  } }
  const cache = new Map()
  function load(file) {
    if (cache.has(file)) return cache.get(file)
    const module = {exports:{}}
    const code = ts.transpileModule(readFileSync(file,'utf8'), {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
    new Function('module','exports','require',code)(module,module.exports,request => {
      if(request === 'react/jsx-runtime') return require(request)
      if(request === '@/web/nav') return navigation
      if(request.endsWith('/customer-branding-header')) return {CustomerHeader:()=>null}
      if(request.endsWith('/payment-panel')) return {PaymentPanel:panel}
      if(request.endsWith('/auth/registered-customer')) return {requireRegisteredCustomer:async()=>{if(!state.signedIn)navigation.redirect('/login');return {supabase,customerId:'owner'}}}
      if(request.endsWith('/customer-checkout')) return {customerCheckoutOpen:async()=>true,createCustomerCheckout:async input=>{state.checkout=input;if(state.checkoutFailure)throw state.checkoutFailure;return {id:'cs_ReturnTest',checkoutUrl:'https://checkout.paymongo.com/cs_ReturnTest'}}}
      if(request.endsWith('/paymongo')) return {PayMongoCheckoutError,createPayMongoCheckout:async input=>{state.checkout=input;return {id:'cs_ReturnTest',checkoutUrl:'https://checkout.paymongo.com/cs_ReturnTest'}}}
      if(request.endsWith('/supabase/admin'))return {createAdminClient:()=>({rpc:async(name,args)=>{assert.equal(name,'settle_gcash_simulation');state.settled=args;return {data:order,error:null}}})}
      if(request.endsWith('/supabase/config')) return {getSiteUrl:()=> 'https://swiftpress.example'}
      if(request.endsWith('/mr08-financial-reader')) return {readFinancialState:async()=>state.financial}
      if(request.endsWith('/registered-order-rpc-diagnostic')) return {logRegisteredOrderRpcDiagnostic:()=>{}}
      if(request.startsWith('.')) return load(path.resolve(path.dirname(file),request+'.ts'))
      throw Error('Unexpected dependency: '+request)
    })
    cache.set(file,module.exports);return module.exports
  }
  const actions = load(path.join(root,'app/order/draft/[submissionId]/payment/actions.ts'))
  const page = load(path.join(root,'app/order/payment-return/[submissionId]/page.tsx')).default
  const render = () => page({params:Promise.resolve({submissionId:sid}),searchParams:Promise.resolve({returned:'success',status:'paid'})})
  return {state,actions,render,panel}
}
function findPanel(tree,panel) {
  if (!tree || typeof tree !== 'object') return null
  if (tree.type === panel) return tree
  const children = tree.props?.children
  for (const child of Array.isArray(children)?children:[children]) {const found=findPanel(child,panel);if(found)return found}
  return null
}
test('converted confirmed payment returns to the existing authorized order without draft-session RPC',async()=>{
  const h=harness();Object.assign(h.state.data,{submission_status:'converted',payment_status:'successful',order_id:order,order_status:'confirmed',order_reference:'ORD-RETURN-TEST'})
  await assert.rejects(h.render(),new RegExp('REDIRECT:/orders/'+order+'\\?confirmed=1'))
  assert.deepEqual(h.state.calls.map(c=>c.name),['get_registered_customer_payment_state'])
})
test('success URL parameters cannot promote a pending payment; existing verification panel is reused',async()=>{
  const h=harness();const panel=findPanel(await h.render(),h.panel)
  assert.ok(panel);assert.equal(panel.props.returnedFromPayMongo,true);assert.equal(panel.props.initialState.paymentStatus,'pending');assert.equal(panel.props.initialState.orderId,null)
  assert.deepEqual(h.state.calls.map(c=>c.name),['get_registered_customer_payment_state'])
})
test('foreign-customer denial from the authorized reader yields not found and no payment UI',async()=>{
  const h=harness({data:null,error:{code:'P0002',message:'SwiftPress payment state is unavailable'}})
  await assert.rejects(h.render(),/NOT_FOUND/);assert.equal(h.state.checkout,null)
})
test('unauthenticated return requires login before any payment read',async()=>{
  const h=harness({signedIn:false});await assert.rejects(h.render(),/REDIRECT:\/login/);assert.equal(h.state.calls.length,0)
})
test('initial checkout uses return route; existing-order balance return and cancel paths stay unchanged',async()=>{
  const first=harness();assert.equal((await first.actions.startPayMongoCheckout(sid)).status,'success')
  assert.equal(first.state.checkout.successUrl,'https://swiftpress.example/order/payment-return/'+sid+'?returned=success')
  assert.equal(first.state.checkout.cancelUrl,'https://swiftpress.example/order/draft/'+sid+'/review?payment=cancelled')
  const balance=harness({financial:{order_id:order,balance_due:true,collection_blocked:false}})
  assert.equal((await balance.actions.startPayMongoCheckout(sid)).status,'success')
  assert.equal(balance.state.checkout.successUrl,'https://swiftpress.example/orders/'+order+'?returned=success')
  assert.equal(balance.state.checkout.cancelUrl,'https://swiftpress.example/orders/'+order+'?payment=cancelled')
})

test('checkout authentication failure gives branch guidance without exposing diagnostics or attaching a session', async () => {
  const h = harness({checkoutFailure:new PayMongoCheckoutError(401)})
  const result = await h.actions.startPayMongoCheckout(sid)
  assert.equal(result.status, 'error')
  assert.match(result.message, /contact the branch/)
  assert.doesNotMatch(result.message, /private provider diagnostic/)
  assert.ok(!h.state.calls.some(call => call.name === 'attach_registered_customer_paymongo_checkout'))
  const uncertain = harness({checkoutFailure:new PayMongoCheckoutError(503)})
  assert.match((await uncertain.actions.startPayMongoCheckout(sid)).message, /temporarily unavailable/)
})

test('simulation verifies mode, owner, kind and price and excludes real checkout',async()=>{
  const h=harness({enabled:true,financial:{settled:false,collection_blocked:false}})
  assert.equal((await h.actions.startPayMongoCheckout(sid)).status,'error')
  assert.equal(await h.actions.simulateGcash(sid,1,'full'),null)
  assert.equal(await h.actions.simulateGcash(sid,10000,'balance'),null)
  assert.equal(h.state.settled,undefined)
  assert.equal(await h.actions.simulateGcash(sid,10000,'full'),order)
  assert.deepEqual(h.state.settled,{p_customer:'owner',p_submission:sid,p_payment:pid})
  assert.equal(h.state.checkout,null)
  h.state.enabled=false
  assert.equal(await h.actions.simulateGcash(sid,10000,'full'),null)
})
