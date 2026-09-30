import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const source = readFileSync(new URL('./abandoned-resource-cleanup.ts', import.meta.url), 'utf8')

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
