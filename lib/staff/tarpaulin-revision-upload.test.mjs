import assert from 'node:assert/strict'
import test from 'node:test'

import {
  makeRevisionObjectPath, parseRevisionFileMetadata, parseRevisionRecordingState,
  readSmallRevisionJson, safeRevisionValidationMessage, signRevisionUploadIntent,
  verifyRevisionUploadIntent,
} from './tarpaulin-revision-upload.ts'

const orderId = '00000000-0000-4000-8000-000000000101'
const actorId = '00000000-0000-4000-8000-000000000102'
const secret = 'swiftpress-local-test-secret-value-32-bytes-minimum'
const now = 1_800_000_000_000

function signed() {
  return signRevisionUploadIntent({
    orderId, actorId, expectedVersion: 1,
    objectPath: makeRevisionObjectPath(orderId, 'pdf'),
    fileName: 'layout.pdf', mimeType: 'application/pdf', sizeBytes: 104_857_600,
  }, secret, now)
}

test('intent binds the order, actor, version, path, file, MIME, size and expiry', () => {
  const token = signed()
  const intent = verifyRevisionUploadIntent(token, secret, now + 1000)
  assert.equal(intent?.orderId, orderId)
  assert.equal(intent?.actorId, actorId)
  assert.equal(intent?.expectedVersion, 1)
  assert.equal(intent?.fileName, 'layout.pdf')
  assert.equal(intent?.mimeType, 'application/pdf')
  assert.equal(intent?.sizeBytes, 104_857_600)
  assert.match(intent.objectPath, /^tarpaulin-revisions\/00000000-0000-4000-8000-000000000101\/[0-9a-f-]+\.pdf$/)
  assert.equal(verifyRevisionUploadIntent(token, secret, now + 16 * 60 * 1000), null)
  assert.equal(verifyRevisionUploadIntent(token, 'wrong-secret-with-32-bytes-minimum-abcdefgh', now), null)
})

test('tampering with any signed authority field fails verification', () => {
  const [encoded, signature] = signed().split('.')
  const original = JSON.parse(Buffer.from(encoded, 'base64url').toString('utf8'))
  const changes = {
    orderId: actorId, actorId: orderId, expectedVersion: 2,
    objectPath: `tarpaulin-revisions/${orderId}/00000000-0000-4000-8000-000000000999.pdf`,
    fileName: 'replacement.pdf', mimeType: 'image/png', sizeBytes: 1, expiresAt: now + 100_000,
  }
  for (const [key, value] of Object.entries(changes)) {
    const altered = Buffer.from(JSON.stringify({ ...original, [key]: value })).toString('base64url')
    assert.equal(verifyRevisionUploadIntent(`${altered}.${signature}`, secret, now), null, key)
  }
})

test('revision formats and exact 100 MiB ceiling remain narrow', () => {
  assert.deepEqual(parseRevisionFileMetadata({ file_name: 'Artwork.JPEG', mime_type: 'image/jpeg', size_bytes: 104_857_600 }),
    { fileName: 'Artwork.JPEG', mimeType: 'image/jpeg', sizeBytes: 104_857_600, extension: 'jpg' })
  assert.equal(parseRevisionFileMetadata({ file_name: 'layout.docx', mime_type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', size_bytes: 20 }), null)
  assert.equal(parseRevisionFileMetadata({ file_name: 'layout.pdf', mime_type: 'image/png', size_bytes: 20 }), null)
  assert.equal(parseRevisionFileMetadata({ file_name: 'layout.pdf', mime_type: 'application/pdf', size_bytes: 104_857_601 }), null)
  assert.equal(parseRevisionFileMetadata({ file_name: 'layout.pdf', mime_type: 'application/pdf', size_bytes: 0 }), null)
})

test('canonical state and validator messages are parsed conservatively', () => {
  assert.deepEqual(parseRevisionRecordingState({ version: 2, object_path: 'tarpaulin-revisions/a',
    is_canonical: false, recording_eligible: true }),
  { version: 2, objectPath: 'tarpaulin-revisions/a', isCanonical: false, recordingEligible: true })
  assert.equal(parseRevisionRecordingState({ version: 2, object_path: null, is_canonical: 'false', recording_eligible: true }), null)
  assert.equal(safeRevisionValidationMessage('Tarpaulin files must contain exactly one printable page or design.'),
    'Tarpaulin files must contain exactly one printable page or design.')
  assert.match(safeRevisionValidationMessage('SQLSTATE 42501: private storage path'), /^The revision was not accepted/)
})

test('route JSON reader refuses a file body and accepts a small intent body', async () => {
  const request = new Request('https://swiftpress.example/authorize', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ intent: signed() }),
  })
  assert.equal(typeof (await readSmallRevisionJson(request)).intent, 'string')
  const oversized = new Request('https://swiftpress.example/authorize', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ payload: 'x'.repeat(5000) }),
  })
  await assert.rejects(readSmallRevisionJson(oversized))
  const fileBody = new Request('https://swiftpress.example/authorize', {
    method: 'POST', headers: { 'Content-Type': 'multipart/form-data' }, body: 'file bytes',
  })
  await assert.rejects(readSmallRevisionJson(fileBody))
})
