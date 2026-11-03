import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const source = readFileSync(new URL('./customer-draft-file-removal.ts', import.meta.url), 'utf8')
const identities = {}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../files/draft-object-identity.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText, { exports: identities })
const submission = '00000000-0000-4000-8000-000000000101'
const file = '00000000-0000-4000-8000-000000000201'
const customer = '00000000-0000-4000-8000-000000000301'
const guest = { sessionId: '00000000-0000-4000-8000-000000000401', token: 'private-test-token' }

function load(admin, unresolvedWrites = false) {
  const exports = {}
  const js = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
  } }).outputText
  vm.runInNewContext(js, { exports, require: (name) => name === 'server-only'
    ? {} : name === '../supabase/admin' ? { createAdminClient: () => admin }
      : name === '../files/draft-write-safety' ? { retainDraftFileForUnresolvedWrites: async (...args) =>
        typeof unresolvedWrites === 'function' ? unresolvedWrites(...args) : unresolvedWrites }
        : name === '../files/draft-object-identity' ? identities : undefined })
  return exports
}

function identity(actor = 'registered', preview = true) {
  return {
    status: 'prepared', file_id: file, submission_id: submission,
    file_sequence: 1, storage_scope: actor === 'registered' ? 'registered' : 'walk_in_temporary',
    original_bucket: 'order-files',
    original_object_path: actor === 'registered'
      ? `registered/${customer}/${submission}/1`
      : `walk-in/${guest.sessionId}/${submission}/1`,
    preview_bucket: preview ? 'order-files' : null,
    preview_object_path: preview
      ? `validation-previews/registered/${submission}/${file}.pdf` : null,
  }
}

function scenario({ prepared = identity(), storageError = null, finalized = { status: 'removed' }, claim = null, unresolvedWrites = false } = {}) {
  const calls = []
  const admin = {
    rpc: async (name, parameters) => {
      calls.push(['rpc', name, parameters])
      if (name === 'claim_guest_unregistered_staged_upload_cleanup') return { data: claim, error: null }
      if (name.startsWith('prepare_')) return { data: prepared, error: null }
      return { data: finalized, error: null }
    },
    storage: { from: (bucket) => ({ remove: async (paths) => {
      calls.push(['storage', bucket, paths]); return { error: storageError }
    } }) },
  }
  return { api: load(admin, unresolvedWrites), calls }
}

test('unresolved tracked writes preserve physical objects and cannot finalize removal', async () => {
  const { api, calls } = scenario({ unresolvedWrites: true })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'retryable')
  assert.deepEqual(calls.map((call) => call[1]), ['prepare_registered_customer_draft_file_removal'])
})

test('managed removal passes both durable identities to the rollback-safe exclusion', async () => {
  const prepared = identity()
  const nonce = '00000000-0000-4000-8000-000000000501'
  prepared.original_object_path += `/${nonce}`
  prepared.preview_object_path = prepared.preview_object_path.slice(0, -4) + `/${nonce}.pdf`
  const checks = []
  const { api, calls } = scenario({ prepared, unresolvedWrites: (...args) => { checks.push(args); return true } })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'retryable')
  assert.equal(checks[0][0], submission)
  assert.equal(checks[0][1], file)
  assert.deepEqual(Array.from(checks[0][2]), [prepared.original_object_path, prepared.preview_object_path])
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
})

test('protected prepared managed identity is logically removed without dispatching any nonce path', async () => {
  const prepared = identity()
  const nonce = '00000000-0000-4000-8000-000000000501'
  prepared.original_object_path += `/${nonce}`
  prepared.preview_object_path = prepared.preview_object_path.slice(0, -4) + `/${nonce}.pdf`
  const { api, calls } = scenario({ prepared })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'removed')
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
  assert.equal(calls.length, 1)
  assert.equal(calls[0][2].p_file_id, file)
})

test('shared logical removal stays server-only and retains original/preview metadata', async () => {
  assert.match(source, /import 'server-only'/)
  const { api, calls } = scenario()
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'removed')
  assert.deepEqual(calls.map((call) => call[0] === 'storage' ? 'storage' : call[1]), [
    'prepare_registered_customer_draft_file_removal',
  ])
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
  assert.equal(calls.some((call) => String(call[1]).startsWith('finalize_')), false)
})

test('malformed trusted identity cannot reach Storage', async () => {
  const { api, calls } = scenario({ prepared: { ...identity(), original_object_path: 'other/path' } })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'retryable')
  assert.equal(calls.length, 1)
})

test('Storage transport failure cannot affect logical removal because no deletion is dispatched', async () => {
  const { api, calls } = scenario({ storageError: { message: 'failed' } })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'removed')
  assert.equal(calls.length, 1)
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
})

test('legacy finalizer is never called or replayed for logical removal', async () => {
  const { api, calls } = scenario({ finalized: { status: 'retryable' } })
  assert.equal(await api.removeCustomerDraftFile({ kind: 'registered', customerId: customer }, submission, file), 'removed')
  assert.equal(calls.length, 1)
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
})

test('legacy Guest staged identity can never dispatch Storage or metadata finalization', async () => {
  const prepared = { ...identity('guest', false), status: 'claimed' }
  const { api, calls } = scenario({ claim: prepared })
  assert.equal(await api.cleanupGuestStagedUpload(guest, submission,
    prepared.original_object_path, false), 'removed')
  assert.deepEqual(calls.map((call) => call[0] === 'storage' ? 'storage' : call[1]), [
    'claim_guest_unregistered_staged_upload_cleanup',
  ])
})

test('registration-won staged cleanup never deletes raw Storage bytes', async () => {
  const { api, calls } = scenario({ claim: { status: 'registered', file_id: file } })
  assert.equal(await api.cleanupGuestStagedUpload(guest, submission,
    identity('guest', false).original_object_path, false), 'registered')
  assert.equal(calls.length, 1)
})

test('explicit Guest cancel takes a registered winner through normal protected removal', async () => {
  const { api, calls } = scenario({ claim: { status: 'registered', file_id: file },
    prepared: identity('guest', false) })
  assert.equal(await api.cleanupGuestStagedUpload(guest, submission,
    identity('guest', false).original_object_path, true), 'removed')
  assert.equal(calls[1][1], 'prepare_guest_draft_file_removal')
  assert.equal(calls.length, 2)
  assert.equal(calls.some(([kind]) => kind === 'storage'), false)
})

test('browser-facing status does not include private paths or Guest tokens', async () => {
  const { api } = scenario({ prepared: { status: 'protected' } })
  const status = await api.removeCustomerDraftFile({ kind: 'guest', ...guest }, submission, file)
  assert.equal(status, 'protected')
  assert.doesNotMatch(JSON.stringify(status), /walk-in|private-test-token|order-files/)
})
