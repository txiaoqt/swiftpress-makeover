/** Real signed PUT versus exact-generation DELETE, isolated provider only. */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fixture, evidenceRoot } from './storage-generation-fixture.mjs'
const results = []
for (const version of ['1.80.2', '1.84.25']) {
  const f = fixture(version)
  const path = 'synthetic-signed-race/' + randomUUID() + '/file.pdf'
  assert.equal(f.request('POST', '/object/order-files/' + path, '%PDF-1.4\nold\n', { 'x-upsert': 'false' }).status, 200)
  const old = JSON.parse(f.request('GET', '/object/info/authenticated/order-files/' + path).body)
  const signed = f.request('POST', '/object/upload/sign/order-files/' + path, {}, { 'x-upsert': 'true' })
  assert.equal(signed.status, 200, signed.body)
  const data = JSON.parse(signed.body), token = data.token ?? new URL('http://local.invalid' + data.url).searchParams.get('token')
  const release = await f.holdRow(path)
  let deletion, upload
  try {
    deletion = f.requestAsync('DELETE', '/object/order-files', { prefixes: [{ path, versionId: old.version }] })
    await f.waitForLocks(1)
    upload = f.requestAsync('PUT', '/object/upload/sign/order-files/' + path + '?token=' + encodeURIComponent(token), '%PDF-1.4\nracing signed upload\n')
    await f.waitForLocks(2)
  } finally { await release() }
  const [d, u] = await Promise.all([deletion, upload])
  assert.equal(d.status, 200, d.body)
  const rows = JSON.parse(d.body)
  assert.ok(rows.length <= 1)
  if (rows.length) { assert.equal(rows[0].version, old.version); assert.equal(rows[0].id, old.id) }
  assert.equal(u.status, 200, u.body)
  const current = JSON.parse(f.request('GET', '/object/info/authenticated/order-files/' + path).body)
  assert.notEqual(current.version, old.version)
  assert.equal(f.backendExists(path, current.version), true)
  const retry = f.request('DELETE', '/object/order-files', { prefixes: [{ path, versionId: old.version }] })
  assert.equal(retry.status, 200)
  assert.deepEqual(JSON.parse(retry.body), [])
  assert.equal(f.backendExists(path, current.version), true)
  results.push({ version, passed: true, signed_race: true, replacement_survived: true, stale_retry_empty: true })
  console.log('PASS concurrent signed PUT / exact DELETE: ' + version)
}
writeFileSync(join(evidenceRoot, 'signed-upload-races.json'), JSON.stringify({ production_mutations: false, results }, null, 2) + '\n')
