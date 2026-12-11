import assert from 'node:assert/strict'
import test from 'node:test'

import {
  canContinueToTarpaulinConfiguration,
  isTarpaulinDirectImageFile,
  parseRegisteredCustomerUploadContext,
  shouldRequestRegisteredCustomerFileValidation,
  tarpaulinInvalidFileMessage,
  documentInvalidFileMessage,
} from './registered-customer-upload-context.ts'

const file = {
  id: '00000000-0000-0000-0000-000000000001',
  file_sequence: 1,
  original_file_name: 'artwork.jpg',
  extension: 'jpg',
  mime_type: 'image/jpeg',
  size_bytes: 1024,
  validation_status: 'valid',
  validation_message: null,
}

test('valid Tarpaulin direct images require trusted reconciliation', () => {
  const context = { service_code: 'tarpaulin_printing' }

  assert.equal(isTarpaulinDirectImageFile(context, file), true)
  assert.equal(
    shouldRequestRegisteredCustomerFileValidation(context, file),
    true,
  )
})

test('trusted Tarpaulin reason is projected and unknown text is not exposed', () => {
  const submission = '00000000-0000-4000-8000-000000000101'
  const invalidFile = { ...file, validation_status: 'invalid',
    validation_message: 'Tarpaulin files must contain exactly one printable page or design.' }
  const context = {
    submission_id: submission,
    branch_id: '00000000-0000-4000-8000-000000000401',
    service_code: 'tarpaulin_printing', branch_locked: true,
    maximum_files: 1, maximum_file_size_bytes: 104857600,
    allowed_extensions: ['pdf', 'docx', 'png', 'jpg', 'jpeg'],
    allowed_mime_types: ['application/pdf', 'image/png', 'image/jpeg'],
    file_count: 1, can_upload_more: false,
    next_file_sequence: null, next_storage_object_name: null,
    files: [invalidFile], pending_removals: [],
  }
  const parsed = parseRegisteredCustomerUploadContext(context, submission)
  assert.equal(parsed?.files[0].validation_message, invalidFile.validation_message)
  assert.equal(tarpaulinInvalidFileMessage(parsed.files[0].validation_message),
    'Invalid artwork. Tarpaulin files must contain exactly one printable page or design.')
  assert.equal(tarpaulinInvalidFileMessage('SQLSTATE 42501: internal path'),
    'Invalid artwork. Choose a readable file with exactly one printable page or design.')
  assert.equal(parseRegisteredCustomerUploadContext({ ...context, files: [{ ...invalidFile,
    validation_message: undefined }] }, submission), null)
})

test('valid non-Tarpaulin images retain the existing validation short circuit', () => {
  const context = { service_code: 'photo_print' }

  assert.equal(isTarpaulinDirectImageFile(context, file), false)
  assert.equal(
    shouldRequestRegisteredCustomerFileValidation(context, file),
    false,
  )
})

test('Tarpaulin configuration remains gated until image reconciliation succeeds', () => {
  const context = {
    service_code: 'tarpaulin_printing',
    files: [file],
  }

  assert.equal(
    canContinueToTarpaulinConfiguration(context, new Set()),
    false,
  )
  assert.equal(
    canContinueToTarpaulinConfiguration(context, new Set([file.id])),
    true,
  )
})

test('valid Tarpaulin PDF does not require image reconciliation', () => {
  const pdf = {
    ...file,
    original_file_name: 'artwork.pdf',
    extension: 'pdf',
    mime_type: 'application/pdf',
  }
  const context = {
    service_code: 'tarpaulin_printing',
    files: [pdf],
  }

  assert.equal(
    shouldRequestRegisteredCustomerFileValidation(context, pdf),
    false,
  )
  assert.equal(
    canContinueToTarpaulinConfiguration(context, new Set()),
    true,
  )
})

test('pending removal is projected safely and still occupies its physical slot', () => {
  const submission = '00000000-0000-4000-8000-000000000101'
  const owner = '00000000-0000-4000-8000-000000000301'
  const context = {
    submission_id: submission,
    branch_id: '00000000-0000-4000-8000-000000000401',
    service_code: 'bw_print', branch_locked: true,
    maximum_files: 5, maximum_file_size_bytes: 1048576,
    allowed_extensions: ['pdf'], allowed_mime_types: ['application/pdf'],
    file_count: 0, can_upload_more: false,
    next_file_sequence: null,
    next_storage_object_name: null,
    files: [],
    pending_removals: [{ id: '00000000-0000-4000-8000-000000000201',
      file_sequence: 1, original_file_name: 'canceled.pdf' }],
  }
  assert.deepEqual(parseRegisteredCustomerUploadContext(context, submission)?.pending_removals,
    context.pending_removals)
  assert.equal(parseRegisteredCustomerUploadContext({ ...context, can_upload_more: true,
    next_file_sequence: 2, next_storage_object_name: `registered/${owner}/${submission}/2`,
  }, submission), null)
  assert.equal(parseRegisteredCustomerUploadContext({ ...context,
    next_file_sequence: 1,
    next_storage_object_name: `registered/${owner}/${submission}/1`,
  }, submission), null)
  assert.equal(parseRegisteredCustomerUploadContext({ ...context,
    pending_removals: [...context.pending_removals, context.pending_removals[0]],
  }, submission), null)
  assert.equal(parseRegisteredCustomerUploadContext({ ...context,
    pending_removals: [{ ...context.pending_removals[0], original_bucket: 'order-files' }],
  }, submission), null)
})


test('document lifecycle admits fresh identities beyond historical sequence limits only with its capability', () => {
  const submission = '00000000-0000-4000-8000-000000000101'
  const owner = '00000000-0000-4000-8000-000000000301'
  const context = {
    submission_id: submission, branch_id: '00000000-0000-4000-8000-000000000401',
    service_code: 'bw_print', branch_locked: true, maximum_files: 10,
    maximum_file_size_bytes: 1048576, allowed_extensions: ['pdf'], allowed_mime_types: ['application/pdf'],
    file_count: 0, can_upload_more: true, next_file_sequence: 12,
    next_storage_object_name: `registered/${owner}/${submission}/12`, files: [], pending_removals: [],
  }
  assert.equal(parseRegisteredCustomerUploadContext(context, submission), null)
  const current = { ...context, document_lifecycle_version: 1 }
  assert.equal(parseRegisteredCustomerUploadContext(current, submission)?.next_file_sequence, 12)
  for (const service_code of ['bw_print','colored_print','book_binding']) {
    assert.ok(parseRegisteredCustomerUploadContext({ ...current, service_code }, submission))
  }
  for (const service_code of ['photo_print','tarpaulin_printing']) {
    assert.equal(parseRegisteredCustomerUploadContext({ ...current, service_code }, submission), null)
  }
  assert.equal(parseRegisteredCustomerUploadContext({ ...current, document_lifecycle_version: 2 }, submission), null)
  assert.equal(parseRegisteredCustomerUploadContext({ ...current, file_count: 10 }, submission), null)
  assert.equal(parseRegisteredCustomerUploadContext({ ...current,
    pending_removals: [{ id: file.id, file_sequence: 1, original_file_name: 'uncertain.pdf' }] }, submission), null)
})

test('invalid document explanations expose only known safe validator messages', () => {
  assert.match(documentInvalidFileMessage('Password-protected files are not supported.'), /Password-protected/)
  assert.doesNotMatch(documentInvalidFileMessage('SQLSTATE 42501 secret/path'), /SQLSTATE|secret/)
  assert.match(documentInvalidFileMessage(null), /Remove/)
})
