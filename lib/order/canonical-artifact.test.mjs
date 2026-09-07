import assert from 'node:assert/strict'
import test from 'node:test'

import { DOCX_CANONICAL_WARNING, isDocxFileName, productionPdfDisplayName, resolveCanonicalArtifact } from './canonical-artifact.ts'

const hash = 'a'.repeat(64)
const base = { id: 'file-id', page_count: 3, canonical_sha256_hex: hash }

test('PDF resolves to the uploaded PDF', () => {
  assert.deepEqual(resolveCanonicalArtifact({ ...base, extension: 'pdf', mime_type: 'application/pdf', sha256_hex: hash, original_bucket: 'order-files', original_object_path: 'original.pdf', preview_bucket: null, preview_object_path: null })?.source, 'original_pdf')
})

test('DOCX resolves to its generated canonical PDF', () => {
  const resolved = resolveCanonicalArtifact({ ...base, extension: 'docx', mime_type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', sha256_hex: 'b'.repeat(64), original_bucket: 'order-files', original_object_path: 'original.docx', preview_bucket: 'order-files', preview_object_path: 'canonical.pdf' })
  assert.equal(resolved?.source, 'generated_pdf')
  assert.equal(resolved?.sha256Hex, hash)
})

test('DOCX without trusted canonical metadata fails closed', () => {
  assert.equal(resolveCanonicalArtifact({ ...base, canonical_sha256_hex: null, extension: 'docx', mime_type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', sha256_hex: 'b'.repeat(64), original_bucket: 'order-files', original_object_path: 'original.docx', preview_bucket: null, preview_object_path: null }), null)
})

test('Tarpaulin PNG and JPEG resolve to their validated original images', () => {
  const png = resolveCanonicalArtifact({ ...base, page_count: 1, extension: 'png', mime_type: 'image/png', sha256_hex: hash, original_bucket: 'order-files', original_object_path: 'artwork.png', preview_bucket: null, preview_object_path: null })
  const jpeg = resolveCanonicalArtifact({ ...base, page_count: 1, extension: 'jpeg', mime_type: 'image/jpeg', sha256_hex: hash, original_bucket: 'order-files', original_object_path: 'artwork.jpg', preview_bucket: null, preview_object_path: null })
  assert.equal(png?.source, 'original_image')
  assert.equal(png?.mimeType, 'image/png')
  assert.equal(jpeg?.source, 'original_image')
  assert.equal(jpeg?.mimeType, 'image/jpeg')
})

test('Tarpaulin images fail closed without a one-design matching canonical hash', () => {
  assert.equal(resolveCanonicalArtifact({ ...base, page_count: 2, extension: 'png', mime_type: 'image/png', sha256_hex: hash, original_bucket: 'order-files', original_object_path: 'artwork.png', preview_bucket: null, preview_object_path: null }), null)
  assert.equal(resolveCanonicalArtifact({ ...base, page_count: 1, extension: 'jpg', mime_type: 'image/jpeg', sha256_hex: 'b'.repeat(64), original_bucket: 'order-files', original_object_path: 'artwork.jpg', preview_bucket: null, preview_object_path: null }), null)
})

test('the exact warning is scoped to DOCX', () => {
  assert.equal(DOCX_CANONICAL_WARNING, 'DOCX layout may change during conversion. Review the PDF preview before proceeding. For exact layout, upload a PDF.')
  assert.equal(isDocxFileName('customer.DOCX'), true)
  assert.equal(isDocxFileName('customer.pdf'), false)
})

test('production PDF display names preserve safe PDF names and convert DOCX names', () => {
  assert.equal(productionPdfDisplayName('Chapters-1-3-Template.docx'), 'Chapters-1-3-Template.pdf')
  assert.equal(productionPdfDisplayName('Research-Paper.PDF'), 'Research-Paper.pdf')
  assert.equal(productionPdfDisplayName('folder\\unsafe:name.DOCX'), 'unsafe-name.pdf')
  assert.equal(productionPdfDisplayName('../..'), 'production-file.pdf')
})
