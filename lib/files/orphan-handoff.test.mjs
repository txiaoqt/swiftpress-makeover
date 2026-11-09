import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
function load(file, deps = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(file, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, Date, TextEncoder, require: key => deps[key] })
  return exports
}
const discovery = load('./abandoned-draft-storage-discovery.ts')
const old = load('./abandoned-draft-eventual-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const { executeEventualRetry } = load('./abandoned-draft-eventual-retry.ts', {
  './abandoned-draft-storage-discovery': discovery, './abandoned-draft-eventual-cleanup': old,
})
const id = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0')
function fixture(preview = false, override = {}) {
  const writer = id(3), successor = id(4)
  const claim = { protocol: 3, policy: 'eventual_observation', source_type: 'managed_handoff', bucket: 'order-files',
    submission_id: id(2), path: preview ? `validation-previews/registered/${id(2)}/${id(8)}/${writer}.pdf` : `registered/${id(1)}/${id(2)}/1/${writer}`,
    writer_attempt_id: writer, handoff_source_queue: writer, handoff_source_digest: 'a'.repeat(64),
    attempt_id: successor, execution_id: id(5), claim_id: id(6), object_id: id(7), storage_version: 'original-generation',
    bytes: 7, probe_only: false, dispatch_before: new Date(Date.now() + 30000).toISOString(), ...override }
  let infos = 0, deletes = 0, dispatches = 0
  const port = { available: async () => true, claim: async () => claim,
    info: async path => { infos++; assert.equal(path, claim.path); return { data: { id: claim.object_id, name: path, bucketId: 'order-files', version: claim.storage_version, size: 7 }, error: null } },
    dispatch: async (actual, deleting) => { dispatches++; assert.equal(actual.attempt_id, successor); assert.equal(actual.writer_attempt_id, writer); assert.equal(deleting, true); return true },
    remove: async actual => { deletes++; assert.equal(actual.path, claim.path); assert.equal(actual.attempt_id, successor); assert.equal(actual.storage_version, 'original-generation'); return { outcome: 'acknowledged', response: {} } },
    absent: async () => ({ http_status: 400, status: 404, code: 'NoSuchKey' }),
    observe: async (actual, outcome, evidence) => { assert.equal(actual.attempt_id, successor); assert.equal(outcome, 'acknowledged'); assert.equal(evidence.physical_erasure, false); return true },
  }
  return { run: () => executeEventualRetry(port, AbortSignal.timeout(1000)), calls: () => ({ infos, deletes, dispatches }) }
}
for (const preview of [false, true]) {
  test(`handoff ${preview ? 'preview' : 'original'} binds writer suffix without changing successor dispatch identity`, async () => {
    const f = fixture(preview)
    assert.equal((await f.run()).status, 'operationally_absent')
    assert.deepEqual(f.calls(), { infos: 1, deletes: 1, dispatches: 1 })
  })
}
for (const override of [
  { writer_attempt_id: id(9) }, { handoff_source_queue: id(9) }, { handoff_source_digest: '' },
  { handoff_source_digest: 'x'.repeat(64) }, { attempt_id: id(3) }, { submission_id: id(9) },
  { source_type: 'unknown' }, { writer_attempt_id: undefined },
]) {
  test(`invalid handoff cannot reach Storage info or dispatch: ${JSON.stringify(override)}`, async () => {
    const f = fixture(false, override)
    await assert.rejects(f.run(), /Invalid eventual retry authorization/)
    assert.deepEqual(f.calls(), { infos: 0, deletes: 0, dispatches: 0 })
  })
}
