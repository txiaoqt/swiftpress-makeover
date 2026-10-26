// Focused pure-contract checks. No database, network, build output or application execution.
// Uses an already installed TypeScript runner; never downloads dependencies.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require(process.env.SWIFTPRESS_TEST_TYPESCRIPT_PATH || 'typescript')
const modules = new Map()
function load(file) {
  file = path.resolve(file)
  if (modules.has(file)) return modules.get(file).exports
  const module = {exports:{}}; modules.set(file,module)
  const js = ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
  vm.runInThisContext('(function(require,module,exports){'+js+'\n})',{filename:file})(name => {
    assert.ok(name.startsWith('.'),'Only pure local modules may be loaded')
    return load(path.resolve(path.dirname(file),name+'.ts'))
  },module,module.exports)
  return module.exports
}
const {parseManualPaymentReview,parseManualFiles} = load('lib/staff/manual-contract.ts')
const {parseManualOriginReport} = load('lib/reporting/manual-origin.ts')
const id='2debd10f-f354-4a45-bf9b-fba37e765790',other='42cde40c-13e8-41c9-b18a-9f9b4e81e710'
const review=()=>({state:'awaiting_payment',submission_id:id,amount:'20.00',quote_fingerprint:'a'.repeat(64),gcash:null})
test('payment review accepts exact locked full amount and scope',()=>assert.equal(parseManualPaymentReview(review(),id).amount,'20.00'))
test('payment review rejects cross-order and unknown response fields',()=>{
  assert.equal(parseManualPaymentReview(review(),other),null)
  assert.equal(parseManualPaymentReview({...review(),provider:'paymongo'},id),null)
})
test('payment review rejects zero, non-finite, numeric and imprecise totals',()=>{
  for(const amount of ['0.00','20.001',20,'Infinity','1e309','9'.repeat(310)+'.00'])assert.equal(parseManualPaymentReview({...review(),amount},id),null)
})
test('shop-owned QR requires a credential-free HTTPS asset without a configuration system',()=>{
  const gcash={merchant_name:'Shop',asset_url:'https://example.invalid/shop.png'}
  assert.ok(parseManualPaymentReview({...review(),gcash},id))
  assert.equal(parseManualPaymentReview({...review(),gcash:{...gcash,version:other}},id),null)
  for(const asset_url of ['http://example.invalid/shop.png','https://user:secret@example.invalid/shop.png','https://example.invalid/shop.png?token=secret'])assert.equal(parseManualPaymentReview({...review(),gcash:{...gcash,asset_url}},id),null)
})
test('confirmed recovery requires canonical UUID identities',()=>{
  const r={state:'confirmed',submission_id:id,order_id:other,payment_id:id}
  assert.ok(parseManualPaymentReview(r,id));assert.equal(parseManualPaymentReview({...r,payment_id:'fake'},id),null)
})
test('file registration does not imply validation or analysis completion',()=>{
  const r={submission_id:id,files:[{id:other,name:'synthetic.pdf',validation_status:'pending',validation_message:null,analysis_status:null,total_pages:null}]}
  assert.equal(parseManualFiles(r,id)[0].validationStatus,'pending')
  assert.equal(parseManualFiles({...r,submission_id:other},id),null)
  assert.equal(parseManualFiles({...r,files:[{...r.files[0],analysis_status:'fabricated'}]},id),null)
  assert.equal(parseManualFiles({...r,files:[r.files[0],r.files[0]]},id),null)
})
function totals(){return {operating_collections:20,cancelled_order_receipts:0,other_verified_receipts:0,gross_verified_receipts:20,operating_payment_count:1,cancelled_payment_count:0,other_payment_count:0,gross_payment_count:1,integrity_exception_count:0,open_order_exceptional:0,submission_only_exceptional:0,integrity_exception:0}}
function projection(){return {version:3,financial_contract_version:2,branch_id:id,start_date:'2026-10-19',end_date:'2026-10-19',origin_receipts:[{origin:'staff_initiated',order_type:'walk_in',method:'cash',category:'operating',receipt_count:1,amount:20}],financial_reconciliation:{totals:totals(),partitions:[{...totals(),branch_id:id,activity_date:'2026-10-19',method:'cash',service_code:'bw_print',order_type:'walk_in',customer_id:null}],cancellations_in_period:0,currently_cancelled_orders:0}}}
const parse=r=>parseManualOriginReport(r,id,'2026-10-19','2026-10-19')
test('origin V3 preserves and reconciles MR08 V2 Walk-in totals',()=>assert.equal(parse(projection()).financial_reconciliation.totals.operating_collections,20))
test('origin projection rejects wrong branch, period and financial version',()=>{
  for(const patch of [{branch_id:other},{start_date:'2026-10-18'},{financial_contract_version:3}])assert.throws(()=>parse({...projection(),...patch}))
})
test('origin audit rejects duplicate and missing receipts',()=>{
  const r=projection();r.origin_receipts.push({...r.origin_receipts[0]});assert.throws(()=>parse(r))
  assert.throws(()=>parse({...projection(),origin_receipts:[]}))
})
test('Manual origin cannot be reclassified as Registered or online GCash',()=>{
  for(const patch of [{order_type:'registered'},{method:'gcash_online'}]){const r=projection();Object.assign(r.origin_receipts[0],patch);assert.throws(()=>parse(r))}
})
test('cancelled receipts cannot be silently counted as operating revenue',()=>{
  const r=projection();r.origin_receipts[0].category='cancelled';assert.throws(()=>parse(r))
})
test('origin reconciliation rejects amount/count disagreement and sub-cent values',()=>{
  for(const patch of [{amount:19},{receipt_count:2},{amount:20.001}]){const r=projection();Object.assign(r.origin_receipts[0],patch);assert.throws(()=>parse(r))}
})
const {manualUploadLinkDisplay}=load('lib/staff/manual-upload-link.ts')
const uploadLink=()=>({capabilityId:id,token:'b'.repeat(64),expiresAt:'2026-10-20T12:15:00Z',databaseNow:'2026-10-20T12:00:00Z'})
test('redisplay preserves the same URL, credential and original expiry across refresh',()=>{
  const first=manualUploadLinkDisplay(uploadLink(),'https://shop.example.invalid',150)
  const refreshed=manualUploadLinkDisplay({...uploadLink(),databaseNow:'2026-10-20T12:05:00Z'},'https://shop.example.invalid',300)
  assert.equal(first.url,refreshed.url)
  assert.equal(first.expires,refreshed.expires)
  assert.equal(first.remainingMs,899850)
  assert.equal(refreshed.remainingMs,599700)
  const url=new URL(refreshed.url)
  assert.equal(url.search,'');assert.equal(url.hash,'#'+'b'.repeat(64))
})
test('expiry or delayed responses cannot redisplay a credential as valid',()=>{
  assert.equal(manualUploadLinkDisplay(uploadLink(),'https://shop.example.invalid',900000),null)
  assert.equal(manualUploadLinkDisplay({...uploadLink(),databaseNow:uploadLink().expiresAt},'https://shop.example.invalid',0),null)
  assert.equal(manualUploadLinkDisplay({...uploadLink(),databaseNow:'2026-10-20T12:16:00Z'},'https://shop.example.invalid',0),null)
})
test('link display fails closed for malformed secrets, lifetimes and insecure origins',()=>{
  for(const change of [{token:'not-a-secret'},{capabilityId:'fake'},{expiresAt:'invalid'},{expiresAt:'2026-10-20T12:16:00Z'}])assert.throws(()=>manualUploadLinkDisplay({...uploadLink(),...change},'https://shop.example.invalid',0))
  for(const origin of ['http://shop.example.invalid','https://user:password@shop.example.invalid','https://shop.example.invalid?secret=value'])assert.throws(()=>manualUploadLinkDisplay(uploadLink(),origin,0))
  for(const duration of [-1,NaN,Infinity])assert.throws(()=>manualUploadLinkDisplay(uploadLink(),'https://shop.example.invalid',duration))
})
