import test from 'node:test'
import assert from 'node:assert/strict'
import {createHmac} from 'node:crypto'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
// Next supplies server-only at build time; remove only that import in this in-memory Node harness.
const source=readFileSync(new URL('../../lib/payments/paymongo.ts',import.meta.url),'utf8').replace("import 'server-only'",'')
const compiled=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText
const {parsePayMongoPaidEvents,parsePayMongoPaidEvent,verifyPayMongoWebhookSignature,createPayMongoCheckout}=await import('data:text/javascript;base64,'+Buffer.from(compiled).toString('base64'))
process.env.PAYMONGO_MODE='test'
process.env.PAYMONGO_WEBHOOK_SECRET='MR08-isolated-synthetic-webhook-secret'
process.env.PAYMONGO_SECRET_KEY='sk_test_MR08synthetic'
const payment=(id,amount=50001)=>({id,attributes:{status:'paid',amount,currency:'PHP',source:{type:'gcash'},paid_at:1791766800}})
const event=payments=>({data:{id:'evt_MR08',attributes:{type:'checkout_session.payment.paid',livemode:false,
 data:{id:'cs_MR08',attributes:{reference_number:'00000000-0000-0000-0000-000000216010',
 metadata:{payment_id:'00000000-0000-0000-0000-000000216010',submission_id:'00000000-0000-0000-0000-000000216011'},payments}}}}})
test('one paid receipt retains existing single-event contract',()=>{
 const value=event([payment('pay_first')]);assert.equal(parsePayMongoPaidEvent(value).providerPaymentId,'pay_first')
 assert.equal(parsePayMongoPaidEvents(value).length,1)
})
test('every distinct paid provider receipt is returned for idempotent accounting',()=>{
 const value=event([payment('pay_first'),payment('pay_second')]);assert.deepEqual(parsePayMongoPaidEvents(value).map(p=>p.providerPaymentId),['pay_first','pay_second'])
 assert.equal(parsePayMongoPaidEvent(value),null)
})
test('a malformed paid receipt fails the entire present event closed',()=>{
 assert.equal(parsePayMongoPaidEvents(event([payment('pay_first'),payment('bad_id')])),null)
 assert.equal(parsePayMongoPaidEvents(event([payment('pay_first'),payment('pay_bad',0)])),null)
})
test('failed attempts are not counted as collected funds',()=>{
 const failed=payment('pay_failed');failed.attributes.status='failed'
 assert.equal(parsePayMongoPaidEvents(event([failed,payment('pay_first')])).length,1)
})
test('signature is mode-specific, raw-body exact and bounded by age',()=>{
 const raw=JSON.stringify(event([payment('pay_first')])),now=1791766800
 const sig=createHmac('sha256',process.env.PAYMONGO_WEBHOOK_SECRET).update(now+'.'+raw).digest('hex')
 assert.equal(verifyPayMongoWebhookSignature(raw,'t='+now+',te='+sig,now),true)
 assert.equal(verifyPayMongoWebhookSignature(raw+' ','t='+now+',te='+sig,now),false)
 assert.equal(verifyPayMongoWebhookSignature(raw,'t='+now+',li='+sig,now),false)
 assert.equal(verifyPayMongoWebhookSignature(raw,'t='+now+',te='+sig,now+301),false)
})
test('checkout sends the exact amount and explicitly absorbs provider fees without network access',async()=>{
 const original=globalThis.fetch
 globalThis.fetch=async(_url,init)=>{const body=JSON.parse(init.body).data.attributes
  assert.equal(body.pass_on_fees,false);assert.equal(body.line_items[0].amount,50001)
  assert.deepEqual(body.payment_method_types,['gcash'])
  return new Response(JSON.stringify({data:{id:'cs_synthetic',attributes:{checkout_url:'https://checkout.paymongo.com/synthetic',livemode:false}}}))}
 try{await createPayMongoCheckout({amountCentavos:50001,paymentId:'synthetic-id',submissionId:'synthetic-submission',idempotencyKey:'synthetic-request',successUrl:'https://example.invalid/success',cancelUrl:'https://example.invalid/cancel',serviceDisplayName:'Book Binding'})}
 finally{globalThis.fetch=original}
})
