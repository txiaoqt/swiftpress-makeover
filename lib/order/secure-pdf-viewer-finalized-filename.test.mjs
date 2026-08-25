import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

import { productionPdfDisplayName } from './canonical-artifact.ts'
import { trustedOriginalFileNameFromProjection } from './secure-pdf-viewer-context-core.ts'

const fileId = '107a8716-c7ae-4928-8766-52bc42d42e3a'
const otherFileId = '4dac0ef4-b010-46c6-abfc-f299740e5582'

const [contextSource, routeSource, viewerSource, staffSource, customerSource] = await Promise.all([
  readFile(new URL('./secure-pdf-viewer-context.ts', import.meta.url), 'utf8'),
  readFile(new URL('../../app/files/[fileId]/viewer/page.tsx', import.meta.url), 'utf8'),
  readFile(new URL('../../components/order/secure-pdf-viewer.tsx', import.meta.url), 'utf8'),
  readFile(new URL('../../components/staff/service-standard-queue.tsx', import.meta.url), 'utf8'),
  readFile(new URL('../../app/orders/[orderId]/page.tsx', import.meta.url), 'utf8'),
])

test('finalized staff DOCX projection resolves the production PDF filename', () => {
  const originalName = trustedOriginalFileNameFromProjection([
    { id: fileId, original_file_name: 'Chapters-1-3-Template.docx' },
  ], fileId)
  assert.equal(originalName, 'Chapters-1-3-Template.docx')
  assert.equal(productionPdfDisplayName(originalName), 'Chapters-1-3-Template.pdf')
})

test('finalized staff direct PDF projection preserves its safe PDF filename', () => {
  const originalName = trustedOriginalFileNameFromProjection([
    { id: fileId, original_file_name: 'Research-Paper.pdf' },
  ], fileId)
  assert.equal(originalName, 'Research-Paper.pdf')
  assert.equal(productionPdfDisplayName(originalName), 'Research-Paper.pdf')
})

test('finalized customer order detail resolves only its matching file', () => {
  const detail = {
    files: [
      { id: otherFileId, original_file_name: 'Other.pdf' },
      { id: fileId, original_file_name: 'Customer-Document.docx' },
    ],
  }
  assert.equal(
    trustedOriginalFileNameFromProjection(detail, fileId),
    'Customer-Document.docx',
  )
  assert.equal(trustedOriginalFileNameFromProjection(detail, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), null)
})

test('wrong-branch or other-customer projections cannot supply filename metadata', () => {
  assert.equal(trustedOriginalFileNameFromProjection([], fileId), null)
  assert.equal(trustedOriginalFileNameFromProjection({ files: [] }, fileId), null)
  assert.equal(trustedOriginalFileNameFromProjection({ files: [
    { id: otherFileId, original_file_name: 'Not-Authorized.pdf' },
  ] }, fileId), null)
})

test('expanded filename is re-resolved through authenticated role projections', () => {
  assert.match(contextSource, /role === 'customer'[\s\S]*get_registered_customer_order_detail/)
  assert.match(contextSource, /role === 'branch_admin'[\s\S]*get_branch_order_canonical_files/)
  assert.match(contextSource, /trustedOriginalFileNameFromProjection\([\s\S]*finalizedFileResult\.data,[\s\S]*fileId/)
  assert.doesNotMatch(contextSource, /\.from\(['"]order_files['"]\)/)
})

test('browser supplies only a validated order locator and cannot supply filename authority', () => {
  assert.match(routeSource, /getSecurePdfViewerContext\(fileId, undefined, orderId\)/)
  assert.match(routeSource, /searchParams: Promise<\{ orderId\?: string \}>/)
  assert.doesNotMatch(routeSource, /searchParams: Promise<\{[^}]*filename/i)
  assert.match(viewerSource, /\?orderId=\$\{encodeURIComponent\(finalizedOrderId\)\}/)
  assert.doesNotMatch(viewerSource, /\?(?:filename|name|originalFileName)=/i)
})

test('trusted finalized order locator is supplied by customer and staff server projections', () => {
  assert.match(staffSource, /orderId=\{order\.id\}/)
  assert.match(customerSource, /orderId=\{order\.id\}/)
})
