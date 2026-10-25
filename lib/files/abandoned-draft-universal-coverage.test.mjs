import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import vm from 'node:vm'
const ts=createRequire(import.meta.url)('typescript')
function load(path,deps={}) {
 const exports={}
 vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path,import.meta.url),'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}
 }).outputText,{exports,require:name=>{assert.ok(Object.hasOwn(deps,name),name);return deps[name]}})
 return exports
}
const discovery=load('./abandoned-draft-storage-discovery.ts')
const previous=load('./abandoned-draft-eventual-cleanup.ts',{'./abandoned-draft-storage-discovery':discovery})
const {executeEventualRetry}=load('./abandoned-draft-eventual-retry.ts',{
 './abandoned-draft-storage-discovery':discovery,'./abandoned-draft-eventual-cleanup':previous})
const user='11111111-1111-4111-8111-111111111111'
const submission='22222222-2222-4222-8222-222222222222'
const file='33333333-3333-4333-8333-333333333333'
function claim(path,source_type='legacy',extra={}) {
 return {protocol:3,policy:'eventual_observation',bucket:'order-files',source_type,path,
 object_id:'44444444-4444-4444-8444-444444444444',
 attempt_id:file,execution_id:'55555555-5555-4555-8555-555555555555',
 claim_id:'66666666-6666-4666-8666-666666666666',
 submission_id:submission,storage_version:'version-1',bytes:7,probe_only:false,
 dispatch_before:new Date(Date.now()+60000).toISOString(),...extra}
}
function create(initial) {
 const claims=[...initial],observed=[]
 let deletes=0,allow=true,present=true
 let current=initial[0]
 const port={
  available:async()=>true,
  claim:async()=>{const c=claims.shift()??null;if(c)current=c;return c},
  info:async path=>({data:present?{id:current.object_id,bucketId:'order-files',
   name:path,version:current.storage_version,size:7}:null,error:present?null:{code:'NoSuchKey'}}),
  dispatch:async()=>allow,
  remove:async c=>{deletes++;present=false;return {outcome:'acknowledged',
   response:{status:200,objects:[{id:c.object_id,bucket_id:'order-files',
    name:c.path,version:c.storage_version,metadata:{size:c.bytes}}]}}},
  absent:async()=>present?null:{http_status:400,status:404,code:'NoSuchKey'},
  observe:async(c,outcome,evidence)=>{observed.push({outcome,evidence});return true}
 }
 return {port,claims,observed,run:()=>executeEventualRetry(port,new AbortController().signal),
  protect:()=>{allow=false},reappear:()=>{present=true},deletes:()=>deletes}
}
for(const [name,path,source_type] of [
 ['legacy Registered','registered/'+user+'/'+submission+'/1','legacy'],
 ['legacy Guest','walk-in/'+user+'/'+submission+'/1','legacy'],
 ['legacy preview','validation-previews/registered/'+submission+'/'+file+'.pdf','legacy'],
 ['managed Guest','walk-in/'+user+'/'+submission+'/1/'+file,undefined]
]) {
 test(name+' exact version and absence',async()=>{
  const f=create([claim(path,source_type)])
  assert.equal((await f.run()).status,'operationally_absent')
  assert.equal(f.deletes(),1)
 })
}
test('active/protected claim never deletes',async()=>{
 const f=create([claim('registered/'+user+'/'+submission+'/1')])
 f.protect()
 assert.equal((await f.run()).status,'protected')
 assert.equal(f.deletes(),0)
})
test('mismatched legacy submission is rejected',async()=>{
 const f=create([claim('registered/'+user+'/99999999-9999-4999-8999-999999999999/1')])
 await assert.rejects(f.run(),/Invalid eventual retry authorization/)
 assert.equal(f.deletes(),0)
})
test('lost response leads to later fresh retry',async()=>{
 const a=claim('registered/'+user+'/'+submission+'/1')
 const b=claim(a.path,'legacy',{execution_id:'77777777-7777-4777-8777-777777777777',
  claim_id:'88888888-8888-4888-8888-888888888888'})
 const f=create([a]);const remove=f.port.remove
 f.port.remove=async()=>{throw Error('lost response')}
 assert.equal((await f.run()).status,'retryable')
 assert.equal(f.observed[0].outcome,'uncertain')
 f.claims.push(b);f.port.remove=remove
 assert.equal((await f.run()).status,'operationally_absent')
 assert.equal(f.deletes(),1)
})
test('reappearing object with new version is cleaned with fresh claim',async()=>{
 const a=claim('walk-in/'+user+'/'+submission+'/1')
 const b=claim(a.path,'legacy',{object_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 storage_version:'version-2',execution_id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
 claim_id:'cccccccc-cccc-4ccc-8ccc-cccccccccccc'})
 const f=create([a])
 assert.equal((await f.run()).status,'operationally_absent')
 f.reappear();f.claims.push(b)
 assert.equal((await f.run()).status,'operationally_absent')
 assert.equal(f.deletes(),2)
})
test('simultaneous calls cannot take the same authorization',async()=>{
 const f=create([claim('registered/'+user+'/'+submission+'/1')])
 let entered,resume
 const waiting=new Promise(resolve=>{entered=resolve})
 const release=new Promise(resolve=>{resume=resolve})
 const original=f.port.remove
 f.port.remove=async c=>{entered();await release;return original(c)}
 const first=f.run();await waiting
 assert.equal((await f.run()).status,'idle')
 resume();assert.equal((await first).status,'operationally_absent')
 assert.equal(f.deletes(),1)
})
