/** Actual HTTP/PostgreSQL/backend qualification against BOTH exact provider tags.
 * Run fixture --init first, then this file with 1.80.2 or 1.84.25.
 * Every DELETE below contains exactly one {path, versionId}; synthetic bytes only.
 * Retains fixtures/evidence. Does not establish production writer finality.
 */
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fixture, evidenceRoot, docker } from './storage-generation-fixture.mjs'

const f = fixture(process.argv[2])
f.verify()
const prefix = 'synthetic-generation-qualification/' + randomUUID()
const bytes = '%PDF-1.4\nSynthetic generation qualification\n'
const q = x => "'" + x.replaceAll("'", "''") + "'"
const results = []
const resultPath = join(evidenceRoot, `provider-${f.version}-results.json`)
const save = () => writeFileSync(resultPath, JSON.stringify({ version: f.version, synthetic: true, network: 'none', backend: 'file', sourceEligibilityProven: false, productionDeletion: false, image: JSON.parse(docker(['image', 'inspect', '--format', '{{json .RepoDigests}}', `public.ecr.aws/supabase/storage-api:v${f.version}`])), results }, null, 2) + '\n')
async function check(name, fn) {
  try { await fn(); results.push({ name, passed: true }); console.log('PASS ' + name) }
  catch (e) { results.push({ name, passed: false, error: e.message }); throw e }
  finally { save() }
}
function info(path) {
  const r = f.request('GET', '/object/info/authenticated/order-files/' + path)
  assert.equal(r.status, 200, r.body)
  const o = JSON.parse(r.body)
  assert.equal(typeof o.version, 'string')
  return { path, object_id: o.id, storage_version: o.version, bytes: o.size }
}
function upload(path, body = bytes, upsert = false) {
  assert.ok(path.startsWith(prefix))
  const r = f.request('POST', '/object/order-files/' + path, body, { 'x-upsert': String(upsert) })
  assert.equal(r.status, 200, r.body)
  return info(path)
}
function remove(c, actor = 'service_role') {
  assert.ok(c.path.startsWith(prefix))
  return f.request('DELETE', '/object/order-files', { prefixes: [{ path: c.path, versionId: c.storage_version }] }, {}, actor)
}
function ack(r, c) {
  assert.equal(r.status, 200, r.body)
  const rows = JSON.parse(r.body)
  assert.equal(rows.length, 1)
  assert.equal(rows[0].id, c.object_id)
  assert.equal(rows[0].bucket_id, 'order-files')
  assert.equal(rows[0].name, c.path)
  assert.equal(rows[0].version, c.storage_version)
  assert.equal(rows[0].metadata.size, c.bytes)
}
function stale(r) { assert.equal(r.status, 200, r.body); assert.deepEqual(JSON.parse(r.body), []) }
function survives(c) {
  assert.equal(info(c.path).storage_version, c.storage_version)
  assert.equal(f.backendExists(c.path, c.storage_version), true)
}
function setVersioning(status) {
  const r = f.request('PUT', '/bucket/order-files', { public: false, versioning_status: status })
  assert.equal(r.status, 200, r.body)
  assert.equal(JSON.parse(f.request('GET', '/bucket/order-files').body).versioning_status, status)
}

await check('exact image version and private disabled-versioning bucket', () => {
  const v = f.request('GET', '/version')
  assert.equal(v.status, 200); assert.equal(v.body, f.version)
  assert.equal(v.headers['content-length'], String(f.version.length))
  const created = f.request('POST', '/bucket', { id: 'order-files', name: 'order-files', public: false })
  assert.ok([200, 400, 409].includes(created.status))
  const b = JSON.parse(f.request('GET', '/bucket/order-files').body)
  assert.equal(b.id, 'order-files'); assert.equal(b.public, false)
  if (f.version === '1.84.25') assert.equal(b.versioning_status, 'DISABLED')
})
await check('current exact generation: identity acknowledgement, backend unlink, explicit NoSuchKey', () => {
  const c = upload(prefix + '/current.pdf')
  assert.equal(f.backendExists(c.path, c.storage_version), true)
  ack(remove(c), c)
  assert.equal(f.backendExists(c.path, c.storage_version), false)
  const r = f.request('GET', '/object/info/authenticated/order-files/' + c.path)
  assert.ok([400, 404].includes(r.status)); assert.equal(JSON.parse(r.body).code, 'NoSuchKey')
  assert.equal(JSON.parse(r.body).statusCode, '404')
})
await check('replacement after info: stale exact delete preserves replacement metadata and bytes', () => {
  const old = upload(prefix + '/replace.pdf'), current = upload(old.path, bytes + 'replacement', true)
  assert.notEqual(current.storage_version, old.storage_version)
  stale(remove(old)); survives(current)
})
await check('duplicate stale delete after path recreation never targets new generation', () => {
  const old = upload(prefix + '/recreated.pdf'); ack(remove(old), old)
  const current = upload(old.path, bytes + 'new generation')
  stale(remove(old)); survives(current)
})
await check('missing and wrong versions return empty acknowledgements without touching current generation', () => {
  const current = upload(prefix + '/wrong-version.pdf')
  stale(remove({ ...current, storage_version: randomUUID() })); survives(current)
  stale(remove({ path: prefix + '/never-created.pdf', storage_version: randomUUID() }))
})
await check('RLS denies authenticated delete while service exact deletion retains authority', () => {
  const c = upload(prefix + '/rls-denied.pdf')
  const r = remove(c, 'authenticated')
  assert.ok([200, 400, 401, 403].includes(r.status))
  if (r.status === 200) stale(r)
  survives(c); ack(remove(c), c)
})
await check('SELECT-only policy does not grant DELETE', () => {
  f.sql(`CREATE POLICY qualification_select_${prefix.split('/').at(-1).replaceAll('-', '')} ON storage.objects FOR SELECT TO authenticated USING (bucket_id='order-files');`)
  const c = upload(prefix + '/select-only.pdf')
  const r = remove(c, 'authenticated')
  if (r.status === 200) stale(r); else assert.ok([400, 401, 403].includes(r.status))
  survives(c)
})
await check('signed capability replay creates a new generation; stale delete cannot erase it', () => {
  const path = prefix + '/signed.pdf'
  const signed = f.request('POST', '/object/upload/sign/order-files/' + path, {})
  assert.equal(signed.status, 200, signed.body)
  const data = JSON.parse(signed.body), url = data.url ?? data.signedURL
  const token = new URL('http://isolated.invalid' + url).searchParams.get('token')
  const route = '/object/upload/sign/order-files/' + path + '?token=' + encodeURIComponent(token)
  assert.equal(f.request('PUT', route, bytes).status, 200)
  const old = info(path); ack(remove(old), old)
  assert.equal(f.request('PUT', route, bytes + 'signed replay').status, 200)
  const current = info(path); assert.notEqual(old.storage_version, current.storage_version)
  stale(remove(old)); survives(current)
})
for (const uploadFirst of [false, true]) {
  await check(`concurrent ${uploadFirst ? 'replacement first' : 'delete first'}: row-lock barrier and stale-generation protection`, async () => {
    const old = upload(prefix + '/race-' + uploadFirst + '.pdf')
    const release = await f.holdRow(old.path)
    let deletion, replacement
    try {
      const startDelete = () => f.requestAsync('DELETE', '/object/order-files', { prefixes: [{ path: old.path, versionId: old.storage_version }] })
      const startUpload = () => f.requestAsync('POST', '/object/order-files/' + old.path, bytes + 'racing replacement', { 'x-upsert': 'true' })
      if (uploadFirst) replacement = startUpload(); else deletion = startDelete()
      await f.waitForLocks(1)
      if (uploadFirst) deletion = startDelete(); else replacement = startUpload()
      await f.waitForLocks(2)
    } finally { await release() }
    const [d, u] = await Promise.all([deletion, replacement])
    assert.equal(u.status, 200, u.body)
    // An upload's RLS authorization probe can wait before its final write lock.
    // Admission order is not commit order. Either no row or ONLY the old exact
    // generation may be acknowledged; the racing replacement must survive.
    if (JSON.parse(d.body).length === 0) stale(d); else ack(d, old)
    const current = info(old.path); assert.notEqual(current.storage_version, old.storage_version)
    survives(current); stale(remove(old)); survives(current)
  })
}
if (f.version === '1.84.25') {
  setVersioning('ENABLED')
  await check('enabled versioning: archived exact deletion preserves the current replacement', () => {
    const old = upload(prefix + '/archive.pdf'), current = upload(old.path, bytes + 'archived replacement', true)
    assert.equal(f.backendExists(old.path, old.storage_version), true)
    ack(remove(old), old); assert.equal(f.backendExists(old.path, old.storage_version), false); survives(current)
  })
  await check('enabled versioning: deleting current promotes archived generation, never proves path absence', () => {
    const old = upload(prefix + '/promotion.pdf'), current = upload(old.path, bytes + 'promoted replacement', true)
    ack(remove(current), current); assert.equal(f.backendExists(current.path, current.storage_version), false)
    survives(old); stale(remove(current)); survives(old)
  })
  await check('exact delete marker fixture removes marker and promotes preserved content', () => {
    const old = upload(prefix + '/marker.pdf'), marker = randomUUID()
    // Construct only a synthetic marker; never exercise path-only DELETE.
    f.sql(`BEGIN; UPDATE storage.objects SET archived_at=clock_timestamp() WHERE bucket_id='order-files' AND name=${q(old.path)}; INSERT INTO storage.objects(bucket_id,name,version,is_delete_marker,is_versioned,metadata) VALUES('order-files',${q(old.path)},${q(marker)},true,true,'{}'); COMMIT;`)
    const r = remove({ ...old, storage_version: marker })
    assert.equal(r.status, 200, r.body); assert.equal(JSON.parse(r.body)[0].is_delete_marker, true)
    survives(old)
  })
  setVersioning('SUSPENDED')
  await check('suspended null-version overwrite still changes internal generation identity', () => {
    const old = upload(prefix + '/suspended.pdf'), current = upload(old.path, bytes + 'suspended replacement', true)
    assert.notEqual(old.storage_version, current.storage_version)
    stale(remove(old)); survives(current)
  })
}
console.log(JSON.stringify({ version: f.version, passed: results.length, evidence: resultPath }))
