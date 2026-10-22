import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const source = readFileSync(new URL('./draft-write-safety.ts', import.meta.url), 'utf8')
function setup(enabled, result, throws = false) {
  const exports = {}, calls = []
  vm.runInNewContext(ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, AbortSignal, process: { env: typeof enabled === 'object' ? enabled : enabled ? {
    SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED: 'true',
  } : {} }, require: (name) => name === 'server-only' ? {} : {
    createAdminClient: () => ({ rpc: (name, args) => {
      calls.push({ name, args })
      return { abortSignal: async () => { if (throws) throw new Error('network failure'); return result } }
    } }),
  } })
  return { check: exports.retainDraftFileForUnresolvedWrites, calls }
}
test('disabled exclusion preserves the independent legacy flow without a database call', async () => {
  const state = setup(false)
  assert.equal(await state.check('submission', 'file'), false)
  assert.equal(state.calls.length, 0)
})

for (const path of [
  'registered/customer/submission/1/attempt',
  'walk-in/session/submission/1/attempt',
  'manual/branch/submission/1/attempt',
  'validation-previews/registered/submission/file/attempt.pdf',
]) test(`rollback retains durable managed identity: ${path}`, async () => {
  for (const result of [{ data: true, error: null }, { data: null, error: { code: 'PGRST202' } },
    { data: null, error: null }]) {
    const state = setup(false, result)
    assert.equal(await state.check('submission', 'file', [null, path]), true)
    assert.equal(state.calls.length, 1)
  }
  assert.equal(await setup(false, null, true).check('submission', 'file', [path]), true)
})

test('rollback preserves legacy removal when only legacy identities exist', async () => {
  const state = setup(false)
  assert.equal(await state.check('submission', 'file', ['registered/customer/submission/1',
    'validation-previews/registered/submission/file.pdf', null]), false)
  assert.equal(state.calls.length, 0)
})
for (const [name, result] of [
  ['unresolved capability', { data: true, error: null }],
  ['missing RPC', { data: null, error: { code: 'PGRST202' } }],
  ['denied RPC', { data: null, error: { code: '42501' } }],
  ['malformed answer', { data: {}, error: null }],
  ['missing answer', { data: null, error: null }],
]) test(`${name} retains the object`, async () => {
  assert.equal(await setup(true, result).check('submission', 'file'), true)
})
test('network ambiguity retains the object', async () => {
  assert.equal(await setup(true, null, true).check('submission', 'file'), true)
})
test('explicit exclusion-clear response only permits continuing the existing removal contract', async () => {
  const state = setup(true, { data: false, error: null })
  assert.equal(await state.check('submission', 'file'), false)
  assert.equal(state.calls[0].name, 'has_unresolved_draft_writes')
  assert.equal(state.calls[0].args.p_file_id, 'file')
})

for (const flag of ['SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED', 'SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED']) {
  test(`${flag} independently enforces unresolved-write exclusion`, async () => {
    for (const result of [{ data: true, error: null }, { data: null, error: { code: 'PGRST202' } }]) {
      const state = setup({ [flag]: 'true' }, result)
      assert.equal(await state.check('submission', 'file'), true)
      assert.equal(state.calls.length, 1)
    }
  })
}
