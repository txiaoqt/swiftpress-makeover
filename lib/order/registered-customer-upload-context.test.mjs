import assert from 'node:assert/strict'
import test from 'node:test'

import {
  canContinueToTarpaulinConfiguration,
  isTarpaulinDirectImageFile,
  shouldRequestRegisteredCustomerFileValidation,
} from './registered-customer-upload-context.ts'

const file = {
  id: '00000000-0000-0000-0000-000000000001',
  file_sequence: 1,
  original_file_name: 'artwork.jpg',
  extension: 'jpg',
  mime_type: 'image/jpeg',
  size_bytes: 1024,
  validation_status: 'valid',
}

test('valid Tarpaulin direct images require trusted reconciliation', () => {
  const context = { service_code: 'tarpaulin_printing' }

  assert.equal(isTarpaulinDirectImageFile(context, file), true)
  assert.equal(
    shouldRequestRegisteredCustomerFileValidation(context, file),
    true,
  )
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
