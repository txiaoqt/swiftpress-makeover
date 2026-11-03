/** Reproduces the S3 per-key error boundary through the ACTUAL Storage image.
 * All HTTP requests target loopback in an owned network=none namespace.
 * A passing test means the blocker was reproduced, NOT provider qualification.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { fixture, docker, evidenceRoot } from './storage-generation-fixture.mjs'

const f = fixture('1.84.25', 's3-fault')
f.verify()
let ready = false
for (let n = 0; n < 20 && !ready; n++) {
  try { ready = f.request('GET', '/version').body === '1.84.25' } catch { /* owned-container startup only */ }
  if (!ready) await new Promise(resolve => setTimeout(resolve, 200))
}
assert.ok(ready, 'Isolated provider is not ready')
assert.ok(process.argv.length === 2 || process.argv.length === 3 && process.argv[2] === '--start-backend')
if (process.argv[2] === '--start-backend') {
  const script = fileURLToPath(new URL('./storage-s3-error-fixture.mjs', import.meta.url))
  docker(['cp', script, f.storage + ':/tmp/storage-s3-error-fixture.mjs'])
  docker(['exec', '-d', f.storage, 'node', '/tmp/storage-s3-error-fixture.mjs'])
}
const prefix = 'synthetic-s3-qualification/' + randomUUID()
const results = []
const resultFile = join(evidenceRoot, 's3-acknowledgement-blocker.json')
function backend(path = '/__proof', method = 'GET', body) {
  const code = `const x=JSON.parse(require('fs').readFileSync(0,'utf8'));fetch('http://127.0.0.1:9000'+x.path,{method:x.method,body:x.body}).then(async r=>console.log(await r.text())).catch(()=>process.exit(1))`
  return docker(['exec', '-i', f.storage, 'node', '-e', code], JSON.stringify({ path, method, body }))
}
assert.equal(f.request('GET', '/version').body, '1.84.25')
const created = f.request('POST', '/bucket', { id: 'order-files', name: 'order-files', public: false })
assert.ok([200, 400, 409].includes(created.status))
assert.equal(JSON.parse(f.request('GET', '/bucket/order-files').body).public, false)

for (const mode of ['per-key-error', 'omitted']) {
  backend('/__mode', 'POST', mode)
  const path = prefix + '/' + mode + '.pdf'
  const upload = f.request('POST', '/object/order-files/' + path, '%PDF-1.4\nSynthetic retained S3 bytes\n', { 'x-upsert': 'false' })
  assert.equal(upload.status, 200, upload.body)
  const before = f.request('GET', '/object/info/authenticated/order-files/' + path)
  assert.equal(before.status, 200, before.body)
  const c = JSON.parse(before.body)
  const beforeProof = JSON.parse(backend())
  assert.ok(beforeProof.objects.some(o => o.key.includes(path) && o.bytes > 0))
  const deletion = f.request('DELETE', '/object/order-files', { prefixes: [{ path, versionId: c.version }] })
  assert.equal(deletion.status, 200, deletion.body)
  const rows = JSON.parse(deletion.body)
  assert.equal(rows.length, 1)
  assert.equal(rows[0].id, c.id); assert.equal(rows[0].version, c.version)
  assert.equal(rows[0].name, path); assert.equal(rows[0].bucket_id, 'order-files')
  assert.equal(rows[0].metadata.size, c.size)
  const after = f.request('GET', '/object/info/authenticated/order-files/' + path)
  assert.ok([400, 404].includes(after.status), after.body)
  assert.equal(JSON.parse(after.body).code, 'NoSuchKey')
  assert.equal(JSON.parse(after.body).statusCode, '404')
  const proof = JSON.parse(backend())
  const retained = proof.objects.filter(o => o.key.includes(path))
  assert.ok(retained.some(o => o.bytes > 0), 'Backend bytes must survive the injected non-deletion result')
  const observation = proof.observations.filter(o => o.keys.some(k => k.includes(path)))
  assert.ok(observation.length >= 1)
  // Exact internal generation key must be targeted; the issue is false success,
  // not a path-only or replacement-generation request.
  assert.ok(observation.every(o => o.keys.every(k => k.endsWith('/' + c.version) || k.endsWith('/' + c.version + '.info'))))
  results.push({ mode, blocker_reproduced: true, exact_generation_request: true, storage_response: { status: deletion.status, objects: rows }, info_response: { status: after.status, body: JSON.parse(after.body) }, retained_backend_objects: retained, backend_delete_observations: observation })
  writeFileSync(resultFile, JSON.stringify({ qualified: false, provider: '1.84.25', backend: 'isolated S3 fault simulator', production_mutations: false, results }, null, 2) + '\n')
  console.log('PASS blocker reproduced: ' + mode + ' retains backend bytes despite exact acknowledgement and NoSuchKey')
}
backend('/__mode', 'POST', 'lost-response')
const lostPath = prefix + '/lost-response.pdf'
assert.equal(f.request('POST', '/object/order-files/' + lostPath, '%PDF-1.4\nSynthetic uncertain delete\n', { 'x-upsert': 'false' }).status, 200)
const lostObject = JSON.parse(f.request('GET', '/object/info/authenticated/order-files/' + lostPath).body)
const lost = f.request('DELETE', '/object/order-files', { prefixes: [{ path: lostPath, versionId: lostObject.version }] })
assert.notEqual(lost.status, 200, 'A lost backend response must not be accepted as success')
const lostProof = JSON.parse(backend())
assert.ok(!lostProof.objects.some(o => o.key.includes(lostPath)))
const lostAttempts = lostProof.observations.filter(o => o.keys.some(k => k.includes(lostPath)))
assert.ok(lostAttempts.length >= 1)
assert.ok(lostAttempts.every(o => o.keys.every(k => k.endsWith('/' + lostObject.version) || k.endsWith('/' + lostObject.version + '.info'))))
results.push({ mode: 'lost-response', uncertain: true, provider_status: lost.status, backend_bytes_absent: true, backend_attempts: lostAttempts.length, exact_generation_only: true })
writeFileSync(resultFile, JSON.stringify({ qualified: false, provider: '1.84.25', backend: 'isolated S3 fault simulator', production_mutations: false, results }, null, 2) + '\n')
console.log('PASS lost response stays uncertain; SDK attempts remain scoped to the exact backend generation')
console.log(JSON.stringify({ qualification: 'BLOCKED', reproductions: results.length, evidence: resultFile }))
