import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
const exports={};const budgets=[]
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./bounded-fetch.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,URL,Request,AbortSignal:{timeout:ms=>{budgets.push(ms);return AbortSignal.timeout(20)},any:signals=>AbortSignal.any(signals)}})
const {boundedProviderFetch,providerDeadlineMs}=exports
const url='https://provider.example.invalid/rest/v1/rpc/protected_write'
test('RPC and Auth have finite transport budgets; Storage retains its upload budget',()=>{
 assert.equal(providerDeadlineMs(url),15000)
 assert.equal(providerDeadlineMs(new Request('https://provider.example.invalid/auth/v1/token')),15000)
 assert.equal(providerDeadlineMs(new URL('https://provider.example.invalid/storage/v1/object/order-files/a')),120000)
})
test('a hanging write times out once and is never resent',async()=>{
 let calls=0;const keepAlive=setTimeout(()=>{},1000)
 try {await assert.rejects(boundedProviderFetch(async(_input,init)=>{calls++;return new Promise((_,reject)=>init.signal.addEventListener('abort',()=>reject(init.signal.reason),{once:true}))})(url,{method:'POST',body:'protected'}),{name:'TimeoutError'});assert.equal(calls,1)}finally{clearTimeout(keepAlive)}
})
test('caller cancellation and Request cancellation remain effective',async()=>{
 for(const request of [false,true]){
  const caller=new AbortController();caller.abort(new Error('caller cancelled'));let observed
  await boundedProviderFetch(async(_input,init)=>{observed=init.signal;return new Response('ok')})(request?new Request(url,{signal:caller.signal}):url,request?{}:{signal:caller.signal})
  assert.equal(observed.aborted,true);assert.equal(observed.reason,caller.signal.reason)
 }
})
test('deadline remains attached to the response body after headers arrive',async()=>{
 let signal;const keepAlive=setTimeout(()=>{},1000)
 try{const response=await boundedProviderFetch(async(_input,init)=>{signal=init.signal;return new Response(new ReadableStream({start(controller){signal.addEventListener('abort',()=>controller.error(signal.reason),{once:true})}}))})(url);await assert.rejects(response.text(),{name:'TimeoutError'});assert.equal(signal.aborted,true)}finally{clearTimeout(keepAlive)}
})
