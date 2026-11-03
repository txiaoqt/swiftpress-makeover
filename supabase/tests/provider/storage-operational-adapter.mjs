/** Current production adapter + executor against isolated real provider HTTP.
 * Database eligibility is covered separately by permanent SQL tests; this port
 * supplies synthetic authority, never a production claim or hosted endpoint.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { join } from 'node:path'
import vm from 'node:vm'
import { createClient } from '@supabase/supabase-js'
import { fixture } from './storage-generation-fixture.mjs'
const ts = createRequire(import.meta.url)('typescript')
function load(name, deps = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../../../lib/files/' + name, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, URL, TextDecoder, Uint8Array, Date, require: key => { assert.ok(Object.hasOwn(deps, key)); return deps[key] } })
  return exports
}
const { versionedStorageRemoval } = load('abandoned-draft-versioned-storage.ts')
const discovery = load('abandoned-draft-storage-discovery.ts')
const { executeFileRetentionCleanup } = load('file-retention-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const output = process.argv[2]
assert.ok(output && !process.argv[3], 'Supply an external local evidence directory')
const results = []
for (const [version, backend] of [['1.80.2', 'file'], ['1.84.25', 'file'], ['1.84.25', 's3-fault']]) {
  const f = fixture(version, backend); f.verify()
  if (backend === 's3-fault') {
    const { docker } = await import('./storage-generation-fixture.mjs')
    docker(['exec', f.storage, 'node', '-e', "fetch('http://127.0.0.1:9000/__mode',{method:'POST',body:'per-key-error'}).then(async r=>{if(!r.ok)process.exit(1);console.log(await r.text())})"])
  }
  const sid = randomUUID(), path = `registered/${randomUUID()}/${sid}/1/${randomUUID()}`
  const upload = f.request('POST', '/object/order-files/' + path, '%PDF-1.4\nSynthetic operational evidence\n', { 'x-upsert': 'false' })
  assert.equal(upload.status, 200, upload.body)
  const current = JSON.parse(f.request('GET', '/object/info/authenticated/order-files/' + path).body)
  const claim = { protocol: 1, cohort: 'retention', bucket: 'order-files', submission_id: sid, order_id: randomUUID(),
    claim_id: randomUUID(), path, object_id: current.id, storage_version: current.version, bytes: current.size,
    dispatch_before: new Date(Date.now() + 30_000).toISOString() }
  let deletes = 0, claimed = false, evidence
  const request = async (url, init = {}) => {
    assert.ok(String(url).startsWith('https://isolated.invalid/storage/v1/'))
    if (init.method === 'DELETE') {
      deletes++
      assert.deepEqual(JSON.parse(init.body), { prefixes: [{ path, versionId: current.version }] })
    }
    const r = f.request(init.method ?? 'GET', String(url).slice('https://isolated.invalid/storage/v1'.length), init.body ? JSON.parse(init.body) : undefined)
    return new Response(r.body, { status: r.status, headers: r.headers })
  }
  const removal = versionedStorageRemoval('https://isolated.invalid', 'synthetic-only', request)
  const sdk = createClient('https://isolated.invalid', 'synthetic-only', {
    global: { fetch: request }, auth: { persistSession: false, autoRefreshToken: false },
  })
  const port = {
    available: removal.available, claim: async () => { if (claimed) return null; claimed = true; return claim },
    info: p => sdk.storage.from('order-files').info(p), dispatch: async () => true,
    remove: removal.remove, absent: removal.absent,
    record: async (_c, outcome, e) => { evidence = { outcome, ...e }; return true },
  }
  const result = await executeFileRetentionCleanup(port, AbortSignal.timeout(30_000))
  assert.equal(result.status, 'operationally_absent', JSON.stringify(evidence))
  assert.equal(evidence.physical_erasure, false); assert.equal(evidence.absent, true); assert.equal(deletes, 1)
  assert.equal((await executeFileRetentionCleanup(port, AbortSignal.timeout(30_000))).status, 'idle')
  assert.equal(deletes, 1, 'Never replay the one-shot claim')
  let bytesRetained = false
  if (backend === 'file') assert.equal(f.backendExists(path, current.version), false)
  else {
    // The Human accepts this demonstrated API-only operational standard.
    const { docker } = await import('./storage-generation-fixture.mjs')
    const proof = JSON.parse(docker(['exec', f.storage, 'node', '-e', "fetch('http://127.0.0.1:9000/__proof').then(async r=>console.log(await r.text()))"]))
    bytesRetained = proof.objects.some(o => o.key.includes(path) && o.bytes > 0)
    assert.equal(bytesRetained, true)
  }
  results.push({ version, backend, passed: true, deletes, operationally_absent: true, physical_erasure: false, bytes_retained: bytesRetained })
  console.log('PASS actual adapter/executor ' + version + ' ' + backend)
}
writeFileSync(join(output, 'actual-adapter-provider.json'), JSON.stringify({ database_eligibility_mocked: true, production_mutations: false, results }, null, 2) + '\n')
