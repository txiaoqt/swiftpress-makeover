import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
import test from 'node:test'

const ts = createRequire(import.meta.url)('typescript')
function load(name, mocks = {}, env = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(name, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, URL, process: { env }, require: name => {
    if (name === 'server-only') return {}
    assert.ok(name in mocks, name); return mocks[name]
  } })
  return exports
}
const managed = load('./managed-upload.ts')
const core = load('./manual-compatibility.ts', { './managed-upload': managed })
const rpc = load('./manual-compatibility-rpc.ts', { './manual-compatibility': core })
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const branch = id(1), submission = id(2), attempt = id(3), order = id(4), file = id(5)
const upload = () => ({ protocol: 1, attempt_id: attempt, ticket: 'a'.repeat(64),
  path: `manual/${branch}/${submission}/1/${attempt}`, size_bytes: 7, mime_type: 'application/pdf',
  upload_url: `https://validator.example/v1/draft-uploads/${attempt}` })
const link = () => ({ protocol: 1, capability_id: id(6), submission_id: submission, branch_id: branch,
  generation: id(7), file_sequence: 1, token: 'b'.repeat(64), database_now: '2026-10-17T00:00:00Z',
  expires_at: '2026-10-17T00:10:00Z', revoked_at: null })
const eligibility = (service = 'bw_print') => ({ protocol: 1, order_id: order, file_id: file,
  submission_id: submission, branch_id: branch, order_origin: 'staff_initiated',
  customer_id: null, guest_session_id: null, service_code: service, order_status: 'completed',
  completed_at: '2026-10-17T00:00:00Z', eligible_at: '2026-10-17T01:00:00Z',
  database_now: '2026-10-17T01:00:00Z', retention_due: true, writes_clear: false,
  physical_deletion_authorized: false })

test('Manual paths require explicit branch context; customer parsers do not broaden', () => {
  assert.ok(core.parseManualUpload(upload(), submission, branch))
  assert.equal(managed.parseManagedUpload(upload(), submission), null)
  for (const value of [upload(), { ...upload(), path: upload().path.replace(branch, id(8)) },
    { ...upload(), path: upload().path + '/extra' }]) {
    assert.equal(core.parseManualUpload(value, id(9), branch), null)
  }
  assert.equal(core.parseManualUpload({ ...upload(), path: upload().path.replace('manual/', 'walk-in/') }, submission, branch), null)
})

test('Registered and Guest admission shapes remain unchanged', () => {
  for (const scope of ['registered', 'walk-in']) {
    const value = { ...upload(), path: upload().path.replace('manual/', scope + '/') }
    assert.ok(managed.parseManagedUpload(value, submission))
    assert.equal(core.parseManualUpload(value, submission, branch), null)
  }
})

test('link responses bind branch/submission, explicit server expiry and revocation state', () => {
  assert.ok(core.parseManualLink(link(), submission, branch))
  for (const patch of [{ branch_id: id(9) }, { submission_id: id(9) }, { revoked_at: link().database_now },
    { expires_at: link().database_now }, { expires_at: '2026-10-16T23:59:59Z' },
    { token: 'short' }, { generation: 'stale' }, { file_sequence: 0 }, { service_role_key: 'forbidden' }]) {
    assert.equal(core.parseManualLink({ ...link(), ...patch }, submission, branch), null)
  }
})

for (const service of ['bw_print', 'colored_print', 'book_binding', 'photo_print']) {
  test(`${service}: completed Manual deadline is exactly one hour, never deletion authority`, () => {
    assert.ok(core.parseCompletedManualEligibility(eligibility(service), order, file))
    const before = { ...eligibility(service), database_now: '2026-10-17T00:59:59Z', retention_due: false }
    assert.ok(core.parseCompletedManualEligibility(before, order, file))
    assert.equal(core.parseCompletedManualEligibility({ ...before, retention_due: true }, order, file), null)
  })
}

test('cancelled/paid cancellation, foreign ownership/services, wrong deadlines and success receipts fail closed', () => {
  for (const patch of [{ order_status: 'cancelled' }, { order_status: 'processing' }, { customer_id: id(7) },
    { guest_session_id: id(7) }, { order_origin: 'customer_initiated' }, { service_code: 'tarpaulin_printing' },
    { eligible_at: '2026-10-18T00:00:00Z' }, { physical_deletion_authorized: true },
    { completed_at: null }, { writes_clear: 'true' }, { order_id: id(9) }]) {
    assert.equal(core.parseCompletedManualEligibility({ ...eligibility(), ...patch }, order, file), null)
  }
})

function setup(response) {
  const calls = []
  const port = async (name, args) => { calls.push({ name, args }); return response }
  return { calls, port, api: rpc.manualFileContracts(port, submission, branch) }
}

test('staff direct issuance uses existing immutable upload protocol without actor spoofing', async () => {
  const state = setup({ data: upload(), error: null })
  assert.equal((await state.api.issueDirect('file.pdf', 'application/pdf', 7)).status, 'available')
  assert.equal(state.calls[0].name, 'issue_manual_draft_upload')
  assert.equal(state.calls[0].args.p_submission_id, submission)
  assert.equal('p_customer_id' in state.calls[0].args, false)
  assert.equal('p_guest_session_id' in state.calls[0].args, false)
  assert.equal('p_branch_id' in state.calls[0].args, false)
})

test('server facade attaches only reviewed Python origin to raw SQL admission', async () => {
  const endpoint = load('./managed-upload-server.ts', { './managed-upload': managed },
    { SWIFTPRESS_DRAFT_UPLOAD_ORIGIN: 'https://validator.example' })
  const server = load('./manual-upload-server.ts', {
    './managed-upload-server': endpoint, './manual-compatibility-rpc': rpc,
  })
  const raw = upload(); delete raw.upload_url
  const api = server.createManualFileContracts(async () => ({ data: raw, error: null }), submission, branch)
  assert.equal((await api.issueDirect('file.pdf', 'application/pdf', 7)).value.upload_url, upload().upload_url)
})

test('link issuance/revocation and scoped request adapters never mint local capabilities', async () => {
  const state = setup({ data: link(), error: null })
  assert.equal((await state.api.issueLink(link().expires_at)).status, 'available')
  assert.equal(state.calls[0].args.p_expires_at, link().expires_at)
  const uploadState = setup({ data: upload(), error: null })
  await uploadState.api.issueFromLink(id(6), link().token, 'file.pdf', 'application/pdf', 7)
  assert.equal(uploadState.calls[0].name, 'issue_manual_link_draft_upload')
  assert.equal(uploadState.calls[0].args.p_capability_id, id(6))
  const revoked = setup({ data: true, error: null })
  await revoked.api.revokeLink(id(6))
  assert.equal(revoked.calls[0].name, 'revoke_manual_upload_link')
})

test('registration/recovery preserve authoritative file identity with no Storage replay', async () => {
  const row = { protocol: 1, submission_id: submission, file_id: file }
  const state = setup({ data: row, error: null })
  for (const result of [await state.api.register(attempt), await state.api.recover(),
    await state.api.registerFromLink(id(6), link().token, attempt), await state.api.recoverFromLink(id(6), link().token)]) {
    assert.equal(result.value.file_id, file)
  }
  assert.equal(state.calls.length, 4)
  assert.equal((await setup({ data: { ...row, file_id: null }, error: null }).api.recover()).value.file_id, null)
  await assert.rejects(setup({ data: { ...row, file_id: null }, error: null }).api.register(attempt))
})

for (const code of ['42501', 'PT409', '55000']) test(`${code}: branch denial, stale generation or canceled state never falls back/retries`, async () => {
  const state = setup({ data: null, error: { code, message: link().token } })
  await assert.rejects(state.api.issueDirect('file.pdf', 'application/pdf', 7), error => !error.message.includes(link().token))
  assert.equal(state.calls.length, 1)
})

test('missing SQL contracts report unavailable; malformed present responses fail closed', async () => {
  for (const code of ['PGRST202', '42883']) {
    assert.equal((await setup({ data: null, error: { code } }).api.recover()).status, 'unavailable')
  }
  await assert.rejects(setup({ data: { accepted: true }, error: null }).api.cancel(attempt))
  const invalid = setup({ data: upload(), error: null })
  assert.throws(() => invalid.api.issueDirect('bad/path.pdf', 'application/pdf', 7))
  assert.equal(invalid.calls.length, 0)
})

test('eligibility adapter cannot invoke claims or deletion', async () => {
  const state = setup({ data: eligibility(), error: null })
  const result = await rpc.completedManualEligibility(state.port, order, file)
  assert.equal(result.value.physical_deletion_authorized, false)
  assert.equal(result.value.writes_clear, false)
  assert.equal(state.calls[0].name, 'get_completed_manual_file_eligibility')
  assert.equal(state.calls.length, 1)
})

test('unacknowledged RPC exceptions are redacted and never retried', async () => {
  let calls = 0
  const api = rpc.manualFileContracts(async () => { calls++; throw new Error('timeout ' + link().token) }, submission, branch)
  await assert.rejects(api.registerFromLink(id(6), link().token, attempt), error => !error.message.includes(link().token))
  assert.equal(calls, 1)
})
