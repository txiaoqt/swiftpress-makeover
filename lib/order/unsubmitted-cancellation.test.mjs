import test from 'node:test'
import assert from 'node:assert/strict'
import vm from 'node:vm'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
const ts = createRequire(import.meta.url)('typescript'), exports = {}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./unsubmitted-cancellation.ts', import.meta.url),'utf8'), {
 compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText, { exports })
const { cancellationDecision, runUnsubmittedCancellation } = exports
const base = { requested:true, submitted:false, paid:false, activeParticipants:false, paymentHandoff:false, explicit:false, payment:'none' }
for (const role of ['registered','guest']) {
 test(role+': abandoned unpaid draft can cancel even at payment_pending',()=>{
  for(const payment of ['none','noncollectible'])assert.equal(cancellationDecision({...base,payment}),'cancel')
 })
 test(role+': active other tabs/devices and external checkout remain protected',()=>{
  for(const patch of [{activeParticipants:true},{paymentHandoff:true},{requested:false},{submitted:true},{paid:true},{payment:'paid'}])
   assert.equal(cancellationDecision({...base,...patch}),'protected')
 })
 test(role+': explicit cancellation/logout overrides participation, never submitted or paid',()=>{
  assert.equal(cancellationDecision({...base,explicit:true,activeParticipants:true,paymentHandoff:true}),'cancel')
  for(const patch of [{submitted:true},{paid:true},{payment:'paid'}])assert.equal(cancellationDecision({...base,explicit:true,...patch}),'protected')
 })
 test(role+': collectible or uncertain payment requires reconciliation',()=>{
  for(const payment of ['unknown','collectible'])assert.equal(cancellationDecision({...base,payment}),'reconcile')
 })
}
test('bounded worker durably records outcomes and lost responses without deleting files',async()=>{
 for(const result of ['paid','noncollectible','unknown',new Error('lost response')]){
  const seen=[]
  await runUnsubmittedCancellation({claim:async()=>({submissionId:'draft',claimId:'claim'}),reconcile:async()=>{seen.push('provider');if(result instanceof Error)throw result;return result},finish:async(work,outcome)=>{seen.push(outcome);return true}},new AbortController().signal)
  assert.deepEqual(seen,['provider',result instanceof Error?'unknown':result])
 }
})
test('idle worker calls neither provider nor finalizer',async()=>{
 const fail=()=>{throw Error('unexpected call')}
 assert.equal((await runUnsubmittedCancellation({claim:async()=>null,reconcile:fail,finish:fail},new AbortController().signal)).status,'idle')
})
