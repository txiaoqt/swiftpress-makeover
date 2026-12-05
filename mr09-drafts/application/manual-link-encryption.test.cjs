// Actual Node AES-GCM plus mocked server/RPC boundary; no SQL or network.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const crypto = require('node:crypto')
const ts = require(process.env.SWIFTPRESS_TEST_TYPESCRIPT_PATH || 'typescript')
function load(file, dependencies) {
  const output = ts.transpileModule(fs.readFileSync(file,'utf8'), {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}})
  const module = {exports:{}}
  vm.runInThisContext('(function(require,module,exports){'+output.outputText+'\n})',{filename:file})(name=>{
    if(name==='server-only')return {}
    if(name==='node:crypto')return crypto
    if(Object.hasOwn(dependencies,name))return dependencies[name]
    throw new Error('Unexpected dependency')
  },module,module.exports)
  return module.exports
}
const encryption=load('lib/staff/manual-link-crypto.ts',{})
const id='2debd10f-f354-4a45-bf9b-fba37e765790', other='42cde40c-13e8-41c9-b18a-9f9b4e81e710'
const originalKey=process.env.SWIFTPRESS_MANUAL_LINK_KEY, originalEnv=process.env.NODE_ENV
test('Manual server credential security',async t=>{
  process.env.SWIFTPRESS_MANUAL_LINK_KEY=crypto.randomBytes(32).toString('hex')
  process.env.NODE_ENV='development'
  try {
    const evidence=encryption.createManualLinkEvidence(id)
    const recover=()=>encryption.recoverManualLinkToken(id,evidence.capabilityId,evidence.ciphertext,evidence.digest)
    await t.test('valid issuance and two identical recoveries',()=>{
      assert.equal(recover(),recover());assert.match(recover(),/^[0-9a-f]{64}$/)
      assert.equal(crypto.createHash('sha256').update(recover()).digest('hex'),evidence.digest)
      assert.ok(!evidence.ciphertext.includes(recover()))
    })
    await t.test('independent random nonces and credentials',()=>{
      const second=encryption.createManualLinkEvidence(id)
      assert.notEqual(second.digest,evidence.digest);assert.notEqual(second.ciphertext.split('.')[1],evidence.ciphertext.split('.')[1])
    })
    await t.test('cross-submission and capability substitution rejected',()=>{
      assert.throws(()=>encryption.recoverManualLinkToken(other,evidence.capabilityId,evidence.ciphertext,evidence.digest))
      assert.throws(()=>encryption.recoverManualLinkToken(id,other,evidence.ciphertext,evidence.digest))
    })
    await t.test('ciphertext, nonce, tag, version and digest tampering rejected',()=>{
      for(const index of [1,2,3]){
        const fields=evidence.ciphertext.split('.');fields[index]=(fields[index][0]==='0'?'1':'0')+fields[index].slice(1)
        assert.throws(()=>encryption.recoverManualLinkToken(id,evidence.capabilityId,fields.join('.'),evidence.digest))
      }
      assert.throws(()=>encryption.recoverManualLinkToken(id,evidence.capabilityId,evidence.ciphertext.replace('v1','v2'),evidence.digest))
      assert.throws(()=>encryption.recoverManualLinkToken(id,evidence.capabilityId,evidence.ciphertext,'0'.repeat(64)))
    })
    await t.test('missing, malformed and wrong keys fail closed without sensitive diagnostics',()=>{
      const saved=process.env.SWIFTPRESS_MANUAL_LINK_KEY
      for(const value of ['', 'bad', crypto.randomBytes(32).toString('hex')]){
        process.env.SWIFTPRESS_MANUAL_LINK_KEY=value
        assert.throws(recover,e=>e.message==='Secure upload credential unavailable.')
        if(value.length!==64)assert.throws(()=>encryption.createManualLinkEvidence(id))
      }
      process.env.SWIFTPRESS_MANUAL_LINK_KEY=saved
    })
    let stored=null,calls=[],deny=false,closed=false,fail=false,closeAfterRead=false
    const rpc=async(name,args)=>{
      calls.push({name,args})
      if(fail)return {data:null,error:{message:'SENSITIVE_DATABASE_DETAIL'}}
      if(closed)return {data:null,error:null}
      if(args.p_create&&!stored)stored={submission_id:id,branch_id:other,capability_id:args.p_capability_id,
        ciphertext:args.p_ciphertext,digest:args.p_digest,created_at:'2026-10-26T00:00:00Z',
        expires_at:'2026-10-26T00:15:00Z',database_now:'2026-10-26T00:00:01Z'}
      const result={data:stored,error:null}
      if(closeAfterRead){closed=true;closeAfterRead=false}
      return result
    }
    const server=load('lib/staff/manual-link-server.ts',{
      '../auth/branch-admin':{requireBranchAdmin:async()=>{if(deny)throw new Error('denied');return {branchId:other,supabase:{auth:{getUser:async()=>({data:{user:{id}},error:null})}}}}},
      '../supabase/admin':{createAdminClient:()=>({rpc})},
      './manual-drafts':{isManualDraftId:v=>typeof v==='string'&&/^[0-9a-f-]{36}$/.test(v)},
      './manual-contract':{manualRecord:v=>!!v&&typeof v==='object'&&!Array.isArray(v)},
      './manual-link-crypto':encryption,
    })
    await t.test('lost-response retry and refresh recover original credential without renewal (mock RPC)',async()=>{
      const first=await server.manualLinkForStaff(id,true)
      assert.deepEqual(await server.manualLinkForStaff(id,true),first)
      assert.deepEqual(await server.manualLinkForStaff(id,false),first)
      assert.deepEqual(await server.manualLinkForStaff(id,false),first)
      assert.equal(first.expiresAt,'2026-10-26T00:15:00Z')
      assert.ok(calls.every(c=>!Object.values(c.args).includes(first.token)))
    })
    await t.test('simultaneous server calls consume the same winning envelope (mock RPC, not database concurrency)',async()=>{
      stored=null
      const [first,second]=await Promise.all([server.manualLinkForStaff(id,true),server.manualLinkForStaff(id,true)])
      assert.deepEqual(first,second)
      assert.equal(stored.capability_id,first.capabilityId)
    })
    await t.test('authorization fails before privileged RPC',async()=>{
      deny=true;const before=calls.length;await assert.rejects(()=>server.manualLinkForStaff(id,true));assert.equal(calls.length,before);deny=false
    })
    await t.test('RPC transaction failure exposes generic message, no success',async()=>{
      fail=true;await assert.rejects(()=>server.manualLinkForStaff(id,true),e=>!e.message.includes('SENSITIVE'));fail=false
    })
    await t.test('closure after first read returns no token',async()=>{
      const savedStored=stored;stored={...stored,database_now:'2026-10-26T00:16:00Z'}
      await assert.rejects(()=>server.manualLinkForStaff(id,false));stored=savedStored
      closed=true;assert.equal(await server.manualLinkForStaff(id,false),null);closed=false
      closeAfterRead=true;assert.equal(await server.manualLinkForStaff(id,false),null);closed=false
    })
    await t.test('cross-branch envelope rejected',async()=>{
      const saved=stored;stored={...stored,branch_id:id};await assert.rejects(()=>server.manualLinkForStaff(id,false));stored=saved
    })
    await t.test('missing key prevents issuance RPC',async()=>{
      const saved=process.env.SWIFTPRESS_MANUAL_LINK_KEY;delete process.env.SWIFTPRESS_MANUAL_LINK_KEY
      const before=calls.length;await assert.rejects(()=>server.manualLinkForStaff(id,true));assert.equal(calls.length,before)
      process.env.SWIFTPRESS_MANUAL_LINK_KEY=saved
    })
    await t.test('production retains authorized encrypted recovery and never sends plaintext to RPC',async()=>{
      process.env.NODE_ENV='production';const before=calls.length
      const recovered=await server.manualLinkForStaff(id,true)
      assert.ok(recovered);assert.ok(calls.length>before)
      assert.equal(recovered.expiresAt,stored.expires_at)
      assert.ok(calls.slice(before).every(c=>!Object.values(c.args).includes(recovered.token)))
      deny=true;const deniedAt=calls.length
      await assert.rejects(()=>server.manualLinkForStaff(id,true));assert.equal(calls.length,deniedAt);deny=false
    })
  } finally {
    if(originalKey===undefined)delete process.env.SWIFTPRESS_MANUAL_LINK_KEY;else process.env.SWIFTPRESS_MANUAL_LINK_KEY=originalKey
    if(originalEnv===undefined)delete process.env.NODE_ENV;else process.env.NODE_ENV=originalEnv
  }
})
