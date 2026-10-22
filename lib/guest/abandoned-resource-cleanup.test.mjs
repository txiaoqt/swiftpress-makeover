import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { createRequire } from 'node:module'
import vm from 'node:vm'

const source = readFileSync(new URL('./abandoned-resource-cleanup.ts', import.meta.url), 'utf8')

test('both Guest cleanup queues pass immutable identities to exclusion and release without deletion', async () => {
  const ts = createRequire(import.meta.url)('typescript')
  const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
  const claim = { file_id: id(1), cleanup_claim_id: id(2), guest_session_id: id(3),
    submission_id: id(4), file_sequence: 1, original_bucket: 'order-files',
    original_object_path: `walk-in/${id(3)}/${id(4)}/1/${id(5)}`,
    preview_bucket: 'order-files', preview_object_path: `validation-previews/registered/${id(4)}/${id(1)}/${id(6)}.pdf` }
  const calls = [], checks = [], exports = {}, identity = {}
  const transpile = (text) => ts.transpileModule(text, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
  vm.runInNewContext(transpile(readFileSync(new URL('../files/draft-object-identity.ts', import.meta.url), 'utf8')), { exports: identity })
  const admin = { rpc: async (name) => { calls.push(name); return { error: null, data: name.startsWith('claim_') ? [claim] : true } },
    storage: { from: () => { throw new Error('Unresolved managed objects must not reach Storage') } } }
  vm.runInNewContext(transpile(source), { exports, require: (name) => name === 'server-only' ? {}
    : name === '../files/draft-object-identity' ? identity
      : name === '../files/draft-write-safety' ? { retainDraftFileForUnresolvedWrites: async (...args) => { checks.push(args); return true } }
        : { createAdminClient: () => admin } })
  const result = await exports.cleanupGuestAbandonedResources(1)
  assert.equal(result.finalized, 0)
  assert.equal(result.retryable, 2)
  assert.equal(checks.length, 2)
  for (const args of checks) {
    assert.equal(args[0], claim.submission_id)
    assert.equal(args[1], claim.file_id)
    assert.deepEqual(Array.from(args[2]), [claim.original_object_path, claim.preview_object_path])
  }
  assert.deepEqual(calls, ['claim_guest_abandoned_file_cleanup', 'release_guest_abandoned_file_cleanup',
    'claim_guest_customer_removed_file_cleanup', 'release_guest_customer_removed_file_cleanup'])
})

test('Guest abandoned cleanup stays server-only and validates private Storage identities', () => {
  assert.match(source, /import 'server-only'/)
  assert.match(source, /originalBucket !== 'order-files'/)
  assert.match(source, /`walk-in\/\$\{sessionId\}\/\$\{submissionId\}\/\$\{fileSequence\}`/)
  assert.match(source, /previewBucket !== 'order-files'/)
  assert.match(source, /`validation-previews\/registered\/\$\{submissionId\}\/\$\{fileId\}\.pdf`/)
})

test('Storage deletion precedes database finalization and failures release retryable claims', () => {
  const removeAt = source.indexOf('.remove([object.path])')
  const finalizeAt = source.indexOf("admin.rpc('finalize_guest_abandoned_file_cleanup'")
  assert.ok(removeAt >= 0 && finalizeAt > removeAt)
  assert.match(source, /if \(storageFailed\)[\s\S]*?await release\(claim\.file_id, claim\.cleanup_claim_id\)/)
  assert.match(source, /result\.error \|\| result\.data !== true/)
})

test('terminal customer removal cleanup uses its own durable claim and Storage-first finalizer', () => {
  const claimAt = source.indexOf("admin.rpc('claim_guest_customer_removed_file_cleanup'")
  const removeAt = source.indexOf('.remove([object.path])', claimAt)
  const finalizeAt = source.indexOf("admin.rpc('finalize_guest_customer_removed_file_cleanup'", claimAt)
  assert.ok(claimAt >= 0 && removeAt > claimAt && finalizeAt > removeAt)
  assert.match(source, /if \(storageFailed\)[\s\S]*?await releaseCustomerRemoval\(claim\.file_id, claim\.cleanup_claim_id\)/)
  assert.match(source, /if \(result\.error \|\| result\.data !== true\)/)
  assert.match(source, /claim\.original_object_path/)
})
