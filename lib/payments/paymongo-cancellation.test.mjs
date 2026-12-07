import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
const source=readFileSync(new URL('./paymongo.ts',import.meta.url),'utf8').replace("import 'server-only'",'')
const {closePayMongoCheckout}=await import('data:text/javascript;base64,'+Buffer.from(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.ESNext,target:ts.ScriptTarget.ES2022}}).outputText).toString('base64'))
process.env.PAYMONGO_MODE='test';process.env.PAYMONGO_SECRET_KEY='sk_test_synthetic'
const attrs=(status,intent='cancelled',payments=[])=>({status,livemode:false,payment_intent:{attributes:{status:intent}},payments})
async function observe(responses){const original=globalThis.fetch,calls=[];globalThis.fetch=async(url,init)=>{calls.push([url,init.method]);const value=responses.shift();if(value instanceof Error)throw value;return new Response(JSON.stringify({data:{id:'cs_synthetic',attributes:value}}),{status:200})};try{return {state:await closePayMongoCheckout('cs_synthetic',new AbortController().signal),calls}}finally{globalThis.fetch=original}}
test('active checkout is expired and independently read again',async()=>{const r=await observe([attrs('active','awaiting_next_action'),attrs('expired'),attrs('expired')]);assert.equal(r.state,'noncollectible');assert.deepEqual(r.calls.map(x=>x[1]),['GET','POST','GET'])})
test('paid callback evidence wins before expiration',async()=>{const r=await observe([attrs('active','succeeded')]);assert.equal(r.state,'paid');assert.equal(r.calls.length,1)})
test('an in-flight payment that wins the expiry race remains protected',async()=>{assert.equal((await observe([attrs('active','awaiting_next_action'),attrs('active','processing'),attrs('active','succeeded')])).state,'paid')})
for(const value of [attrs('expired','processing'),attrs('expired','awaiting_payment_method'),{status:'expired',livemode:false},attrs('expired','cancelled',[{attributes:{status:'pending'}}]),{...attrs('expired'),livemode:true}])test('incomplete or ongoing provider state supplies no finality: '+JSON.stringify(value),async()=>{assert.equal((await observe([value])).state,'unknown')})
test('expired session may contain only failed historical attempts',async()=>{assert.equal((await observe([attrs('expired','cancelled',[{attributes:{status:'failed'}}])])).state,'noncollectible')})
