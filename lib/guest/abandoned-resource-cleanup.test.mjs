import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import {createRequire} from 'node:module'
import vm from 'node:vm'

const source=readFileSync(new URL('./abandoned-resource-cleanup.ts',import.meta.url),'utf8')
function load(){const exports={};vm.runInNewContext(createRequire(import.meta.url)('typescript').transpileModule(source,{compilerOptions:{module:1}}).outputText,{exports,require:name=>{assert.equal(name,'server-only','disabled legacy transport must not construct a service or Storage client');return {}}});return exports}

test('quarantined Guest cleanup cannot claim, release, finalize or delete any object',async()=>{
  const api=load(), result=await api.cleanupGuestAbandonedResources(1)
  assert.equal(result.claimed,0)
  assert.equal(result.finalized,0)
  assert.equal(result.retryable,0)
  assert.deepEqual(Object.keys(result).sort(),['claimed','finalized','retryable'])
})

test('Guest cleanup remains server-only and consumes no bucket/path authority',()=>{
  assert.match(source,/import 'server-only'/)
  assert.doesNotMatch(source,/createAdminClient|\.storage|\.remove\(|\.rpc\(/)
  assert.doesNotMatch(source,/process\.env/)
})

test('disabled cleanup never claims metadata absence or erases retry evidence',async()=>{
  const result=await load().cleanupGuestAbandonedResources(100)
  assert.equal(result.finalized,0)
  assert.equal(result.claimed,0)
  assert.doesNotMatch(source,/finalize_guest_|release_guest_|claim_guest_/)
})

test('legacy cleanup bounds remain enforced before any privileged operation',async()=>{
  const api=load()
  for(const invalid of [0,101,-1,1.5,NaN,'1'])await assert.rejects(()=>api.cleanupGuestAbandonedResources(invalid),/batch size is invalid/)
  assert.equal((await api.cleanupGuestAbandonedResources()).finalized,0)
})
