/** Real pinned LOCAL Storage contract qualification. Synthetic objects only.
 * Separately verifies provider semantics; does not substitute for SQL eligibility.
 * No SQL Storage DELETE, hosted connection, arbitrary bucket or path input.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
import { verify, docker, storage, storageRequest as api } from './256_local_environment.mjs'
verify()
const ts=createRequire(import.meta.url)('typescript'),exports={}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../../../lib/files/abandoned-draft-versioned-storage.ts',import.meta.url),'utf8'),
 {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,URL,TextDecoder,Uint8Array})
const transport=exports.versionedStorageRemoval('https://retention.local.invalid','opaque-local-test-key',async(url,init={})=>{
 assert.ok(String(url).startsWith('https://retention.local.invalid/storage/v1/'))
 const r=api(init.method??'GET',String(url).slice('https://retention.local.invalid/storage/v1'.length),init.body?JSON.parse(init.body):undefined)
 return new Response(r.body,{status:r.status,headers:r.headers})
})
assert.equal(await transport.available(),true,'Actual pinned version and private bucket required')
const prefix='retention-provider-qualification/'+randomUUID(),bytes='%PDF-1.4\nSynthetic local retention proof\n'
function info(path){const r=api('GET','/object/info/authenticated/order-files/'+path);assert.equal(r.status,200);return JSON.parse(r.body)}
function claim(path){const o=info(path);return {path,object_id:o.id,storage_version:o.version,bytes:o.size}}
function upload(path,body=bytes,upsert=false){assert.ok(path.startsWith(prefix));const r=api('POST','/object/order-files/'+path,body,{'x-upsert':String(upsert)});assert.equal(r.status,200,'Local upload failed');return claim(path)}
function backendExists(c){
 const code="const x=JSON.parse(require('fs').readFileSync(0,'utf8'));console.log(require('fs').existsSync('/var/lib/storage/retention-p1-local/retention-p1-local/order-files/'+x.path+'/'+x.storage_version))"
 return docker(['exec','-i',storage,'node','-e',code],JSON.stringify(c))==='true'
}
const results=[]
async function check(name,fn){await fn();results.push({name,passed:true});console.log('PASS '+name)}
await check('qualified generation physically unlinked and API absent',async()=>{
 const c=upload(prefix+'/eligible.pdf');assert.equal(backendExists(c),true)
 assert.equal((await transport.remove(c)).outcome,'acknowledged')
 assert.ok(await transport.absent(c));assert.equal(backendExists(c),false)
})
await check('replacement between precheck and DELETE survives atomic version predicate',async()=>{
 const old=upload(prefix+'/replacement.pdf'),current=upload(old.path,bytes+'replacement',true)
 assert.notEqual(current.storage_version,old.storage_version)
 assert.equal((await transport.remove(old)).outcome,'identity_mismatch')
 assert.equal(info(old.path).version,current.storage_version);assert.equal(backendExists(current),true)
 assert.equal((await transport.remove(current)).outcome,'acknowledged')
})
await check('duplicate stale DELETE cannot delete a new generation',async()=>{
 const old=upload(prefix+'/duplicate.pdf');assert.equal((await transport.remove(old)).outcome,'acknowledged')
 const current=upload(old.path,bytes+'new')
 assert.equal((await transport.remove(old)).outcome,'identity_mismatch')
 assert.equal(info(old.path).version,current.storage_version);assert.equal(backendExists(current),true)
 assert.equal((await transport.remove(current)).outcome,'acknowledged')
})
await check('signed upload capability can recreate path after exact generation deletion',async()=>{
 const path=prefix+'/signed.pdf',signed=api('POST','/object/upload/sign/order-files/'+path,{})
 assert.equal(signed.status,200)
 const data=JSON.parse(signed.body),url=data.url??data.signedURL
 assert.equal(typeof url,'string')
 const token=new URL('http://local'+url).searchParams.get('token')
 assert.ok(token)
 const route='/object/upload/sign/order-files/'+path+'?token='+encodeURIComponent(token)
 assert.equal(api('PUT',route,bytes).status,200)
 const first=claim(path);assert.equal((await transport.remove(first)).outcome,'acknowledged')
 assert.equal(backendExists(first),false)
 assert.equal(api('PUT',route,bytes+'later transfer').status,200,'Capability was not a single-use revocation fence')
 const second=claim(path);assert.notEqual(second.storage_version,first.storage_version)
 assert.equal(backendExists(second),true)
 assert.equal((await transport.remove(first)).outcome,'identity_mismatch')
 assert.equal(backendExists(second),true)
 assert.equal((await transport.remove(second)).outcome,'acknowledged')
})
const folder=new URL('../../operations/file-retention-package1/',import.meta.url)
mkdirSync(folder,{recursive:true})
writeFileSync(new URL('storage-provider-result.json',folder),JSON.stringify({provider:'supabase/storage-api:v1.80.2',backend:'file',
 realAPI:true,backendFilesIndependentlyChecked:true,databaseEligibilityIntegrated:false,physicalErasureClaimForProduction:false,results},null,2)+'\n')
